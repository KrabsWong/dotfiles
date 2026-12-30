#!/usr/bin/env bash
# Initialize a unique, session-bound persistent blackboard directory for OpenCode tasks.
# Usage: bash ~/.local/bin/agent-bb-init <short-slug>
# Prints the created directory path on stdout. Never deletes existing directories.
set -euo pipefail

RAW_SLUG="${1:-task}"
# Sanitize slug to safe lowercase ASCII + hyphen/underscore (max 40 chars)
SLUG="$(printf '%s' "$RAW_SLUG" | tr '[:upper:]' '[:lower:]' | tr -cs 'a-z0-9_-' '-' | sed -e 's/^-*//' -e 's/-*$//' | cut -c1-40)"
[ -n "$SLUG" ] || SLUG="task"

MONTH="$(date +%Y-%m)"
STAMP="$(date +%Y%m%d-%H%M%S)"
RAW_SID="${OPENCODE_SESSION_ID:-}"
if [ -n "$RAW_SID" ]; then
  # Use concise session prefix (14 chars, e.g. ses_d4543c13af) for readability + uniqueness
  SID="$(printf '%s' "$RAW_SID" | tr -cd 'a-zA-Z0-9_-' | cut -c1-14)"
else
  SID="r$(LC_ALL=C tr -dc 'a-z0-9' </dev/urandom | head -c 8)"
fi

BASE_DIR="$HOME/.local/share/agent-blackboard/oc/$MONTH"
TARGET_DIR="$BASE_DIR/${STAMP}-${SID}-${SLUG}"

# Guarantee zero collision even if called twice in the same second with the same slug
if [ -e "$TARGET_DIR" ]; then
  SUFFIX="$(LC_ALL=C tr -dc 'a-z0-9' </dev/urandom | head -c 4)"
  TARGET_DIR="${TARGET_DIR}-${SUFFIX}"
fi

mkdir -p "$TARGET_DIR"
printf '%s\n' "$TARGET_DIR"
