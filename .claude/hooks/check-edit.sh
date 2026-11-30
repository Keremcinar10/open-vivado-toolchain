#!/usr/bin/env bash
# PostToolUse hook (Edit|Write): cheap syntax check of the edited file.
# Silent + exit 0 on success / unsupported file; short stderr + exit 2 on error
# (exit 2 feeds the message back to Claude). Logic lives in check_edit.cmake.
in="$(cat)"
f="$(printf '%s' "$in" | grep -o '"file_path"[[:space:]]*:[[:space:]]*"[^"]*"' | head -1 \
     | sed -e 's/^.*:[[:space:]]*"//' -e 's/"$//' -e 's#\\\\#/#g')"
[ -n "$f" ] && [ -f "$f" ] || exit 0
out="$(cmake -DFILE="$f" -P "$(dirname "$0")/check_edit.cmake" 2>&1)" && exit 0
printf 'syntax check failed for %s:\n%s\n' "$f" "$(printf '%s' "$out" | head -n 15)" >&2
exit 2
