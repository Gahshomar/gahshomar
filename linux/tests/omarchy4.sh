#!/usr/bin/env bash
# Gahshomar's plugin in Omarchy 4's own shell, with the app's D-Bus service:
#   linux/tests/omarchy4.sh OUT_DIR path/to/gahshomar
# On a bar at each edge of the screen: a click opens the month beside the bar, whole and in
# the screen; the button, Escape and a click elsewhere close it. The app's tray icon steps
# aside for it. In the month: a picked month, the years, the Gregorian calendar, the keys,
# whole names, and the app opened on the picked day. Omarchy's own commands accept, remove
# and add the plugin. Without the app the bar says so, and the date comes with the app.
# Runs as root in the image of linux/tests/desktops/Dockerfile. The date is 2026-12-18.
set -euo pipefail
INNER=; [ "${1:-}" = --inner ] && { INNER=1; shift; }
OUT=$(realpath -m "${1:?output dir}")
CLI=$(realpath "${2:?path to the gahshomar CLI}")
HERE=$(cd "$(dirname "$0")" && pwd)
W=1280 H=800 ID=org.gahshomar.Gahshomar
mkdir -p "$OUT"

inner() { # LANG THEME PART, on a session bus and screen of its own
  local name=$1-$2-$3 rtl= shell= size= down=0; THEME=$2 FAILS=0
  # The Persian letters are taller: what is under the big date is lower.
  [ "$1" = fa ] && { rtl=1; down=13; }
  export WLR_BACKENDS=x11 WLR_RENDERER=pixman OMARCHY_PLUGIN=$HERE/../omarchy/$ID
  labwc >>"$OUT/$name-desktop.log" 2>&1 & local wm=$!
  export WAYLAND_DISPLAY=wayland-0
  for _ in $(seq 50); do [ -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ] && break; sleep 0.1; done
  wlr-randr --output X11-1 --custom-mode ${W}x$H
  local desk='#2b3440'; [ "$THEME" = dark ] || desk='#c3cbd8'
  swaybg -c "$desk" >/dev/null 2>&1 &
  # Omarchy's clock shows the real time: without its weekday, which isn't the tests' date's.
  OMARCHY_CLOCK=HH:mm
  start() { # EDGE: starts Omarchy's shell with its bar there
    OMARCHY_EDGE=$1
    . "$HERE/desktops/omarchy4-config.inc" >>"$OUT/$name-desktop.log" 2>&1
    omarchy4 >>"$OUT/$name.log" 2>&1 & shell=$!
  }
  check() { # NAME COMMAND...: waits up to 5 s for it to succeed (WAIT: in fifths of a second)
    local what=$1; shift
    for _ in $(seq ${WAIT:-25}); do "$@" && { echo "ok: $name: $what"; return; }; sleep 0.2; done
    echo "FAIL $name: $what"; FAILS=$((FAILS + 1))
  }
  # What is on the desktop beside the bar, as "x y width height": the month, when it's open.
  month() {
    grim "$T/now.png"
    python3 - "$T/now.png" "$edge" "$desk" <<'PY'
import sys
from PIL import Image, ImageChops
im = Image.open(sys.argv[1]).convert('RGB'); edge = sys.argv[2]
w, h = im.size; bar = 29
box = {'top': (0, bar, w, h), 'bottom': (0, 0, w, h - bar), 'left': (bar, 0, w, h), 'right': (0, 0, w - bar, h)}[edge]
b = ImageChops.difference(im, Image.new('RGB', im.size, sys.argv[3])).convert('L').point(lambda v: 255 * (v > 4)).crop(box).getbbox()
if b: print(b[0] + box[0], b[1] + box[1], b[2] - b[0], b[3] - b[1])
PY
  }
  open() { [ -n "$(month)" ]; }
  shut() { [ -z "$(month)" ]; }
  owned() { gdbus call --session -d org.freedesktop.DBus -o / -m org.freedesktop.DBus.NameHasOwner $ID.Applet | grep -q true; }
  not_owned() { ! owned; }
  away() { xdotool mousemove $((W - 60)) $((H - 60)); }
  click() { xdotool mousemove "$1" "$2" sleep 0.3 click "${3:-1}"; sleep 0.7; }
  key() { xdotool key "$@"; sleep 0.5; }
  shot() { sleep 0.5; grim "$OUT/$name-$1.png"; }
  # The month is next to the bar, whole: its size is the same at every edge.
  beside() {
    local x y w h; read -r x y w h < <(month) || return 1
    [ -n "$size" ] || size=$h
    echo "$edge: month at $x,$y, $w x $h" >>"$OUT/$name-desktop.log"
    [ "$h" = "$size" ] && [ "$w" = 408 ] && [ "$h" -ge 560 ] && [ "$h" -le 700 ] || return 1
    case $edge in
      top) [ "$y" -le 36 ] ;; bottom) [ $((y + h)) -ge $((H - 36)) ] ;;
      left) [ "$x" -le 36 ] ;; right) [ $((x + w)) -ge $((W - 36)) ] ;;
    esac
  }
  # As in Omarchy's own clock on this compositor, the keyboard goes to the month once it is used.
  use() { click $((px + 12)) $((py + 12)); }
  local edge=top x=$((W / 2 + 50)) y=13 px py pw ph
  case $3 in
  edges)
    for edge in left right bottom top; do
      [ -z "$shell" ] || { kill "$shell"; check "$edge: without the shell, its name is free" not_owned; }
      start $edge
      WAIT=100 check "$edge: the plugin is there" owned
      sleep 2
      # The date is after the clock, in the middle of the bar.
      x=$((W / 2 + 50)) y=$((H / 2 + 40))
      case $edge in top) y=13 ;; bottom) y=$((H - 13)) ;; left) x=13 ;; right) x=$((W - 13)) ;; esac
      away
      shot "$edge-bar"
      click $x $y
      check "$edge: a click opens the month" open
      check "$edge: beside the bar, inside the screen" beside
      shot "$edge"
      click $x $y
      away
      check "$edge: the button closes it" shut
    done ;;
  month)
    start top
    WAIT=100 check "the plugin is there" owned
    sleep 2
    click $x $y
    check "it opens" open
    read -r px py pw ph < <(month)
    echo "month at $px,$py, $pw x $ph" >>"$OUT/$name-desktop.log"
    use
    key Escape
    away
    check "Escape closes it" shut
    click $x $y
    check "open for a click elsewhere" open
    click 100 500
    check "a click elsewhere closes it" shut
    # Places in the month, from its start edge (the left in English, the right in Persian).
    at() { if [ -n "$rtl" ]; then echo $((px + pw - $1)); else echo $((px + $1)); fi; }
    low() { echo $((py + down + $1)); }
    click $x $y
    click "$(at 150)" "$(low 127)"
    shot months
    key Escape
    check "Escape closes the menu, not the month" open
    click "$(at 150)" "$(low 127)"
    click "$(at 200)" "$(low 238)"   # Aban, the eighth of twelve
    shot aban
    click "$(at 281)" "$(low 127)"
    shot years
    key Escape
    away
    sleep 0.5
    grim -g "$((px + 20)),$(low 180) 368x220" "$T/persian.png"
    click "$(at 110)" "$(low 90)"
    away
    shot gregorian
    changed() { grim -g "$((px + 20)),$(low 180) 368x220" "$T/days.png"; ! cmp -s "$T/persian.png" "$T/days.png"; }
    check "the Gregorian month has other days" changed
    click "$(at 60)" $((py + ph - 57 - down / 2))
    check "the app opens on the same day of the picked month" grep -qsx "open 2026-11-18" "$GAHSHOMAR_HOME/opened"
    check "and the month closes" shut
    # From today, 18 December: a week on, two days towards the end of the row, then Enter.
    local on=Right; [ -z "$rtl" ] || on=Left
    click $x $y
    use
    key Down; key $on; key $on; key c
    shot keys
    key Return
    check "the keys pick a day, and Enter opens the app on it" grep -qsx "open 2026-12-27" "$GAHSHOMAR_HOME/opened"
    click $x $y
    click "$(at 60)" $((py + ph - 28))
    check "New Yearly Event" grep -qsx "open --new" "$GAHSHOMAR_HOME/opened"
    xdotool mousemove $x $y sleep 0.2 mousemove_relative 2 0
    sleep 1.5
    shot tooltip ;;
  long)
    # Ordibehesht is wider than a side bar, and the date over the month takes two lines in English.
    for edge in left right; do
      [ -z "$shell" ] || { kill "$shell"; check "$edge: without the shell, its name is free" not_owned; }
      start $edge
      WAIT=100 check "$edge: the plugin is there" owned
      sleep 2
      away
      shot "$edge-bar"
      x=13 y=$((H / 2 + 60)); [ $edge = left ] || x=$((W - 13))
      click $x $y
      check "$edge: a click opens the month" open
      read -r px py pw ph < <(month)
      check "$edge: inside the screen" [ "$py" -ge 0 -a $((py + ph)) -le $H -a "$pw" = 408 ]
      shot "$edge"
    done ;;
  setup)
    start top
    WAIT=100 check "the plugin is there" owned
    trays() { gdbus call --session -d org.freedesktop.DBus -o / -m org.freedesktop.DBus.ListNames | grep -c "org.kde.StatusNotifierItem-$tray" || true; }
    tray_there() { [ "$(trays)" = 1 ]; }
    tray_gone() { [ "$(trays)" = 0 ]; }
    "$CLI" tray 2>>"$OUT/$name.log" & local tray=$!
    sleep 1
    check "no tray icon beside the date" tray_gone
    check "Omarchy's own check of the plugin" omarchy-plugin-validate "$OMARCHY_PLUGIN"
    omarchy-plugin-disable $ID >>"$OUT/$name-desktop.log" 2>&1 || true
    check "the plugin removed, its name is free" not_owned
    check "and the tray icon comes" tray_there
    omarchy-plugin-enable $ID --after omarchy.clock >>"$OUT/$name-desktop.log" 2>&1 || true
    check "added again after the clock, as the README says" owned
    check "and the tray icon goes" tray_gone
    sleep 1
    shot enabled
    kill "$tray" "$shell"
    check "the shell ended" not_owned
    mv "$HOME/bin/gahshomar" "$HOME/bin/away"
    start top
    sleep 5
    shot no-app
    mv "$HOME/bin/away" "$HOME/bin/gahshomar"
    for _ in $(seq 6); do owned && break; sleep 5; done
    check "the date comes once the app is installed" owned ;;
  esac
  kill "$shell" "$wm"
  # Our files, and the bar's words about what is in them.
  if grep -E "$ID/|Gahshomar.*(rror|failed)|panicked" "$OUT/$name.log"; then echo "FAIL $name: errors in the shell's log"; FAILS=$((FAILS + 1)); fi
  echo "$FAILS problem(s) in $name"
  [ "$FAILS" = 0 ]
}
if [ -n "$INNER" ]; then T=$HOME; inner "$3" "$4" "$5"; exit; fi

T=$(mktemp -d)
one() { # LANG THEME LOCALE SCREEN DATE PART
  local h=$T/$1-$2-$6 x ok=0
  mkdir -p "$h/bin" "$h/share/dbus-1/services" "$h/run"
  chmod 700 "$h/run"
  Xvfb ":$4" -screen 0 ${W}x${H}x24 -nolisten tcp >/dev/null 2>&1 & x=$!
  # Opening the app is only noted.
  printf '#!/bin/sh\n[ "$1" = open ] && { echo "$@" > "%s/opened"; exit; }\nexec "%s" "$@"\n' "$h" "$CLI" > "$h/bin/gahshomar"
  chmod +x "$h/bin/gahshomar"
  printf '[D-BUS Service]\nName=org.gahshomar.Gahshomar.Service\nExec=%s service\n' "$CLI" \
    > "$h/share/dbus-1/services/org.gahshomar.Gahshomar.Service.service"
  echo "{\"lang\":\"$1\"}" > "$h/prefs.json"
  cat > "$h/events.json" <<'JSON'
{"app":"gahshomar","v":2,"events":[{"id":"long","title":"Grandfather and grandmother's wedding anniversary, with the whole family","cal":"persian","m":10,"d":9,"alarm":1,"note":""},
{"id":"a","title":"Baba Bozorg's memorial","cal":"persian","m":3,"d":1,"alarm":1,"note":""},
{"id":"b","title":"Sara's birthday","cal":"persian","m":3,"d":9,"alarm":1,"note":""},
{"id":"c","title":"Wedding anniversary","cal":"persian","m":4,"d":2,"alarm":1,"note":""},
{"id":"d","title":"Kian's birthday","cal":"persian","m":4,"d":9,"alarm":1,"note":""}]}
JSON
  for _ in $(seq 50); do [ -e "/tmp/.X11-unix/X$4" ] && break; sleep 0.1; done
  env HOME="$h" XDG_CONFIG_HOME="$h/.config" XDG_RUNTIME_DIR="$h/run" DISPLAY=":$4" LANG="$3" LC_ALL="$3" NO_AT_BRIDGE=1 \
    GAHSHOMAR_HOME="$h" GAHSHOMAR_TODAY="$5" PATH="$h/bin:$PATH" XDG_DATA_DIRS="$h/share:/usr/local/share:/usr/share" \
    timeout 120 dbus-run-session -- "$0" --inner "$OUT" "$CLI" "$1" "$2" "$6" 2>>"$OUT/$1-$2-$6.log" || ok=1
  kill "$x"
  return $ok
}
FAILS=0
wait_all() { for p in "${P[@]}"; do wait "$p" || FAILS=$((FAILS + 1)); done; P=(); }
P=()
one en dark en_US.UTF-8 71 2026-12-18 edges & P+=($!)
one fa light fa_IR.UTF-8 72 2026-12-18 edges & P+=($!)
one en dark en_US.UTF-8 75 2026-12-18 setup & P+=($!)
wait_all # more at once are slower on four cores
one en light en_US.UTF-8 73 2026-12-18 month & P+=($!)
one fa dark fa_IR.UTF-8 74 2026-12-18 month & P+=($!)
# 27 Ordibehesht, with more coming up than the month shows.
one en light en_US.UTF-8 76 2027-05-17 long & P+=($!)
one fa dark fa_IR.UTF-8 77 2027-05-17 long & P+=($!)
wait_all
echo "$FAILS run(s) with problems"
[ "$FAILS" = 0 ]
