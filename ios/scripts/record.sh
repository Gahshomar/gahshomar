#!/bin/bash
# Screen recording of a simulator while UI tests drive it, for the visual review.
#   record.sh start <simulator id> <file.mp4>   starts recording in the background
#   record.sh stop                               finishes the file (recordVideo needs SIGINT)
# Next to the video it writes <file>.start and <file>.stop (seconds since 1970).
# ios/scripts/caption_recordings.py lines up the tests' steps (<file>.steps.jsonl) with the video
# by the stop time: recordVideo can start its first frame many seconds after it was launched,
# but the file always ends when it is stopped.
set -euo pipefail
pidfile="${RUNNER_TEMP:-/tmp}/gahshomar-record.pid"
now() { python3 -c 'import time; print(time.time())'; }
case "$1" in
  start)
    mkdir -p "$(dirname "$3")"
    log="${3%.mp4}.log"
    xcrun simctl io "$2" recordVideo --codec=h264 --force "$3" > "$log" 2>&1 &
    printf '%s\n%s\n' "$!" "$3" > "$pidfile"
    # Wait (at most 60 s) until the recorder says it is recording.
    for _ in $(seq 1 120); do grep -q "Recording started" "$log" 2> /dev/null && break; sleep 0.5; done
    now > "${3%.mp4}.start"
    ;;
  stop)
    [ -f "$pidfile" ] || exit 0
    pid=$(sed -n 1p "$pidfile"); file=$(sed -n 2p "$pidfile"); rm -f "$pidfile"
    now > "${file%.mp4}.stop"
    kill -INT "$pid" 2> /dev/null || exit 0
    for _ in $(seq 1 30); do kill -0 "$pid" 2> /dev/null || exit 0; sleep 1; done
    ;;
esac
