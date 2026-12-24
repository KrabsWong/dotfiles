#!/usr/bin/env bash
# AGY 状态栏展示层：沿用 statusline.sh 的视觉样式与胶囊 UI 设定。
# 依赖 lib/format/format.sh；仅定义函数，source 时无副作用。

# 将 AGY 模型 ID 或展示名规范化为紧凑标签（兼容 macOS Bash 3.2 与 BSD awk）
# 用法: format_agy_model_name <raw> [compact=0|1]
format_agy_model_name() {
    local raw=$1
    local compact=${2:-0}

    if [ -z "$raw" ] || [ "$raw" = "null" ]; then
        printf '%s' "agent"
        return 0
    fi

    LC_ALL=C awk -v raw="$raw" -v compact="$compact" '
    function cap(w) {
        return toupper(substr(w, 1, 1)) tolower(substr(w, 2))
    }
    BEGIN {
        s = raw
        gsub(/^[ \t]+|[ \t]+$/, "", s)
        low = tolower(s)

        # 特殊处理 Orchestrator (X) 展示名
        if (low ~ /^orchestrator/) {
            inner = s
            if (match(s, /\([^)]+\)/)) {
                inner = substr(s, RSTART + 1, RLENGTH - 2)
                gsub(/^[ \t]+|[ \t]+$/, "", inner)
                gsub(/[ \t]+/, "-", inner)
                print "Orch·" inner
            } else {
                print "Orch"
            }
            exit
        }

        # 去除 (thinking) 等冗余括号标记（使用 tolower 后的 match+substr 兼容 BSD awk）
        if (match(low, /[ \t]*\(thinking\)[ \t]*$/)) {
            s = substr(s, 1, RSTART - 1)
        } else if (match(low, /[ \-_]+thinking[ \t]*$/)) {
            s = substr(s, 1, RSTART - 1)
        }
        gsub(/^[ \t]+|[ \t]+$/, "", s)
        low = tolower(s)

        # 解析思维等级后缀（xhigh / Extra, high / High, medium / Medium, low / Low）
        effort = ""
        if (match(low, /[ \-_]*\((extra|xhigh)\)[ \t]*$/) || match(low, /[ \-_]+(extra|xhigh)[ \t]*$/)) {
            effort = "X"
            s = substr(s, 1, RSTART - 1)
        } else if (match(low, /[ \-_]*\(high\)[ \t]*$/) || match(low, /[ \-_]+high[ \t]*$/)) {
            effort = "H"
            s = substr(s, 1, RSTART - 1)
        } else if (match(low, /[ \-_]*\(medium\)[ \t]*$/) || match(low, /[ \-_]+medium[ \t]*$/)) {
            effort = "M"
            s = substr(s, 1, RSTART - 1)
        } else if (match(low, /[ \-_]*\(low\)[ \t]*$/) || match(low, /[ \-_]+low[ \t]*$/)) {
            effort = "L"
            s = substr(s, 1, RSTART - 1)
        }

        gsub(/^[ \t]+|[ \t]+$/, "", s)
        low = tolower(s)

        # Claude 系列：claude-opus-5-5 -> Claude-Opus-5.5
        if (low ~ /^claude/) {
            gsub(/[ _]+/, "-", s)
            n = split(s, parts, "-")
            out = ""
            for (i = 1; i <= n; i++) {
                p = parts[i]
                if (p == "") continue
                if (compact == 1 && i == 1 && tolower(p) == "claude") continue
                if (p ~ /^[0-9]+$/ && i < n && parts[i + 1] ~ /^[0-9]+$/) {
                    tok = p "." parts[i + 1]
                    i++
                } else if (p ~ /^[0-9]+(\.[0-9]+)?$/) {
                    tok = p
                } else {
                    tok = cap(p)
                }
                out = (out == "") ? tok : out "-" tok
            }
            if (effort != "") out = out "(" effort ")"
            print out
            exit
        }

        # Gemini 系列：gemini-4-neon -> Gemini-4-Neon(M) 或 compact: 4-Neon(M)
        if (low ~ /^gemini/) {
            gsub(/[ _]+/, "-", s)
            n = split(s, parts, "-")
            out = ""
            for (i = 1; i <= n; i++) {
                p = parts[i]
                if (p == "") continue
                if (compact == 1 && i == 1 && tolower(p) == "gemini") continue
                if (p ~ /^[0-9]+(\.[0-9]+)?$/) {
                    tok = p
                } else {
                    tok = cap(p)
                }
                out = (out == "") ? tok : out "-" tok
            }
            if (effort != "") out = out "(" effort ")"
            print out
            exit
        }

        # 通用兜底
        gsub(/[ \t]+/, "-", s)
        if (effort != "") s = s "(" effort ")"
        if (length(s) > 24) s = substr(s, 1, 23) "…"
        print s
    }'
}

# 将模型 ID 或展示名格式化为完整名称，保留思考强度
# 用法: format_agy_model_full_name <raw>
format_agy_model_full_name() {
    local raw=$1

    if [ -z "$raw" ] || [ "$raw" = "null" ]; then
        printf '%s' "agent"
        return 0
    fi

    LC_ALL=C awk -v raw="$raw" '
    function cap(w) {
        return toupper(substr(w, 1, 1)) tolower(substr(w, 2))
    }
    function effort_label(e) {
        e = tolower(e)
        if (e == "xhigh" || e == "extra") return "Extra"
        return cap(e)
    }
    BEGIN {
        s = raw
        gsub(/^[ \t]+|[ \t]+$/, "", s)
        low = tolower(s)

        if (s == "agent") {
            print "agent"
            exit
        }

        # stdin 的 display_name 通常已经是完整名称，直接保留
        if (s ~ / / && s !~ /^[a-z0-9._-]+$/) {
            print s
            exit
        }

        if (match(low, /[ \t]*\(thinking\)[ \t]*$/)) {
            s = substr(s, 1, RSTART - 1)
            low = tolower(s)
        }

        effort = ""
        if (match(low, /[ \t]*\((low|medium|high|xhigh|extra|max)\)[ \t]*$/)) {
            effort = substr(low, RSTART + 1, RLENGTH - 2)
            s = substr(s, 1, RSTART - 1)
        } else if (match(low, /[-_](low|medium|high|xhigh|extra|max)[ \t]*$/)) {
            effort = substr(low, RSTART + 1, RLENGTH - 1)
            s = substr(s, 1, RSTART - 1)
        }

        gsub(/[-_]+/, " ", s)
        n = split(s, parts, /[ \t]+/)
        out = ""
        prev_numeric = 0
        for (i = 1; i <= n; i++) {
            p = parts[i]
            if (p == "") continue
            if (tolower(p) == "tiered") continue
            if (p ~ /^[0-9]+$/ && prev_numeric) {
                out = out "." p
                prev_numeric = 0
            } else if (p ~ /^v?[0-9]+(\.[0-9]+)*$/) {
                out = (out == "") ? p : out " " p
                prev_numeric = 1
            } else {
                tok = cap(p)
                out = (out == "") ? tok : out " " tok
                prev_numeric = 0
            }
        }
        if (effort != "") out = out " (" effort_label(effort) ")"
        print out
    }'
}

format_quota_reset() {
    local seconds=${1:-0}
    local total_minutes days hours minutes

    if ! [ "$seconds" -gt 0 ] 2>/dev/null; then
        return 0
    fi

    total_minutes=$((seconds / 60))
    days=$((total_minutes / 1440))
    total_minutes=$((total_minutes - days * 1440))
    hours=$((total_minutes / 60))
    minutes=$((total_minutes % 60))

    if [ "$days" -gt 0 ]; then
        printf '%dd%dh' "$days" "$hours"
    elif [ "$hours" -gt 0 ]; then
        printf '%dh%dm' "$hours" "$minutes"
    else
        printf '%dm' "$minutes"
    fi
}

format_quota_bucket() {
    local label=$1
    local rem=$2
    local reset_sec=$3
    local pct color reset_fmt

    [ -z "$rem" ] && return 0

    pct=$(LC_ALL=C awk -v r="$rem" 'BEGIN { p = r * 100; if (p < 0) p = 0; if (p > 100) p = 100; printf "%.2f", p }')
    if LC_ALL=C awk -v p="$pct" 'BEGIN { exit !(p >= 50) }'; then
        color="\\033[0;32m"
    elif LC_ALL=C awk -v p="$pct" 'BEGIN { exit !(p >= 20) }'; then
        color="\\033[0;33m"
    else
        color="\\033[0;31m"
    fi

    reset_fmt=""
    if LC_ALL=C awk -v p="$pct" 'BEGIN { exit !(p < 100) }' && [ "${reset_sec:-0}" -gt 0 ] 2>/dev/null; then
        reset_fmt=$(format_quota_reset "$reset_sec")
        [ -n "$reset_fmt" ] && reset_fmt="\\033[0;90m(${reset_fmt})\\033[0m"
    fi

    printf '%s' "\\033[0;90m${label}:\\033[0m${color}${pct}%\\033[0m${reset_fmt}"
}

render_agy_quota() {
    local b5 bw out=""

    if [ "${show_quota:-1}" -ne 1 ]; then
        return 0
    fi

    b5=$(format_quota_bucket "5h" "$quota_5h_rem" "$quota_5h_reset")
    bw=$(format_quota_bucket "W" "$quota_w_rem" "$quota_w_reset")

    if [ -n "$b5" ] && [ -n "$bw" ]; then
        out="${b5} ${bw}"
    elif [ -n "$b5" ]; then
        out="$b5"
    elif [ -n "$bw" ]; then
        out="$bw"
    fi

    printf '%s' "$out"
}

format_agy_tool_summary() {
    local tool_compact_str

    if [ "$tools_mode" = "full" ] && [ "${tool_calls_known:-0}" -eq 1 ] &&
       [ "${tool_calls:-0}" -gt 0 ] 2>/dev/null && [ -n "$tool_names" ]; then
        tool_compact_str=$(printf '%s\n' "$tool_names" | sort | uniq -c | sort -rn | awk -v times="×" '
        { gsub(/^ +/, ""); split($0, a, " "); c=a[1]; name=a[2]; counts[NR]=c; names[NR]=name; total++ }
        END {
            has_multi = 0
            singles = 0
            for (i = 1; i <= total; i++) {
                if (counts[i] > 1) has_multi = 1
                else singles++
            }

            result = ""
            others = 0
            for (i = 1; i <= total; i++) {
                c = counts[i]
                name = names[i]
                if (c > 1) {
                    entry = "\\033[0;37m" name ":\\033[1;33m" c "\\033[0m"
                } else if (!has_multi) {
                    entry = "\\033[0;37m" name ":\\033[1;33m" c "\\033[0m"
                } else if (singles <= 1) {
                    entry = "\\033[0;37m" name "\\033[0m"
                } else {
                    others++
                    continue
                }
                result = (result == "") ? entry : result " " entry
            }

            if (others > 0) {
                summary = "\\033[0;90m...+" others " others (" times "1)\\033[0m"
                result = (result == "") ? summary : result " " summary
            }

            if (result != "") print result
        }')

        printf '%s' "$tool_compact_str"
    fi

    return 0
}

# 从显式 effort 值或模型名/ID 中提取并规范化思考强度标签（如 Low / Medium / High / Extra）
format_agy_effort() {
    local explicit_effort=$1
    local raw_model=${2:-}
    local fallback_model=${3:-}
    local transcript_model=${4:-}

    LC_ALL=C awk -v exp_eff="$explicit_effort" -v m1="$raw_model" -v m2="$fallback_model" -v m3="$transcript_model" '
    function cap(w) {
        return toupper(substr(w, 1, 1)) tolower(substr(w, 2))
    }
    function norm_effort(e) {
        gsub(/^[ \t]+|[ \t]+$/, "", e)
        e = tolower(e)
        if (e == "" || e == "null") return ""
        if (e == "xhigh" || e == "extra") return "Extra"
        return cap(e)
    }
    function extract_from_model(s,    low, e) {
        gsub(/^[ \t]+|[ \t]+$/, "", s)
        if (s == "" || s == "null") return ""
        low = tolower(s)
        if (match(low, /[ \t]*\(thinking\)[ \t]*$/)) {
            s = substr(s, 1, RSTART - 1)
            low = tolower(s)
        }
        e = ""
        if (match(low, /[ \-_]*\((low|medium|high|xhigh|extra|max)\)[ \t]*$/)) {
            e = substr(low, RSTART, RLENGTH)
            gsub(/^.*\(|\).*$/, "", e)
        } else if (match(low, /[ \-_]+(low|medium|high|xhigh|extra|max)[ \t]*$/)) {
            e = substr(low, RSTART, RLENGTH)
            gsub(/^[ \-_]+|[ \t]+$/, "", e)
        }
        return norm_effort(e)
    }
    BEGIN {
        res = norm_effort(exp_eff)
        if (res == "") res = extract_from_model(m1)
        if (res == "") res = extract_from_model(m2)
        if (res == "") res = extract_from_model(m3)
        if (res != "") print res
    }'
}

render_agy_model_badge() {
    local badge_label p_full e_full raw_model effort_label
    local badge_bg badge_cap badge_fg badge_seed badge_emoji section_model
    local -a badge_emojis

    if [ "${is_orchestrator:-0}" -eq 1 ]; then
        if [ -n "$planner_model" ] && [ -n "$executor_model" ]; then
            p_full=$(format_agy_model_full_name "$planner_model")
            e_full=$(format_agy_model_full_name "$executor_model")
            if [ "$active_role" = "executor" ]; then
                badge_label="Orchestrator · Planner ${p_full} → ⚡Executor ${e_full}"
            else
                badge_label="Orchestrator · ⚡Planner ${p_full} → Executor ${e_full}"
            fi
        elif [ -n "$planner_model" ]; then
            p_full=$(format_agy_model_full_name "$planner_model")
            badge_label="Orchestrator · Planner ${p_full}"
        elif [ -n "$executor_model" ]; then
            e_full=$(format_agy_model_full_name "$executor_model")
            badge_label="Orchestrator · Executor ${e_full}"
        elif [ -n "$model_display" ] && [ "$model_display" != "null" ]; then
            badge_label=$(format_agy_model_full_name "$model_display")
            effort_label=$(format_agy_effort "$model_effort" "$model_display" "$model_id")
            [ -n "$effort_label" ] && badge_label="${badge_label} · ${effort_label}"
        elif [ -n "$model_id" ] && [ "$model_id" != "null" ]; then
            badge_label=$(format_agy_model_full_name "$model_id")
            effort_label=$(format_agy_effort "$model_effort" "$model_id")
            [ -n "$effort_label" ] && badge_label="${badge_label} · ${effort_label}"
        else
            badge_label="Orchestrator"
        fi
    else
        raw_model=""
        if [ -n "$model_display" ] && [ "$model_display" != "null" ]; then
            raw_model="$model_display"
        elif [ -n "$model_id" ] && [ "$model_id" != "null" ]; then
            raw_model="$model_id"
        elif [ -n "$latest_model" ]; then
            raw_model="$latest_model"
        else
            raw_model="agent"
        fi
        badge_label=$(format_agy_model_name "$raw_model" 0)
        effort_label=$(format_agy_effort "$model_effort" "$raw_model" "$model_id" "$latest_model")
        if [ -n "$effort_label" ]; then
            badge_label="${badge_label} · ${effort_label}"
        fi
    fi

    case "${COLORTERM:-}" in
        truecolor|24bit)
            badge_bg="\\033[48;2;124;58;237m"   # #7c3aed
            badge_cap="\\033[38;2;124;58;237m"
            ;;
        *)
            badge_bg="\\033[48;5;99m"           # 256 色紫罗兰 #875fd7
            badge_cap="\\033[38;5;99m"
            ;;
    esac
    badge_fg="\\033[1m\\033[38;2;255;255;255m"

    badge_emojis=(🤡 🐱 🐶 🦊 🐼 🐸 🐵 🦄 🐙 🦖 👻 👽 🤖 🎃 🐧 🦉 🐳 🍄 🌵 🚀)
    badge_seed=$(printf '%s' "${conversation_id:-${transcript_path:-$PPID}}" | cksum | cut -d' ' -f1)
    badge_emoji=${badge_emojis[$((badge_seed % ${#badge_emojis[@]}))]}

    section_model="\\033[0m${badge_cap}\\xEE\\x82\\xB6${badge_bg}\\033[39m${badge_emoji}${badge_fg}\\xE2\\xA0\\x80${badge_label}\\033[0m${badge_cap}\\xEE\\x82\\xB4\\033[0m"
    printf '%s' "$section_model"
}

render_agy_statusline() {
    local display_dir context_percentage cache_hit_str git_compact wt_prefix tool_stats quota_str
    local GRAY RESET SEP input_tokens_formatted output_tokens_formatted context_color context_bar
    local section_dir line1 section_model section_context section_tokens section_time line2 stats_suffix

    display_dir="$display_identifier"
    if [ "$display_dir" = "null" ] || [ -z "$display_dir" ]; then
        display_dir="-"
    fi

    context_percentage=0
    if [ -n "$context_used_pct" ] && [ "$context_used_pct" != "null" ]; then
        context_percentage=$(printf "%.0f" "$context_used_pct" 2>/dev/null || echo 0)
    fi

    cache_hit_str=""
    if [ -n "$cache_hit_pct" ]; then
        cache_hit_str=" \\033[0;90mCache:\\033[0;36m${cache_hit_pct}%\\033[0m"
    fi

    git_compact=""
    if [ -n "$branch" ]; then
        wt_prefix=""
        [ "${is_worktree:-0}" -eq 1 ] && wt_prefix=" \\033[0;35m[wt]\\033[0m"
        if [ "$git_is_dirty" -eq 1 ]; then
            git_compact="${wt_prefix} \\033[0;33m(${branch}*)\\033[0m"
        else
            git_compact="${wt_prefix} \\033[0;32m(${branch})\\033[0m"
        fi
    fi

    tool_stats=$(format_agy_tool_summary)

    GRAY="\\033[0;90m"
    RESET="\\033[0m"
    SEP="${GRAY}│${RESET}"

    quota_str=$(render_agy_quota)

    input_tokens_formatted=$(format_number "$input_tokens")
    output_tokens_formatted=$(format_number "$output_tokens")

    context_color=$(get_context_color "$context_percentage")
    context_bar=$(build_progress_bar "$context_percentage" "$context_color")

    section_dir="\\033[0;36m${display_dir}${RESET}${git_compact}"
    if [ -n "$quota_str" ]; then
        line1="${section_dir} ${SEP} ${quota_str}"
    else
        line1="${section_dir}"
    fi

    section_model=$(render_agy_model_badge)
    section_context="${context_bar}"
    section_tokens="\\033[0;90mIn:\\033[0;32m${input_tokens_formatted} \\033[0;90mOut:\\033[0;33m${output_tokens_formatted}${RESET}${cache_hit_str}"
    section_time="\\033[0;34m${runtime}${RESET}"

    printf "%b\n" "$line1"
    stats_suffix=""
    if [ -n "$runtime" ]; then
        stats_suffix=" ${SEP} ${section_time}"
    fi
    if [ "$tools_mode" = "simple" ] && [ "${tool_calls_known:-0}" -eq 1 ]; then
        stats_suffix="${stats_suffix} ${SEP} ${GRAY}Tools:\\033[1;33m${tool_calls}${RESET}"
    fi

    line2="${section_model} ${SEP} ${section_context} ${SEP} ${section_tokens}${stats_suffix}"

    printf "%b\n" "$line2"

    if [ -n "$tool_stats" ]; then
        printf "%b\n" "🔧 ${tool_stats}"
    fi
}
