#!/usr/bin/env bash
# claude-state.sh <state> — Claude Code hook: paint this tmux window's tab by session state.
#   working  🟡 a turn is running       (UserPromptSubmit)
#   ready    🟢 your turn                (Stop, SessionStart)
#   attn     🔴 asking you something     (Notification, PermissionRequest)
#   clear    back to a plain tab         (SessionEnd)
# Sets the window option @claude_state, which rainbow.tmux's tab format reads.
# Never fails: a hook must not break Claude.
[ -n "${TMUX_PANE:-}" ] || exit 0
cat >/dev/null   # drain the hook payload
if [ "${1:-}" = clear ]; then
    tmux set -wu -t "$TMUX_PANE" @claude_state 2>/dev/null
else
    tmux set -w -t "$TMUX_PANE" @claude_state "${1:-ready}" 2>/dev/null
fi
exit 0
