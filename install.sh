#!/usr/bin/env bash
# install.sh [--settings] — copy the scripts into place.
#   --settings   also merge claude/settings.snippet.json into ~/.claude/settings.json
#                (backs it up first; appends hooks, never removes yours)
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
ts=$(date +%Y%m%d-%H%M%S)

need() { command -v "$1" >/dev/null || { echo "missing: $1" >&2; exit 1; }; }
need jq; need tmux

put() {  # src dest — back up anything already there
    if [ -e "$2" ] && ! cmp -s "$1" "$2"; then cp -p "$2" "$2.bak-$ts"; echo "  backed up $2"; fi
    install -m 755 "$1" "$2"; echo "  $2"
}

mkdir -p ~/.claude ~/.config/tmux/scripts
echo "Installing:"
put "$here/claude/statusline.sh"          ~/.claude/statusline.sh
put "$here/claude/statusline-guard.sh"    ~/.claude/statusline-guard.sh
put "$here/tmux/scripts/gauges.sh"        ~/.config/tmux/scripts/gauges.sh
put "$here/tmux/scripts/moon-phase.sh"    ~/.config/tmux/scripts/moon-phase.sh
put "$here/tmux/scripts/claude-state.sh"  ~/.config/tmux/scripts/claude-state.sh
install -m 644 "$here/tmux/rainbow.tmux" ~/.config/tmux/rainbow.tmux; echo "  ~/.config/tmux/rainbow.tmux"

conf=~/.tmux.conf; [ -f ~/.config/tmux/tmux.conf ] && [ ! -f ~/.tmux.conf ] && conf=~/.config/tmux/tmux.conf
if ! grep -qs 'rainbow.tmux' "$conf"; then
    printf '\n# Claude rainbow bar (keep last)\nsource-file ~/.config/tmux/rainbow.tmux\n' >> "$conf"
    echo "  appended source-file line to $conf"
fi

if [ "${1:-}" = --settings ]; then
    s=~/.claude/settings.json
    [ -f "$s" ] || echo '{}' > "$s"
    cp -p "$s" "$s.bak-$ts"
    jq -s '
      .[0] as $cur | .[1] as $add
      | $cur
      | .statusLine = $add.statusLine
      | .hooks = (reduce ($add.hooks | keys[]) as $k (($cur.hooks // {});
            .[$k] = ((.[$k] // []) + $add.hooks[$k])))
    ' "$s" "$here/claude/settings.snippet.json" > "$s.tmp" && mv "$s.tmp" "$s"
    echo "Merged statusLine + hooks into $s (backup: $s.bak-$ts)"
else
    echo
    echo "Next: add claude/settings.snippet.json to ~/.claude/settings.json"
    echo "      (or re-run: ./install.sh --settings)"
fi
[ -n "${TMUX:-}" ] && tmux source-file "$conf" && echo "Reloaded tmux."
echo "Done. Restart Claude Code sessions to pick up the status line."
