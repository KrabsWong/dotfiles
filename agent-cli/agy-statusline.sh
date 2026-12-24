#!/usr/bin/env bash
# Antigravity CLI (agy) 状态栏：沿用 statusline.sh 的 UI 设定，仅使用官方 stdin JSON 与 transcript_path。

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
source "$SCRIPT_DIR/lib/format/format.sh"
source "$SCRIPT_DIR/lib/git/git_info.sh"
source "$SCRIPT_DIR/lib/parse/agy_parse_input.sh"
source "$SCRIPT_DIR/lib/parse/agy_parse_transcript.sh"
source "$SCRIPT_DIR/lib/render/agy_render.sh"

main() {
    local tools_mode show_quota arg
    local current_dir model_display model_id model_effort conversation_id transcript_path display_identifier
    local context_used_pct context_window_size context_input_tokens context_output_tokens cache_read_tokens
    local agent_state cycle_mode quota_5h_rem quota_5h_reset quota_w_rem quota_w_reset is_orchestrator
    local runtime input_tokens output_tokens tool_calls tool_calls_known tool_names transcript_has_usage cache_hit_pct
    local planner_model executor_model latest_model active_role
    local branch git_is_dirty is_worktree

    tools_mode=simple
    show_quota=1
    for arg in "$@"; do
        case "$arg" in
            --tools=simple) tools_mode=simple ;;
            --tools=full) tools_mode=full ;;
            --no-quota) show_quota=0 ;;
            *) printf '未知参数：%s（支持 --tools=simple、--tools=full、--no-quota）\n' "$arg" >&2; exit 2 ;;
        esac
    done

    agy_parse_input
    agy_parse_transcript "$SCRIPT_DIR/lib/jq/agy_transcript.jq"
    agy_prepare_usage
    collect_git_info
    render_agy_statusline
}

main "$@"
