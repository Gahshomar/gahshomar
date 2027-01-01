#!/usr/bin/env bash
# Lets the iPhone simulator live through a midnight, with the app closed, and looks whether the Control
# Center control, the Home Screen widget and the line on the Lock Screen turn to the new day
# (testMidnight, qa/decisions.yml control-turns-after-midnight). For a Mac of GitHub's only: it sets the
# Mac's clock back to 23:45 of the day before, and right again at the end.
# It needs the control and the Lock Screen's line in place: testControlCenter and testLockScreen put them
# there, on the same simulator.
# Usage: midnight-test.sh <simulator.sh's word, "iPhone" for none> <folder for pictures> <xcodebuild's arguments: what was built>
#        midnight-test.sh restore
# The second is for a step of its own that always runs: GitHub kills a step that is over its time or
# cancelled, and then the end of this script may not run. It ends what is left of the first and sets the
# clock right, and does nothing when that is done already.
set -euo pipefail
# What the clock is set right from, and what runs: there from before the clock is changed until it is right.
STATE=${RUNNER_TEMP:-${TMPDIR:-/tmp}}/gahshomar-midnight-clock
# Seconds for the simulator's start and the test. Well below the step's limit in ios.yml (45 minutes), so
# that this script ends by itself. The test needs about 30 minutes at most.
LIMIT=${MIDNIGHT_LIMIT:-2160}
used=0
group=0
logger=0

# Ends a process group: asks, and after ten seconds forces.
stop() {
  if [ "$1" = 0 ]; then return 0; fi
  kill -TERM -- "-$1" 2> /dev/null || return 0
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    kill -0 -- "-$1" 2> /dev/null || return 0
    sleep 1
  done
  kill -KILL -- "-$1" 2> /dev/null || true
}

note() { echo "$real $steady $$ $group $logger" > "$STATE.new" && mv "$STATE.new" "$STATE"; }

# limited <seconds> <command...>: its exit status, or 124 when it had to be ended. macOS has no `timeout`.
# It counts sleeps, because the clock jumps, and runs the command in the background, because bash runs a
# trap only between two commands.
limited() {
  local most=$1 n=0 pid status=0
  shift
  set -m # a process group of its own
  "$@" &
  pid=$!
  set +m
  group=$pid
  if [ -f "$STATE" ]; then note; fi
  while kill -0 "$pid" 2> /dev/null; do
    if [ "$n" -ge "$most" ]; then
      stop "$pid"
      status=124
      break
    fi
    sleep 1
    n=$((n + 1))
    used=$((used + 1))
  done
  if [ "$status" = 0 ]; then wait "$pid" || status=$?; fi
  group=0
  if [ -f "$STATE" ]; then note; fi
  return "$status"
}

# Each step for itself: one that fails must not keep the next from running.
# Time servers did not answer on these Macs after the clock had been set (ios-howto.yml run 52911801182), so
# the right time is worked out from the time at the start and a clock that setting the time does not move.
set_right() {
  local t right=1
  if ! t=$(python3 -c '
import datetime, sys, time
t = float(sys.argv[1]) + time.clock_gettime(time.CLOCK_MONOTONIC_RAW) - float(sys.argv[2])
print(datetime.datetime.fromtimestamp(t, datetime.timezone.utc).strftime("%m%d%H%M%Y.%S"))' "$real" "$steady") || ! sudo date -u "$t"; then
    right=0
    echo "::warning title=MIDNIGHT: the Mac's clock is not right::It could not be set back to the real time"
  fi
  sudo systemsetup -setusingnetworktime on > /dev/null || echo "::warning title=MIDNIGHT: network time is off::It could not be switched on again"
  echo "The Mac's clock again: $(date)"
  [ "$right" = 1 ]
}

# The clock before everything that can take long: GitHub gives a cancelled step about ten seconds.
restore() {
  set +e
  trap '' INT TERM
  local right=1 g=$group l=$logger
  for x in "$g" "$l"; do if [ "$x" != 0 ]; then kill -TERM -- "-$x" 2> /dev/null; fi; done
  set_right || right=0
  stop "$g"
  stop "$l"
  group=0 logger=0
  limited 60 xcrun simctl shutdown all || echo "::warning title=MIDNIGHT: simulator::It could not be shut down"
  # Kept after a failure: the step that always runs then tries again.
  if [ "$right" = 1 ]; then rm -f "$STATE"; fi
}

if [ "${1:-}" = restore ]; then
  if [ ! -f "$STATE" ]; then echo "Nothing to do: the Mac's clock was not changed, or is right again: $(date)"; exit 0; fi
  read -r real steady script group logger < "$STATE"
  # Still running: its own end sets the clock right.
  if ps -p "$script" -o command= | grep -q midnight-test; then
    echo "Ending the midnight test that is still running"
    kill -TERM "$script" 2> /dev/null || true
    for _ in {1..30}; do
      kill -0 "$script" 2> /dev/null || break
      sleep 1
    done
    kill -KILL "$script" 2> /dev/null || true
    if [ ! -f "$STATE" ]; then echo "It set the Mac's clock right: $(date)"; exit 0; fi
    read -r real steady script group logger < "$STATE"
  fi
  stop "$group"
  stop "$logger"
  group=0 logger=0
  restore
  exit 0
fi

KIND=$1
PICTURES=$2
shift 2
work=$(mktemp -d)
here=$(cd "$(dirname "$0")" && pwd)
limited 60 xcrun simctl shutdown all || true

read -r real steady < <(python3 -c 'import time; print(time.time(), time.clock_gettime(time.CLOCK_MONOTONIC_RAW))')
note
trap restore EXIT
trap 'exit 1' INT TERM
echo "The Mac's clock: $(date)"
sudo systemsetup -setusingnetworktime off > /dev/null || echo "::warning title=MIDNIGHT: network time::It could not be switched off and may correct the clock during the test"
# Back and not forward: a time in the future could end the Mac's sign-in at GitHub.
sudo date "$(date -v-1d +%m%d2345%Y.00)"
echo "The Mac's clock for this test: $(date)"

# Started only now, so that iOS plans its updates with this clock.
used=0
if ! limited "$LIMIT" "$here/simulator.sh" "$KIND" > "$work/sim"; then
  echo "::error title=MIDNIGHT: no simulator::It did not start, or not within $LIMIT seconds"
  exit 1
fi
SIM=$(cat "$work/sim")
xcrun simctl status_bar "$SIM" clear || true # the pictures show the real time
# The widgets' and controls' own lines (category midnight), and what iOS says of them.
set -m
xcrun simctl spawn "$SIM" log stream --style compact --predicate \
  '(subsystem == "org.gahshomar.Gahshomar" AND category == "midnight") OR (process == "chronod" AND eventMessage CONTAINS[c] "gahshomar")' \
  > "$work/ios.log" 2>&1 &
logger=$!
set +m
note

over_midnight() {
  TEST_RUNNER_MIDNIGHT=1 TEST_RUNNER_SCREENSHOT_DIR=$PICTURES xcodebuild test-without-building "$@" \
    -destination "platform=iOS Simulator,id=$SIM" \
    -only-testing:GahshomarUITests/GahshomarUITests/testMidnight 2>&1 | tee "$work/test.log"
}
status=0
touch "$work/test.log"
limited $((LIMIT - used)) over_midnight "$@" || status=$?
if [ "$status" = 124 ]; then echo "::error title=MIDNIGHT: stopped::The test was not done within $LIMIT seconds"; fi
sleep 2
stop "$logger"
logger=0
note

echo "== The widgets' and controls' own lines"
grep "org.gahshomar.Gahshomar:midnight" "$work/ios.log" | tail -n 200 || echo "none"
echo "== What iOS said of them around and after midnight"
grep "chronod" "$work/ios.log" | grep -E "^[0-9-]+ (23:59|00:)" | tail -n 200 || echo "none"
echo "== Result"
grep -E "^(::warning title=)?MIDNIGHT" "$work/test.log" || echo "MIDNIGHT: the test said nothing"
python3 - "$work/ios.log" "$work/test.log" <<'PY'
import os, re, sys
ours = [m.groups() for m in re.finditer(r'^(\d{4}-\d\d-\d\d) (\d\d:\d\d:\d\d)\S* .*org\.gahshomar\.Gahshomar:midnight\] (timeline|control) (\S+)',
                                        open(sys.argv[1], encoding='utf-8', errors='replace').read(), re.M)]
look = re.search(r'MIDNIGHT: first look on (\S+) at (\S+)', open(sys.argv[2], encoding='utf-8', errors='replace').read())
if look:
    day, at = look.groups()
    # The first line about the new day, of each kind: the control's value, and a widget's timeline.
    control, timeline = (next((t for d, t, kind, iso in ours if kind == k and iso == day and d == day), None) for k in ('control', 'timeline'))
    print(f'MIDNIGHT: a widget asked for its next timeline at {timeline or "no time"}; the control was given the new day at {control or "no time"}; first look at {at}')
    if control and control < at:
        by = "a widget's timeline, which reloads the control" if timeline and timeline <= control else 'iOS, before any widget asked'
        print(f'MIDNIGHT: path: {by}, with the app closed and before Control Center was opened')
    else:
        when = f'only at {control}, when the test had begun to open Control Center ({at})' if control else 'at no time that it wrote down'
        text = (f'NOT SHOWN: that the control turns by itself after midnight. It was given the new day {when}. Opening Control Center may be all '
                'that turned it, and then a person sees yesterday until they open it. This is a warning only until a run has shown that a reload '
                'at midnight reaches the control (TESTING.md, "The iPhone over midnight").')
        print('MIDNIGHT: ' + '#' * 90 + f'\nMIDNIGHT: {text}\nMIDNIGHT: ' + '#' * 90)
        print(f'::warning title=MIDNIGHT: the control was NOT seen to turn by itself::{text}')
        if os.environ.get('GITHUB_STEP_SUMMARY'): # the run's own page
            with open(os.environ['GITHUB_STEP_SUMMARY'], 'a', encoding='utf-8') as page:
                page.write(f'## Over midnight: the control was NOT seen to turn by itself\n\n{text}\n')
print("MIDNIGHT: not covered: the background refresh (a simulator never runs it), a locked iPhone's delays, iOS's limits on reloads, an iPhone without a Gahshomar widget")
PY
exit "$status"
