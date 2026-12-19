#!/usr/bin/env bash
# One picture per review video: a still every few seconds, tiled, so a whole flow on one device
# can be looked at in one image. Usage: contact-sheet.sh <dir with .mp4 files>
set -euo pipefail
for v in "$1"/*.mp4; do
  [ -e "$v" ] || continue
  len=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$v" | cut -d. -f1)
  step=$(( (${len:-24} + 23) / 24 ))
  ffmpeg -loglevel error -y -i "$v" -vf "fps=1/$step,scale=320:-2,tile=6x4:padding=4:color=white" \
    -frames:v 1 "${v%.mp4}-sheet.png"
done
