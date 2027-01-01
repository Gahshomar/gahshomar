#!/usr/bin/env bash
# Runs the GTK app's own tests under a virtual X screen:
#   linux/tests/gtk.sh sweep|flows|tour|restart|drag OUT_DIR [video.mp4|video.webm]
# sweep: every window size x fa/en x normal/large text (+ dark), checked for
#        overlap, clipping, sideways scrolling and cut text; a picture of each.
# flows: the main tasks, then the tour, checked step by step; filmed when a
#        video path is given (needs ffmpeg).
# restart: changes pinned dates, events and every setting, kills the app, and opens
#        it again twice to see that all of it is still there.
# drag: drags the divider of the two panes with the mouse (xdotool) in the app as people
#        run it, stops the app at once (SIGTERM, a normal close, Quit, a kill a second
#        later) and opens it again each time: the side column is as wide as it was dragged.
#        Then the same with the divider moved by the keyboard (F8, arrow keys).
# Fails on any FAIL line, on a crash, and on GTK warnings or criticals.
set -euo pipefail
WHAT=${1:?sweep, flows, tour, restart or drag}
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
# -noreset: the screen stays as it is between two starts of the app (restart, drag).
Xvfb "$DISP" -screen 0 1920x1200x24 -nolisten tcp -noreset >/dev/null 2>&1 & XPID=$!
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
elif [ "$WHAT" = drag ]; then
  command -v xdotool >/dev/null || { echo "drag needs xdotool"; exit 1; }
  LOG="$OUT/$WHAT.log"
  : > "$LOG"
  # No session bus, as in CI: the app must not hand over to a Gahshomar already open on this desktop.
  export DBUS_SESSION_BUS_ADDRESS="unix:path=$HOME_DIR/no-bus"
  panes() { # a start of the app that says where the divider is: the PANES line of testing.rs
    GAHSHOMAR_TEST=panes timeout 60 "$BIN" > "$LOG.one" 2>&1 || CODE=1
    cat "$LOG.one" >> "$LOG"
    grep '^PANES ' "$LOG.one" || true
  }
  val() { sed -n 's/.* '"$1"'=\(-\{0,1\}[0-9]*\).*/\1/p' <<< " $2"; }
  corner() { # the corner of the app's window on the screen, once it is there
    local w
    for _ in $(seq 100); do
      for w in $(xdotool search --onlyvisible --class gahshomar 2>/dev/null); do
        eval "$(xdotool getwindowgeometry --shell "$w" 2>/dev/null)" || continue
        if [ "${WIDTH:-0}" -gt 200 ]; then echo "$X $Y"; return; fi
      done
      sleep 0.1
    done
    return 1
  }
  round() { # NAME PIXELS-WIDER STOP: drags the divider, stops the app with STOP, opens it again
    local name=$1 by=$2 stop=$3 before after x y wx wy want got i
    before=$(panes)
    [ -n "$before" ] || { echo "FAIL $name: the app did not say where its divider is" >> "$LOG"; CODE=1; return; }
    want=$(( $(val side "$before") + by ))
    env -u GAHSHOMAR_TEST -u GAHSHOMAR_TEST_OUT "$BIN" >> "$LOG" 2>&1 & APP=$!
    read -r wx wy < <(corner) || { echo "FAIL $name: no window" >> "$LOG"; CODE=1; kill "$APP" 2>/dev/null; return; }
    sleep 1.5   # the window is drawn and the divider placed
    read -r wx wy < <(corner)
    x=$(( wx + $(val handle "$before") )) y=$(( wy + $(val y "$before") ))
    # In English the side column is on the right: it grows as the divider goes left.
    xdotool mousemove "$x" "$y"; sleep 0.2
    xdotool mousedown 1; sleep 0.1
    for i in $(seq 1 10); do xdotool mousemove $(( x - by * i / 10 )) "$y"; sleep 0.04; done
    xdotool mouseup 1
    sleep 0.1   # the release reaches the app; far less than a person needs to close it
    eval "$stop"
    for _ in $(seq 50); do kill -0 "$APP" 2>/dev/null || break; sleep 0.1; done
    if kill -0 "$APP" 2>/dev/null; then echo "FAIL $name: the app does not end" >> "$LOG"; CODE=1; kill -KILL "$APP"; fi
    wait "$APP" 2>/dev/null || true
    xdotool mousemove 5 5
    after=$(panes)
    rm -f "$LOG.one"
    got=$(val side "$after")
    # Within 8 pixels: GTK moves the handle by where in its grab area it was caught.
    if [ -n "$got" ] && [ $(( got - want )) -ge -8 ] && [ $(( got - want )) -le 8 ]; then
      echo "ok: $name: the side column was dragged from $(val side "$before") to $want and is $got after the app was opened again" >> "$LOG"
    else
      echo "FAIL $name: the side column was dragged from $(val side "$before") to $want and is ${got:-not there} after the app was opened again" >> "$LOG"; CODE=1
    fi
  }
  round "stopped at once (SIGTERM)" 80 'kill -TERM $APP'
  round "closed at once (Ctrl+W)" -50 'xdotool key ctrl+w'
  round "quit at once (Ctrl+Q)" 40 'xdotool key ctrl+q'
  round "killed a second later" -30 'sleep 1; kill -KILL $APP'
  # The keyboard moves the divider too. How far a key moves it is GTK's choice: only wider is asked.
  before=$(val side "$(panes)")
  env -u GAHSHOMAR_TEST -u GAHSHOMAR_TEST_OUT "$BIN" >> "$LOG" 2>&1 & APP=$!
  corner >/dev/null || true
  sleep 1.5
  for key in Tab F8 ctrl+Left ctrl+Left; do xdotool key "$key"; sleep 0.2; done
  xdotool key ctrl+w
  for _ in $(seq 50); do kill -0 "$APP" 2>/dev/null || break; sleep 0.1; done
  kill -KILL "$APP" 2>/dev/null || true
  wait "$APP" 2>/dev/null || true
  after=$(val side "$(panes)")
  rm -f "$LOG.one"
  if [ "${after:-0}" -gt "${before:-9999}" ]; then
    echo "ok: moved with the keyboard, closed at once: the side column was $before wide and is $after after the app was opened again" >> "$LOG"
  else
    echo "FAIL moved with the keyboard, closed at once: the side column was ${before:-not there} wide and is ${after:-not there} after the app was opened again" >> "$LOG"; CODE=1
  fi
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
