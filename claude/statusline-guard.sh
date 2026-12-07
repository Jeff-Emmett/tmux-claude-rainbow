#!/usr/bin/env bash
# statusline-guard.sh CMD... — run the statusline at most once at a time per session.
#
# Claude Code re-runs the status line every refreshInterval in every session. If a
# refresh is slow (busy box), they pile up. This keeps one per session: if the previous
# one is still running, print its last output and exit. Each run is capped at 15 s.
set -uo pipefail
in=$(cat)
sid=$(printf '%s' "$in" | grep -oE '"session_id" *: *"[A-Za-z0-9-]+"' | head -1 | grep -oE '[A-Za-z0-9-]+"$' | tr -d '"')
d="${XDG_RUNTIME_DIR:-/tmp}/claude-statusline-$(id -u)"
mkdir -p "$d" && chmod 700 "$d"
key="${sid:-nosession}"
exec 9>"$d/$key.lock"
if ! flock -n 9; then
  cat "$d/$key.out" 2>/dev/null
  exit 0
fi
out=$(printf '%s' "$in" | timeout 15 "$@" 9>&-)
rc=$?
if [ $rc -eq 0 ] || [ -n "$out" ]; then
  printf '%s' "$out" > "$d/$key.out.tmp" && mv -f "$d/$key.out.tmp" "$d/$key.out"
fi
printf '%s' "$out"
exit $rc
