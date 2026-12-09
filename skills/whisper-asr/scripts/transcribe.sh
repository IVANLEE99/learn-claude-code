#!/bin/bash
# transcribe.sh — 本地音频转文字（whisper.cpp + Metal GPU，完全离线）
#
# 用法:
#   transcribe.sh <音频文件> [输出目录] [领域提示词] [模型名]
#
# 示例:
#   transcribe.sh 录音.m4a
#   transcribe.sh 录音.m4a ~/Downloads/转写
#   transcribe.sh 录音.m4a ~/Downloads/转写 "技术面试，涉及前端、全栈、Vue、K8s"
#   transcribe.sh 录音.m4a ~/Downloads/转写 "" large-v3
#
# 输出:
#   <文件名>.txt   纯文本（按段分行）
#   <文件名>.srt   带时间戳字幕，可直接导入剪辑软件

set -euo pipefail

INSTALL_BIN="$HOME/.local/share/whisper-cpp/bin"
INSTALL_MODELS="$HOME/.local/share/whisper-models"
WHISPER="${WHISPER_BIN:-$INSTALL_BIN/whisper-cli}"
VAD_MODEL="${WHISPER_VAD_MODEL:-$INSTALL_MODELS/ggml-silero-v5.1.2.bin}"

if [ $# -lt 1 ]; then
  sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 1
fi

INPUT="$1"
OUTDIR="${2:-$(dirname "$INPUT")}"
PROMPT="${3:-}"
MODEL_NAME="${4:-large-v3-turbo}"
MODEL="${WHISPER_MODEL:-$INSTALL_MODELS/ggml-${MODEL_NAME}.bin}"
BASENAME="$(basename "${INPUT%.*}")"

# ---------- 前置检查 ----------
[ -f "$INPUT" ] || { echo "文件不存在: $INPUT" >&2; exit 1; }
[ -x "$WHISPER" ] || {
  echo "whisper-cli 未安装: $WHISPER" >&2
  echo "先运行: $(dirname "$0")/install_whisper.sh" >&2
  exit 1
}
[ -f "$MODEL" ] || {
  echo "模型未下载: $MODEL" >&2
  echo "可用模型: $(ls "$INSTALL_MODELS" 2>/dev/null | grep '^ggml-' | tr '\n' ' ')" >&2
  exit 1
}
command -v ffmpeg >/dev/null 2>&1 || { echo "缺少 ffmpeg（brew install ffmpeg）" >&2; exit 1; }

mkdir -p "$OUTDIR"

# ---------- 预处理 ----------
# 1) 转 16kHz 单声道（whisper 的硬性输入要求）
# 2) loudnorm 响度标准化到 -16 LUFS（手机录音通常只有 -28dB，偏轻会掉识别率）
TMPWAV="$(mktemp -t asr).wav"
trap 'rm -f "$TMPWAV"' EXIT

echo ">> 预处理音频..."
ffmpeg -y -v error -i "$INPUT" \
  -af "loudnorm=I=-16:TP=-1.5:LRA=11,aresample=16000" \
  -ac 1 -c:a pcm_s16le "$TMPWAV"

# ---------- 组装参数 ----------
ARGS=(-m "$MODEL" -f "$TMPWAV" -l zh -t "$(sysctl -n hw.ncpu)" -bs 5 -bo 5)

# VAD：跳过静音段，是抑制「点赞订阅」幻觉的关键
if [ -f "$VAD_MODEL" ]; then
  ARGS+=(--vad -vm "$VAD_MODEL")
else
  echo ">> 警告: 未找到 VAD 模型，静音段可能出现幻觉（见 SKILL.md 坑 2）" >&2
fi

# 领域提示词：显著提升专有名词识别率
[ -n "$PROMPT" ] && ARGS+=(--prompt "$PROMPT")

ARGS+=(-otxt -osrt -of "$OUTDIR/$BASENAME")

# ---------- 转写 ----------
echo ">> 转写中（模型: $MODEL_NAME，语言: zh）..."
"$WHISPER" "${ARGS[@]}"

# ---------- 质检 ----------
echo ""
echo ">> 质检"

TXT="$OUTDIR/$BASENAME.txt"
SRT="$OUTDIR/$BASENAME.srt"

if [ -f "$TXT" ]; then
  HALLUC=$(grep -c "点赞\|订阅\|明镜\|Amara\|字幕由" "$TXT" 2>/dev/null || true)
  echo "   幻觉残留: ${HALLUC:-0} 处"
  if [ "${HALLUC:-0}" -gt 5 ]; then
    echo "   ⚠️  幻觉较多。若集中在开头属正常（无人声段）；" >&2
    echo "      若大面积重复，说明模型选错，改用 large-v3-turbo（见 SKILL.md 坑 1）" >&2
  fi
  echo "   文本行数: $(wc -l < "$TXT" | tr -d ' ')"
fi

if [ -f "$SRT" ]; then
  DURATION=$(ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$INPUT" 2>/dev/null || echo 0)
  LAST_TS=$(grep -oE "[0-9]{2}:[0-9]{2}:[0-9]{2}" "$SRT" | tail -1)
  echo "   音频时长: $(printf '%.0f' "$DURATION") 秒"
  echo "   末条字幕: $LAST_TS"
fi

echo ""
echo "完成:"
echo "  文本: $TXT"
echo "  字幕: $SRT"
