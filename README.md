# tmux-claude-rainbow

A rainbow powerline status line for [Claude Code](https://claude.com/claude-code), with
host-gauge pills right-aligned on the same row and a matching pill-style tmux bar
whose window tabs show each Claude session's state.

```
 Opus 5.5  dev-ops/security  main  5h 42%·2h  +120/-8  sess $3.65   laptop 43% 🤖3 💾46%   gpu 81%
└──violet──┴──indigo──────────┴─blue─┴──green────┴─yellow─┴──red─────┘ └──── host pills ─────────────┘

tmux:  (🍄 you@laptop)   ● 1 api  ● 2 docs  (3 web)  ○ 4 shell          (2026-12-08 Tue (14:05 🌔)
```

## What's in it

**Claude status line** (`claude/statusline.sh`)
- Violet: model. Indigo: directory (under `~/Github` it shows as `repo/sub/dir` and folds to fit).
  Blue: git branch. Green: usage, rotating each turn through 5-hour limit → 7-day limit → context
  window, with time to reset. Yellow: lines changed. Red: session cost.
- Fits itself to the terminal width. The path folds first, then the gauges narrow, then the branch
  clips and lesser segments drop. If it still doesn't fit (phone, split pane), the gauges move to
  their own row. Otherwise it stretches to end flush with the right edge.
- `statusline-guard.sh` runs at most one refresh per session at a time, so slow refreshes can't pile up.

**Host gauges** (`tmux/scripts/gauges.sh`): one rounded pill per machine.
- `43%` RAM used, `🤖3` running `claude` processes, `💾46%` root disk.
- Green / orange / red is the worst metric (RAM 75/90%, disk 85/95%). Grey `?` means no fresh reading.
- Remote hosts are read over ssh **in the background**, so a redraw never waits on the network:
  ```bash
  export GAUGES_LABEL=laptop
  export GAUGES_HOSTS="gpu=gpubox vps=me@my-vps"   # label=ssh-target
  ```
  Use `ControlMaster auto` + `ControlPersist 10m` in `~/.ssh/config` to make those reads cheap.
  Works on Linux and macOS hosts.

**tmux bar** (`tmux/rainbow.tmux`)
- Left pill: `user@host` in teal. When the focused pane is ssh/mosh it turns amber and shows the pane title.
  `^A` / `copy` appear while the prefix or copy mode is active.
- Tabs: a dot per window. Green = Claude is done and it's your turn, yellow = working,
  red = waiting on a permission prompt or question, dim ○ = no Claude. The current window is a pill.
- Right pill: date, time, and tonight's moon phase (computed from true lunar elongation, no network).
- Under 120 columns both end pills drop and tabs shrink to just the dot and number.
- Plain shell windows are named after their directory instead of `bash`.

## Requirements

- tmux ≥ 3.2, bash ≥ 4, `jq`, a truecolor terminal
- A [Nerd Font](https://www.nerdfonts.com/) (for the `` `` round caps and `` chevrons)
- macOS: `brew install bash jq coreutils flock` (bash 4, `timeout`, `flock`)

## Install

```bash
git clone <this repo> && cd tmux-claude-rainbow
./install.sh --settings     # copies scripts, adds source line to tmux.conf, merges Claude settings
```

`--settings` backs up `~/.claude/settings.json` and merges in `claude/settings.snippet.json`:
the `statusLine` entry plus six hooks that drive the tab dots. Your existing hooks stay; these are added
alongside them. Leave the flag off to merge by hand.

Source `rainbow.tmux` **last** in your tmux config so no theme or plugin overwrites the formats.
To rename the host pill: `set -g @host_label laptop` after the source line.

## Customising

- Colours live at the top of each script (`BG_*` in statusline.sh, `GREEN/ORANGE/RED` in gauges.sh,
  `#00abab` teal in rainbow.tmux).
- Repo root for path folding: `export RAINBOW_REPOS='~/code'` (literal tilde).
- Gauges script location: `CLAUDE_RAINBOW_GAUGES=/path/to/gauges.sh`. Delete it to get the
  rainbow on its own.
- Use only single-codepoint emoji in the status line. ZWJ sequences (like ⛓️‍💥) are measured
  differently by Claude Code and tmux, and partial redraws then leave stale characters behind.

## Test it without Claude

```bash
echo '{"model":{"display_name":"Claude Opus"},"workspace":{"current_dir":"'$PWD'"},"cost":{"total_cost_usd":1.23}}' \
  | COLUMNS=$(tput cols) ~/.claude/statusline.sh
```

MIT licensed.
