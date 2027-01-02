#!/usr/bin/env bash
# Lets the iPhone simulator live through a midnight, with the app closed, and looks whether the Control
# Center control, the Home Screen widget and the line on the Lock Screen turn to the new day
# (testMidnight, qa/decisions.yml control-turns-after-midnight), and whether the control did so before
# anybody opened Control Center; it fails when one of them does not. For a Mac of GitHub's only: it sets the
# Mac's clock back to 23:40 of the day before, and right again at the end.
# It needs the control and the Lock Screen's line in place: testControlCenter and testLockScreen put them
# there, on the same simulator.
# With the word "watch" it is the Apple Watch app instead (testMidnight in ios/GahshomarWatchUITests,
# qa/decisions.yml apple-watch-turns-at-midnight). It erases the simulators first, or the app would show what
# the iPhone sent in watch-sync-test.sh: watchOS hands that over again at each launch. That test lives through
# two midnights, so the clock starts at 23:50 of two days before, and it asks for the second one and for
# another time zone (`serve_watch`).
# With the word "mac" it is the Mac app, on the Mac itself (testMidnight in ios/GahshomarMacUITests, qa/decisions.yml
# mac-turns-at-midnight). No simulator is used. The clock starts at 23:00 of two days before, and the test asks for
# 23:58 twice, when it is ready, and for another time zone (`serve_mac`). macos.yml has changed the clock before:
# the real time is taken from the file that it wrote then (REAL).
# Usage: midnight-test.sh <simulator.sh's word, "iPhone" for none> <folder for pictures> <xcodebuild's arguments: what was built>
#        midnight-test.sh watch <folder for pictures> <xcodebuild's arguments: what was built>
#        midnight-test.sh mac <folder for pictures> <xcodebuild's arguments: what was built>
#        midnight-test.sh restore
# The last is for a step of its own that always runs: GitHub kills a step that is over its time or
# cancelled, and then the end of this script may not run. It ends what is left of the first and sets the
# clock right, and does nothing when that is done already.
set -euo pipefail
if [ "${GITHUB_ACTIONS:-}" != true ]; then
  echo "midnight-test.sh sets the computer's clock: it runs only on GitHub's Macs" >&2
  exit 2
fi
# What the clock is set right from, and what runs: there from before the clock is changed until it is right.
STATE=${RUNNER_TEMP:-${TMPDIR:-/tmp}}/gahshomar-midnight-clock
# The Mac's own time zone, there only while another one is set (a link: what /etc/localtime leads to).
ZONE=$STATE-zone
# The real time and the steady clock from before macos.yml set the Mac's clock to the tests' day.
REAL=${RUNNER_TEMP:-${TMPDIR:-/tmp}}/gahshomar-real-time
# Where the app is watched: `close` is testMidnight's wish to have it closed, `app` what the Mac sees of it.
APP=$STATE-app
# The app's own process, not its widgets' (GahshomarWidgets, in Gahshomar.app/PlugIns).
APP_PROCESS='/Gahshomar\.app/Gahshomar( |$)'
# Seconds for the simulator's start and the test. Below the step's limit in ios.yml (45 minutes), so
# that this script ends by itself. The two need about 36 minutes at most:
# 20 until midnight, 12 after it, and the last look.
LIMIT=${MIDNIGHT_LIMIT:-2280}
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

note() { echo "$real $steady $$ $group $logger $KIND" > "$STATE.new" && mv "$STATE.new" "$STATE"; }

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

# Says every second in $APP/app, with the time, whether the Mac has a process of the app: running, gone,
# never-seen, and once testMidnight wants it closed: closed, or for good `again` when it ran after that.
# `closed` needs the app to have been seen first, or a wrong APP_PROCESS would look like a closed app.
# XCTest is not always able to close it (iOS 27, ios.yml run 53218519912). So an app that still runs is ended
# from here, from the mildest way to the surest. None of them waits for the one before: each may hang.
watch_app() {
  set +e
  local seen='' asked='' closed='' again='' told='' n=0 word pids found
  while sleep 1; do
    if [ -e "$APP/close" ]; then asked=1; fi # before the look, so that the look is later than the wish
    pids=$(pgrep -f "$APP_PROCESS")
    found=$?
    case $found in
      0) seen=1 word=running
         if [ -n "$closed" ] && [ -z "$again" ]; then again=1; echo "$(date +%T) it runs again: $pids"; fi ;;
      1) word=never-seen
         if [ -n "$seen" ]; then word=gone; fi
         if [ -n "$asked" ] && [ -n "$seen" ]; then
           if [ -z "$closed" ]; then closed=1; echo "$(date +%T) it is closed"; fi
           word=closed
         fi
         if [ "$asked$word" = 1never-seen ] && [ -z "$told" ]; then
           told=1
           echo "$(date +%T) it was never seen running. What there is:"
           ps -axo pid,args | grep -i 'gahshomar\.app' | cut -c1-300
         fi ;;
      *) continue ;; # not known: what `app` says grows old, and the test takes that for nothing
    esac
    if [ -n "$again" ]; then word=again; fi
    echo "$word $(date +%s)" > "$APP/app.new" && mv "$APP/app.new" "$APP/app"
    if [ -n "$asked" ] && [ "$word" = running ]; then
      n=$((n + 1))
      case $n in
        10) echo "$(date +%T) it still runs: simctl terminate"; xcrun simctl terminate "$SIM" org.gahshomar.Gahshomar & ;;
        30) echo "$(date +%T) it still runs: kill $pids"; kill -TERM $pids ;;
        40) echo "$(date +%T) it still runs: kill -KILL $pids"; kill -KILL $pids ;;
      esac
    fi
  done
}

# Two minutes before the next midnight. Never in the future: the clock started two days back.
set_2358() { sudo date "$(date +%m%d2358%Y.00)" && echo "The Mac's clock for the next midnight: $(date)"; }

set_honolulu() {
  [ -s "$ZONE" ] || readlink /etc/localtime > "$ZONE"
  [ -s "$ZONE" ] && sudo systemsetup -settimezone Pacific/Honolulu
  echo "The Mac's time zone: $(date)"
}

# What the Mac's testMidnight asks for, each once. Its runner is in a sandbox and can write no file here, so it
# says it in xcodebuild's output; it sees for itself when it is done.
serve_mac() {
  set +e
  local asked
  while sleep 1; do
    for asked in clock-1 clock-2 zone; do
      if [ -e "$APP/$asked.done" ] || ! grep -q "MIDNIGHT asks for $asked" "$work/test.log"; then continue; fi
      touch "$APP/$asked.done"
      if [ "$asked" = zone ]; then set_honolulu; else set_2358; fi
    done
  done
}

# What the watch's testMidnight asks for with a file in $APP: `clock`, two minutes before the next midnight, and
# `zone`, another time zone. `<name>.done` says that it is so. And `away`, the watch's Settings in front, when Home
# did not put the app away: started only, as it may hang, and the test looks at its app's state itself.
serve_watch() {
  set +e
  while sleep 1; do
    if [ -e "$APP/clock" ] && [ ! -e "$APP/clock.done" ]; then
      # Forward by a day at most, and still not in the future: the clock started two days back.
      set_2358 && touch "$APP/clock.done"
    fi
    if [ -e "$APP/away" ] && [ ! -e "$APP/away.done" ]; then
      xcrun simctl launch "$SIM" com.apple.NanoSettings &
      touch "$APP/away.done"
    fi
    if [ -e "$APP/zone" ] && [ ! -e "$APP/zone.done" ]; then
      set_honolulu
      if [ "$(date +%z)" = -1000 ]; then touch "$APP/zone.done"; fi
    fi
  done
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
  if [ -s "$ZONE" ]; then
    if sudo ln -sfn "$(cat "$ZONE")" /etc/localtime; then rm -f "$ZONE"; else
      right=0
      echo "::warning title=MIDNIGHT: the Mac's time zone is not right::It could not be set back"
    fi
  fi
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
  if [ "$KIND" != mac ]; then limited 60 xcrun simctl shutdown all || echo "::warning title=MIDNIGHT: simulator::It could not be shut down"; fi
  # Kept after a failure: the step that always runs then tries again.
  if [ "$right" = 1 ]; then rm -f "$STATE"; fi
}

if [ "${1:-}" = restore ]; then
  if [ ! -f "$STATE" ]; then echo "Nothing to do: the Mac's clock was not changed, or is right again: $(date)"; exit 0; fi
  read -r real steady script group logger KIND < "$STATE"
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
    read -r real steady script group logger KIND < "$STATE"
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
# LATEST: no second start at or after this time ("Once more" below).
# iPhone: a slow Mac needs about 11 minutes from here until the four places are read, and that must be by 23:58:30.
BACK=1 START=2340 LATEST=2347 PLATFORM=iOS SYSTEM=iOS TEST=GahshomarUITests/GahshomarUITests/testMidnight
if [ "$KIND" = watch ]; then
  # Leaves the test 3 minutes to have the app open before its last touch at 23:59:15. In three runs it began within one.
  BACK=2 START=2350 LATEST=2356 PLATFORM=watchOS TEST=GahshomarWatchUITests/WatchUITests/testMidnight
  # 10 minutes until midnight and about 6 after it.
  LIMIT=${MIDNIGHT_LIMIT:-1260}
elif [ "$KIND" = mac ]; then
  # Midnight comes when the test asks for it. This leaves it 8 of LIMIT's 13 minutes.
  BACK=2 START=2300 LATEST=2305 SYSTEM=macOS TEST=GahshomarMacUITests/MacUITests/testMidnight
  # Twice 2 minutes until midnight, and about 4 for the rest; on a slow Mac more.
  LIMIT=${MIDNIGHT_LIMIT:-780}
fi
work=$(mktemp -d)
here=$(cd "$(dirname "$0")" && pwd)
if [ "$KIND" != mac ]; then limited 60 xcrun simctl shutdown all || true; fi
if [ "$KIND" = watch ] && ! limited 180 xcrun simctl erase all; then
  echo "::error title=MIDNIGHT: simulators not erased::The app could show events from the iPhone instead of the test's"
  exit 1
fi

if [ "$KIND" != mac ]; then
  read -r real steady < <(python3 -c 'import time; print(time.time(), time.clock_gettime(time.CLOCK_MONOTONIC_RAW))')
elif ! read -r real steady 2> /dev/null < "$REAL" || [ -z "$steady" ]; then
  echo "::error title=MIDNIGHT: the real time is not known::$REAL is missing, and the clock could not be set right afterwards"
  exit 1
fi
note
trap restore EXIT
trap 'exit 1' INT TERM
echo "The Mac's clock: $(date)"
sudo systemsetup -setusingnetworktime off > /dev/null || echo "::warning title=MIDNIGHT: network time::It could not be switched off and may correct the clock during the test"
# Back and not forward: a time in the future could end the Mac's sign-in at GitHub.
sudo date "$(date -v-${BACK}d +%m%d$START%Y.00)"
echo "The Mac's clock for this test: $(date)"

# Started only now, so that iOS plans its updates with this clock.
used=0
if [ "$KIND" = mac ]; then
  DESTINATION=platform=macOS
  spawn=()
else
  if ! limited "$LIMIT" "$here/simulator.sh" "$KIND" > "$work/sim"; then
    echo "::error title=MIDNIGHT: no simulator::It did not start, or not within $LIMIT seconds"
    exit 1
  fi
  SIM=$(cat "$work/sim")
  DESTINATION="platform=$PLATFORM Simulator,id=$SIM"
  spawn=(xcrun simctl spawn "$SIM")
  xcrun simctl status_bar "$SIM" clear || true # the pictures show the real time
fi
# The widgets' and controls' own lines (category midnight), and what iOS says of them. In the same process
# group, so that they end together: the look at the app's process, or what the watch's and the Mac's test ask for.
rm -rf "$APP"
mkdir "$APP"
touch "$work/test.log"
set -m
{
  set +m
  case $KIND in watch) serve_watch ;; mac) serve_mac ;; *) watch_app ;; esac > "$work/app.log" 2>&1 &
  exec ${spawn[@]+"${spawn[@]}"} log stream --style compact --predicate \
    '(subsystem == "org.gahshomar.Gahshomar" AND category == "midnight") OR (process == "chronod" AND eventMessage CONTAINS[c] "gahshomar")' \
    > "$work/ios.log" 2>&1
} &
logger=$!
set +m
note

over_midnight() {
  TEST_RUNNER_MIDNIGHT=1 TEST_RUNNER_MIDNIGHT_APP=$APP TEST_RUNNER_SCREENSHOT_DIR=$PICTURES xcodebuild test-without-building "$@" \
    -destination "$DESTINATION" \
    "-only-testing:$TEST" 2>&1 | tee "$work/test.log"
}
begun() { grep -q "^Test Case .* started" "$work/test.log"; }
status=0 again=''
limited $((LIMIT - used)) over_midnight "$@" || status=$?
# Once more, only when no test began (ios.yml run 53271518401: XCTest's runner crashed before it). A test that
# began is never run again. The clock is not set back for it: the simulator has planned its updates with this one.
# So the midnight, and the end, stay where they were. Nothing was asked of the helpers yet; they and the log run on.
if ! begun && [ "$status" != 124 ]; then
  at=$(date +%H%M)
  if [ "$at" -ge "$START" ] && [ "$at" -lt "$LATEST" ]; then # START: after midnight it is 0000
    again=$(date +%T)
    echo "No test began: trying once more, at $again"
    # xcodebuild refuses a result bundle that is there already.
    before=''
    for word in "$@"; do
      if [ "$before" = -resultBundlePath ]; then rm -rf "$word"; fi
      before=$word
    done
    status=0
    limited $((LIMIT - used)) over_midnight "$@" || status=$?
  fi
fi
if [ "$status" = 124 ]; then echo "::error title=MIDNIGHT: stopped::The test was not done within $LIMIT seconds"; fi
sleep 2
stop "$logger"
logger=0
note

echo "== The widgets' and controls' own lines"
grep "org.gahshomar.Gahshomar:midnight" "$work/ios.log" | tail -n 200 || echo "none"
echo "== What $SYSTEM said of them around and after midnight"
grep "chronod" "$work/ios.log" | grep -E "^[0-9-]+ (23:59|00:)" | tail -n 200 || echo "none"
if [ "$KIND" = watch ] || [ "$KIND" = mac ]; then echo "== What the test asked for"; else echo "== The app's process, as the Mac saw it once the test wanted it closed"; fi
cat "$work/app.log" || true
echo "== Result"
# The Mac's test says its lines as steps ("    t =    12.34s MIDNIGHT: ..."): only those are known to come at once.
if [ "$KIND" = mac ]; then
  sed -nE 's/^ +t = +[0-9.]+s +((::warning title=)?MIDNIGHT: )/\1/p' "$work/test.log" > "$work/said"
else
  grep -E "^(::warning title=)?MIDNIGHT" "$work/test.log" > "$work/said" || true
fi
if [ -s "$work/said" ]; then cat "$work/said"; else echo "MIDNIGHT: the test said nothing"; fi
if [ -n "$again" ]; then echo "MIDNIGHT: no test began at the first start, so xcodebuild was started once more, at $again"; fi
if ! begun; then
  if [ -n "$again" ]; then why="No test began, at neither of two starts"
  elif [ "$status" = 124 ]; then why="No test began until xcodebuild was stopped"
  else why="No test began, and at $at it was too late for a second start"; fi
  echo "::error title=MIDNIGHT: nothing was tested::$why"
  if [ "$status" = 0 ]; then status=1; fi
fi
needed=()
if [ "$KIND" = watch ]; then
  echo "MIDNIGHT: not covered: the complications on a watch face, the wrist down (Always On), sleep, a real watch"
  needed=("MIDNIGHT: open and untouched: the new day was seen"
          "MIDNIGHT: (shown again after midnight: the new day was seen|the background is not checked)")
elif [ "$KIND" = mac ]; then
  echo "MIDNIGHT: not covered: the desktop widgets themselves, sleep, the app after Quit"
  needed=("MIDNIGHT: window open: the window is on" "MIDNIGHT: window open: the menu bar is on" "MIDNIGHT: window closed: the menu bar is on"
          "MIDNIGHT: (window open: the Dock is on|the Dock is not checked)" "MIDNIGHT: (window closed: the Dock is on|the Dock is not checked)"
          "MIDNIGHT: (another time zone: the menu bar is on|the time zone is not checked)")
fi
if [ "${#needed[@]}" != 0 ]; then
  # A test that was skipped or not found passes for xcodebuild.
  for said in "${needed[@]}"; do
    if [ "$status" = 0 ] && ! grep -qE "^(::warning title=)?$said" "$work/said"; then
      echo "::error title=MIDNIGHT: nothing was tested::The test passed without the line \"$said\""
      status=1
    fi
  done
  exit "$status"
fi
# Fails (1) when the control was not given the new day before Control Center was opened. A log that has a gap
# there says nothing about the control: that is a warning and does not fail.
turned=0
python3 - "$work/ios.log" "$work/test.log" <<'PY' || turned=$?
import os, re, sys
log = open(sys.argv[1], encoding='utf-8', errors='replace').read()
ours = [m.groups() for m in re.finditer(r'^(\d{4}-\d\d-\d\d) (\d\d:\d\d:\d\d(?:\.\d+)?)\S* .*org\.gahshomar\.Gahshomar:midnight\] (timeline|control) (\S+)', log, re.M)]
every = re.findall(r'^(\d{4}-\d\d-\d\d) (\d\d:\d\d:\d\d(?:\.\d+)?)', log, re.M) # iOS's own lines too
failed = False
test = open(sys.argv[2], encoding='utf-8', errors='replace').read()
# The moment before the finger opens Control Center. The line "first look" is some seconds older: the test goes
# to the Home Screen in between, and the control can turn then. It counts only when the other is missing.
opening = re.search(r'MIDNIGHT: opening Control Center on (\S+) at (\S+)', test)
look = opening or re.search(r'MIDNIGHT: first look on (\S+) at (\S+)', test)
if look:
    day, at = look.groups()
    what = 'Control Center opened' if opening else 'first look (the test did not say when it opened Control Center)'
    def by_then(t): return t[:len(at)] <= at # as exact as `at` is: the first look has no parts of a second
    # The first line about the new day, of each kind: the control's value, and a widget's timeline.
    control, timeline = (next((t for d, t, kind, iso in ours if kind == k and iso == day and d == day), None) for k in ('control', 'timeline'))
    print(f'MIDNIGHT: a widget asked for its next timeline at {timeline or "no time"}; the control was given the new day at {control or "no time"}; {what} at {at}')
    # Whether the log reaches from before midnight to the opening. In run 53206837608 opening Control Center made
    # iOS write lines, so a log without any from then on is taken as one that had ended before.
    gap = ('it has no line from before midnight' if not any(d < day for d, t in every) else
           f'its last line is from before Control Center was opened ({at})' if not any(d == day and t[:len(at)] >= at for d, t in every) else
           'iOS left lines out of it ("Messages dropped")' if re.search('messages dropped', log, re.I) else None)
    if control and by_then(control):
        by = "a widget's timeline, which reloads the control" if timeline and timeline <= control else 'iOS, before any widget asked'
        print(f'MIDNIGHT: path: {by}, with the app closed and before Control Center was opened. This is at least one of the two controls: both write the same line')
    else:
        failed = not gap
        if gap:
            kind, title = 'warning', 'not known whether the control turned by itself'
            text = (f'NOT KNOWN: whether the control turns by itself after midnight. The simulator\'s log cannot say it: {gap}. '
                    'This says nothing about the control and does not fail the job (TESTING.md, "The iPhone over midnight").')
        else:
            kind, title = 'error', 'the control did NOT turn by itself'
            when = (f'only at {control}, after the test had begun to open Control Center ({at})' if control else
                    'at no time that it wrote down' if ours else 'at no time that it wrote down, and the widgets and controls wrote no line at all, while iOS did')
            text = (f'NOT SHOWN: that the control turns by itself after midnight. It was given the new day {when}. Opening Control Center may be all '
                    'that turned it, and then a person sees yesterday until they open it. On iOS 26 it has turned within a minute of midnight '
                    '(ios.yml run 53206837608; TESTING.md, "The iPhone over midnight").')
        print('MIDNIGHT: ' + '#' * 90 + f'\nMIDNIGHT: {text}\nMIDNIGHT: ' + '#' * 90)
        print(f'::{kind} title=MIDNIGHT: {title}::{text}')
        if os.environ.get('GITHUB_STEP_SUMMARY'): # the run's own page
            with open(os.environ['GITHUB_STEP_SUMMARY'], 'a', encoding='utf-8') as page:
                page.write(f'## Over midnight: {title}\n\n{text}\n')
print("MIDNIGHT: not covered: the background refresh (a simulator never runs it), a locked iPhone's delays, iOS's limits on reloads, an iPhone without a Gahshomar widget")
sys.exit(failed)
PY
# The test's own failure comes first.
if [ "$status" = 0 ]; then status=$turned; fi
exit "$status"
