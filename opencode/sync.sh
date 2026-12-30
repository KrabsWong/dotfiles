#!/usr/bin/env bash
# Idempotent sync script for OpenCode & Antigravity multi-agent workflow configs.
# - Symlinks pure rules & scripts from dotfiles into ~/.config/opencode and ~/.gemini/config/rules
# - Deep-merges opencode.base.json into ~/.config/opencode/opencode.json while preserving
#   machine-local providers, MCP servers, and custom agents.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
DOTFILES_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
OPENCODE_HOME="$HOME/.config/opencode"
ANTIGRAVITY_RULES_DIR="$HOME/.gemini/config/rules"

DRY_RUN=0
if [ "${1:-}" = "--dry-run" ]; then
  DRY_RUN=1
  echo "[dry-run] No files will be modified."
fi

link_file() {
  local src="$1"
  local dst="$2"
  if [ "$DRY_RUN" -eq 1 ]; then
    echo "[dry-run] ln -sfn $src $dst"
    return
  fi
  mkdir -p "$(dirname "$dst")"
  ln -sfn "$src" "$dst"
  echo "Linked: $dst -> $src"
}

chmod +x "$DOTFILES_DIR/opencode/scripts/precheck.sh" "$DOTFILES_DIR/opencode/scripts/bb-init.sh" "$DOTFILES_DIR/opencode/backup.sh" 2>/dev/null || true

# 1. Symlink rules & scripts
link_file "$DOTFILES_DIR/opencode/AGENTS.md" "$OPENCODE_HOME/AGENTS.md"
link_file "$DOTFILES_DIR/opencode/rules/delegate.md" "$OPENCODE_HOME/rules/delegate.md"
link_file "$DOTFILES_DIR/opencode/rules/delegate-detail.md" "$OPENCODE_HOME/rules/delegate-detail.md"
link_file "$DOTFILES_DIR/opencode/scripts/precheck.sh" "$OPENCODE_HOME/scripts/precheck.sh"
link_file "$DOTFILES_DIR/antigravity/rules/opencode-coding.md" "$ANTIGRAVITY_RULES_DIR/opencode-coding.md"

# 1b. Persistent blackboard directory & proxy-safe helper binaries (no symlinks, no "opencode" in path)
BLACKBOARD_DIR="$HOME/.local/share/agent-blackboard/oc"
LOCAL_BIN="$HOME/.local/bin"
if [ "$DRY_RUN" -eq 1 ]; then
  echo "[dry-run] mkdir -p $BLACKBOARD_DIR $LOCAL_BIN"
  echo "[dry-run] install -m 755 $DOTFILES_DIR/opencode/scripts/precheck.sh $LOCAL_BIN/agent-precheck"
  echo "[dry-run] install -m 755 $DOTFILES_DIR/opencode/scripts/bb-init.sh $LOCAL_BIN/agent-bb-init"
else
  mkdir -p "$BLACKBOARD_DIR" "$LOCAL_BIN"
  install -m 755 "$DOTFILES_DIR/opencode/scripts/precheck.sh" "$LOCAL_BIN/agent-precheck"
  install -m 755 "$DOTFILES_DIR/opencode/scripts/bb-init.sh" "$LOCAL_BIN/agent-bb-init"
  echo "Installed: $LOCAL_BIN/agent-precheck, $LOCAL_BIN/agent-bb-init"
  echo "Ensured:   $BLACKBOARD_DIR"
fi

# 2. Deep-merge opencode.base.json into ~/.config/opencode/opencode.json
BASE_JSON="$DOTFILES_DIR/opencode/opencode.base.json"
TARGET_JSON="$OPENCODE_HOME/opencode.json"

if [ "$DRY_RUN" -eq 1 ]; then
  echo "[dry-run] Deep-merge $BASE_JSON into $TARGET_JSON (preserving local providers/mcp/custom agents)"
  exit 0
fi

mkdir -p "$OPENCODE_HOME"

python3 - "$BASE_JSON" "$TARGET_JSON" <<'PY'
import json
import os
import sys
import tempfile

base_path, target_path = sys.argv[1], sys.argv[2]

with open(base_path, "r", encoding="utf-8") as f:
    base = json.load(f)

if os.path.exists(target_path):
    with open(target_path, "r", encoding="utf-8") as f:
        target = json.load(f)
else:
    target = {}

# Merge top-level schema & scalar/object settings
if "$schema" in base:
    target["$schema"] = base["$schema"]

# Merge instructions list without dropping local entries
existing_inst = target.get("instructions")
if not isinstance(existing_inst, list):
    existing_inst = []
for item in base.get("instructions", []):
    if item not in existing_inst:
        existing_inst.append(item)
target["instructions"] = existing_inst

# Update compaction & tool_output from base
for key in ("compaction", "tool_output"):
    if key in base:
        target[key] = base[key]

# Merge agents: update base-managed agents while preserving local-only agents and any local model override
target_agents = target.get("agents")
if not isinstance(target_agents, dict):
    target_agents = {}

merged_agents = {}
# Put base-managed agents first in deterministic order
for name, base_cfg in base.get("agents", {}).items():
    existing_cfg = target_agents.get(name)
    new_cfg = dict(base_cfg)
    # Preserve machine-local model override if user set one directly in global opencode.json
    if isinstance(existing_cfg, dict) and "model" in existing_cfg and "model" not in base_cfg:
        new_cfg["model"] = existing_cfg["model"]
    merged_agents[name] = new_cfg

# Preserve any local-only agents (e.g. yooooo-forge, title, custom agents)
for name, existing_cfg in target_agents.items():
    if name not in merged_agents:
        merged_agents[name] = existing_cfg

target["agents"] = merged_agents

# Preserve original key order as much as possible, keeping base keys at top
ordered = {}
for k in ("$schema", "plugins", "instructions", "compaction", "tool_output", "agents"):
    if k in target:
        ordered[k] = target[k]
for k, v in target.items():
    if k not in ordered:
        ordered[k] = v

fd, tmp_path = tempfile.mkstemp(prefix="opencode.json.", dir=os.path.dirname(target_path))
try:
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(ordered, f, ensure_ascii=False, indent=2)
        f.write("\n")
    os.replace(tmp_path, target_path)
except Exception:
    if os.path.exists(tmp_path):
        os.unlink(tmp_path)
    raise

print(f"Merged: {base_path} -> {target_path} (local providers/mcp/custom agents preserved)")
PY

if command -v opencode >/dev/null 2>&1; then
  opencode reload || true
fi

echo "Sync complete."
