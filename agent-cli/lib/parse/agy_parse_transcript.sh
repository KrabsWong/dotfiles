#!/usr/bin/env bash
# agy_parse_transcript <jq_program>: 解析官方 transcript_path 指向的 AGY transcript.jsonl。
# 提取模型角色（planner/executor/latest/active_role）、token/cache 累计、工具调用及运行时长。
# 仅定义函数，source 时无副作用。

agy_parse_transcript() {
    local jq_program=$1 jq_output
    local transcript_cached usage_count first_epoch last_epoch total_duration
    local raw_tools_known raw_planner raw_executor raw_latest raw_role

    transcript_has_usage=0
    tool_calls_known=0
    tool_names=""

    if [ -z "$transcript_path" ] || [ "$transcript_path" = "null" ] || [ ! -f "$transcript_path" ]; then
        return 0
    fi

    jq_output=$(jq -r -n -R -f "$jq_program" "$transcript_path" 2>/dev/null)
    if [ -z "$jq_output" ]; then
        return 0
    fi

    IFS=$'\t' read -r input_tokens output_tokens transcript_cached usage_count tool_calls raw_tools_known \
        first_epoch last_epoch raw_planner raw_executor raw_latest raw_role <<< "$jq_output"

    [ "$raw_tools_known" = "1" ] && tool_calls_known=1
    [ "$raw_planner" != "-" ] && planner_model="$raw_planner"
    [ "$raw_executor" != "-" ] && executor_model="$raw_executor"
    [ "$raw_latest" != "-" ] && latest_model="$raw_latest"
    [ "$raw_role" != "-" ] && active_role="$raw_role"

    if [ "${usage_count:-0}" -gt 0 ] 2>/dev/null; then
        transcript_has_usage=1
        cache_read_tokens=${transcript_cached:-0}
    fi

    if [ "${first_epoch:-0}" -gt 0 ] 2>/dev/null && [ "${last_epoch:-0}" -gt 0 ] 2>/dev/null; then
        total_duration=$((last_epoch - first_epoch))
        if [ "$total_duration" -gt 0 ]; then
            runtime=$(format_duration "$total_duration")
        fi
    fi

    if [ "$tools_mode" = "full" ] && [ "$tool_calls_known" -eq 1 ] && [ "${tool_calls:-0}" -gt 0 ] 2>/dev/null; then
        tool_names=$(jq -r -R 'fromjson? | select(type == "object" and .source == "MODEL") | (.tool_calls // [])[] | .name // empty' "$transcript_path" 2>/dev/null)
    fi

    return 0
}

# 渲染前处理 token 回退与缓存命中率，保持展示层只读。
agy_prepare_usage() {
    if [ "$transcript_has_usage" -eq 0 ]; then
        if [ "$input_tokens" -eq 0 ] && [ "${context_input_tokens:-0}" -gt 0 ] 2>/dev/null; then
            input_tokens=$context_input_tokens
        fi
        if [ "$output_tokens" -eq 0 ] && [ "${context_output_tokens:-0}" -gt 0 ] 2>/dev/null; then
            output_tokens=$context_output_tokens
        fi
    fi

    cache_hit_pct=""
    if [ "${cache_read_tokens:-0}" -ge 0 ] 2>/dev/null && [ "${input_tokens:-0}" -gt 0 ] 2>/dev/null &&
       { [ "${cache_read_tokens:-0}" -gt 0 ] || [ "$transcript_has_usage" -eq 1 ]; }; then
        cache_hit_pct=$(LC_ALL=C awk -v cached="$cache_read_tokens" -v input="$input_tokens" \
            'BEGIN { pct = cached * 100 / input; if (pct > 100) pct = 100; printf "%.2f", pct }')
    fi
}
