#!/usr/bin/env bash
# Claude Code status line — rainbow powerline (ROYGBIV reversed, left → right):
#   Violet  model
#   Indigo  directory (folds to fit)
#   Blue    git branch
#   Green   rate limit / context use — rotates each user turn: 5h → 7d → ctx
#   Yellow  lines changed this session
#   Red     session cost
# …then host gauges (gauges.sh) right-aligned on the same row, or on a second row
# when the terminal is too narrow for both.
#
# Needs: bash 4+, jq, a Nerd Font (powerline glyphs  ), truecolor terminal.

export LC_ALL=C.UTF-8   # ${#var} must count characters, not bytes

read -r input
printf -v now '%(%s)T' -1

US=$'\x1f'
IFS=$US read -r model cwd cost lines_added lines_removed \
    five_hour_pct five_hour_reset seven_day_pct seven_day_reset context_pct \
    session_id transcript < <(echo "$input" | jq -r --arg us "$US" '[
        .model.display_name // "Claude",
        .workspace.current_dir // .cwd // "~",
        .cost.total_cost_usd // 0,
        .cost.total_lines_added // 0,
        .cost.total_lines_removed // 0,
        .rate_limits.five_hour.used_percentage // "null",
        .rate_limits.five_hour.resets_at // "null",
        .rate_limits.seven_day.used_percentage // "null",
        .rate_limits.seven_day.resets_at // "null",
        .context_window.used_percentage // "null",
        .session_id // "unknown",
        .transcript_path // ""
    ] | map(tostring) | join($us)')

# ---- Green slot: rotates once per real user turn, not per redraw ---------------------
state_dir="${XDG_RUNTIME_DIR:-/tmp}/claude-statusline-$(id -u)"
mkdir -p "$state_dir" 2>/dev/null
state_file="$state_dir/rotate.${session_id}"

slot_labels=("5h" "7d" "ctx")
slot_pcts=("$five_hour_pct" "$seven_day_pct" "$context_pct")
slot_resets=("$five_hour_reset" "$seven_day_reset" "null")
N_SLOTS=${#slot_labels[@]}

last_turn=0 index=0 last_size=0
[ -f "$state_file" ] && read -r last_turn index last_size < "$state_file" 2>/dev/null
[[ "$last_turn" =~ ^[0-9]+$ ]] || last_turn=0
[[ "$index" =~ ^[0-9]+$ ]] || index=0
[[ "$last_size" =~ ^[0-9]+$ ]] || last_size=0

# Count user turns incrementally (only bytes appended since last time), so a big
# transcript costs nothing on idle refreshes.
turn_count=$last_turn size=$last_size
if [ -n "$transcript" ] && [ -f "$transcript" ]; then
    size=$(stat -c %s "$transcript" 2>/dev/null || stat -f %z "$transcript")
    if (( size > last_size && last_size > 0 )); then
        new_turns=$(tail -c +$(( last_size + 1 )) "$transcript" | grep '"type":"user"' | grep -vc '"toolUseResult"')
        turn_count=$(( last_turn + new_turns ))
    elif (( size != last_size )); then
        turn_count=$(grep '"type":"user"' "$transcript" | grep -vc '"toolUseResult"')
    fi
fi
[ "$turn_count" != "$last_turn" ] && index=$(( (index + 1) % N_SLOTS ))
printf '%s %s %s\n' "$turn_count" "$index" "$size" > "$state_file"

chosen=-1
for offset in 0 1 2; do
    probe=$(( (index + offset) % N_SLOTS ))
    [ "${slot_pcts[$probe]}" != "null" ] && { chosen=$probe; break; }
done
if (( chosen < 0 )); then
    token_str="--"
else
    printf -v pct_int '%.0f' "${slot_pcts[$chosen]}"
    (( pct_int < 0 )) && pct_int=0; (( pct_int > 100 )) && pct_int=100
    reset="${slot_resets[$chosen]}" reset_str=""
    if [ "$reset" != "null" ]; then
        printf -v reset_int '%.0f' "$reset"
        delta=$(( reset_int - now ))
        if   (( delta > 86400 )); then reset_str="·$((delta/86400))d"
        elif (( delta > 3600 ));  then reset_str="·$((delta/3600))h"
        elif (( delta > 0 ));     then reset_str="·$((delta/60))m"; fi
    fi
    token_str="${slot_labels[$chosen]} ${pct_int}%${reset_str}"
fi

# ---- Colours (tropical pastel ROYGBIV, dark text reads on all) ----------------------
RESET='\033[0m' BOLD='\033[1m'
FG_CRUST='\033[38;2;17;17;27m'
BG_MAUVE='\033[48;2;220;110;240m'    FG_MAUVE='\033[38;2;220;110;240m'
BG_LAVENDER='\033[48;2;145;100;220m' FG_LAVENDER='\033[38;2;145;100;220m'
BG_BLUE='\033[48;2;70;200;215m'      FG_BLUE='\033[38;2;70;200;215m'
BG_GREEN='\033[48;2;130;220;110m'    FG_GREEN='\033[38;2;130;220;110m'
BG_YELLOW='\033[48;2;255;220;90m'    FG_YELLOW='\033[38;2;255;220;90m'
BG_RED='\033[48;2;240;110;100m'      FG_RED='\033[38;2;240;110;100m'
SEP=$'' LEFT_CAP=$'' RIGHT_CAP=$''

short_cwd="${cwd/#$HOME/\~}"

branch=""
if branch=$(git -C "$cwd" branch --show-current 2>/dev/null) && [ -z "$branch" ]; then
    branch="@$(git -C "$cwd" rev-parse --short HEAD 2>/dev/null)"   # detached HEAD
fi

cost_str=""
[[ ! "$cost" =~ ^0*\.?0*$ ]] && printf -v cost_str "sess \$%.4f" "$cost"

lines_str=""
[ "$lines_added" != "0" ] || [ "$lines_removed" != "0" ] && lines_str="+${lines_added}/-${lines_removed}"

short_model=${model#Claude }
short_model=${short_model/ (1M context)/}

# ---- Gauges: gauges.sh prints renderings widest first, "<cells>\t<ansi>\t<filled>" ----
GAUGES="${CLAUDE_RAINBOW_GAUGES:-$HOME/.config/tmux/scripts/gauges.sh}"
gauge_w=() gauge_s=() gauge_f=()
fill_w=0
[[ "${COLUMNS:-}" =~ ^[0-9]+$ ]] && (( COLUMNS > 4 )) && fill_w=$(( COLUMNS - 4 ))
if [ -x "$GAUGES" ]; then
    while IFS=$'\t' read -r w s f; do
        gauge_w+=("$w"); gauge_s+=("$s"); gauge_f+=("${f:-$s}")
    done < <(GAUGES_FILL=$fill_w "$GAUGES" levels 2>/dev/null)
fi
gl=0

# ---- Fit to the terminal ($COLUMNS is set by Claude Code before each run) ------------
# Giving way in order: path folds, then narrower gauges, then branch clipped, lines
# dropped, cost shortened. If nothing fits, gauges get a row of their own.
FIT_MARGIN=4
inline=$(( ${#gauge_w[@]} > 0 ))

line_width() {
    local b=" " l=" " c=" "
    [ -n "$branch" ] && b="  ${branch} "
    [ -n "$lines_str" ] && l=" ${lines_str} "
    [ -n "$cost_str" ] && c=" ${cost_str} "
    LW=$(( 7 + ${#short_model} + 2 + ${#short_cwd} + 2 + ${#b} + ${#token_str} + 2 + ${#l} + ${#c} ))
}
row_over() {
    local g=0
    (( inline )) && g=$(( 1 + gauge_w[gl] ))
    line_width
    over=$(( LW + g - budget ))
}

# Every rendering of the directory, most to least kept. Under $RAINBOW_REPOS (default
# ~/Github) a path reads as its repo and folds below the repo first.
REPOS_ROOT="${RAINBOW_REPOS:-~/Github}"
path_ladder() {
    local lead="" tail=$short_cwd slashes costly=0
    PATH_L=("$short_cwd") PATH_K=(99)
    if [[ $short_cwd == "$REPOS_ROOT"/* ]]; then
        local rest=${short_cwd#"$REPOS_ROOT"/}
        lead=${rest%%/*}/
        tail=${rest#*/}; [ "$tail" = "$rest" ] && tail=""
        PATH_L+=("${lead%/}${tail:+/$tail}"); PATH_K+=(99)
        while [[ $tail == */* ]]; do
            tail=${tail#*/}; PATH_L+=("$lead.../$tail"); PATH_K+=(2)
        done
        tail=$short_cwd costly=1
    fi
    while [[ $tail == */* ]]; do
        tail=${tail#*/}
        slashes=${tail//[^\/]/}
        PATH_L+=(".../$tail")
        if (( costly || ${#slashes} == 0 )); then PATH_K+=(1); else PATH_K+=(2); fi
    done
}
fit_path() {  # max_cells min_keep
    local i best=-1
    for (( i = 0; i < ${#PATH_L[@]}; i++ )); do
        (( PATH_K[i] < $2 )) && continue
        if (( ${#PATH_L[i]} <= $1 )); then best=$i; break; fi
        (( best < 0 || ${#PATH_L[i]} < ${#PATH_L[best]} )) && best=$i
    done
    (( best >= 0 && ${#PATH_L[best]} < ${#short_cwd} )) && short_cwd=${PATH_L[best]}
}
fold_path() { fit_path $(( ${#short_cwd} - $1 )) "$2"; }

fit_rainbow() {  # [cheap]
    row_over; (( over <= 0 )) && return 0
    fold_path "$over" 2; row_over; (( over <= 0 )) && return 0
    fold_path "$over" 1; row_over; (( over <= 0 )) && return 0
    [ "${1:-}" = cheap ] && return 1
    if (( ${#branch} > 8 )); then
        keep=$(( ${#branch} - over - 3 )); (( keep < 8 )) && keep=8
        branch="${branch:0:keep}..."
        row_over; (( over <= 0 )) && return 0
    fi
    lines_str=""; row_over; (( over <= 0 )) && return 0
    cost_str=${cost_str#sess }
    [[ $cost_str =~ ^(\$[0-9]+\.[0-9]{2})[0-9]+$ ]] && cost_str=${BASH_REMATCH[1]}
    row_over; (( over <= 0 ))
}

PATH_CAP=34
path_ladder
if (( ${#short_cwd} > PATH_CAP )); then
    fit_path "$PATH_CAP" 2
    if (( ${#short_cwd} > PATH_CAP )); then
        kept=$short_cwd
        fit_path "$PATH_CAP" 1
        (( ${#short_cwd} > PATH_CAP )) && short_cwd="${kept:0:PATH_CAP-3}..."
    fi
fi

SP_L=("" "" "" "" "" "") SP_R=("" "" "" "" "" "")
stretch() {  # spread spare cells over the 6 segments so the row ends flush
    local k each slack
    line_width; slack=$(( budget - LW ))
    (( slack > 0 )) || return 0
    for k in 0 1 2 3 4 5; do
        each=$(( slack / 6 + (k < slack % 6) ))
        printf -v "SP_L[$k]" '%*s' $(( each / 2 )) ''
        printf -v "SP_R[$k]" '%*s' $(( each - each / 2 )) ''
    done
}
restore() {
    short_cwd=${saved[0]} token_str=${saved[1]} branch=${saved[2]}
    lines_str=${saved[3]} cost_str=${saved[4]}
}
MIN_RAINBOW=40
row2=""
if [[ "${COLUMNS:-}" =~ ^[0-9]+$ ]] && (( COLUMNS > 0 )); then
    row_w=$(( COLUMNS - FIT_MARGIN ))
    saved=("$short_cwd" "$token_str" "$branch" "$lines_str" "$cost_str")
    inline=0 gl=-1
    ninl=$(( ${#gauge_w[@]} > 1 ? ${#gauge_w[@]} - 1 : ${#gauge_w[@]} ))   # tiny = own row only
    order=()
    for (( g = 0; g < ninl; g++ )); do order+=("$g"); done
    for mode in cheap full; do
        [ "$mode" = full ] && for (( g = 0; g < ninl / 2; g++ )); do
            t=${order[g]} order[g]=${order[ninl-1-g]} order[ninl-1-g]=$t
        done
        for g in "${order[@]}"; do
            budget=$(( row_w - gauge_w[g] - 1 ))
            (( budget >= MIN_RAINBOW )) || continue
            restore
            if fit_rainbow "$mode"; then gl=$g; break 2; fi
        done
    done
    if (( gl >= 0 )); then
        inline=1; stretch
    else
        restore; budget=$row_w; fit_rainbow; stretch
        if (( ${#gauge_w[@]} )); then
            gl2=0
            while (( gl2 < ${#gauge_w[@]} - 1 && gauge_w[gl2] > row_w )); do gl2=$(( gl2 + 1 )); done
            if (( gauge_w[gl2] <= row_w )); then row2=$'\n'"${gauge_f[gl2]}"
            else row2=$'\n'"${gauge_s[gl2]}"; fi
        fi
    fi
fi

# ---- Draw ---------------------------------------------------------------------------
seg() {  # bg fg_of_bg next_bg text idx
    if [ -n "$4" ]; then out+="$1${FG_CRUST}${BOLD} ${SP_L[$5]}$4${SP_R[$5]} ${RESET}"
    else out+="$1 ${SP_L[$5]}${SP_R[$5]}${RESET}"; fi
    [ -n "$3" ] && out+="$2$3${SEP}${RESET}"
}
out="${FG_MAUVE}${LEFT_CAP}${RESET}"
seg "$BG_MAUVE"    "$FG_MAUVE"    "$BG_LAVENDER" "$short_model" 0
seg "$BG_LAVENDER" "$FG_LAVENDER" "$BG_BLUE"     "$short_cwd"   1
seg "$BG_BLUE"     "$FG_BLUE"     "$BG_GREEN"    "${branch:+ $branch}" 2
seg "$BG_GREEN"    "$FG_GREEN"    "$BG_YELLOW"   "$token_str"   3
seg "$BG_YELLOW"   "$FG_YELLOW"   "$BG_RED"      "$lines_str"   4
seg "$BG_RED"      "$FG_RED"      ""             "$cost_str"    5
out+="${FG_RED}${RIGHT_CAP}${RESET}"

if (( inline )); then
    printf '%b %s\n' "$out" "${gauge_s[gl]}"
else
    printf '%b%s\n' "$out" "$row2"
fi
