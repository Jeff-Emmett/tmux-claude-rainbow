# rainbow.tmux — pill-style tmux bar with Claude session dots.
# Source it LAST in ~/.tmux.conf (after any theme/plugin that sets status formats):
#     source-file ~/.config/tmux/rainbow.tmux
#
#     (🍄 you@laptop)  ● 1 api  ● 2 docs  (3 web)  ○ 4 shell     (2026-12-08 Tue (14:05 🌔)
#
# Left pill   = where your keystrokes land: user@host in teal, or amber "ssh <target>"
#               when the focused pane is an ssh/mosh session. ^A / copy beside it.
# Tabs        = a dot per window: 🟢-green your turn, 🟡-yellow working, 🔴-red asking you,
#               dim ○ no Claude. Current window is a teal pill. Dots come from the
#               @claude_state window option, set by scripts/claude-state.sh hooks.
# Right pill  = date, then time + tonight's moon phase (scripts/moon-phase.sh).
# Under 120 columns (a phone) both ends drop and tabs shrink to "● 12".
#
# Needs tmux ≥ 3.2 and a Nerd Font for the round caps  .
# Styles use #[fg=x bg=y] space-separated: a comma would end a #{?...} branch.

# Label in the left pill; override after sourcing: set -g @host_label laptop
set -gF @host_label "#{host_short}"

set -g status-interval 5
set -g status-style 'fg=#626262 bg=#262626'
set -g status-left-length 40
set -g status-right-length 40
set -g window-status-separator ''

set -g status-left '#{?#{e|<:#{client_width},120},,#{?#{m/r:^(ssh|mosh-client)$,#{pane_current_command}},#[fg=#ffb86c bg=#262626]#[fg=#1c1c1c bg=#ffb86c bold]🍄 #{=/24/…:pane_title}#[fg=#ffb86c bg=#262626 nobold],#[fg=#00abab bg=#262626]#[fg=#1c1c1c bg=#00abab bold]🍄 #{user}@#{@host_label}#[fg=#00abab bg=#262626 nobold]}#[default]#{?client_prefix,#[fg=#00abab bold] ^A,#{?pane_in_mode,#[fg=#00abab bold] copy,}}#[default] }'

set -g status-right '#{?#{e|<:#{client_width},120},, #[fg=#3a3a3a bg=#262626]#[fg=#00abab bg=#3a3a3a]%F %a #[fg=#00abab bg=#3a3a3a]#[fg=#1c1c1c bg=#00abab bold]%H:%M #(~/.config/tmux/scripts/moon-phase.sh)#[fg=#00abab bg=#262626 nobold]#[default]}'

# Tab dot colour from @claude_state.
%hidden DOT="#{?#{==:#{@claude_state},working},#[fg=#bfa046]●,#{?#{==:#{@claude_state},ready},#[fg=#5f9f7f]●,#{?#{==:#{@claude_state},attn},#[fg=#d75f5f]●,#[fg=#5f5f5f]○}}}"

set -g window-status-format "  $DOT #[fg=#5f5f5f]#I#{?#{e|<:#{client_width},120},, #[fg=#8a8a8a]#{=/12/…:window_name}}#{?window_bell_flag,#[fg=#d75f5f] !,}#[default]"
set -g window-status-current-format " #[fg=#00abab bg=#262626]#[fg=#1c1c1c bg=#00abab bold]#I#{?#{e|<:#{client_width},120},, #{=/16/…:window_name}}#{?window_zoomed_flag, Z,}#[fg=#00abab bg=#262626 nobold]#[default]"

# Plain shells show their directory instead of "bash bash bash".
set -g automatic-rename on
set -g automatic-rename-format "#{?#{m/r:^(fish|bash|zsh|sh)$,#{pane_current_command}},#{b:pane_current_path},#{pane_current_command}}"

# Dim ‹ › overflow markers instead of tmux's raw < > when tabs scroll.
run-shell 'f=$(tmux show -gv "status-format[0]") && n=$(printf %s "$f" | sed "s/#\\[list=left-marker\\]<#\\[list=right-marker\\]>/#[list=left-marker]#[fg=#5f5f5f]‹#[list=right-marker]#[fg=#5f5f5f]›/") && [ "$n" != "$f" ] && tmux set -g "status-format[0]" "$n"; true'
