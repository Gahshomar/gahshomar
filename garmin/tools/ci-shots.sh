#!/usr/bin/env bash
# Takes simulator screenshots of every screen, and a video per watch, for visual
# review (CI, under Xvfb).
#   tools/ci-shots.sh KEY.der OUTDIR DEVICE...
# Each device: Today, Coming up, month, month picker, settings in English, then
# the language is switched to Persian in settings and the same screens again.
set -uo pipefail
key=$1
outdir=$2
shift 2
here=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$outdir"
simulator >/tmp/simulator-shots.log 2>&1 &
sim=$!
trap 'kill $sim 2>/dev/null || true' EXIT
sleep 8

win() {
  local w=""
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    w=$(xdotool search --onlyvisible --name "CIQ Simulator" 2>/dev/null | head -n 1)
    [ -n "$w" ] && break
    sleep 1
  done
  echo "${w:-root}"
}
shot() {
  sleep 2.5
  import -window "$(win)" "$outdir/$1.png"
}
press() {
  # A click on the plain background gives the simulator keyboard focus (no window manager here).
  local w
  w=$(win)
  [ "$w" = root ] || xdotool mousemove --window "$w" 6 60 click 1
  sleep 0.3
  xdotool key "$1"
  sleep 1
}
run() {
  # monkeydo keeps running with the app, so it goes to the background.
  for _ in 1 2 3 4 5 6; do
    pkill -f "monkeydo|shell --transport" 2>/dev/null || true
    monkeydo "$1" "$2" >/tmp/monkeydo.log 2>&1 &
    sleep 6
    grep -q "Unable to connect" /tmp/monkeydo.log || return 0
  done
  return 1
}

for device in "$@"; do
  # Where the simulator draws this watch's buttons (to learn how to press them).
  python3 - "$HOME/.Garmin/ConnectIQ/Devices/$device/simulator.json" <<'PY' || true
import json, sys
j = json.load(open(sys.argv[1]))
print({k: (v if not isinstance(v, (list, dict)) else "...") for k, v in j.items()})
print("display", j.get("display"))
for k in j.get("keys", []):
    print("key", k)
PY
  prg=$(mktemp -d)/app.prg
  monkeyc -f "$here/monkey.jungle" -d "$device" -y "$key" -w -o "$prg" || continue
  run "$prg" "$device" || { echo "$device: simulator did not take the app"; continue; }
  sleep 10
  # A video of the whole walk-through, cropped to the simulator window.
  X=0 Y=0 WIDTH=1600 HEIGHT=1200
  w=$(win)
  [ "$w" = root ] || eval "$(xdotool getwindowgeometry --shell "$w")"
  ffmpeg -loglevel error -y -f x11grab -framerate 15 -video_size "$((WIDTH / 2 * 2))x$((HEIGHT / 2 * 2))" \
    -i "$DISPLAY+$X,$Y" -c:v libx264 -pix_fmt yuv420p -preset veryfast "$outdir/$device.mp4" &
  rec=$!
  # Watches with glances start the app in its glance; Start opens the app.
  shot "$device-en-0-glance"
  press Return; shot "$device-probe-return"
  press KP_Enter; shot "$device-probe-kpenter"
  press space; shot "$device-probe-space"
  for lang in en fa; do
    shot "$device-$lang-1-today"
    press Down;   shot "$device-$lang-2-coming"
    press Down;   shot "$device-$lang-3-month"
    press Return; shot "$device-$lang-4-picker"
    press Escape
    press Escape
    press m;      shot "$device-$lang-5-settings"
    if [ $lang = en ]; then
      # Language is the fourth item; one press: same as phone -> Persian.
      press Down; press Down; press Down; press Return
      shot "$device-$lang-6-language"
    fi
    press Escape
    press Up; press Up
  done
  press Escape
  shot "$device-fa-0-glance"
  kill -INT $rec 2>/dev/null; wait $rec 2>/dev/null
done
ls "$outdir"
