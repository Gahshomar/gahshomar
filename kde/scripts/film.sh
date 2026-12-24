# Films the Xvfb screen for the UI tests, with captions (rule videos-captioned). Sourced by
# scripts/drive.sh and tests/plasma-film.sh:
#   film_start <dir>             starts recording the screen (VIDEO_SIZE, default 1600x900)
#   film_step <dir> <text>       logs a caption step from a shell script
#   film_finish <dir> <video>    cuts the film to the logged run and captions each step
# Steps are "[drive] step <text>" lines in <dir>/log.txt, each line starting with its wall-clock
# time; the film ends at the last "[drive] done". A video named *-fa.mp4 gets Persian captions.
film_here=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)

film_start() {
    ffmpeg -loglevel error -y -f x11grab -draw_mouse 0 -framerate 25 -video_size "${VIDEO_SIZE:-1600x900}" -i "$DISPLAY+0,0" \
        -copyts -c:v libx264 -preset ultrafast -pix_fmt yuv420p "$1/raw.mkv" & film_rec=$!
    sleep 1
}

film_step() { printf '%s [drive] step %s\n' "$(date +%s.%N)" "$2" >> "$1/log.txt"; }

film_finish() {
    local out=$1 video=$2
    kill -INT "$film_rec"; wait "$film_rec" || true
    # x11grab stamps frames with the wall clock and -copyts keeps it: the film's first frame
    # time lines it up with the timestamped log.
    local recstart; recstart=$(ffprobe -v error -show_entries format=start_time -of csv=p=0 "$out/raw.mkv")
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
# end on "done": after it the window closes and the screen goes grey
t1 = done if done is not None else marks[-1][0] + 3
json.dump([{"t": round(t - t0, 2), "text": text} for t, text in marks], open(steps, "w"), ensure_ascii=False, indent=1)
open(cut, "w").write("%.2f %.2f\n" % (t0, t1))
PY
    local t0 t1; read -r t0 t1 < "$out/cut.txt"
    ffmpeg -loglevel error -y -i "$out/raw.mkv" -ss "$t0" -to "$t1" -c:v libx264 -preset veryfast -crf 20 -pix_fmt yuv420p "$out/cut.mp4"
    local lang=en font=/usr/share/fonts/noto/NotoSans-Medium.ttf
    case "$video" in *-fa.mp4) lang=fa font=/usr/share/fonts/noto/NotoSansArabic-Medium.ttf ;; esac
    python3 "${CAPTION_VIDEO:-$film_here/../qa/caption_video.py}" "$out/cut.mp4" "$out/steps.json" "$video" --lang "$lang" --font "$font"
    rm -f "$out/raw.mkv" "$out/cut.mp4"
}
