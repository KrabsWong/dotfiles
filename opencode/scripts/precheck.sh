#!/usr/bin/env bash
# Zero-token Step 1 deterministic precheck (inspired by MiniMax Bunny & dsh-focusdeck)
# Usage: bash ~/.config/opencode/scripts/precheck.sh [expected_file1 expected_file2 ...]
set -u

echo "=== [Precheck] Working Dir ==="
pwd

if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "=== [Precheck] Git Status ==="
  git status --short || true

  echo "=== [Precheck] Diff Stat (Unstaged) ==="
  git diff --stat || true

  STAGED_STAT="$(git diff --cached --stat || true)"
  if [ -n "$STAGED_STAT" ]; then
    echo "=== [Precheck] Diff Stat (Staged) ==="
    printf '%s\n' "$STAGED_STAT"
  fi

  echo "=== [Precheck] Placeholder Scan (Added Lines, max 30) ==="
  MATCHES="$(git diff -U0 HEAD -- . ':(exclude)*.md' ':(exclude)*.txt' 2>/dev/null \
    | grep -E '^\+[^+]' \
    | grep -En 'TODO|FIXME|TBD|NotImplementedError|unimplemented!|placeholder|PLACEHOLDER' \
    | head -n 30 || true)"
  if [ -n "$MATCHES" ]; then
    printf '%s\n' "$MATCHES"
    echo "[WARN] Found placeholder markers in added lines."
  else
    echo "PASS: No placeholder markers in added lines."
  fi
else
  echo "[INFO] Not a git repository; skipped git status/diff checks."
fi

if [ "$#" -gt 0 ]; then
  echo "=== [Precheck] Expected Files ==="
  MISSING=0
  for f in "$@"; do
    if [ -s "$f" ]; then
      echo "PASS: $f (exists, non-empty)"
    elif [ -e "$f" ]; then
      echo "WARN: $f (exists, but EMPTY)"
      MISSING=1
    else
      echo "FAIL: $f (MISSING)"
      MISSING=1
    fi
  done
  if [ "$MISSING" -ne 0 ]; then
    exit 2
  fi
fi
