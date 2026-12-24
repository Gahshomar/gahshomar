#!/usr/bin/env bash
# Runs the GTK app's own tests under a virtual X screen:
#   linux/tests/gtk.sh sweep|flows|tour|restart OUT_DIR [video.mp4|video.webm]
# sweep: every window size x fa/en x normal/large text (+ dark), checked for
#        overlap, clipping, sideways scrolling and cut text; a picture of each.
# flows: the main tasks, then the tour, checked step by step; filmed when a
#        video path is given (needs ffmpeg).
# restart: changes pinned dates, events and every setting, kills the app, and opens
#        it again twice to see that all of it is still there.
# Fails on any FAIL line, on a crash, and on GTK warnings or criticals.
set -euo pipefail
WHAT=${1:?sweep, flows, tour or restart}
OUT=$(realpath -m "${2:?output dir}")
VIDEO=${3:-}
BIN=${GAHSHOMAR_GTK:-$(dirname "$0")/../../target/debug/gahshomar-gtk}
mkdir -p "$OUT"
rm -f "$OUT"/*.png   # no pictures left from an earlier run
HOME_DIR=$(mktemp -d)
trap 'rm -rf "$HOME_DIR"' EXIT
cat > "$HOME_DIR/events.json" <<'JSON'
{"app":"gahshomar","v":2,"events":[
 {"id":"sara","title":"تولد سارا","cal":"persian","m":10,"d":2,"y":1371,"alarm":1,"note":""},
 {"id":"wed","title":"Wedding anniversary","cal":"persian","m":10,"d":14,"y":1398,"alarm":3,"note":""},
 {"id":"dad","title":"Dad's birthday","cal":"persian","m":11,"d":20,"y":1340,"alarm":1,"note":""}
]}
JSON
echo '{"lang":"en","tourSeen":true}' > "$HOME_DIR/prefs.json"
export GAHSHOMAR_HOME=$HOME_DIR GAHSHOMAR_TODAY=${GAHSHOMAR_TODAY:-2026-12-19}
export GAHSHOMAR_TEST=$WHAT GAHSHOMAR_TEST_OUT=$OUT
export GSK_RENDERER=${GSK_RENDERER:-cairo} GTK_A11Y=${GTK_A11Y:-none} NO_AT_BRIDGE=1 GDK_BACKEND=x11
# An English desktop, where Pango knows the language ("C" tells it none, and it then draws
# Persian in whichever font comes first).
if locale -a 2>/dev/null | grep -qi '^en_US\.utf-\?8$'; then LC_ALL=en_US.UTF-8; else LC_ALL=C.UTF-8; fi
export LC_ALL LANG=$LC_ALL
DISP=:${DISPLAY_NUM:-77}
Xvfb "$DISP" -screen 0 1920x1200x24 -nolisten tcp >/dev/null 2>&1 & XPID=$!
KEEP_PID= CPID=
trap 'kill $XPID $KEEP_PID $CPID 2>/dev/null || true; rm -rf "$HOME_DIR"' EXIT
for _ in $(seq 50); do [ -e "/tmp/.X11-unix/X${DISP#:}" ] && break; sleep 0.1; done
export DISPLAY=$DISP
# A compositor, as every desktop has: without one, popovers' shadows are drawn black.
if command -v xcompmgr >/dev/null; then xcompmgr >/dev/null 2>&1 & CPID=$!; sleep 0.3; fi
FPID=
SEEN_W=1920 SEEN_H=1200
if [ -n "$VIDEO" ]; then SEEN_W=1600 SEEN_H=900; export GAHSHOMAR_TEST_FILM=1; fi
# No window manager here, so GTK places a resized window wherever it likes, at
# times partly off screen. Move it back into the corner (filmed or photographed) only then: a window
# moved behind GTK's back opens its popovers where it used to be.
if command -v xdotool >/dev/null; then
  ( while sleep 0.2; do
      for w in $(xdotool search --onlyvisible --class gahshomar 2>/dev/null); do
        eval "$(xdotool getwindowgeometry --shell "$w" 2>/dev/null)" || continue
        [ "${WIDTH:-0}" -gt 200 ] || continue
        if [ "$X" -lt 0 ] || [ "$Y" -lt 0 ] || [ $((X + WIDTH)) -gt "$SEEN_W" ] || [ $((Y + HEIGHT)) -gt "$SEEN_H" ]; then
          xdotool windowmove "$w" 0 0 2>/dev/null
        fi
      done
    done ) & KEEP_PID=$!
fi
if [ -n "$VIDEO" ]; then
  case "$VIDEO" in
    *.webm) CODEC=(-c:v libvpx-vp9 -deadline realtime -cpu-used 8 -b:v 0 -crf 40) ;;
    *) CODEC=(-c:v libx264 -preset veryfast -crf 28) ;;
  esac
  ffmpeg -loglevel error -y -f x11grab -draw_mouse 0 -framerate 15 -video_size 1600x900 -i "$DISP" \
    "${CODEC[@]}" -pix_fmt yuv420p "$VIDEO" & FPID=$!
fi
CODE=0
if [ "$WHAT" = restart ]; then
  # First run: change everything, then die without a chance to save.
  GAHSHOMAR_TEST=restart-change timeout 120 "$BIN" > "$OUT/$WHAT.log" 2>&1 & APP=$!
  for _ in $(seq 600); do
    grep -q '^READY$' "$OUT/$WHAT.log" && break
    kill -0 "$APP" 2>/dev/null || break
    sleep 0.1
  done
  if grep -q '^READY$' "$OUT/$WHAT.log"; then pkill -KILL -P "$APP"; else CODE=1; fi
  wait "$APP" 2>/dev/null || true
  for part in restart-check restart-empty; do
    echo "== $part" >> "$OUT/$WHAT.log"
    GAHSHOMAR_TEST=$part timeout 120 "$BIN" >> "$OUT/$WHAT.log" 2>&1 || CODE=1
  done
else
  timeout 900 "$BIN" > "$OUT/$WHAT.log" 2>&1 || CODE=$?
fi
if [ -n "$FPID" ]; then kill -INT "$FPID"; wait "$FPID" || true; fi
cat "$OUT/$WHAT.log"
if grep -E "Gtk-(WARNING|CRITICAL)|Adwaita-(WARNING|CRITICAL)|GLib-(GObject-)?CRITICAL" "$OUT/$WHAT.log"; then
  echo "GTK warnings above"; exit 1
fi
[ "$CODE" = 0 ] || { echo "$WHAT failed ($CODE)"; exit 1; }
echo "$WHAT passed"
