# 输入：逐行 AGY transcript.jsonl（经 jq -n -R 传入，fromjson? 自动跳过未写完的残缺行）。
# 输出 TSV：total_input, total_output, total_cached, usage_count, tool_calls,
#           tool_calls_known, first_epoch, last_epoch, planner_model, executor_model,
#           latest_model, active_role。

def is_plan_reset:
  (.type == "USER_INPUT") or
  (((.content // "") | tostring) | startswith("[plan review]"));

def has_exit_plan:
  any((.tool_calls // [])[]; .name == "exit_plan_mode");

def has_enter_plan:
  any((.tool_calls // [])[]; .name == "enter_plan_mode");

def nv($v):
  if ($v // "") == "" then "-" else $v end;

[inputs | fromjson? | select(type == "object")] as $all |

# 1. 模型与 Orchestrator 阶段追踪：
#    - USER_INPUT 或 [plan review] 重置为规划阶段 (in_exec = false)
#    - MODEL 记录按当前阶段写入 planner 或 executor
#    - exit_plan_mode 后切换为执行阶段 (in_exec = true)
#    - enter_plan_mode 后切回规划阶段 (in_exec = false)
(reduce $all[] as $rec (
  {in_exec: false, planner: "", executor: "", latest: "", first_model: "", second_model: ""};
  if ($rec | is_plan_reset) then
    .in_exec = false
  elif ($rec.source == "MODEL") and (($rec.model // "") | length > 0) then
    .latest = $rec.model |
    (if .first_model == "" then
       .first_model = $rec.model
     elif .second_model == "" and $rec.model != .first_model then
       .second_model = $rec.model
     else . end) |
    (if .in_exec then .executor = $rec.model else .planner = $rec.model end) |
    (if ($rec | has_exit_plan) then
       .in_exec = true
     elif ($rec | has_enter_plan) then
       .in_exec = false
     else . end)
  else . end
)) as $phase0 |

(if $phase0.executor == "" and $phase0.second_model != "" then
   $phase0 + {planner: $phase0.first_model, executor: $phase0.second_model}
 else
   $phase0
 end) as $phase |

(if $phase.latest == "" then ""
 elif $phase.executor != "" and $phase.latest == $phase.executor and
      ($phase.executor != $phase.planner or $phase.in_exec) then "executor"
 else "planner"
 end) as $active_role |

# 2. Token 与 Cache 统计：
#    AGY transcript 中 input_tokens 为未命中缓存的输入，cache_read_tokens 为缓存读取，
#    单步总输入 = input_tokens + cache_read_tokens。
[$all[] | select(.source == "MODEL" and
  ((.input_tokens // 0) > 0 or (.output_tokens // 0) > 0 or (.cache_read_tokens // 0) > 0))] as $usage_rows |
($usage_rows | length) as $usage_count |
($usage_rows | map((.input_tokens // 0) + (.cache_read_tokens // 0)) | add // 0) as $total_input |
($usage_rows | map(.output_tokens // 0) | add // 0) as $total_output |
($usage_rows | map(.cache_read_tokens // 0) | add // 0) as $total_cached |

# 3. 工具调用次数
([$all[] | select(.source == "MODEL") | (.tool_calls // []) | length] | add // 0) as $tool_calls |
([$all[] | select(.source == "MODEL") | select(has("tool_calls"))] | length > 0) as $tool_calls_known |

# 4. 会话时间戳（ISO 8601 字符串，去除毫秒后转 epoch）
[$all[] | select(.created_at != null and (.created_at | type) == "string" and (.created_at | length) > 0)
  | .created_at | gsub("\\.[0-9]+Z$"; "Z") | try fromdateiso8601 catch empty] as $epochs |
($epochs | min // 0) as $first_epoch |
($epochs | max // 0) as $last_epoch |

[
  $total_input,
  $total_output,
  $total_cached,
  $usage_count,
  $tool_calls,
  (if $tool_calls_known then 1 else 0 end),
  $first_epoch,
  $last_epoch,
  nv($phase.planner),
  nv($phase.executor),
  nv($phase.latest),
  nv($active_role)
] | @tsv
