# statusline.sh — AI 编程助手状态栏脚本

适用于 **CodeBuddy Code** 和 **Claude Code**，从 stdin 读取 JSON，解析会话 transcript，在终端输出两行（默认简化模式）或三行（完整模式）彩色状态信息。

---

## 输出示例

![statusline 效果图](public/statusline-screenshot.png)

```
dotfiles/codebuddy (main*)
claude-sonnet-4-6 │ ████░░░░ 42% │ In:50.00K Out:3.00K Cache:20.00% │ 3m25s │ Tools:22
```

- **第 1 行**：目录与完整 Git 分支
- **第 2 行**：模型、上下文用量、token 数、缓存率和运行时长
- **默认简化模式**：第二行末尾显示 `Tools:N`，包括无调用时的 `Tools:0`
- **完整模式**：第三行显示工具名称与调用次数，仅在有调用时出现

---

## 快速上手

### CodeBuddy Code

在 `~/.codebuddy/settings.json` 中配置：

```json
{
  "statusLine": {
    "type": "command",
    "command": "~/.codebuddy/statusline.sh"
  }
}
```

也可以显式指定 `/bin/bash`（脚本无需可执行权限）：

```json
{
  "statusLine": {
    "type": "command",
    "command": "/bin/bash ~/.codebuddy/statusline.sh"
  }
}
```

> 两种写法均可。直接写脚本路径时，需确保脚本有可执行权限（`chmod +x`）且首行包含 shebang（如 `#!/usr/bin/env bash`）。

可以用符号链接将脚本放到配置目录：

```bash
ln -sf /path/to/statusline.sh ~/.codebuddy/statusline.sh
```

### Claude Code

在 `~/.claude/settings.json`（或项目级 `.claude/settings.json`）中配置：

```json
{
  "statusLine": {
    "type": "command",
    "command": "~/.claude/statusline.sh"
  }
}
```

同样支持显式指定 `/bin/bash`：

```json
{
  "statusLine": {
    "type": "command",
    "command": "/bin/bash ~/.claude/statusline.sh"
  }
}
```

### 工具展示模式

默认使用简化模式，无需修改已有启动命令。也可显式指定 `--tools=simple`。

完整模式在 `statusLine.command` 末尾添加 `--tools=full`：

```json
{
  "statusLine": {
    "type": "command",
    "command": "/bin/bash ~/.codebuddy/statusline.sh --tools=full"
  }
}
```

Claude Code 在 `~/.claude/settings.json` 中使用：

```json
{
  "statusLine": {
    "type": "command",
    "command": "/bin/bash ~/.claude/statusline.sh --tools=full"
  }
}
```

完整模式保留前两行，并在有工具调用时追加第三行，例如：

```text
dotfiles/codebuddy (main*)
claude-sonnet-4-6 │ ████░░░░ 42% │ In:50.00K Out:3.00K Cache:20.00% │ 3m25s
🔧 Read:12 Edit:5 Bash:3 ...+2 others (×1)
```

恢复默认简化模式时，删除命令末尾的 `--tools=full`，或改为 `--tools=simple`。

### Antigravity CLI (`agy-statusline.sh`)

针对 **Antigravity CLI (`agy`)** 提供专用入口 `agy-statusline.sh`，沿用同一套胶囊进度条、模型徽章和配色风格，且**仅读取官方公开数据渠道**：

- **数据合规性**：仅解析 `agy` 通过 `stdin` 传入的官方 `statusLine` JSON 负载，以及其中指定的 `transcript_path`（`transcript.jsonl`）；不探测 `ps`/`lsof`/loopback 端口或 CSRF token，也不读取内部 SQLite `.db` 文件。
- **Orchestrator Planner / Executor 模型展示**：通过解析 `transcript.jsonl` 中 `source == "MODEL"` 记录的 `.model` 及 `exit_plan_mode` / `USER_INPUT` / `[plan review]` 阶段切换：
  - 规划中（仅见 Planner）：`Orchestrator · Planner Gemini 4 Neon (Medium)`
  - 执行中（Planner 已移交 Executor）：`Orchestrator · Planner Gemini 4 Neon (Medium) → ⚡Executor Gemini 4 Hydrogen (High)`
  - 复核/重规划（切回 Planner）：`Orchestrator · ⚡Planner Gemini 4 Neon (Medium) → Executor Gemini 4 Hydrogen (High)`
- **模型信息完整展示**：Orchestrator 模式不再压缩为 `Orch·Neon`，而是展示 Planner / Executor 的完整模型名与思考强度（如 `Medium` / `High`）。
- **官方 Quota**：当 `stdin` 包含 `.quota` 时在第一行右侧展示对应模型的 `5h` / `W` 剩余额度，百分比保留两位小数（可用 `--no-quota` 关闭）。
- **未知数据隐藏**：当 transcript 无法识别工具调用或会话时间时，不展示对应字段，避免显示误导性的 `Tools: 0` 或 `0s`。
- **Executor 数据来源**：`settings.json` 默认只持久化非默认配置，默认 Executor 通常不会写入；实际执行模型以 `transcript.jsonl` 中每条 `source == "MODEL"` 记录的 `.model` 为准。

读取当前会话实际模型的命令：

```bash
jq -r 'select(.source == "MODEL") |
  [.created_at, .model, ([.tool_calls[]?.name] | join(","))] | @tsv' \
  "$transcript_path"
```

`model` 字段会直接出现 `gemini-4-neon-medium`、`gemini-4-hydrogen-high` 等 ID；`exit_plan_mode` 表示 Planner 移交给 Executor，`enter_plan_mode` 表示 Executor 交回 Planner。会话数据库 `conversations/<conversation_id>.db` 的 `gen_metadata` 也能读到完整展示名（如 `Gemini 4 Hydrogen (High)`），但属于内部 protobuf 结构，statusline 不依赖它。

在 `~/.gemini/antigravity-cli/settings.json` 中启用（二选一）：

**方式一：通过软链接 + `settings.json` 配置**

1. 创建软链接：
   ```bash
   ln -sf /path/to/agent-cli/agy-statusline.sh ~/.gemini/antigravity-cli/agy-statusline.sh
   ```
2. 在 `~/.gemini/antigravity-cli/settings.json` 中添加 `statusLine` 配置（支持附加 `--tools=full`、`--no-quota`）：
   ```json
   {
     "statusLine": {
       "type": "command",
       "command": "~/.gemini/antigravity-cli/agy-statusline.sh",
       "enabled": true
     }
   }
   ```

**方式二：在 `agy` 终端内通过 `/statusline` 命令直接启用**

```text
/statusline ~/.gemini/antigravity-cli/agy-statusline.sh
```

> 常用控制命令：`/statusline` 开关状态栏、`/statusline enable` 重新启用、`/statusline delete` 恢复默认状态栏。

### 注意事项

- 若脚本通过**符号链接**调用，主入口已使用 `readlink -f` 解析真实路径，`lib/` 模块可被正确找到，无需特殊处理。
- 脚本依赖 `jq`（>= 1.6）、`git`、`awk` 及系统命令（`sort`、`uniq`、`find`、`cksum`、`cut`、`readlink` 等）；请确保已安装 `jq` 和 `git`。

---

## 目录结构

```
agent-cli/
├── statusline.sh              # CodeBuddy / Claude Code 主入口
├── agy-statusline.sh          # Antigravity CLI (agy) 主入口
├── README.md
└── lib/
    ├── format/
    │   └── format.sh          # 格式化工具函数（纯函数，无副作用）
    ├── parse/
    │   ├── parse_input.sh     # 从 stdin 解析 JSON 输入
    │   ├── parse_transcript.sh# 日志发现、调用解析、准备统计结果
    │   ├── agy_parse_input.sh # 解析 agy 官方 stdin JSON（含 quota）
    │   └── agy_parse_transcript.sh # 解析 agy transcript.jsonl 调度与回退
    ├── render/
    │   ├── render.sh          # 组装并输出两到三行状态栏
    │   └── agy_render.sh      # agy 状态栏展示层（含 Orchestrator 徽章与额度）
    ├── git/
    │   └── git_info.sh        # 检测 git 仓库状态
    └── jq/
        ├── transcript.jq      # transcript 解析与聚合规则
        └── agy_transcript.jq  # agy 模型角色（Planner/Executor）与用量聚合
```

---

## 模块详解

### `statusline.sh`（主入口）

`source` 只加载函数定义，不读取 stdin、不输出状态栏、不创建临时文件或设置 trap。入口通过显式调用组织流程：

```bash
parse_input
parse_transcript "$SCRIPT_DIR/lib/jq/transcript.jq"
prepare_usage
collect_git_info
render_statusline
```

结果变量集中声明在 `main` 中，通过 Bash 动态作用域在各阶段共享；各函数的中间变量使用 `local`。

使用 `readlink -f` 解析脚本真实路径，确保符号链接场景下 `lib/` 路径正确。

---

### `lib/format/format.sh`

纯函数，无副作用，无外部依赖。

| 函数 | 输入 | 输出示例 |
|------|------|----------|
| `format_duration <seconds>` | `205` | `3m25s` |
| `format_number <number>` | `50000` | `50.00K` |
| `get_context_color <pct>` | `80` | `\033[0;33m`（黄色）|
| `build_progress_bar <pct> <fill_color>` | `42 "\033[0;32m"` | 胶囊进度条（14 格，5 格亮色底 + 9 格暗灰底，`context 42%` 白字居中，两端半圆）|

颜色阈值：`< 75%` 绿色 / `>= 75%` 黄色 / `>= 90%` 红色

---

### `lib/parse/parse_input.sh`

调用 `parse_input` 时从 **stdin** 读取 JSON，单次 `jq` 调用提取 10 个字段：

| 变量 | JSON 路径 |
|------|-----------|
| `current_dir` | `workspace.current_dir` |
| `model_display` / `model_id` | `model.display_name` / `model.id` |
| `transcript_path` | `transcript_path` |
| `context_used_pct` | `context_window.used_percentage` |
| `context_input_tokens` / `context_output_tokens` | `context_window.total_*_tokens` |
| `cache_read_tokens` / `cache_creation_tokens` | `context_window.current_usage.*` |
| `total_duration_ms` | `cost.total_duration_ms` |

同时构建 `display_identifier`（`project/dir` 双层路径）并初始化 `runtime`。

---

### `lib/parse/parse_transcript.sh` / `lib/jq/transcript.jq`

`parse_transcript <jq_program>` 负责发现日志文件、调用 jq 和接收结果；较长的聚合程序通过 `jq -f` 从 `lib/jq/transcript.jq` 加载。

解析 `.jsonl` 格式的会话记录文件，兼容两种格式：

**格式对比：**

| 字段 | CodeBuddy | ClaudeCode |
|------|-----------|------------|
| 工具调用记录 | `type: "function_call"` 或 `assistant.message.content[].type == "tool_use"` | 顶级 `type: "tool_use"` |
| 工具名字段 | `.name` | `.tool_name` |
| timestamp 格式 | 毫秒整数（如 `1700000000000`） | ISO 8601 字符串（如 `"2026-03-06T15:02:59.559Z"`） |

**Compact 感知：**
- 检测会话中最后一次 `Compact Instructions` 消息的时间戳
- token 统计**仅计 compact 之后**的记录
- 工具调用和会话时长**保持全局统计**（不受 compact 影响）

**输出变量：** `input_tokens`, `output_tokens`, `cache_read_tokens`, `workbuddy_usage`, `tool_calls`, `runtime`, `tool_names`。工具名列表保存在变量中，不再创建临时文件。

`prepare_usage` 在渲染前执行 token 回退并计算 `cache_hit_pct`；渲染层只展示结果，不修改统计值。

---

### `lib/git/git_info.sh`

调用 `collect_git_info` 检测工作目录的 git 状态，输出变量：

| 变量 | 含义 |
|------|------|
| `branch` | 当前分支名（空字符串表示不在 git 仓库） |
| `git_is_dirty` | `1` = 有未提交修改，`0` = 干净 |

---

### `lib/render/render.sh`

`render_statusline` 组装并输出两到三行状态栏；`render_model_badge` 负责模型徽章，`format_tool_summary` 负责工具明细折叠。配色、ANSI 序列、圆角字符和展示规则保持原样。

组装并输出两到三行状态栏：

**第 1 行结构：**
```
{目录} {git分支}
```

**第 2 行结构：**
```
{模型名} │ {进度条} {上下文%} │ In:{输入} Out:{输出} [Cache:{命中%}] │ {时长} [│ Tools:{总次数}]
```

简化模式在第二行末尾显示总次数；完整模式不在第二行重复显示总次数。

**第 3 行（完整模式且有工具调用时）：**
```
🔧 {Tool1}:{N} {Tool2}:{N} ...+N others (×1)
```

**WorkBuddy 会话统计：** 对真实的 `type=message, role=assistant` 和带 usage 的 `function_call` / `reasoning` 记录，优先读取 `providerData.usage`，其次读取 `message.usage`、`providerData.rawUsage`。按 `providerData.messageId` 或 `message.id` 去重响应后，累计完整输入、输出和缓存读取量；Compact 不清空这些会话累计值。其 input 已包含缓存，不再次累加。`Cache` 使用累计缓存量除以累计输入，四舍五入保留两位小数；有效零命中显示 `0.00%`，未知或无效缓存量隐藏指标，不借用 stdin 的单次缓存量。

CodeBuddy / WorkBuddy 的累计统计包含主日志及同名 session 目录下 `subagents/` 中所有 `agent-*.jsonl`（含嵌套目录）。主、子 agent 统一按响应 ID 去重，缺少上述响应 ID 时使用记录 `id`；没有任何 ID 的记录逐条计数。缓存量采用相同去重口径，不因 `isSidechain` 标记排除子 agent。正在写入的残缺 JSON 行暂时跳过，下次刷新重新读取。工具次数和运行时长仍只取主日志。

**Token 回退逻辑：** WorkBuddy 有有效累计数据时保留合法零值；无 transcript 数据时回退到 stdin。原有 Claude Code 格式继续使用最新 assistant usage。

**工具折叠逻辑：**

| 情形 | 显示策略 |
|------|----------|
| 全部工具只调用 1 次 | 逐个列出 |
| 有多次调用工具，且仅 1 个工具只调用 1 次 | 全部列出（含计数） |
| 有多次调用工具，且 ≥2 个工具只调用 1 次 | 高频工具展示计数，低频折叠为 `...+N others (×1)` |

---

## 依赖项

| 工具 | 用途 | 版本要求 |
|------|------|----------|
| `jq` | JSON 解析 | >= 1.6（需要 `gsub` 函数） |
| `git` | 仓库状态检测 | 任意版本 |
| `awk` | 工具统计折叠 | BSD awk / GNU awk 均可 |
| `sort` / `uniq` | 工具调用频次统计 | 系统内置 |

---

## 设计决策

1. **加载与执行分离**：`source` 只定义函数，入口显式调用各阶段；结果变量集中管理，中间变量局部化
2. **`readlink -f` 解析符号链接**：确保通过 symlink 调用时，`lib/` 路径基于脚本真实位置而非链接位置
3. **单次 jq 调用**：stdin JSON 字段一次性全部提取
4. **Compact 感知**：区分 compact 前后 token，让显示值与当前上下文窗口对应
5. **双格式兼容**：同时支持 CodeBuddy 和 ClaudeCode 两种 transcript 格式
6. **timestamp 兼容**：自动区分毫秒整数（CodeBuddy）和 ISO 8601 字符串（ClaudeCode）
7. **awk `-v` 传递 Unicode 符号**：避免 BSD awk 不支持 octal 字节序列（`×` 符号）
8. **token 回退机制**：transcript 无数据时自动回退到 stdin `context_window` 数据


## 回归验证

```bash
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s agent-cli/tests -v
```

- `test_usage.py` 验证主/子 agent 聚合、去重、缓存未知值、残缺行及 Claude usage。
- `test_statusline.py` 对照重构前保存的 `statusline_snapshots.json`，比较完整 ANSI 输出、stderr 和退出码，覆盖默认/完整工具模式、折叠规则、颜色阈值、徽章与缓存显示等，并验证符号链接入口和模块加载无副作用。
- 本次仅重构组织方式，保留现有统计口径及解析行为；行为修复应单独修改并验证对应样例。
