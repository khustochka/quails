#!/bin/bash
# PreToolUse hook (Bash): runs rubocop and the full test suite before
# Claude runs `git commit`; blocks the commit (exit 2) and reports failures.

cmd=$(jq -r ".tool_input.command // empty")
grep -Eq '(^|[;&|(]|[[:space:]])git([[:space:]][^;&|]*)?[[:space:]]commit([[:space:]]|$)' <<<"$cmd" || exit 0

cd "$CLAUDE_PROJECT_DIR" || exit 0

if ! out=$(bundle exec rubocop --format simple 2>&1); then
  { echo "Commit blocked: rubocop failed."; tail -n 60 <<<"$out"; } >&2
  exit 2
fi

if ! out=$(bin/rails test:all 2>&1); then
  # Strip the progress reporter's ANSI codes and carriage returns.
  out=$(sed $'s/\x1b\\[[0-9;]*[A-Za-z]//g' <<<"$out" | tr '\r' '\n')
  { echo "Commit blocked: tests failed."; grep -E -A 12 "(FAIL|ERROR) " <<<"$out" | head -n 150; tail -n 3 <<<"$out"; } >&2
  exit 2
fi
