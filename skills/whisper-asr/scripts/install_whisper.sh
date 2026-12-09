#!/bin/bash
# install_whisper.sh — 安装/检查 whisper.cpp 本地转写环境
#
# 用法:
#   install_whisper.sh --check    # 只检查，不就绪则退出码 1
#   install_whisper.sh            # 完整安装（编译 + 下载模型）
#
# 安装位置:
#   ~/.local/share/whisper-cpp/bin/     whisper-cli + 6 个 dylib
#   ~/.local/share/whisper-models/      模型文件

set -euo pipefail

INSTALL_BIN="$HOME/.local/share/whisper-cpp/bin"
INSTALL_MODELS="$HOME/.local/share/whisper-models"
WHISPER_CLI="$INSTALL_BIN/whisper-cli"
MODEL="$INSTALL_MODELS/ggml-large-v3-turbo.bin"
VAD_MODEL="$INSTALL_MODELS/ggml-silero-v5.1.2.bin"
BUILD_DIR="$HOME/.local/share/whisper-cpp/src"

HF_BASE="${HF_BASE:-https://huggingface.co}"

CHECK_ONLY=0
[ "${1:-}" = "--check" ] && CHECK_ONLY=1

# ---------- 检查 ----------
check_env() {
  local ok=1
  echo "==> 检查环境"

  for cmd in ffmpeg cmake git; do
    if command -v "$cmd" >/dev/null 2>&1; then
      printf "  %-10s ✅ %s\n" "$cmd" "$(command -v "$cmd")"
    else
      printf "  %-10s ❌ 未安装（brew install %s）\n" "$cmd" "$cmd"
      ok=0
    fi
  done

  if [ -x "$WHISPER_CLI" ]; then
    printf "  %-10s ✅ %s\n" "whisper" "$WHISPER_CLI"
  else
    printf "  %-10s ❌ 未安装（%s）\n" "whisper" "$WHISPER_CLI"
    ok=0
  fi

  if [ -f "$MODEL" ]; then
    printf "  %-10s ✅ %s (%s)\n" "模型" "$(basename "$MODEL")" "$(du -h "$MODEL" | cut -f1)"
  else
    printf "  %-10s ❌ 未下载（%s）\n" "模型" "$MODEL"
    ok=0
  fi

  if [ -f "$VAD_MODEL" ]; then
    printf "  %-10s ✅ %s\n" "VAD" "$(basename "$VAD_MODEL")"
  else
    printf "  %-10s ⚠️  未下载（可选，但没有它会增加幻觉）\n" "VAD"
  fi

  [ "$ok" = 1 ]
}

if [ "$CHECK_ONLY" = 1 ]; then
  if check_env; then
    echo "==> 环境就绪"
    exit 0
  else
    echo "==> 环境未就绪，运行不带 --check 的本脚本进行安装" >&2
    exit 1
  fi
fi

# ---------- 依赖检查 ----------
for cmd in ffmpeg cmake git; do
  command -v "$cmd" >/dev/null 2>&1 || {
    echo "缺少依赖: $cmd" >&2
    echo "请先执行: brew install ffmpeg cmake git" >&2
    exit 1
  }
done

mkdir -p "$INSTALL_BIN" "$INSTALL_MODELS"

# ---------- 编译 whisper.cpp ----------
if [ ! -x "$WHISPER_CLI" ]; then
  echo "==> 编译 whisper.cpp（约 2 分钟）"
  rm -rf "$BUILD_DIR"
  mkdir -p "$(dirname "$BUILD_DIR")"
  git clone --depth 1 https://github.com/ggml-org/whisper.cpp.git "$BUILD_DIR"
  cmake -S "$BUILD_DIR" -B "$BUILD_DIR/build" \
    -DCMAKE_BUILD_TYPE=Release \
    -DWHISPER_METAL=ON \
    -DWHISPER_COREML=OFF \
    -DWHISPER_BUILD_TESTS=OFF \
    -DWHISPER_BUILD_EXAMPLES=ON >/dev/null
  cmake --build "$BUILD_DIR/build" -j "$(sysctl -n hw.ncpu)" --target whisper-cli

  # 二进制 + 全部 dylib 一起拷（rpath 指向编译目录，不能只拷二进制，见 SKILL.md 坑 4）
  cp "$BUILD_DIR/build/bin/whisper-cli" "$INSTALL_BIN/"
  cp "$BUILD_DIR"/build/bin/lib*.dylib "$INSTALL_BIN/"
  # 修正 rpath：原路径是编译目录，编译目录将来会被删
  install_name_tool -delete_rpath "$BUILD_DIR/build/bin" "$WHISPER_CLI" 2>/dev/null || true
  install_name_tool -add_rpath "$INSTALL_BIN" "$WHISPER_CLI"
  echo "    ✅ 编译完成"
else
  echo "==> whisper-cli 已存在，跳过编译"
fi

# ---------- 下载模型 ----------
download() {
  local url="$1" dest="$2" name="$3"
  if [ -f "$dest" ]; then
    echo "==> $name 已存在，跳过"
    return 0
  fi
  echo "==> 下载 $name"
  curl -L --fail --retry 2 -o "$dest.part" "$url" || {
    echo "    ❌ 下载失败: $url" >&2
    echo "    可尝试镜像: HF_BASE=https://hf-mirror.com $0" >&2
    rm -f "$dest.part"
    return 1
  }
  mv "$dest.part" "$dest"
  echo "    ✅ $(du -h "$dest" | cut -f1)"
}

download "$HF_BASE/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo.bin" \
  "$MODEL" "large-v3-turbo 模型（1.5GB）"

download "$HF_BASE/ggml-org/whisper-vad/resolve/main/ggml-silero-v5.1.2.bin" \
  "$VAD_MODEL" "Silero VAD 模型（864KB）"

# ---------- 冒烟测试 ----------
echo "==> 冒烟测试"
if "$WHISPER_CLI" --version >/dev/null 2>&1; then
  echo "    ✅ whisper-cli 可执行"
else
  echo "    ❌ whisper-cli 无法运行（dylib 缺失？）" >&2
  exit 1
fi

echo ""
echo "==> 安装完成"
echo "  二进制: $INSTALL_BIN"
echo "  模型:   $INSTALL_MODELS"
echo ""
echo "转写: $(dirname "$0")/transcribe.sh 录音.m4a"
