#!/bin/bash
# Films Gahshomar on Plasma for the release review, in one language, with captions:
#   scripts/ui-env.sh light normal tests/plasma-film.sh <fa|en> <out dir> <video.mp4>
# The applet (its own QML, in the test frame of plasmoid/tests/Harness.qml, against the real
# `gahshomar service`), the real KRunner window querying our runner and opening the app from a
# result, and `gahshomar open` starting the Qt app on Plasma. Uses the same fixed date as the applet checks.
# A real Plasma panel needs KWin, which needs a GPU render node: CI machines have none.
# GAHSHOMAR_CLI is the `gahshomar` binary; GAHSHOMAR_KDE the app (default target/debug).
set -euo pipefail
lang=$1 out=$2 video=$3
here=$(cd "$(dirname "$0")/.." && pwd)
app=${GAHSHOMAR_KDE:-$here/target/debug/gahshomar-kde}
fa() { [ "$lang" = fa ]; }
t() { if fa; then printf '%s' "$1"; else printf '%s' "$2"; fi; }
mkdir -p "$out/applet"; : > "$out/log.txt"
. "$here/tests/session-app.sh"
export PATH=$(dirname "$app"):$PATH LANG=$(t fa_IR.UTF-8 en_US.UTF-8)
. "$here/scripts/film.sh"
pids=()
cleanup() { for p in "${pids[@]}"; do kill "$p" 2>/dev/null || true; done; stop_session_app; }
trap cleanup EXIT
"$GAHSHOMAR_CLI" service & pids+=($!)
# Our KRunner plugin, as the AUR package installs it (install.sh), for this throwaway home.
mkdir -p "$XDG_DATA_HOME/krunner/dbusplugins" "$XDG_DATA_HOME/dbus-1/services"
cp "$here/data/org.gahshomar.Gahshomar.KRunner.desktop" "$XDG_DATA_HOME/krunner/dbusplugins/"
sed "s#@BINDIR@#$(dirname "$app")#" "$here/data/org.gahshomar.Gahshomar.KRunner.service.in" > "$XDG_DATA_HOME/dbus-1/services/org.gahshomar.Gahshomar.KRunner.service"
log() { while IFS= read -r line; do printf '%s %s\n' "$(date +%s.%N)" "$line"; done >> "$out/log.txt"; }
sleep 1
film_start "$out"
pids+=("$film_rec")

# 1. The applet, filmed by the app's test driver (its own captions).
GAHSHOMAR_DRIVE="plasmoidflows$(t '' -en):$out/applet:$here/plasmoid" QT_FORCE_STDERR_LOGGING=1 timeout 300 "$app" 2> >(log)
sleep 1
sed -i 's/\[drive\] done,/[drive] applet finished,/' "$out/log.txt"

# 2. KRunner: a query, then opening the app from the result.
krunner > "$out/krunner.log" 2>&1 & pids+=($!)
sleep 4
q=$(t 'یلدا' 'yalda')
film_step "$out" "$(t 'کِی‌رانر: جستجوی «یلدا»' 'KRunner: search for “yalda”')"
qdbus6 org.kde.krunner /App org.kde.krunner.App.query "$q"
sleep 4
import -window root -crop 1000x400+0+0 "$out/krunner-$lang.png"
film_step "$out" "$(t 'انتخاب نتیجه، گاه‌شمار را روی همان روز باز می‌کند' 'Choosing the result opens Gahshomar on that day')"
id=$(gdbus call --session -d org.gahshomar.Gahshomar.KRunner -o /runner -m org.kde.krunner1.Match "$q" | grep -o "'[0-9-]*'" | head -1 | tr -d "'")
kill "${pids[-1]}" 2>/dev/null || true
gdbus call --session -d org.gahshomar.Gahshomar.KRunner -o /runner -m org.kde.krunner1.Run "$id" "" >/dev/null
sleep 6
import -window root -crop 1600x900+0+0 "$out/krunner-opened-$lang.png"
stop_session_app; sleep 1

# 3. `gahshomar open` on Plasma starts the Qt app.
film_step "$out" "$(t 'دستور باز کردن گاه‌شمار در پلاسما، برنامه‌ی کیوت را باز می‌کند' '`gahshomar open` on Plasma starts the Qt app')"
line="XDG_CURRENT_DESKTOP=KDE gahshomar open 2026-12-25"
XDG_CURRENT_DESKTOP=KDE "$GAHSHOMAR_CLI" open 2026-12-25 > "$out/gahshomar-open.out" 2>&1
sleep 5
{ echo "\$ $line"; cat "$out/gahshomar-open.out"; echo "# running: $(tr '\0' ' ' < "/proc/$(session_app_pid)/cmdline" | sed "s#$(dirname "$app")/##")"; } > "$out/gahshomar-open-$lang.txt"
import -window root -crop 1600x900+0+0 "$out/gahshomar-open-$lang.png"
printf '%s [drive] done\n' "$(date +%s.%N)" >> "$out/log.txt"
film_finish "$out" "$video"
grep -q "gahshomar-kde 2026-12-25" "$out/gahshomar-open-$lang.txt" || { echo "FAIL: gahshomar open did not start gahshomar-kde"; exit 1; }
