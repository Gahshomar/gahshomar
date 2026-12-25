#!/usr/bin/env bash
# The panel applet in a real MATE panel, on virtual X screens, with the app's D-Bus service:
#   linux/tests/mate.sh OUT_DIR path/to/gahshomar
# On a panel at each edge of the screen: a click opens the month beside the panel, whole and
# in the screen; the button, Escape and a click elsewhere close it. Its menu opens the app's
# settings, and the app's tray icon steps aside for it. (What is in the month: panels.sh.)
# Runs as root in the image of linux/tests/desktops/Dockerfile. The date is 2026-12-18.
set -euo pipefail
INNER=; [ "${1:-}" = --inner ] && { INNER=1; shift; }
OUT=$(realpath -m "${1:?output dir}")
CLI=$(realpath "${2:?path to the gahshomar CLI}")
HERE=$(cd "$(dirname "$0")" && pwd)
W=1280 H=800
mkdir -p "$OUT"

inner() { # LANG THEME, on a session bus and screen of its own
  local name=$1-$2 rtl=; THEME=$2 FAILS=0
  case $LC_ALL in fa*) rtl=1 ;; esac
  local part=3 row=118; [ -n "$rtl" ] && part=7 row=138
  . "$HERE/desktops/mate-config.inc"
  dconf write /org/mate/panel/general/object-id-list "['menu', 'gahshomar', 'tray']"
  dconf write /org/mate/panel/objects/gahshomar/position 0
  /usr/libexec/mate-settings-daemon >>"$OUT/$name.log" 2>&1 & local settings=$!
  marco --no-composite >>"$OUT/$name.log" 2>&1 & local wm=$!
  caja -n --force-desktop >>"$OUT/$name-desktop.log" 2>&1 & local desktop=$!
  mate-panel >>"$OUT/$name.log" 2>&1 & local panel=$!
  check() { # NAME COMMAND...: waits up to 5 s for it to succeed
    local what=$1; shift
    for _ in $(seq 50); do "$@" && { echo "ok: $name: $what"; return; }; sleep 0.1; done
    echo "FAIL $name: $what"; FAILS=$((FAILS + 1))
  }
  month() { xdotool search --onlyvisible --name '^Gahshomar Persian Calendar$' 2>/dev/null | tail -1; }
  open() { [ -n "$(month)" ]; }
  shut() { [ -z "$(month)" ]; }
  owned() { gdbus call --session -d org.freedesktop.DBus -o / -m org.freedesktop.DBus.NameHasOwner org.gahshomar.Gahshomar.Applet | grep -q true; }
  not_owned() { ! owned; }
  click() { xdotool mousemove "$1" "$2" sleep 0.3 click "${3:-1}"; sleep 0.5; }
  shot() { sleep 0.5; import -window root "$OUT/$name-$1.png"; }
  # The panel is at least as thick as set, more when the theme needs it.
  panel_size() {
    local X Y WIDTH HEIGHT WINDOW SCREEN w
    for w in $(xdotool search --onlyvisible --class mate-panel); do
      eval "$(xdotool getwindowgeometry --shell "$w")"
      if [ "$WIDTH" = $W ]; then echo "$HEIGHT"; return; elif [ "$HEIGHT" = $H ]; then echo "$WIDTH"; return; fi
    done
    echo 0
  }
  # The month touches the panel and is inside the screen.
  beside() { # EDGE
    local X Y WIDTH HEIGHT WINDOW SCREEN
    eval "$(xdotool getwindowgeometry --shell "$(month)")"
    [ "$WIDTH" -ge 300 ] && [ "$HEIGHT" -ge 400 ] && [ "$X" -ge 0 ] && [ "$Y" -ge 0 ] \
      && [ $((X + WIDTH)) -le $W ] && [ $((Y + HEIGHT)) -le $H ] || return 1
    local bar=$(panel_size)
    case $1 in
      top) [ "$Y" = "$bar" ] ;; bottom) [ $((Y + HEIGHT)) = $((H - bar)) ] ;;
      left) [ "$X" = "$bar" ] ;; right) [ $((X + WIDTH)) = $((W - bar)) ] ;;
    esac
  }
  check "the applet is there" owned
  sleep 2
  for edge in top bottom left right; do
    dconf write /org/mate/panel/toplevels/top/orientation "'$edge'"
    sleep 1.5
    # The date is the last thing on the panel.
    local x=$((W - 20)) y=$((H - 20))
    [ -n "$rtl" ] && x=20
    case $edge in top) y=14 ;; bottom) y=$((H - 14)) ;; left) x=14 ;; right) x=$((W - 14)) ;; esac
    click $x $y
    check "$edge: a click opens the month" open
    check "$edge: beside the panel, inside the screen" beside $edge
    shot "$edge"
    click $x $y
    check "$edge: the button closes it" shut
  done
  dconf write /org/mate/panel/toplevels/top/orientation "'top'"
  sleep 1.5
  x=$((W - 20)); [ -n "$rtl" ] && x=20
  click $x 14
  check "it opens again" open
  xdotool key Escape
  check "Escape closes it" shut
  click $x 14
  check "and again" open
  # The month menu: a popover in the window, which must not close it.
  eval "$(xdotool getwindowgeometry --shell "$(month)")"
  click $((X + WIDTH * part / 10)) $((Y + row))
  check "still open, with a menu open in it" open
  shot months
  xdotool key Escape
  sleep 0.5
  click $((W / 2)) $((H - 100))
  check "a click elsewhere closes it" shut
  # Pointing at the date shows a tooltip: a small window of the panel's own.
  tooltip() {
    local X Y WIDTH HEIGHT WINDOW SCREEN w
    for w in $(xdotool search --onlyvisible --class mate-panel); do
      eval "$(xdotool getwindowgeometry --shell "$w")"
      [ "$HEIGHT" -lt 60 ] && [ "$WIDTH" -lt 400 ] && [ "$Y" -ge 20 ] && [ "$Y" -lt 100 ] && return 0
    done
    return 1
  }
  xdotool mousemove $x 14 sleep 0.2 mousemove_relative 0 2
  check "a tooltip" tooltip
  shot tooltip
  click $x 14 3
  shot menu
  xdotool key Down Return
  check "Preferences opens the app's settings" grep -qsx "open --settings" "$GAHSHOMAR_HOME/opened"
  trays() { gdbus call --session -d org.freedesktop.DBus -o / -m org.freedesktop.DBus.ListNames | grep -c "org.kde.StatusNotifierItem-$tray" || true; }
  tray_there() { [ "$(trays)" = 1 ]; }
  tray_gone() { [ "$(trays)" = 0 ]; }
  "$CLI" tray 2>>"$OUT/$name.log" & local tray=$!
  sleep 1
  check "no tray icon beside the date" tray_gone
  dconf write /org/mate/panel/general/object-id-list "['menu', 'tray']"
  check "the applet removed, its name is free" not_owned
  check "and the tray icon comes" tray_there
  kill "$tray" "$panel" "$desktop" "$wm" "$settings"
  if grep -iE "gahshomar.*(critical|warning)|mate-panel.*CRITICAL" "$OUT/$name.log"; then echo "FAIL $name: errors in the panel's log"; FAILS=$((FAILS + 1)); fi
  echo "$FAILS problem(s) in $name"
  [ "$FAILS" = 0 ]
}
if [ -n "$INNER" ]; then inner "$3" "$4"; exit; fi

T=$(mktemp -d)
{ meson setup "$T/build" "$HERE/../panels" --prefix=/usr -Dwerror=true && meson install -C "$T/build"; } >"$T/build.log" 2>&1 \
  || { cat "$T/build.log"; exit 1; }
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
  for _ in $(seq 50); do [ -e "/tmp/.X11-unix/X$4" ] && break; sleep 0.1; done
  env HOME="$h" XDG_CONFIG_HOME="$h/config" XDG_RUNTIME_DIR="$h/run" DISPLAY=":$4" LANG="$3" LC_ALL="$3" NO_AT_BRIDGE=1 \
    GAHSHOMAR_HOME="$h" GAHSHOMAR_TODAY=2026-12-18 PATH="$h/bin:$PATH" XDG_DATA_DIRS="$h/share:/usr/local/share:/usr/share" \
    timeout 120 dbus-run-session -- "$0" --inner "$OUT" "$CLI" "$1" "$2" 2>>"$OUT/$1-$2.log" || ok=1
  kill "$x"
  return $ok
}
one en light en_US.UTF-8 71 & P1=$!
one fa dark fa_IR.UTF-8 72 & P2=$!
FAILS=0
for p in $P1 $P2; do wait "$p" || FAILS=$((FAILS + 1)); done
echo "$FAILS run(s) with problems"
[ "$FAILS" = 0 ]
