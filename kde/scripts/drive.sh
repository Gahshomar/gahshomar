#!/bin/bash
# Runs one test-driver script of the app (see app/qml/Driver.qml) inside scripts/ui-env.sh:
#   drive.sh <shots|sweep|flows-fa|flows-en|plasmoid|plasmoidflows> <out dir> [video.mp4]
# Starts the Gahshomar D-Bus service first (the applet reads it) when GAHSHOMAR_CLI points at
# the `gahshomar` binary. With a video file, the screen is filmed and every check the driver
# step the driver names is captioned. Exits with the driver's status.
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
        -copyts -c:v libx264 -preset ultrafast -pix_fmt yuv420p "$out/raw.mkv" & rec=$!
    sleep 1
fi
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
    # x11grab stamps frames with the wall clock and -copyts keeps it: the film's first frame
    # time lines it up with the timestamped log.
    recstart=$(ffprobe -v error -show_entries format=start_time -of csv=p=0 "$out/raw.mkv")
    # Cut the film to the driver's run (no blank start or end) and caption each step from the
    # moment it begins, with the project's caption band (qa/caption_video.py, rule
    # videos-captioned). A video named *-fa.mp4 gets Persian captions.
    python3 - "$recstart" "$out/log.txt" "$out/steps.json" "$out/cut.txt" <<'PY'
import json, sys
recstart, log, steps, cut = float(sys.argv[1]), sys.argv[2], sys.argv[3], sys.argv[4]
marks, done = [], None
for line in open(log, encoding="utf-8"):
    stamp, _, rest = line.partition(" ")
    if "[drive] step " in rest:
        marks.append((float(stamp) - recstart, rest.split("[drive] step ", 1)[1].strip()))
    elif "[drive] done" in rest:
        done = float(stamp) - recstart
if not marks:
    sys.exit("no captioned steps in the log")
t0 = max(marks[0][0] - 0.3, 0)
t1 = (done if done is not None else marks[-1][0] + 3) + 0.3
json.dump([{"t": round(t - t0, 2), "text": text} for t, text in marks], open(steps, "w"), ensure_ascii=False, indent=1)
open(cut, "w").write("%.2f %.2f\n" % (t0, t1))
PY
    read -r t0 t1 < "$out/cut.txt"
    ffmpeg -loglevel error -y -i "$out/raw.mkv" -ss "$t0" -to "$t1" -c:v libx264 -preset veryfast -crf 20 -pix_fmt yuv420p "$out/cut.mp4"
    lang=en; case "$video" in *-fa.mp4) lang=fa ;; esac
    font=/usr/share/fonts/noto/NotoSans-Medium.ttf; [ "$lang" = fa ] && font=/usr/share/fonts/noto/NotoSansArabic-Medium.ttf
    python3 "${CAPTION_VIDEO:-$here/../qa/caption_video.py}" "$out/cut.mp4" "$out/steps.json" "$video" --lang "$lang" --font "$font"
    rm -f "$out/raw.mkv" "$out/cut.mp4"
fi
exit $status
