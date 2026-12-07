#!/usr/bin/env bash
# moon-phase.sh [epoch-seconds] — the moon's current phase as one emoji, for the
# right-hand corner of the tmux bar.
#
#   🌑 new   🌒 waxing crescent   🌓 first quarter   🌔 waxing gibbous
#   🌕 full  🌖 waning gibbous    🌗 last quarter    🌘 waning crescent
#
# From the moon's TRUE elongation from the sun (Meeus, Astronomical Algorithms
# ch. 48, low-precision terms), not the mean lunar age: the mean-age shortcut
# drifts up to ~14 h from the real phase because the orbit is eccentric, and at
# an emoji boundary that is the wrong emoji for half a day. These six terms hold
# it to well under an hour. Each emoji spans 45 degrees of elongation, centred on
# its phase (full = 157.5..202.5). Crescents are drawn as seen from the northern
# hemisphere, which is how the emoji are drawn.
#
# One awk process, no network; tmux runs it once per status-interval.
awk -v t="${1:-$(date +%s)}" 'BEGIN {
    r  = atan2(0, -1) / 180
    T  = (t / 86400 + 2440587.5 - 2451545.0) / 36525        # centuries from J2000
    D  = 297.8501921 + 445267.1114034 * T                    # mean elongation
    M  = 357.5291092 +  35999.0502909 * T                    # sun mean anomaly
    Mp = 134.9633964 + 477198.8675055 * T                    # moon mean anomaly
    E  = D + 6.289 * sin(Mp * r) - 2.100 * sin(M * r) + 1.274 * sin((2 * D - Mp) * r) \
           + 0.658 * sin(2 * D * r) + 0.214 * sin(2 * Mp * r) + 0.110 * sin(D * r)
    E  = E - 360 * int(E / 360); if (E < 0) E += 360
    split("🌑 🌒 🌓 🌔 🌕 🌖 🌗 🌘", m, " ")
    printf "%s", m[int(E / 45 + 0.5) % 8 + 1]
}'
