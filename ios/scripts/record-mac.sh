#!/bin/bash
# Screen recording of the Mac's main display while UI tests drive the app, for the visual review.
#   record-mac.sh start <file.mp4>   starts recording in the background (ffmpeg, AVFoundation)
#   record-mac.sh stop                finishes the file
# The time recording started goes to <file.mp4>.start, for the captions (mac-captions.py).
# Recording needs the Screen Recording permission; when the runner does not give it, this warns
# and the tests run on without a video.
set -uo pipefail
pidfile="${RUNNER_TEMP:-/tmp}/gahshomar-record-mac.pid"
case "$1" in
  start)
    mkdir -p "$(dirname "$2")"
    # The first screen device ("Capture screen 0"), 10 frames a second, no audio.
    screen=$(ffmpeg -f avfoundation -list_devices true -i "" 2>&1 | sed -n 's/.*\[\([0-9]*\)\] Capture screen 0.*/\1/p' | head -1)
    if [ -z "$screen" ]; then echo "::warning::no screen to record"; exit 0; fi
    prog="${RUNNER_TEMP:-/tmp}/record-mac.progress"; rm -f "$prog"
    ffmpeg -hide_banner -loglevel error -progress "$prog" -f avfoundation -capture_cursor 1 -framerate 10 -i "$screen:none" \
      -vf "scale=trunc(iw/2)*2:trunc(ih/2)*2" -c:v libx264 -preset veryfast -tune zerolatency -pix_fmt yuv420p -crf 23 -y "$2" \
      < /dev/null > "${RUNNER_TEMP:-/tmp}/record-mac.log" 2>&1 &
    echo $! > "$pidfile"
    # When the video's first frame was on screen, for the captions (mac-captions.py): ffmpeg's
    # progress reports how much video it has; the start is now minus that. (Without zerolatency
    # the encoder holds back a few seconds of video, and the captions come that much too early.)
    python3 - "$prog" > "$2.start" <<'PY'
import re, sys, time
for _ in range(100):
    try:
        us = [int(x) for x in re.findall(r'out_time_us=(\d+)', open(sys.argv[1]).read())]
    except OSError:
        us = []
    if us and us[-1] > 0:
        print(time.time() - us[-1] / 1e6)
        break
    time.sleep(0.1)
else:
    print(time.time())
PY
    sleep 3
    if ! kill -0 "$(cat "$pidfile")" 2> /dev/null; then
      echo "::warning::screen recording did not start: $(cat "${RUNNER_TEMP:-/tmp}/record-mac.log")"
      rm -f "$pidfile"
    fi
    ;;
  stop)
    [ -f "$pidfile" ] || exit 0
    pid=$(cat "$pidfile"); rm -f "$pidfile"
    kill -INT "$pid" 2> /dev/null || exit 0
    for _ in $(seq 1 30); do kill -0 "$pid" 2> /dev/null || exit 0; sleep 1; done
    ;;
esac
exit 0
