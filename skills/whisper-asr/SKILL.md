---
name: whisper-asr
description: 本地离线语音转文字（whisper.cpp + Metal GPU）。把 iPhone 录音 / m4a / mp3 / wav / 会议录音 / 面试录音转成文本、SRT 字幕，并可整理成带说话人的对话稿。全程本地运行，不上传云端，免费。触发词：语音转文字、录音转文字、转写、转录、听写、音频转文字、m4a 转文字、把录音变成文字、字幕生成、srt、transcribe、whisper、本地转写、面试录音整理、会议纪要
version: 1.0.0
---

# whisper-asr — 本地离线语音转文字

用 `whisper.cpp` + `large-v3-turbo` 在 Mac 上本地转写，Metal GPU 加速。
27 分钟录音约 5 分钟转完，不联网、不上传、免费。

---

## 触发条件

用户说：

- 「语音转文字」「录音转文字」「音频转文字」「把这段录音变成文字」
- 「转写」「转录」「听写」「字幕生成」「srt」
- 「transcribe」「whisper」「本地转写」
- 给了一个 `.m4a` / `.mp3` / `.wav` 文件问「怎么转成文本」
- 「面试录音整理」「会议录音整理」「把录音整理成对话稿」

**如果用户只是问「怎么做」，先给结论 + 命令；如果给了文件路径，直接跑。**

---

## 快速开始

```bash
# 1) 检查环境（首次会自动编译 whisper.cpp + 下载模型，约 1.5GB）
~/.claude/skills/whisper-asr/scripts/install_whisper.sh

# 2) 转写（默认中文、turbo 模型、自动 VAD + 响度标准化）
~/.claude/skills/whisper-asr/scripts/transcribe.sh 录音.m4a

# 3) 指定输出目录 + 领域提示词（显著改善专有名词）
~/.claude/skills/whisper-asr/scripts/transcribe.sh 录音.m4a ~/Downloads/转写 "技术面试，涉及前端、全栈、AI、K8s、OpenLayers"
```

输出：`<文件名>.txt`（纯文本）+ `<文件名>.srt`（带时间戳字幕）。

---

## 执行流程（Claude 按此顺序做）

### Step 1 — 定位文件

用户没给路径时，先找：

```bash
find ~/Downloads ~/Desktop ~/Movies -maxdepth 2 -iname "*.m4a" -mtime -14 2>/dev/null
```

iPhone 语音备忘录导出的文件通常是 `<标题>.m4a`，AAC 单声道 48kHz。

用 `ffprobe` 确认时长和格式：

```bash
ffprobe -v error -show_entries format=duration -show_entries stream=codec_name,sample_rate,channels \
  -of default=noprint_wrappers=1 "文件.m4a"
```

### Step 2 — 检查/安装环境

```bash
~/.claude/skills/whisper-asr/scripts/install_whisper.sh --check
```

- 退出码 0 → 环境就绪，进 Step 3
- 非 0 → 运行不带 `--check` 的版本做完整安装（编译约 2 分钟，模型下载约 1.5GB）

### Step 3 — 转写

```bash
~/.claude/skills/whisper-asr/scripts/transcribe.sh "<文件>" "<输出目录>" "<领域提示词>"
```

**领域提示词很重要**。把录音里可能出现的专有名词列进去（技术栈、人名、公司名、业务术语），
whisper 的 initial prompt 会显著提升这些词的识别率。例如：

- 技术面试：`技术面试，涉及前端、全栈、Vue、React、webpack、K8s、AI、Agent、Cursor`
- 医疗：`门诊对话，涉及高血压、糖尿病、CT、核磁、处方`
- 商务：`商务谈判，涉及合同、报价、交付周期、验收标准`

转写是长任务（27 分钟音频约 5 分钟），用后台运行 + 监视器等完成，不要前台阻塞。

### Step 4 — 质检

转写完成后**必须检查**，不要直接交付：

```bash
# 幻觉残留：whisper 在静音段会吐出固定句子
grep -c "点赞\|订阅\|明镜\|字幕由\|Amara" 输出.txt

# 覆盖度：最后一条字幕时间戳应接近音频总时长
tail -3 输出.srt
```

- 幻觉计数 > 0 且集中在开头 → 正常（前几秒无人声），整理稿里删掉即可
- 幻觉大面积重复（整段整段相同）→ 模型选错了，见坑 1，换回 `large-v3-turbo`
- 最后时间戳远小于总时长 → 音频尾部可能损坏，用 `ffmpeg` 截取尾部单独跑

### Step 5 —（可选）整理成对话稿

用户要「整理稿」「对话稿」「会议纪要」时，把 `.txt` 改写成可读版本：

1. **分块**：每 100–150 行切成一块，逐块处理（避免上下文过长丢细节）
2. **去口水词**：删「嗯」「呃」「就是」「然后」这类填充词，但**不要删掉语义**
3. **修正同音错字**：按上下文改（如「全账」→「全栈」、「线木」→「项目」、「view」→「Vue」）
4. **分说话人**：根据问答关系判断，标注 **面试官** / **候选人**（或 主持人 / 嘉宾）
5. **分章节**：按话题切段，每段加小标题
6. **不确定的词标 `（音）`**：绝不编造。整理稿开头写清楚：
   > 标 **（音）** 处为原音频不清晰、按上下文推测的词，引用前请核对原音。

整理稿存为 `<标题> 对话整理稿.md`，和原始 `.txt`、`.srt` 放在同一目录。

### Step 6 — 交付

告诉用户：

- 三个文件分别是什么、推荐看哪个
- 转写耗时和模型
- 哪些地方识别不确定（列出 `（音）` 的词）

---

## 参数与调优

### 模型选择

| 模型 | 文件 | 大小 | 适用 |
| --- | --- | --- | --- |
| `large-v3-turbo` | `ggml-large-v3-turbo.bin` | 1.5G | **默认**。质量接近 large-v3，速度 6–8 倍，**嘈杂录音上更稳** |
| `large-v3` | `ggml-large-v3.bin` | 2.9G | 干净录音追求极限精度；**嘈杂录音会陷入重复幻觉，见坑 1** |
| `medium` | `ggml-medium.bin` | 1.4G | 机器内存紧张时 |
| `small` | `ggml-small.bin` | 460M | 只要大意、不在乎错字 |

切换：`transcribe.sh 文件.m4a 输出目录 "" large-v3`（第 4 个参数）。

### 关键参数（脚本已内置最佳组合）

| 参数 | 作用 | 为什么 |
| --- | --- | --- |
| `loudnorm=I=-16:TP=-1.5:LRA=11` | 响度标准化 | 手机录音平均只有 -28dB，偏轻会掉识别率 |
| `--vad -vm ggml-silero-v5.1.2.bin` | 跳过静音 | 静音段是幻觉的主要来源 |
| `-l zh` | 强制中文 | `auto` 在中文录音上会误判成日文/英文 |
| `-t 8` | CPU 线程 | M 系列 8 核，配合 Metal |
| `--prompt` | 领域词表 | 专有名词识别率显著提升 |

---

## 坑（实测沉淀）

### 坑 1：完整 `large-v3` 在嘈杂录音上会整段重复幻觉

2026-12-09 实测：27 分钟餐厅环境面试录音，`large-v3` + VAD 从第 3 秒起整段输出
「请不吝点赞 订阅 转发 打赏支持明镜与点点栏目」，连续 8 分钟不带停。
同一音频换 `large-v3-turbo` + 同样的 VAD/响度参数，输出正常可读。

**结论：默认永远用 turbo。** 只有用户明确说「录音很干净、要最高精度」才试 large-v3，
且必须先跑 2 分钟试听片段验证不幻觉。

### 坑 2：「请不吝点赞 订阅 转发 打赏支持明镜与点点栏目」是 whisper 的经典幻觉

这句话来自训练数据里的 YouTube 字幕，出现在**静音/纯噪声段**。
没有 VAD 时几乎必现，通常集中在开头和结尾。

判断：如果整段只有开头 1–3 条是这个，属正常，删掉即可；
如果大面积重复，说明音频信噪比太低或模型选错（见坑 1）。

### 坑 3：手机录音音量偏轻，必须先 loudnorm

iPhone 录音在安静环境平均音量约 -28dB。whisper 对小音量不鲁棒，
直接转会出现大量漏句。`loudnorm` 标准化到 -16 LUFS 后识别率明显提升。
脚本已内置，不要跳过。

### 坑 4：`whisper-cli` 的 rpath 指向编译目录，不能单独拷贝二进制

`otool -l whisper-cli` 显示 `LC_RPATH = /tmp/whisper-src/whisper.cpp/build/bin`。
单独 `cp whisper-cli` 到别处会报 `dyld: Library not loaded`。
要么**连同 6 个 dylib 一起拷**（libwhisper/libggml/libggml-base/libggml-cpu/libggml-blas/libggml-metal），
要么用 `install_name_tool -add_rpath` 改路径。`install_whisper.sh` 用前者。

**`/tmp` 会被系统清理**——不要把编译产物留在 `/tmp` 当作长期安装。

### 坑 5：Homebrew 装 whisper.cpp 可能卡在源码编译 libomp

2026-12-09 实测：`brew install whisper.cpp`（原 `whisper-cpp`，已改名）在 Tier 3 环境
从源码编译 `libomp`，10 分钟未完成，且锁住 Cellar 导致并发安装报
`A process has already locked /opt/homebrew/Cellar/whisper.cpp`。
同时 GitHub API 对该网络限流（`API rate limit exceeded`），拿不到预编译 asset 列表。

**结论：不要依赖 brew。** 直接 `git clone --depth 1` + `cmake` 编译，
8 核机器约 2 分钟完成，且能开 Metal。

### 坑 6：`-l auto` 在中文录音上会误判

中文录音用 `auto` 偶尔被识别成日文或英文，输出全是假名/乱码。
**中文录音一律显式 `-l zh`。**

### 坑 7：VAD 裁掉静音后，SRT 时间戳仍然对齐原音频

whisper.cpp 的 VAD 会建立 `time mapping table`，把压缩后的时间轴映射回原始时间轴
（日志里 `Created time mapping table with 1580 points`）。
所以 `.srt` 可以直接导入剪辑软件对齐原视频/音频，不需要手动偏移。
本次实测：VAD 压缩掉 23.2% 的样本，SRT 最后一条 `00:27:02`，音频总长 27:29.6，对齐正确。

### 坑 8：整理稿里不确定的词必须标 `（音）`，不能猜

ASR 在专有名词上必然出错（「全栈」→「全章」、「项目」→「线木」、「Vue」→「view」）。
整理时按上下文修正是合理的，但**改不动的词必须标注**，否则用户会当成原文引用。
本次整理稿标了 20+ 处 `（音）`，全部是上下文能推断但发音不清晰的词。

---

## 目录结构

```
~/.claude/skills/whisper-asr/
├── SKILL.md
└── scripts/
    ├── install_whisper.sh   # 检查/编译 whisper.cpp + 下载模型
    └── transcribe.sh        # 主转写脚本
```

运行时依赖（不在 skill 目录内）：

```
~/.local/share/whisper-cpp/bin/        # whisper-cli + dylib
~/.local/share/whisper-models/         # ggml-large-v3-turbo.bin 等模型
```

---

## 环境要求

| 项 | 要求 |
| --- | --- |
| 系统 | macOS（Apple Silicon 走 Metal；Intel 也能跑，只是慢） |
| 依赖 | `ffmpeg`、`cmake`、`git`（`brew install ffmpeg cmake git`） |
| 磁盘 | 约 2GB（编译产物 + turbo 模型） |
| 内存 | 8GB 可用（turbo 模型常驻约 2GB） |
| 网络 | 仅首次安装需要（拉源码 + 模型） |

模型下载源：

```
https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo.bin
https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3.bin
https://huggingface.co/ggml-org/whisper-vad/resolve/main/ggml-silero-v5.1.2.bin
```

国内网络慢时可用 `hf-mirror.com` 替换域名。
