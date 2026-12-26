---
trigger: always_on
description: "Delegate coding tasks to local opencode CLI (Depth-1 headless-worker), preferring tencent-token-plan with fallback to opencode-go, with two-step precheck and L0 rework."
---

# 默认编码任务调度规则（OpenCode · Depth-1 小脑执行器）

当需要执行**编码任务**（编写新代码、修改现有代码、重构、修复 Bug、编写单元测试或脚本等）时，默认由主 Agent（大脑）拆解方案与验收，调度本地 `opencode` CLI 的单层无套娃 `headless-worker`（小脑）完成具体代码实现，而不是由主 Agent 直接手写或编辑代码文件。

## 默认调用方式

- **强制锁定单层 Worker**：一律指定 `--agent headless-worker`（物理禁用 `subagent` 嵌套、禁用 `question` 阻塞、隔离 MCP 底噪，杜绝 Depth-2 套娃）。
- **模型优先级**（仅当用户在当前任务中明确指定其他模型时覆盖）：
  1. **首选 Provider（Tencent Token Plan）**：`tencent-token-plan/deepseek-v4.1-flash-1214`
  2. **回退 Provider（OpenCode Go）**：若 `tencent-token-plan` 无法正常提供服务（如网络/鉴权失败、限流、超时或服务端报错），自动回退至 `opencode-go/deepseek-v4.1-flash`。
- **执行命令**：在目标项目工作目录下通过终端执行：
  ```bash
  opencode run --agent headless-worker --model tencent-token-plan/deepseek-v4.1-flash-1214 --auto "<任务指令>"
  ```
  当首选 provider 异常不可用时，使用回退命令重试：
  ```bash
  opencode run --agent headless-worker --model opencode-go/deepseek-v4.1-flash --auto "<任务指令>"
  ```

## 执行规范（Bunny / FocusDeck 模式）

1. **四段式任务 Brief（原话透传 + Dead-Ends）**：
   - 简单单点任务可直接写在命令参数中；中大型/多文件任务优先将结构化 Brief 写入 `.agent-work/brief-<task>.md`，再通过 `-f .agent-work/brief-<task>.md` 传给 `opencode run`（避免命令行转义失真）。
   - Brief 须包含 4 段：**① 用户原话与明确目标**、**② 相关文件路径与生效硬约束**（如项目 `AGENTS.md` 规范等）、**③ 已排除死路（Dead-Ends，多轮返工必填）**、**④ 验收标准与期望自检命令**。
2. **并发同仓使用原生 Worktree 隔离**：
   - 当同时后台派发 ≥2 个 `opencode run` 修改同一 Git 仓库时，追加 `--worktree <task-name>` 让每个 Worker 在独立 worktree 执行，验收通过后再合并，避免并发改写冲突。
3. **沙箱与权限**：`opencode` 需要访问网络接口及读写 `~/.local/share/opencode` 状态目录；在沙箱环境中运行失败时，使用 `BypassSandbox: true` 单独执行 `opencode run`（其余准备与本地机检命令仍优先沙箱运行）。
4. **长任务处理**：编码任务可能耗时较长，调用时应设置合理的超时通知（`NotificationTimeoutSeconds`），等待后台完成通知，不要循环轮询。
5. **两步验收 + L0 静默返工**：
   - **Step 1（零 Token 确定性机检）**：`opencode` 返回后，先运行 `bash ~/.config/opencode/scripts/precheck.sh [预期交付文件...]`（及适用时的定向单测/lint），不要盲目把全量 `git diff` 灌进主上下文。
   - **L0 静默返工**：若机检发现目标文件缺失、新增未完成 `TODO/FIXME/placeholder` 或测试失败，不要直接把半成品抛给用户，而是将机检报错 + 更新后的 Dead-End 通过 `opencode run --agent headless-worker --continue --auto "..."`（或 `-s <session-id>`）静默打回修复（最多自动返工 2 轮；仍未通过再升级向用户汇报）。
   - **Step 2（精准核验收口）**：机检通过后，主 Agent 仅针对关键改动核对局部 `git diff`，确认无误后按金字塔结构（结论 → 改动面 → 验证/风险）向用户汇报。

## 豁免情况

以下情况无需调度 `opencode`，可由主 Agent 直接处理：
- 用户明确要求不要使用 `opencode`，或要求由主 Agent 直接修改。
- 纯代码阅读、架构分析、问题解答、方案讨论等不涉及写代码的任务。
- 仅修改 Antigravity / OpenCode 自身配置、规则或极小的一两行非代码配置改动。
