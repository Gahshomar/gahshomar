#!/bin/bash
# Runs one test-driver script of the app (see app/qml/Driver.qml) inside scripts/ui-env.sh:
#   drive.sh <shots|sweep|flows|plasmoid|plasmoidflows> <out dir> [video.mp4]
# Starts the Gahshomar D-Bus service first (the applet reads it) when GAHSHOMAR_CLI points at
# the `gahshomar` binary. With a video file, the screen is filmed and every check the driver
# passes is burnt in as a caption. Exits with the driver's status.
set -euo pipefail
script=$1 out=$2 video=${3:-}
here=$(cd "$(dirname "$0")/.." && pwd)
app=${GAHSHOMAR_KDE:-$here/target/debug/gahshomar-kde}
mkdir -p "$out"
export PATH=$(dirname "$app"):$PATH
pids=()
if [ -n "${GAHSHOMAR_CLI:-}" ]; then "$GAHSHOMAR_CLI" service & pids+=($!); fi
if [ -n "$video" ]; then
    ffmpeg -loglevel error -y -f x11grab -draw_mouse 0 -framerate 25 -video_size "${VIDEO_SIZE:-1600x900}" -i "$DISPLAY+0,0" \
        -c:v libx264 -preset ultrafast -pix_fmt yuv420p "$out/raw.mp4" & rec=$!
    sleep 1
fi
start=$(date +%s.%N)
set +e
GAHSHOMAR_DRIVE="$script:$out:$here/plasmoid" QT_FORCE_STDERR_LOGGING=1 timeout "${DRIVE_TIMEOUT:-600}" "$app" 2> >(
    while IFS= read -r line; do printf '%s %s\n' "$(date +%s.%N)" "$line"; done > "$out/log.txt")
status=$?
set -e
sleep 1
for p in "${pids[@]}"; do kill "$p" 2>/dev/null || true; done
grep -o '\[drive\].*' "$out/log.txt" || true
if [ -n "$video" ]; then
    kill -INT "$rec"; wait "$rec" || true
    # Captions: each passed check for 2.5 s from the moment it passed.
    python3 - "$start" "$out/log.txt" "$out/captions.srt" <<'PY'
import sys
start, log, srt = float(sys.argv[1]), sys.argv[2], sys.argv[3]
def ts(t):
    t = max(t, 0); h, r = divmod(t, 3600); m, s = divmod(r, 60)
    return "%02d:%02d:%06.3f" % (h, m, s)
cues = []
for line in open(log, encoding="utf-8"):
    stamp, _, rest = line.partition(" ")
    if "[drive] ok " in rest:
        t = float(stamp) - start + 1.0
        cues.append((t, rest.split("[drive] ok ", 1)[1].strip()))
with open(srt, "w", encoding="utf-8") as f:
    for i, (t, text) in enumerate(cues):
        end = min(t + 2.5, cues[i + 1][0]) if i + 1 < len(cues) else t + 2.5
        f.write("%d\n%s --> %s\n✓ %s\n\n" % (i + 1, ts(t).replace(".", ","), ts(end).replace(".", ","), text))
PY
    ffmpeg -loglevel error -y -i "$out/raw.mp4" -vf "subtitles=$out/captions.srt:force_style='FontName=Noto Sans,FontSize=20,BorderStyle=3,Outline=1,Shadow=0,MarginV=24'" \
        -c:v libx264 -crf 28 -pix_fmt yuv420p "$video"
    rm -f "$out/raw.mp4"
fi
exit $status
