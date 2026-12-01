#!/usr/bin/env bash
# 读取 Antigravity CLI (agy) statusLine 通过 stdin 传入的官方 JSON 负载。
# 依赖 format_duration；仅定义函数，source 时无副作用。

agy_parse_input() {
    local raw_input jq_tsv dir_name project_name parent_dir
    local raw_dir raw_display raw_id raw_effort raw_conv raw_transcript
    local raw_pct raw_win_size raw_in raw_out raw_cache
    local raw_state raw_mode raw_q5_rem raw_q5_reset raw_qw_rem raw_qw_reset
    local model_lower

    raw_input=$(cat)

    # 初始化全部输出变量（确保即使 stdin 为空或非法 JSON 也安全退出）
    current_dir="null"
    model_display="null"
    model_id="null"
    model_effort=""
    conversation_id=""
    transcript_path="null"
    context_used_pct="null"
    context_window_size=0
    context_input_tokens=0
    context_output_tokens=0
    cache_read_tokens=0
    agent_state=""
    cycle_mode=""
    quota_5h_rem=""
    quota_5h_reset=""
    quota_w_rem=""
    quota_w_reset=""
    is_orchestrator=0

    runtime=""
    input_tokens=0
    output_tokens=0
    tool_calls=0
    tool_calls_known=0
    tool_names=""
    transcript_has_usage=0
    planner_model=""
    executor_model=""
    latest_model=""
    active_role=""

    if [ -n "$raw_input" ]; then
        jq_tsv=$(printf '%s' "$raw_input" | jq -r '
            def s($v): ($v // "") | tostring | if . == "" then "-" else . end;
            def num_s($v): if ($v | type) == "number" then ($v | tostring) else "-" end;
            def model_lower: ((.model.display_name // .model.id // "") | ascii_downcase);
            def pick_quotas:
              (.quota // {}) as $q |
              (model_lower) as $m |
              if ($m | contains("claude") or contains("gpt") or contains("oss")) then
                [$q["3p-5h"], $q["3p-weekly"]]
              elif ($m | contains("argon")) and (($m | contains("orchestrator")) | not) and ($q | has("gemini-argon-wtu-weekly")) then
                [null, $q["gemini-argon-wtu-weekly"]]
              else
                [$q["gemini-5h"], $q["gemini-weekly"]]
              end;
            if type == "object" then
              pick_quotas as [$q5, $qw] |
              [
                s(.workspace.current_dir // .cwd),
                s(.model.display_name),
                s(.model.id),
                s(.model.effort),
                s(.conversation_id // .session_id),
                s(.transcript_path),
                s(.context_window.used_percentage),
                s(.context_window.context_window_size // 0),
                s(.context_window.total_input_tokens // 0),
                s(.context_window.total_output_tokens // 0),
                s(.context_window.current_usage.cache_read_input_tokens // 0),
                s(.agent_state),
                s(.cycle_mode),
                num_s($q5.remaining_fraction),
                num_s($q5.reset_in_seconds),
                num_s($qw.remaining_fraction),
                num_s($qw.reset_in_seconds)
              ] | @tsv
            else empty end
        ' 2>/dev/null)

        if [ -n "$jq_tsv" ]; then
            IFS=$'\t' read -r raw_dir raw_display raw_id raw_effort raw_conv raw_transcript \
                raw_pct raw_win_size raw_in raw_out raw_cache \
                raw_state raw_mode raw_q5_rem raw_q5_reset raw_qw_rem raw_qw_reset <<< "$jq_tsv"

            [ "$raw_dir" != "-" ] && [ -n "$raw_dir" ] && current_dir="$raw_dir"
            [ "$raw_display" != "-" ] && [ -n "$raw_display" ] && model_display="$raw_display"
            [ "$raw_id" != "-" ] && [ -n "$raw_id" ] && model_id="$raw_id"
            [ "$raw_effort" != "-" ] && model_effort="$raw_effort"
            [ "$raw_conv" != "-" ] && conversation_id="$raw_conv"
            [ "$raw_transcript" != "-" ] && [ -n "$raw_transcript" ] && transcript_path="$raw_transcript"
            [ "$raw_pct" != "-" ] && [ -n "$raw_pct" ] && context_used_pct="$raw_pct"
            [ "$raw_win_size" != "-" ] && [ -n "$raw_win_size" ] && context_window_size="$raw_win_size"
            [ "$raw_in" != "-" ] && [ -n "$raw_in" ] && context_input_tokens="$raw_in"
            [ "$raw_out" != "-" ] && [ -n "$raw_out" ] && context_output_tokens="$raw_out"
            [ "$raw_cache" != "-" ] && [ -n "$raw_cache" ] && cache_read_tokens="$raw_cache"
            [ "$raw_state" != "-" ] && agent_state="$raw_state"
            [ "$raw_mode" != "-" ] && cycle_mode="$raw_mode"
            [ "$raw_q5_rem" != "-" ] && quota_5h_rem="$raw_q5_rem"
            [ "$raw_q5_reset" != "-" ] && quota_5h_reset="$raw_q5_reset"
            [ "$raw_qw_rem" != "-" ] && quota_w_rem="$raw_qw_rem"
            [ "$raw_qw_reset" != "-" ] && quota_w_reset="$raw_qw_reset"
        fi
    fi

    # 当 stdin 未给出 used_percentage 时，用 total_input_tokens / context_window_size 兜底
    if [ "$context_used_pct" = "null" ] || [ -z "$context_used_pct" ]; then
        if [ "${context_window_size:-0}" -gt 0 ] 2>/dev/null && [ "${context_input_tokens:-0}" -gt 0 ] 2>/dev/null; then
            context_used_pct=$(LC_ALL=C awk -v inp="$context_input_tokens" -v win="$context_window_size" \
                'BEGIN { pct = inp * 100 / win; if (pct > 100) pct = 100; printf "%.2f", pct }')
        fi
    fi

    # 检测 Orchestrator 模式（兼容 macOS Bash 3.2）
    model_lower=$(printf '%s %s' "$model_display" "$model_id" | tr '[:upper:]' '[:lower:]')
    case "$model_lower" in
        *orchestrator*) is_orchestrator=1 ;;
        *) is_orchestrator=0 ;;
    esac

    # 构建 project/dir 双层路径标识（与 lib/parse/parse_input.sh 保持一致）
    dir_name=$(basename "$current_dir" 2>/dev/null || echo "unknown")
    project_name=""
    if [ -n "$current_dir" ] && [ "$current_dir" != "null" ] && [ "$current_dir" != "unknown" ]; then
        parent_dir=$(dirname "$current_dir")
        if [ "$parent_dir" != "/" ]; then
            project_name=$(basename "$parent_dir")
            if [ "$project_name" = "." ] || [ "$project_name" = ".." ]; then
                project_name=""
            fi
        fi
    fi

    display_identifier="$dir_name"
    if [ -n "$project_name" ] && [ "$project_name" != "$dir_name" ]; then
        display_identifier="${project_name}/${dir_name}"
    fi
}
