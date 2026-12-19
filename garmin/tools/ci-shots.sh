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
    monkeydo "$1" "$2" >"$outdir/$2-$3.log" 2>&1 &
    sleep 6
    grep -q "Unable to connect" "$outdir/$2-$3.log" || return 0
  done
  return 1
}

# The simulator shows an app with a glance only as its glance and does not
# open it from there, so the walk-through uses a build without the glance
# (getGlanceView is left out), built as a device app, which opens straight
# into its first screen.
sed 's/type="widget"/type="watch-app"/' "$here/manifest.xml" > "$here/shots-manifest.xml"
printf 'project.manifest = shots-manifest.xml\nbase.sourcePath = source\nbase.excludeAnnotations = withGlance\n' > "$here/shots.jungle"
trap 'kill $sim 2>/dev/null || true; rm -f "$here/shots-manifest.xml" "$here/shots.jungle"' EXIT

for device in "$@"; do
  # Every watch starts from a fresh install: no language or settings left by the previous one.
  find /tmp -path "*com.garmin.connectiq*" \( -ipath "*APPS/DATA*" -o -ipath "*APPS/SETTINGS*" \) -type f -print -delete 2>/dev/null
  dir=$(mktemp -d)
  monkeyc -f "$here/monkey.jungle" -d "$device" -y "$key" -w -o "$dir/glance.prg" || continue
  monkeyc -f "$here/shots.jungle" -d "$device" -y "$key" -w -o "$dir/app.prg" || continue
  run "$dir/glance.prg" "$device" glance || { echo "$device: simulator did not take the app"; continue; }
  sleep 10
  shot "$device-en-0-glance"
  run "$dir/app.prg" "$device" app || continue
  sleep 8
  # A video of the whole walk-through, cropped to the simulator window.
  X=0 Y=0 WIDTH=1600 HEIGHT=1200
  w=$(win)
  [ "$w" = root ] || eval "$(xdotool getwindowgeometry --shell "$w")"
  ffmpeg -loglevel error -y -f x11grab -framerate 15 -video_size "$((WIDTH / 2 * 2))x$((HEIGHT / 2 * 2))" \
    -i "$DISPLAY+$X,$Y" -c:v libx264 -pix_fmt yuv420p -preset veryfast "$outdir/$device.mp4" &
  rec=$!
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
  run "$dir/glance.prg" "$device" glance-fa && sleep 8 && shot "$device-fa-0-glance"
  kill -INT $rec 2>/dev/null; wait $rec 2>/dev/null
done
find /tmp -maxdepth 7 -ipath "*connectiq*" 2>/dev/null | head -80 > "$outdir/simulator-files.txt"
ls "$outdir"
