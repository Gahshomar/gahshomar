#!/usr/bin/env bash
# Loads the installed applet in Plasma's plasmoidviewer, on the desktop and on a panel, against
# the real D-Bus service, and fails on any QML error from it. Saves a screenshot of the desktop one.
# Run inside scripts/ui-env.sh: tests/plasmoidviewer-smoke.sh <applet folder> <out dir>
# GAHSHOMAR_CLI is the `gahshomar` binary (for `gahshomar service`).
set -euo pipefail
APPLET=$1 OUT=$2
mkdir -p "$OUT"
"$GAHSHOMAR_CLI" service & SVC=$!
trap 'kill $SVC 2>/dev/null || true' EXIT
fail=0
run() { # name formfactor size extra-args...
    local name=$1 ff=$2 size=$3; shift 3
    QT_FORCE_STDERR_LOGGING=1 plasmoidviewer -a "$APPLET" -f "$ff" -s "$size" "$@" > "$OUT/$name.log" 2>&1 & local pv=$!
    sleep 10
    # plasmoidviewer's panel containment shows the full popup under its own toolbar, which is not
    # what a Plasma panel looks like, so only the desktop run is kept as a picture.
    [ "$name" = desktop ] && { import -window root -crop "${size/X/x}+0+0" "$OUT/$name.png" 2>/dev/null || true; }
    kill $pv 2>/dev/null || true; wait $pv 2>/dev/null || true
    if grep -E "org\.gahshomar\.gahshomar\.applet.*(Error|error|is not defined|Cannot|unavailable|not a type)" "$OUT/$name.log"; then
        echo "FAIL: $name: QML errors from the applet"; fail=1
    else
        echo "ok: $name loads without QML errors"
    fi
}
run desktop planar 700X760
run panel horizontal 500X140 -c org.kde.panel -l topedge
exit $fail
