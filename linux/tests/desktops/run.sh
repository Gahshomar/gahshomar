#!/usr/bin/env bash
# All the desktop films, in Persian and English, captioned and checked:
#   linux/tests/desktops/run.sh OUT_DIR [BIN_DIR] [FILM...]
# Films (default all): gnome xfce mate cinnamon budgie lxqt cosmic omarchy4 sway walker i3 firstrun. Each runs in the
# gahshomar-desktops image (built from the Dockerfile here when missing), with
# BIN_DIR's gahshomar, gahshomar-gtk and gahshomar-cosmic-applet (default target/release; built on a
# system no newer than Fedora's). Then qa/caption_video.py adds the captions
# (needs ffmpeg with libx264, Pillow with raqm, Vazirmatn) and qa/media.py checks
# every film (needs tesseract with eng and fas). Writes OUT_DIR/<film>-<lang>.mp4,
# the stills and logs, and OUT_DIR/ui.txt: which app `gahshomar open` started where.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/../../.." && pwd)
OUT=$(realpath -m "${1:?output dir}")
BIN=$(realpath "${2:-$ROOT/target/release}")
shift $(( $# > 1 ? 2 : 1 ))
FILMS=("${@:-gnome xfce mate cinnamon budgie lxqt cosmic omarchy4 sway walker i3 firstrun}")
read -r -a FILMS <<< "${FILMS[*]}"
IMAGE=${DESKTOPS_IMAGE:-gahshomar-desktops}
docker image inspect "$IMAGE" >/dev/null 2>&1 || docker build -t "$IMAGE" "$ROOT/linux/tests/desktops"
# Uncaptioned recordings stay outside OUT (qa/media.py checks everything in it).
RAW=${RAW_DIR:-$(mktemp -d)}
mkdir -p "$OUT" "$RAW"
FAILS=0
# The stills and the log go to OUT, of a film that failed too: they show where it stopped.
keep() { mv "$RAW/$1"*.png "$RAW/$1".{steps.json,log,ui.txt} "$OUT/" 2>/dev/null || true; }
for film in "${FILMS[@]}"; do
  for lang in fa en; do
    echo "== $film $lang"
    if ! timeout 600 docker run --rm -v "$ROOT:/src:ro" -v "$BIN:/bin-gahshomar:ro" -v "$RAW:/out" -w /src "$IMAGE" \
         "linux/tests/desktops/$film.sh" "$lang" /out /bin-gahshomar; then
      echo "FAIL: $film $lang"; FAILS=$((FAILS + 1)); keep "$film-$lang"; continue
    fi
    python3 "$ROOT/qa/caption_video.py" "$RAW/$film-$lang.raw.mkv" "$RAW/$film-$lang.steps.json" "$OUT/$film-$lang.mp4" --lang "$lang"
    keep "$film-$lang"
  done
done
cat "$OUT"/*.ui.txt > "$OUT/ui.txt" 2>/dev/null || true
python3 "$ROOT/qa/media.py" videos "$OUT" || FAILS=$((FAILS + 1))
echo "$FAILS problem(s)"
[ "$FAILS" = 0 ]
