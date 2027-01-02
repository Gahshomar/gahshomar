#!/bin/bash
# Screen recording of a simulator while UI tests drive it, for the visual review.
#   record.sh start <simulator id> <file.mp4>   starts recording in the background
#   record.sh stop                               finishes the file (recordVideo needs SIGINT), waits for it,
#                                                and warns when it is not a whole film
# Next to the video it writes <file>.start (when simctl says "Recording started", i.e. the video's
# first frame), <file>.stop and <file>.log (seconds since 1970). ios/scripts/caption_recordings.py
# places the tests' steps (<file>.steps.jsonl) in the video by the start time.
set -euo pipefail
pidfile="${RUNNER_TEMP:-/tmp}/gahshomar-record.pid"
now() { python3 -c 'import time; print(time.time())'; }

# A film is whole when it has its index (the box `moov`), which is written last. That simctl ends and says
# "Wrote video to" does not prove it: in ios.yml run 53288002769 the file had stopped growing 11 minutes
# before the SIGINT, and simctl said so all the same. Then this warns, and shows what the Mac logged when the
# file was last written, to find out why.
whole() {
  local said from to pid n
  said=$(python3 - "$1" "${1%.mp4}.stop" <<'PY'
import os, struct, sys, time
film, stop = sys.argv[1:]
try:
    size, at = os.path.getsize(film), 0
    with open(film, 'rb') as f:
        while at + 8 <= size:
            f.seek(at)
            head = f.read(16)
            length, kind = struct.unpack('>I4s', head[:8])
            if length == 1 and len(head) == 16:
                length = struct.unpack('>Q', head[8:])[0]
            if kind == b'moov' and length >= 8 and at + length <= size:
                sys.exit()
            if length < 8:  # 0: to the end of the file, as the recorder leaves it until it finishes
                break
            at += length
    last = os.path.getmtime(film)
except OSError:
    print('0 0 There is no file.')
    sys.exit()
day = lambda t: time.strftime('%Y-%m-%d_%H:%M:%S', time.localtime(t))
print(day(last - 60), day(last + 30), f'It has {size} bytes and no index, and was last written '
      f'{max(0, float(open(stop).read()) - last):.0f} seconds before the recording was ended.')
PY
  ) || said="0 0 It could not be checked."
  if [ -z "$said" ]; then echo "$1 is a whole film"; return 0; fi
  read -r from to said <<< "$said"
  echo "::warning title=Recording not whole::$1 cannot be played. $said$2 In ios.yml the job that captions it will fail."
  cat "${1%.mp4}.log" || true
  if [ "$from" = 0 ] || ! command -v log > /dev/null; then return 0; fi
  echo "What the Mac logged about the recorder and its memory from ${from/_/ } to ${to/_/ }:"
  log show --start "${from/_/ }" --end "${to/_/ }" --style compact --predicate 'process == "simctl" OR process BEGINSWITH "VTEncoder" OR process CONTAINS "SimRender" OR (process == "kernel" AND eventMessage CONTAINS[c] "memorystatus")' > "${1%.mp4}.mac.log" 2>&1 &
  pid=$!
  for ((n = 0; n < 90; n++)); do kill -0 "$pid" 2> /dev/null || break; sleep 1; done
  kill "$pid" 2> /dev/null || true
  tail -n 200 "${1%.mp4}.mac.log"
}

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
    # Nothing may shut the simulator down or move the Mac's clock before the recorder has ended: whole
    # films took up to 4 seconds. It never fails: the tests' result is not the film's (caption_recordings.py
    # fails for a film that cannot be read).
    why=""
    if kill -INT "$pid" 2> /dev/null; then
      for ((n = 0; n < ${RECORD_WAIT:-120}; n++)); do kill -0 "$pid" 2> /dev/null || break; sleep 1; done
      if kill -0 "$pid" 2> /dev/null; then
        why=" The recorder had not ended ${RECORD_WAIT:-120} seconds after SIGINT and was killed."
        kill -KILL "$pid" 2> /dev/null || true
      fi
    else
      why=" The recorder was no longer running when the tests ended."
    fi
    whole "$file" "$why" || true
    exit 0
    ;;
esac
