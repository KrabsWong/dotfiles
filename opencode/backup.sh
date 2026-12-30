#!/usr/bin/env bash
# Bundle OpenCode config, session database, and persistent agent-blackboard together for machine migration.
# Usage:
#   bash ~/Personal/dotfiles/opencode/backup.sh              # creates ~/opencode-migration-YYYYMMDD-HHMMSS.tar.gz
#   bash ~/Personal/dotfiles/opencode/backup.sh --dry-run    # prints included paths and sizes without archiving
#   bash ~/Personal/dotfiles/opencode/backup.sh /path/out.tar.gz
set -euo pipefail

DRY_RUN=0
OUT_PATH=""

for arg in "$@"; do
  case "$arg" in
    --dry-run) DRY_RUN=1 ;;
    *) OUT_PATH="$arg" ;;
  esac
done

[ -n "$OUT_PATH" ] || OUT_PATH="$HOME/opencode-migration-$(date +%Y%m%d-%H%M%S).tar.gz"

ITEMS=(
  ".config/opencode"
  ".local/share/opencode"
  ".local/share/agent-blackboard"
)

EXISTING=()
for rel in "${ITEMS[@]}"; do
  if [ -e "$HOME/$rel" ]; then
    EXISTING+=("$rel")
  else
    echo "[skip] ~/$rel (not found)"
  fi
done

if [ "${#EXISTING[@]}" -eq 0 ]; then
  echo "Nothing to back up."
  exit 1
fi

echo "=== Included paths ==="
for rel in "${EXISTING[@]}"; do
  du -sh "$HOME/$rel" 2>/dev/null || echo "?  $HOME/$rel"
done

if [ "$DRY_RUN" -eq 1 ]; then
  echo "[dry-run] Would write archive to: $OUT_PATH"
  exit 0
fi

tar -czf "$OUT_PATH" -C "$HOME" "${EXISTING[@]}"
echo "Backup created: $OUT_PATH"
ls -lh "$OUT_PATH"
