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
  # Presses a watch button by clicking it on the simulator's watch image
  # (key presses do not reach the simulator without a window manager).
  local w how x y arg
  w=$(win)
  read -r how x y arg < <(python3 "$here/tools/sim-button.py" "$device" "$1") || return 0
  xdotool mousemove --window "$w" "$x" "$y"
  if [ "$how" = swipe ]; then
    xdotool mousedown 1 mousemove_relative --sync -- 0 "$((arg / 2))" mousemove_relative --sync -- 0 "$((arg / 2))" mouseup 1
  elif [ "$arg" = 1 ]; then
    xdotool mousedown 1; sleep 1.5; xdotool mouseup 1
  else
    xdotool click 1
  fi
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
  press enter
  for lang in en fa; do
    shot "$device-$lang-1-today"
    press down;   shot "$device-$lang-2-coming"
    press down;   shot "$device-$lang-3-month"
    press enter; shot "$device-$lang-4-picker"
    press esc
    press esc
    press menu;      shot "$device-$lang-5-settings"
    if [ $lang = en ]; then
      # Language is the fourth item; one press: same as phone -> Persian.
      press down; press down; press down; press enter
      shot "$device-$lang-6-language"
    fi
    press esc
    press up; press up
  done
  press esc
  shot "$device-fa-0-glance"
  kill -INT $rec 2>/dev/null; wait $rec 2>/dev/null
done
ls "$outdir"
