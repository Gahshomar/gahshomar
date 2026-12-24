#!/bin/bash
# Pinned dates, events, settings, the calendar and the pane widths survive closing and killing
# the app (rules pinned-dates-kept, events-and-settings-kept):
#   scripts/ui-env.sh light normal tests/restart.sh <gahshomar-kde> <out dir>
# The app's test driver (Driver.qml, restart-1 to restart-5) changes everything with the app's
# own controls and prints what it holds; the next run must print the same.
set -euo pipefail
app=$1 out=$2
mkdir -p "$out"
status=0 last=""
kept() { sed -n "s/.*\\[drive\\] $2 \\({.*\\)/\\1/p" "$out/log-$1.txt" | tail -1; }
run() { # number, how it ends: close | kill | end
    local log=$out/log-$1.txt; : > "$log"
    GAHSHOMAR_DRIVE="restart-$1:$out" QT_FORCE_STDERR_LOGGING=1 timeout 120 "$app" 2> "$log" & local job=$!
    local pid="" dragged=0
    while kill -0 "$job" 2>/dev/null; do
        [ -n "$pid" ] || pid=$(pgrep -P "$job" || true)
        # Each "drag x y x2 y2" the app asks for, with the real pointer.
        if [ "$(grep -c '\[drive\] drag [0-9]' "$log")" -gt "$dragged" ]; then
            dragged=$((dragged + 1))
            read -r x y x2 y2 < <(sed -n 's/.*\[drive\] drag \([0-9]\)/\1/p' "$log" | sed -n "${dragged}p")
            xdotool mousemove "$x" "$y" sleep 0.3 mousedown 1
            for k in 1 2 3 4 5 6 7 8 9 10 11 12; do
                xdotool mousemove "$((x + (x2 - x) * k / 12))" "$((y + (y2 - y) * k / 12))" sleep 0.03
            done
            xdotool sleep 0.3 mouseup 1
        fi
        if [ "$2" = kill ] && grep -q '\[drive\] kill' "$log"; then kill -9 "$pid"; break; fi
        sleep 0.05
    done
    local code=0; wait "$job" 2>/dev/null || code=$?
    grep -o '\[drive\].*' "$log" | grep -v 'kept\|found' || true
    if grep -q '\[drive\] FAIL' "$log" || { [ "$2" != kill ] && [ "$code" != 0 ]; }; then echo "FAIL: run $1 (exit $code)"; status=1; fi
    if grep -E 'Binding loop detected|TypeError|ReferenceError' "$log" | grep -v '/usr/lib/qt6/qml/'; then echo "FAIL: QML warnings above"; status=1; fi
    if [ "$1" != 1 ]; then
        if [ -n "$last" ] && [ "$(kept "$1" found)" = "$last" ]; then echo "ok: run $1 shows everything run $(($1 - 1)) had"
        else echo "FAIL: run $1 differs from run $(($1 - 1))"; echo "  had:   $last"; echo "  found: $(kept "$1" found)"; status=1; fi
    fi
    last=$(kept "$1" kept)
    if [ "$2" != end ] && [ -z "$last" ]; then echo "FAIL: run $1 did not finish"; status=1; fi
}
run 1 close
run 2 kill
run 3 kill
run 4 kill
run 5 end
exit $status
