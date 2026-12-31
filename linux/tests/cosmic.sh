#!/usr/bin/env bash
# The COSMIC applet in COSMIC's real panel, with the app's D-Bus service:
#   linux/tests/cosmic.sh OUT_DIR path/to/gahshomar path/to/gahshomar-cosmic-applet
# On a panel at each edge of the screen: a click opens the month beside the panel, whole and
# in the screen; the button and Escape close it. The app's tray icon steps
# aside for it. In the month: a picked month, the Gregorian calendar, whole names, and the
# app opened on the picked day.
# Runs as root in the image of linux/tests/desktops/Dockerfile. The date is 2026-12-18.
# The panel runs on labwc, in an X screen: COSMIC's own compositor needs a graphics card.
set -euo pipefail
INNER=; [ "${1:-}" = --inner ] && { INNER=1; shift; }
OUT=$(realpath -m "${1:?output dir}")
CLI=$(realpath "${2:?path to the gahshomar CLI}")
HERE=$(cd "$(dirname "$0")" && pwd)
W=1280 H=800
mkdir -p "$OUT"

inner() { # LANG THEME, on a session bus and screen of its own
  local name=$1-$2 rtl= panel= size=; THEME=$2 FAILS=0
  [ "$1" = fa ] && rtl=1
  export WLR_BACKENDS=x11 WLR_RENDERER=pixman
  labwc >>"$OUT/$name-desktop.log" 2>&1 & local wm=$!
  export WAYLAND_DISPLAY=wayland-0
  for _ in $(seq 50); do [ -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ] && break; sleep 0.1; done
  wlr-randr --output X11-1 --custom-mode ${W}x$H
  panel() { # EDGE: starts the panel there
    COSMIC_EDGE=${1^}
    . "$HERE/desktops/cosmic-config.inc"
    cosmic-panel >>"$OUT/$name.log" 2>&1 & panel=$!
  }
  check() { # NAME COMMAND...: waits up to 5 s for it to succeed
    local what=$1; shift
    for _ in $(seq 25); do "$@" && { echo "ok: $name: $what"; return; }; sleep 0.2; done
    echo "FAIL $name: $what"; FAILS=$((FAILS + 1))
  }
  # What is on the screen beside the panel, as "x y width height": the month, when it's open.
  # The panel's own windows aren't known to anyone but it, so this looks at the picture: the
  # desktop is black.
  month() {
    grim "$T/now.png"
    python3 - "$T/now.png" "$edge" <<'PY'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert('L').point(lambda v: 255 * (v > 8)); edge = sys.argv[2]
w, h = im.size; bar = 34
box = {'top': (0, bar, w, h), 'bottom': (0, 0, w, h - bar), 'left': (bar, 0, w, h), 'right': (0, 0, w - bar, h)}[edge]
b = im.crop(box).getbbox()
if b: print(b[0] + box[0], b[1] + box[1], b[2] - b[0], b[3] - b[1])
PY
  }
  open() { [ -n "$(month)" ]; }
  shut() { [ -z "$(month)" ]; }
  owned() { gdbus call --session -d org.freedesktop.DBus -o / -m org.freedesktop.DBus.NameHasOwner org.gahshomar.Gahshomar.Applet | grep -q true; }
  not_owned() { ! owned; }
  click() { xdotool mousemove "$1" "$2" sleep 0.3 click "${3:-1}"; sleep 0.7; }
  shot() { sleep 0.5; grim "$OUT/$name-$1.png"; }
  # The month is next to the panel, whole: its size is the same at every edge.
  beside() {
    local x y w h; read -r x y w h < <(month) || return 1
    [ -n "$size" ] || size=$h
    [ $((size - h)) -ge -4 ] && [ $((size - h)) -le 4 ] || return 1
    echo "$edge: month at $x,$y, $w x $h" >>"$OUT/$name-desktop.log"
    [ "$w" -ge 340 ] && [ "$w" -le 380 ] && [ "$h" -ge 600 ] && [ "$h" -le 740 ] || return 1
    case $edge in
      top) [ "$y" -le 40 ] ;; bottom) [ $((y + h)) -ge $((H - 40)) ] ;;
      left) [ "$x" -le 40 ] ;; right) [ $((x + w)) -ge $((W - 40)) ] ;;
    esac
  }
  # Without COSMIC's clock: the applet's date is the tests' one, the clock's is not.
  export COSMIC_CENTER= COSMIC_APPLETS='"org.gahshomar.Gahshomar.CosmicApplet"'
  local edge x y
  for edge in left right bottom top; do
    [ -z "$panel" ] || { kill "$panel"; check "$edge: without the panel, its name is free" not_owned; }
    panel $edge
    check "$edge: the applet is there" owned
    sleep 2
    # The date is the last thing on the panel.
    x=$((W - 50)) y=$((H - 30))
    case $edge in top) y=16 ;; bottom) y=$((H - 16)) ;; left) x=16 ;; right) x=$((W - 16)) ;; esac
    shot "$edge-panel"
    click $x $y
    check "$edge: a click opens the month" open
    check "$edge: beside the panel, inside the screen" beside
    shot "$edge"
    click $x $y
    check "$edge: the button closes it" shut
  done
  click $x $y
  check "it opens again" open
  # The keyboard goes to it once it is used, as in COSMIC's own clock.
  click $((W - 200)) 60
  xdotool key Escape
  check "Escape closes it" shut
  # A click elsewhere isn't tried: outside COSMIC's compositor it ends the panel, with
  # COSMIC's own clock too ("surface was destroyed before its role object").
  # Places in the month, from its start edge (the left in English, the right in Persian).
  click $x $y
  check "open for the month menu" open
  local px py pw ph; read -r px py pw ph < <(month)
  echo "month menu: month at $px,$py, $pw x $ph" >>"$OUT/$name-desktop.log"
  at() { if [ -n "$rtl" ]; then echo $((px + pw - $1)); else echo $((px + $1)); fi; }
  click "$(at 46)" $((py + 309))   # the first day of the fourth week; both dates over the month follow
  shot day
  click "$(at 300)" $((py + 90))   # Today
  click "$(at 119)" $((py + 135))
  shot months
  xdotool key Escape
  sleep 0.5
  check "Escape closes the menu, not the month" open
  click "$(at 119)" $((py + 135))
  click "$(at 140)" $((py + 260))   # Aban, the eighth of twelve
  shot aban
  click "$(at 240)" $((py + 135))
  shot years
  xdotool key Escape
  sleep 0.5
  click "$(at 200)" $((py + 94))
  shot gregorian
  # Aban has the same number of weeks; the menu is at the end of the popup.
  read -r px py pw ph < <(month)
  click "$(at 60)" $((py + ph - 63))
  check "the app opens on the same day of the picked month" grep -qsx "open 2026-11-18" "$GAHSHOMAR_HOME/opened"
  check "and the month closes" shut
  xdotool mousemove $x $y sleep 0.2 mousemove_relative 2 0
  sleep 1
  shot tooltip
  trays() { gdbus call --session -d org.freedesktop.DBus -o / -m org.freedesktop.DBus.ListNames | grep -c "org.kde.StatusNotifierItem-$tray" || true; }
  tray_there() { [ "$(trays)" = 1 ]; }
  tray_gone() { [ "$(trays)" = 0 ]; }
  "$CLI" tray 2>>"$OUT/$name.log" & local tray=$!
  sleep 1
  check "no tray icon beside the date" tray_gone
  kill "$panel"
  COSMIC_APPLETS='"com.system76.CosmicAppletStatusArea"'
  panel top
  check "the applet removed, its name is free" not_owned
  check "and the tray icon comes" tray_there
  kill "$tray" "$panel" "$wm"
  if grep -E "Gahshomar:|panicked" "$OUT/$name.log"; then echo "FAIL $name: errors in the panel's log"; FAILS=$((FAILS + 1)); fi
  echo "$FAILS problem(s) in $name"
  [ "$FAILS" = 0 ]
}
if [ -n "$INNER" ]; then T=$HOME; inner "$3" "$4"; exit; fi

APPLET=$(realpath "${3:?path to gahshomar-cosmic-applet}")
install -Dm755 "$APPLET" /usr/bin/gahshomar-cosmic-applet
install -Dm644 "$HERE/../cosmic/org.gahshomar.Gahshomar.CosmicApplet.desktop" -t /usr/share/applications
T=$(mktemp -d)
one() { # LANG THEME LOCALE SCREEN
  local h=$T/$1-$2 x ok=0
  mkdir -p "$h/bin" "$h/share/dbus-1/services" "$h/run"
  chmod 700 "$h/run"
  Xvfb ":$4" -screen 0 ${W}x${H}x24 -nolisten tcp >/dev/null 2>&1 & x=$!
  printf '#!/bin/sh\necho "$@" > "%s/opened"\n' "$h" > "$h/bin/gahshomar"
  chmod +x "$h/bin/gahshomar"
  printf '[D-BUS Service]\nName=org.gahshomar.Gahshomar.Service\nExec=%s service\n' "$CLI" \
    > "$h/share/dbus-1/services/org.gahshomar.Gahshomar.Service.service"
  echo "{\"lang\":\"$1\"}" > "$h/prefs.json"
  cat > "$h/events.json" <<'JSON'
{"app":"gahshomar","v":2,"events":[{"id":"long","title":"Grandfather and grandmother's wedding anniversary, with the whole family","cal":"persian","m":10,"d":9,"alarm":1,"note":""}]}
JSON
  for _ in $(seq 50); do [ -e "/tmp/.X11-unix/X$4" ] && break; sleep 0.1; done
  env HOME="$h" XDG_CONFIG_HOME="$h/config" XDG_RUNTIME_DIR="$h/run" DISPLAY=":$4" LANG="$3" LC_ALL="$3" NO_AT_BRIDGE=1 \
    GAHSHOMAR_HOME="$h" GAHSHOMAR_TODAY=2026-12-18 PATH="$h/bin:$PATH" XDG_DATA_DIRS="$h/share:/usr/local/share:/usr/share" \
    timeout 170 dbus-run-session -- "$0" --inner "$OUT" "$CLI" "$1" "$2" 2>>"$OUT/$1-$2.log" || ok=1
  kill "$x"
  return $ok
}
one en light en_US.UTF-8 71 & P1=$!
one fa dark fa_IR.UTF-8 72 & P2=$!
FAILS=0
for p in $P1 $P2; do wait "$p" || FAILS=$((FAILS + 1)); done
echo "$FAILS run(s) with problems"
[ "$FAILS" = 0 ]
