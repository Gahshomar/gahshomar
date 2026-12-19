#!/usr/bin/env bash
# Takes simulator screenshots of every screen for visual review (CI, under Xvfb).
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

focus() {
  local w
  w=$(xdotool search --onlyvisible --name "Simulator" 2>/dev/null | head -n 1)
  [ -n "$w" ] && xdotool windowfocus --sync "$w" 2>/dev/null
}
shot() {
  sleep 1.5
  import -window root "$outdir/$1.png"
}
press() {
  focus
  xdotool key "$1"
  sleep 0.8
}

for device in "$@"; do
  prg=$(mktemp -d)/app.prg
  monkeyc -f "$here/monkey.jungle" -d "$device" -y "$key" -w -o "$prg" || continue
  monkeydo "$prg" "$device" &
  sleep 8
  xdotool search --onlyvisible --name . getwindowname %@ 2>/dev/null | sort -u > "$outdir/$device-windows.txt"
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
  pkill -f "monkeydo" 2>/dev/null || true
done
ls "$outdir"
