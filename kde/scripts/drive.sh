#!/bin/bash
# Runs one test-driver script of the app (see app/qml/Driver.qml) inside scripts/ui-env.sh:
#   drive.sh <shots|sweep|reorder|flows-fa|flows-en|plasmoid|plasmoidflows[-en]> <out dir> [video.mp4]
# Starts the Gahshomar D-Bus service first (the applet reads it) when GAHSHOMAR_CLI points at
# the `gahshomar` binary. With a video file, the screen is filmed (scripts/film.sh) and every
# step the driver names is captioned. Exits with the driver's status.
set -euo pipefail
script=$1 out=$2 video=${3:-}
here=$(cd "$(dirname "$0")/.." && pwd)
app=${GAHSHOMAR_KDE:-$here/target/debug/gahshomar-kde}
mkdir -p "$out"
export PATH=$(dirname "$app"):$PATH
pids=()
if [ -n "${GAHSHOMAR_CLI:-}" ]; then "$GAHSHOMAR_CLI" service & pids+=($!); fi
xdotool mousemove 1999 1199 # out of the way: a pointer resting on a row draws it as hovered
. "$here/scripts/film.sh"
[ -n "$video" ] && film_start "$out"
set +e
GAHSHOMAR_DRIVE="$script:$out:$here/plasmoid" QT_FORCE_STDERR_LOGGING=1 timeout "${DRIVE_TIMEOUT:-600}" "$app" 2> >(
    while IFS= read -r line; do printf '%s %s\n' "$(date +%s.%N)" "$line"; done > "$out/log.txt")
status=$?
set -e
sleep 1
for p in "${pids[@]}"; do kill "$p" 2>/dev/null || true; done
grep -o '\[drive\].*' "$out/log.txt" || true
# A binding loop or a QML type error in our QML is a bug even when every check passed
# (warnings from KDE's own files under /usr/lib are not ours to fix).
if grep -E 'Binding loop detected|TypeError|ReferenceError' "$out/log.txt" | grep -v '/usr/lib/qt6/qml/'; then echo "[drive] FAIL QML warnings above"; status=1; fi
[ -n "$video" ] && film_finish "$out" "$video"
exit $status
