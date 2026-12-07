#!/usr/bin/env bash
# gauges.sh — host gauge pills for the Claude rainbow status line.
#
#   gauges.sh levels          4 renderings, widest first: "<cells>\t<ansi>\t<filled>"
#                             (filled = gaps widened to $GAUGES_FILL cells, for a row of its own)
#   gauges.sh refresh <name> <ssh-target>   background: one remote reading into the cache
#
# One rounded pill per host:   laptop 66% 🤖3 💾41%
#   %    RAM used (1 - MemAvailable/MemTotal)
#   🤖   running `claude` processes (local host only)
#   💾   root filesystem fill
# Colour is the worst metric: green / orange / red. Grey "?" = no fresh reading.
#
# Config (env, e.g. in ~/.bashrc or the statusLine command):
#   GAUGES_LABEL="laptop"                 this host's label (default: short hostname)
#   GAUGES_HOSTS="gpu=gpubox vps=me@vps"  remote pills: label=ssh-target, read over ssh
#                                         in the background (never blocks a redraw).
#                                         Use ssh ControlMaster/ControlPersist for speed.
#   GAUGES_RAM_WARN=75 GAUGES_RAM_CRIT=90 GAUGES_DISK_WARN=85 GAUGES_DISK_CRIT=95
#
# Only single-codepoint emoji on this row: ZWJ sequences get measured differently by
# Claude Code and tmux, and partial redraws then land a cell off.
set -uo pipefail
export LC_ALL=C.UTF-8

RUN="${XDG_RUNTIME_DIR:-/tmp}/claude-gauges-$(id -u)"
mkdir -p "$RUN" 2>/dev/null && chmod 700 "$RUN"
REFRESH_S=15 STALE_S=120
RAM_WARN=${GAUGES_RAM_WARN:-75} RAM_CRIT=${GAUGES_RAM_CRIT:-90}
DISK_WARN=${GAUGES_DISK_WARN:-85} DISK_CRIT=${GAUGES_DISK_CRIT:-95}
printf -v NOW '%(%s)T' -1

ESC=$'\033' RESET=$'\033[0m' BOLD=$'\033[1m'
LCAP=$'' RCAP=$''
INK="17;17;27"
GREEN="130;220;110" ORANGE="255;160;70" RED="240;110;100" GREY="140;140;150"
BOT='🤖' DISK='💾'
WIDE="$BOT$DISK"   # every 2-cell glyph used here

# Prints "<ram_used_pct> <disk_pct>" from whatever host runs it (Linux or macOS).
# Same snippet runs remotely over ssh, so it is plain sh.
READER='
if [ -r /proc/meminfo ]; then
  awk "/^MemTotal:/{t=\$2} /^MemAvailable:/{a=\$2} END{if(t) printf \"%d \", (t-a)*100/t; else printf \"- \"}" /proc/meminfo
else
  t=$(sysctl -n hw.memsize 2>/dev/null); ps=$(sysctl -n hw.pagesize 2>/dev/null)
  vm_stat 2>/dev/null | awk -v t="$t" -v ps="$ps" "/Pages free/{f=\$3} /Pages inactive/{i=\$3} /Pages speculative/{s=\$3} END{if(t) printf \"%d \", 100-(f+i+s)*ps*100/t; else printf \"- \"}"
fi
df -P / 2>/dev/null | awk "NR==2{sub(\"%\",\"\",\$5); print \$5}"
'

cache_age() { local m; m=$(stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0); AGE=$(( NOW - m )); }

refresh() {  # name target
    local out
    out=$(timeout 10 ssh -o BatchMode=yes -o ConnectTimeout=5 "$2" "$READER" 2>/dev/null) || return 0
    [[ $out =~ ^[0-9]+\ [0-9]+$ ]] || return 0
    printf '%s\n' "$out" > "$RUN/$1.tmp" && mv -f "$RUN/$1.tmp" "$RUN/$1.reading"
}

spawn_refresh() {  # name target — at most one in flight per host, detached
    local stamp="$RUN/$1.kicked"
    cache_age "$stamp"; (( AGE < REFRESH_S )) && return 0
    : > "$stamp"
    ( exec </dev/null >/dev/null 2>&1
      command -v flock >/dev/null && { exec 9>"$RUN/$1.lock"; flock -n 9 || exit 0; }
      setsid "$0" refresh "$1" "$2" & )
}

score() {  # value warn crit → 0 green / 1 orange / 2 red, worst-of into SCORE
    local s=0
    (( $1 >= $3 )) && s=2 || { (( $1 >= $2 )) && s=1; }
    (( s > SCORE )) && SCORE=$s
}

P_COL=() P_0=() P_1=() P_2=() P_3=()
add_pill() {  # label ram disk [bots]
    local label=$1 ram=$2 disk=$3 bots=${4:-} b="" d=""
    if [[ ! $ram =~ ^[0-9]+$ ]]; then
        P_COL+=("$GREY"); P_0+=("$label ?"); P_1+=("$label ?"); P_2+=("$label ?"); P_3+=("${label:0:1}?")
        return
    fi
    SCORE=0
    score "$ram" "$RAM_WARN" "$RAM_CRIT"
    local ds=$SCORE; SCORE=0
    [[ $disk =~ ^[0-9]+$ ]] && score "$disk" "$DISK_WARN" "$DISK_CRIT"
    local dhot=$SCORE
    (( ds > SCORE )) && SCORE=$ds
    case $SCORE in 0) P_COL+=("$GREEN") ;; 1) P_COL+=("$ORANGE") ;; *) P_COL+=("$RED") ;; esac
    [ -n "$bots" ] && b=" $BOT$bots"
    [[ $disk =~ ^[0-9]+$ ]] && d=" $DISK$disk%"
    P_0+=("$label $ram%$b$d")
    if (( dhot )); then P_1+=("$label $ram%$b$d"); P_2+=("$label $ram%$d"); P_3+=("${label:0:1}$ram%$d")
    else P_1+=("$label $ram%$b"); P_2+=("$label $ram%"); P_3+=("${label:0:1}$ram%"); fi
}

cells() { local wide=${1//[!$WIDE]/}; W=$(( ${#1} + ${#wide} )); }

chain() {  # level [fill] → CHAIN, CHAIN_W
    local -n text=P_$1
    local k n=${#text[@]} total=0 slack=0 gap t c
    for t in "${text[@]}"; do cells "$t"; total=$(( total + W + 2 )); done
    (( n > 1 )) && total=$(( total + n - 1 ))
    (( ${2:-0} > total && n > 1 )) && slack=$(( $2 - total ))
    CHAIN="" CHAIN_W=0
    for k in "${!text[@]}"; do
        t=${text[k]} c=${P_COL[k]}
        if (( k )); then
            gap=$(( 1 + slack / (n - 1) + (k - 1 < slack % (n - 1)) ))
            printf -v gap '%*s' "$gap" ''
            CHAIN+=$gap; CHAIN_W=$(( CHAIN_W + ${#gap} ))
        fi
        cells "$t"
        CHAIN+="$ESC[38;2;${c}m$LCAP$ESC[48;2;${c}m$ESC[38;2;${INK}m$BOLD$t$RESET$ESC[38;2;${c}m$RCAP$RESET"
        CHAIN_W=$(( CHAIN_W + W + 2 ))
    done
}

levels() {
    local label=${GAUGES_LABEL:-$(hostname -s 2>/dev/null || hostname)} r d n pair name target
    read -r r d < <(sh -c "$READER")
    n=$(pgrep -xc claude 2>/dev/null || echo 0)
    add_pill "$label" "$r" "$d" "$n"
    for pair in ${GAUGES_HOSTS:-}; do
        name=${pair%%=*} target=${pair#*=}
        spawn_refresh "$name" "$target"
        cache_age "$RUN/$name.reading"
        r=- d=-
        (( AGE < STALE_S )) && read -r r d < "$RUN/$name.reading" 2>/dev/null
        add_pill "$name" "$r" "$d"
    done
    local lv plain
    for lv in 0 1 2 3; do
        chain "$lv"; plain=$CHAIN; local w=$CHAIN_W
        chain "$lv" "${GAUGES_FILL:-0}"
        printf '%s\t%s\t%s\n' "$w" "$plain" "$CHAIN"
    done
}

case "${1:-levels}" in
    levels)  levels ;;
    refresh) refresh "$2" "$3" ;;
    *)       echo "usage: $0 levels | refresh <name> <ssh-target>" >&2; exit 2 ;;
esac
