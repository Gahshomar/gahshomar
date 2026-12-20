#!/bin/bash
# Films Gahshomar on Plasma for the release review, in one language, with captions:
#   scripts/ui-env.sh light normal tests/plasma-film.sh <fa|en> <out dir> <video.mp4>
# The applet (its own QML, in the test frame of plasmoid/tests/Harness.qml, against the real
# `gahshomar service`), the real KRunner window querying our runner and opening the app from a
# result, and `gahshomar open` starting the Qt app on Plasma. Uses the real date.
# A real Plasma panel needs KWin, which needs a GPU render node: CI machines have none.
# GAHSHOMAR_CLI is the `gahshomar` binary; GAHSHOMAR_KDE the app (default target/debug).
set -euo pipefail
lang=$1 out=$2 video=$3
here=$(cd "$(dirname "$0")/.." && pwd)
app=${GAHSHOMAR_KDE:-$here/target/debug/gahshomar-kde}
fa() { [ "$lang" = fa ]; }
t() { if fa; then printf '%s' "$1"; else printf '%s' "$2"; fi; }
mkdir -p "$out/applet"; : > "$out/log.txt"
unset GAHSHOMAR_TODAY
export PATH=$(dirname "$app"):$PATH LANG=$(t fa_IR.UTF-8 en_US.UTF-8)
. "$here/scripts/film.sh"
pids=()
cleanup() { for p in "${pids[@]}"; do kill "$p" 2>/dev/null || true; done; pkill -x gahshomar-kde 2>/dev/null || true; }
trap cleanup EXIT
"$GAHSHOMAR_CLI" service & pids+=($!)
# Our KRunner plugin, as the AUR package installs it (install.sh), for this throwaway home.
mkdir -p "$XDG_DATA_HOME/krunner/dbusplugins" "$XDG_DATA_HOME/dbus-1/services"
cp "$here/data/org.gahshomar.Gahshomar.KRunner.desktop" "$XDG_DATA_HOME/krunner/dbusplugins/"
sed "s#@BINDIR@#$(dirname "$app")#" "$here/data/org.gahshomar.Gahshomar.KRunner.service.in" > "$XDG_DATA_HOME/dbus-1/services/org.gahshomar.Gahshomar.KRunner.service"
log() { while IFS= read -r line; do printf '%s %s\n' "$(date +%s.%N)" "$line"; done >> "$out/log.txt"; }
# KRunner waits in the background, as on Plasma, so the film shows it only once it has a query.
krunner --daemon > "$out/krunner.log" 2>&1 & pids+=($!)
sleep 3
film_start "$out"

# The Plasma services are D-Bus activated: they must use the real date too.
gdbus call --session -d org.freedesktop.DBus -o /org/freedesktop/DBus -m org.freedesktop.DBus.UpdateActivationEnvironment "{'GAHSHOMAR_TODAY': ''}" >/dev/null

# 1. The applet, filmed by the app's test driver (its own captions).
GAHSHOMAR_DRIVE="plasmoidhandover$(t '' -en):$out/applet:$here/plasmoid" QT_FORCE_STDERR_LOGGING=1 timeout 300 "$app" 2> >(log) & applet=$!

# 2. KRunner, called up over the applet as it finishes: a query, then opening the app from the result.
until grep -q '\[drive\] handover' "$out/log.txt"; do kill -0 "$applet" 2>/dev/null || break; sleep 0.1; done
krunner_pid=${pids[-1]}
q=$(t 'یلدا' 'yalda')
qdbus6 org.kde.krunner /App org.kde.krunner.App.query "$q"
# captioned once its window is on screen
timeout 20 xdotool search --sync --onlyvisible --class krunner >/dev/null || true
film_step "$out" "$(t 'کِی‌رانر: جستجوی «یلدا»' 'KRunner: search for “yalda”')"
wait "$applet" || true
sed -i 's/\[drive\] done,/[drive] applet finished,/' "$out/log.txt"
sleep 3
import -window root -crop 1000x400+0+0 "$out/krunner-$lang.png"
film_step "$out" "$(t 'انتخاب نتیجه، گاه‌شمار را روی همان روز باز می‌کند' 'Choosing the result opens Gahshomar on that day')"
id=$(gdbus call --session -d org.gahshomar.Gahshomar.KRunner -o /runner -m org.kde.krunner1.Match "$q" | grep -o "'[0-9-]*'" | head -1 | tr -d "'")
gdbus call --session -d org.gahshomar.Gahshomar.KRunner -o /runner -m org.kde.krunner1.Run "$id" "" >/dev/null
# KRunner stays on screen until the app's window is up, as it does on Plasma.
timeout 20 xdotool search --sync --onlyvisible --class "^gahshomar$" >/dev/null || true
sleep 2
kill "$krunner_pid" 2>/dev/null || true
sleep 3
import -window root -crop 1600x900+0+0 "$out/krunner-opened-$lang.png"

# 3. `gahshomar open` on Plasma starts the Qt app, typed in Konsole so the film shows the command.
line="XDG_CURRENT_DESKTOP=KDE gahshomar open 2026-12-25"
cat > "$out/open.sh" <<SH
#!/bin/bash
export LANG=C.UTF-8 LC_ALL=C.UTF-8
printf '\$ %s' "$line"
while [ ! -e "$out/go" ]; do sleep 0.1; done
echo
XDG_CURRENT_DESKTOP=KDE QT_LOGGING_RULES="*.debug=false;qt.qml.binding.removal.info=false" "$GAHSHOMAR_CLI" open 2026-12-25 2>&1 | grep -v "^QQmlExpression\|^    QQuick" | tee "$out/gahshomar-open.out"
sleep 60
SH
chmod +x "$out/open.sh"
film_step "$out" "$(t 'دستور باز کردن گاه‌شمار در پلاسما، برنامه‌ی کیوت را باز می‌کند' '`gahshomar open` on Plasma starts the Qt app')"
konsole --nofork --hide-menubar --hide-tabbar -qwindowgeometry 900x260+40+600 -e "$out/open.sh" >/dev/null 2>&1 & pids+=($!)
timeout 20 xdotool search --sync --onlyvisible --class konsole >/dev/null || true
sleep 1
# the app from KRunner closes behind Konsole, so this run has to start a new one
pkill -x gahshomar-kde || true
sleep 1
touch "$out/go"
timeout 20 xdotool search --sync --onlyvisible --class "^gahshomar$" >/dev/null || true
sleep 4
{ echo "\$ $line"; cat "$out/gahshomar-open.out" 2>/dev/null; echo "# running: $(pgrep -a gahshomar-kde | grep -v defunct | sed "s#$(dirname "$app")/##")"; } > "$out/gahshomar-open-$lang.txt"
import -window root -crop 1600x900+0+0 "$out/gahshomar-open-$lang.png"
printf '%s [drive] done\n' "$(date +%s.%N)" >> "$out/log.txt"
film_finish "$out" "$video"
if grep -E 'Binding loop detected|TypeError|ReferenceError' "$out/log.txt" | grep -v '/usr/lib/qt6/qml/'; then echo "FAIL: QML warnings above"; exit 1; fi
grep -q "gahshomar-kde 2026-12-25" "$out/gahshomar-open-$lang.txt" || { echo "FAIL: gahshomar open did not start gahshomar-kde"; exit 1; }
