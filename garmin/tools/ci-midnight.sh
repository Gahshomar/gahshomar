#!/usr/bin/env bash
# The new day on a real clock (issue #379, rule garmin-battery): the clock of GitHub's runner is set to a
# minute and a half before midnight, and the simulator lives through it, untouched, three times: with the app
# open on Today, with the converter open, and with the glance. The first time it also waits for the app's
# wake-up of 00:01 and then reads the date on a watch face.
#   tools/ci-midnight.sh KEY.der OUTDIR DEVICE
# It changes the whole computer's clock, so it does nothing outside GitHub's own runners.
#
# The night from 29 to 30 Azar 1405 (20 to 21 December 2026): Yalda is one day off, then today. What is read
# is what the builds with a trace print (Seen in source/Day.mc, Publish in source/App.mc): each day they draw
# with the watch's own time, and "turned=" when their timer saw the new day, so that a drawing which the
# simulator makes by itself does not pass for the app's.
# Nothing is tried twice. A date that is still the old one says "stale"; whatever the simulator does not do
# says "the simulator did not ...", and an app that crashed says so instead of either. All fail the run.
set -uo pipefail
if [ "${GITHUB_ACTIONS:-}" != true ] || [ "${RUNNER_ENVIRONMENT:-}" != github-hosted ]; then
  echo "ci-midnight.sh sets the computer's clock: it runs only on GitHub's own runners" >&2
  exit 2
fi
key=$1
out=$2
device=$3
here=$(cd "$(dirname "$0")/.." && pwd)
clock=$here/../web/e2e/real-clock.sh
mkdir -p "$out"
OLD="29 Azar 1405"
NEW="30 Azar 1405"
midnight=$(date -u -d 2026-12-21T00:00:00Z +%s)
sim=
failed=0
stop_sim() {
  pkill -f "monkeydo|shell --transport" 2>/dev/null
  [ -n "$sim" ] && { kill "$sim" 2>/dev/null; wait "$sim" 2>/dev/null; }
  sim=
}
trap 'stop_sim; rm -f "$here/midnight-app.jungle" "$here/midnight-glance.jungle" "$here/tools/complication-face/manifest.xml"; "$clock" restore' EXIT

say() { echo "$1" | tee -a "$out/midnight.txt"; }
bad() { say "FAILED: $1"; echo "::error title=NEW DAY on Garmin::$1"; failed=1; }
# The first line of a crash in $log after its first $from lines; `who` is the program that wrote it.
crash() { tail -n "+$((from + 1))" "$log" 2>/dev/null | grep -m 1 -iE 'app crash|watchdog|^([A-Z][a-z]+: )?Error: '; }
# fault NAME WHAT: what went wrong, unless the program crashed: then that is the reason.
fault() {
  local line
  if line=$(crash); then bad "$1: $who crashed: ${line%$'\r'} (see $(basename "$log"))"; else bad "$1: $2"; fi
}
# Seconds since midnight, negative before it.
since() { echo $(($(date +%s) - midnight)); }
# wait_for SECONDS COMMAND...: until the command succeeds, at the latest SECONDS after midnight.
wait_for() {
  local end=$1
  shift
  until "$@"; do
    [ "$(since)" -lt "$end" ] || return 1
    sleep 1
  done
}
win() { xdotool search --onlyvisible --name "CIQ Simulator" 2>/dev/null | head -n 1; }
shot() { import -window root "$out/$1.png"; }

# The app's own screen needs a build without the glance; see ci-shots.sh. These have the real day, and a trace.
printf 'project.manifest = manifest.xml\nbase.sourcePath = source\nbase.excludeAnnotations = withGlance;defaultFa;noTrace;pictureDay\n' > "$here/midnight-app.jungle"
printf 'project.manifest = manifest.xml\nbase.sourcePath = source\nbase.excludeAnnotations = defaultFa;noTrace;pictureDay\n' > "$here/midnight-glance.jungle"
face=$here/tools/complication-face
products=$(mktemp)
grep '<iq:product ' "$here/manifest.xml" > "$products"
sed -e "/<!-- PRODUCTS -->/r $products" -e '/<!-- PRODUCTS -->/d' "$face/manifest.in.xml" > "$face/manifest.xml"
prg=$(mktemp -d)
for b in "$here/midnight-app.jungle app" "$here/midnight-glance.jungle glance" "$face/monkey.jungle face"; do
  monkeyc -f "${b% *}" -d "$device" -y "$key" -w -o "$prg/${b##* }.prg" || { bad "the build ${b##* } did not compile"; exit 1; }
done

start() {
  # start PRG LOG UNTIL: runs a program; the simulator may not take one in its first seconds.
  # monkeydo keeps running with the app, so it goes to the background.
  while :; do
    pkill -f "monkeydo|shell --transport" 2>/dev/null
    stdbuf -oL monkeydo "$prg/$1.prg" "$device" > "$2" 2>&1 &
    sleep 6
    grep -q "Unable to connect" "$2" || return 0
    [ "$(since)" -lt "$3" ] || return 1
  done
}

# The app's lines; the simulator writes "Background: " before those of a wake-up. "29 Azar 1405 23:58:31"
# is the last day that VIEW drew and when; after_turn is the log from where the app's timer saw the new day.
lines() { sed -E 's/\r$//; s/^[A-Z][a-z]+: //' "$log" 2>/dev/null; }
last() { lines | sed -nE "s/^shown=$1 (.*[0-9]{4})( next=[0-9]+)? at=([0-9:]+)$/\1 \3/p" | tail -n 1; }
shows() { [[ "$(last "$1")" == "$2 "* ]]; }
after_turn() { lines | sed -n "/^turned=$NEW /,\$p"; }
turned() { [ -n "$(after_turn)" ]; }
drew_new() { after_turn | grep -c "^shown=$1 $NEW " > /dev/null; }

night() {
  # night NAME PROGRAM VIEW: from 23:58:30 over midnight. The log is $log; fails when there is no new day.
  local name=$1 view=$3 x y at h m s key
  log=$out/$device-$name.log from=0 who="the app"
  echo "== $name"
  stop_sim
  "$clock" set 2026-12-20T23:58:15Z Etc/UTC > /dev/null || { bad "the computer's clock could not be set"; return 1; }
  # Every night starts from a fresh install.
  find /tmp -path "*com.garmin.connectiq*" \( -ipath "*APPS/DATA*" -o -ipath "*APPS/SETTINGS*" \) -type f -delete 2>/dev/null
  simulator > "$out/$device-$name-simulator.log" 2>&1 &
  sim=$!
  sleep 8
  start "$2" "$log" -25 || { fault "$name" "the simulator did not take the app before midnight"; return 1; }
  if [ "$view" = convert ]; then
    # Start opens the converter from Today.
    wait_for -25 shows today "$OLD" || { fault "$name" "the simulator did not show Today on $OLD before midnight (last: $(last today))"; return 1; }
    sleep 8 # as ci-shots.sh before its first press: a click too early is lost
    read -r key x y _ < <(python3 "$here/tools/sim-button.py" "$device" enter)
    xdotool mousemove --window "$(win)" "$x" "$y" click 1
  fi
  wait_for -10 shows "$view" "$OLD" || { fault "$name" "the simulator did not show $OLD before midnight (last: $(last "$view"), this computer: $(date +%T))"; shot "$device-$name-before"; return 1; }
  at=$(last "$view")
  case $at in
    *" 23:58:"* | *" 23:59:"*) ;;
    *) bad "$name: the simulator did not take this computer's clock: $at at $(date +%T)"; return 1 ;;
  esac
  shot "$device-$name-before"
  say "$name: before midnight $at"
  # The app looks every 30 seconds.
  if ! wait_for 60 drew_new "$view"; then
    shot "$device-$name-after"
    if [ "$(since)" -gt 300 ] || [ "$(since)" -lt 0 ]; then bad "$name: this computer's clock was changed during the test: $(date)"
    elif turned; then fault "$name" "the new day was seen but not drawn (by the app or the simulator)"
    else fault "$name" "the date is stale: $(last "$view") is still shown at $(date +%T)"; fi
    return 1
  fi
  sleep 2
  shot "$device-$name-after"
  at=$(after_turn | sed -nE "s/^shown=$view $NEW.* at=([0-9:]+).*/\1/p" | head -n 1)
  IFS=: read -r h m s <<< "$at"
  say "$name: after midnight $NEW, $((10#$h * 3600 + 10#$m * 60 + 10#$s)) seconds late"
  if [ "$view" = today ]; then
    # The occasion under the date: Yalda, one day off and then today.
    { lines | grep -c "^shown=today $OLD next=1 " && after_turn | grep -c "^shown=today $NEW next=0 "; } > /dev/null \
      || { bad "today: the days left to the next occasion did not go from 1 to 0"; return 1; }
  fi
  # The lines above are printed before the drawing is done.
  if crash > /dev/null; then fault "$name" ""; return 1; fi
}

published() { lines | sed -n 's/^published=//p'; }
woke() { lines | grep -cx 'midnight=woke' > /dev/null; }
asked_for() { lines | grep -cx "wake=$1" > /dev/null; }
face_says() { sed -nE 's/^face=(.*[^\r])\r?$/\1/p' "$out/$device-face.log" 2>/dev/null | tail -n 1; }
face_drew() { [ -n "$(face_says)" ]; }
fire() {
  # Simulation > Background Events, a temporal event, OK. Where they are is known from ci-shots.sh
  # (midnight); whether the clicks did anything shows in the app's log.
  local w d dlg="" X=0 Y=0 WIDTH=0 HEIGHT=0
  w=$(win)
  xdotool mousemove --window "$w" 150 12 click 1
  sleep 1
  xdotool mousemove --window "$w" 170 157 click 1
  sleep 2
  for d in $(xdotool search --onlyvisible --name . 2>/dev/null); do
    case $(xdotool getwindowname "$d" 2>/dev/null) in *"CIQ Simulator"* | simulator) ;; *) dlg=$d; break ;; esac
  done
  shot "$device-wake-window"
  [ -n "$dlg" ] || return 1
  eval "$(xdotool getwindowgeometry --shell "$dlg" | grep -E '^(X|Y|WIDTH|HEIGHT)=[0-9]+$')"
  xdotool mousemove "$((X + WIDTH - 70))" "$((Y + HEIGHT - 35))" click 1
}
faces() {
  # The date for other watch faces, after the night with the app open. Only the wake-up publishes it then.
  local how="by itself at its time" first
  from=$(grep -c "" "$log") # a crash before this was the night's
  first=$(published | head -n 1)
  [ "$first" = "$OLD" ] || { bad "faces: $OLD was not published before midnight, but: ${first:-nothing}"; return; }
  asked_for "2026-12-21 00:01" || { bad "faces: the app did not ask for a wake-up at 00:01"; return; }
  say "faces: before midnight $first, wake-up asked for at 00:01"
  if ! wait_for 90 woke; then
    how="from the simulator's menu, as it did not come by itself by 00:01:30"
    fire || { bad "faces: the simulator did not open its window for background events (see $device-wake-window.png)"; return; }
    wait_for 120 woke || { fault faces "the simulator did not wake the app, by itself or from its menu (see $device-wake-window.png)"; return; }
  fi
  sleep 2
  [ "$(published | tail -n 1)" = "$NEW" ] || { bad "faces: the date is stale: the wake-up published $(published | tail -n 1)"; return; }
  asked_for "2026-12-22 00:01" || { bad "faces: the wake-up did not ask for the next one, at 00:01 the day after"; return; }
  say "faces: $NEW published by the wake-up, which came $how"
  # What a watch face gets, which the app's own log does not show.
  if crash > /dev/null; then fault faces ""; return; fi
  log=$out/$device-face.log from=0 who="the test's watch face"
  start face "$out/$device-face.log" 170 || { fault faces "the simulator did not take the watch face"; return; }
  wait_for 200 face_drew || { fault faces "the simulator did not draw the watch face"; return; }
  sleep 2
  shot "$device-face-after"
  case $(face_says) in
    "$NEW") say "faces: the watch face shows $NEW" ;;
    "$OLD") bad "faces: the date is stale: the watch face shows $OLD" ;;
    *) bad "faces: the simulator did not give the watch face a date: $(face_says)" ;;
  esac
}

: > "$out/midnight.txt"
say "$device, the night to 21 December 2026"
night today app today
# Its log is there also when Today was stale: the wake-up is another thing.
if [ -n "$(last today)" ] && [ "$(since)" -ge 0 ]; then faces; else bad "faces: not looked at, as the app was not open over midnight"; fi
night converter app convert
night glance glance glance
if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then sed 's/^/- /' "$out/midnight.txt" >> "$GITHUB_STEP_SUMMARY"; fi
exit "$failed"
