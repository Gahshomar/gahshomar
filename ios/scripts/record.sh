#!/bin/bash
# Screen recording of a simulator while UI tests drive it, for the visual review.
#   record.sh start <simulator id> <file.mp4>   starts recording in the background
#   record.sh stop                               finishes the file (recordVideo needs SIGINT)
set -euo pipefail
pidfile="${RUNNER_TEMP:-/tmp}/gahshomar-record.pid"
case "$1" in
  start)
    mkdir -p "$(dirname "$3")"
    xcrun simctl io "$2" recordVideo --codec=h264 --force "$3" > /dev/null 2>&1 &
    echo $! > "$pidfile"
    sleep 2
    ;;
  stop)
    [ -f "$pidfile" ] || exit 0
    pid=$(cat "$pidfile"); rm -f "$pidfile"
    kill -INT "$pid" 2> /dev/null || exit 0
    for _ in $(seq 1 30); do kill -0 "$pid" 2> /dev/null || exit 0; sleep 1; done
    ;;
esac
