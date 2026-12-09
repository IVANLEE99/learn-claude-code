# whisper-asr — 本地离线语音转文字

把 iPhone 录音、会议录音、面试录音转成文本和字幕。**全程本地运行，不上传云端，免费。**

## 为什么用它

| | whisper-asr | 在线转写服务 |
| --- | --- | --- |
| 隐私 | ✅ 音频不出本机 | ❌ 上传到服务器 |
| 费用 | ✅ 免费 | 按分钟计费 |
| 网络 | ✅ 断网可用 | 需要联网 |
| 速度 | 27 分钟录音 ≈ 5 分钟（M 系列 Metal） | 取决于上传带宽 |

适合：面试录音、会议纪要、访谈整理、播客转稿、课程录音。

## 安装

```bash
# 检查环境
~/.claude/skills/whisper-asr/scripts/install_whisper.sh --check

# 完整安装（编译 whisper.cpp + 下载模型，约 2GB）
~/.claude/skills/whisper-asr/scripts/install_whisper.sh
```

首次安装约 3–5 分钟（编译 2 分钟 + 模型下载 1.5GB）。

## 使用

```bash
# 最简单：输出到音频同目录
~/.claude/skills/whisper-asr/scripts/transcribe.sh ~/Downloads/录音.m4a

# 指定输出目录
~/.claude/skills/whisper-asr/scripts/transcribe.sh ~/Downloads/录音.m4a ~/Downloads/转写

# 加领域提示词（强烈推荐，专有名词识别率显著提升）
~/.claude/skills/whisper-asr/scripts/transcribe.sh 录音.m4a ./out \
  "技术面试，涉及前端、全栈、Vue、webpack、K8s、AI、Agent、Cursor"

# 换模型（默认 large-v3-turbo）
~/.claude/skills/whisper-asr/scripts/transcribe.sh 录音.m4a ./out "" large-v3
```

输出两个文件：

- `<文件名>.txt` — 纯文本，按段分行
- `<文件名>.srt` — 带时间戳字幕，可直接导入 Premiere / Final Cut / 剪映

## 模型对比

| 模型 | 大小 | 速度 | 适用 |
| --- | --- | --- | --- |
| `large-v3-turbo` | 1.5G | 快 6–8 倍 | **默认推荐**，嘈杂录音更稳 |
| `large-v3` | 2.9G | 慢 | 干净录音追求极限精度 |
| `medium` | 1.4G | 中 | 内存紧张 |
| `small` | 460M | 快 | 只要大意 |

> ⚠️ 实测：`large-v3` 在嘈杂录音（餐厅、街道）上会陷入整段重复幻觉，
> `large-v3-turbo` 反而更稳。详见 SKILL.md 坑 1。

## 转写质量

`transcribe.sh` 内置了三项调优，缺一不可：

1. **loudnorm 响度标准化**（-16 LUFS）— 手机录音平均只有 -28dB，偏轻会大量漏句
2. **Silero VAD 跳过静音** — 静音段是 whisper 幻觉的主要来源
3. **领域提示词** — 把专有名词喂给模型，识别率明显提升

## 依赖

- macOS（Apple Silicon 走 Metal 加速）
- `ffmpeg`、`cmake`、`git`：`brew install ffmpeg cmake git`
- 磁盘约 2GB

## 文件位置

```
~/.claude/skills/whisper-asr/
├── SKILL.md
├── README.md
└── scripts/
    ├── install_whisper.sh
    └── transcribe.sh

~/.local/share/whisper-cpp/bin/       # whisper-cli + dylib
~/.local/share/whisper-models/        # 模型
```
