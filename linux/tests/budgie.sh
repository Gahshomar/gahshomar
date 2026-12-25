#!/usr/bin/env bash
# The panel applet in a real Budgie panel (on labwc, in virtual X screens), with the app's
# D-Bus service:
#   linux/tests/budgie.sh OUT_DIR path/to/gahshomar
# On a panel at each edge of the screen: a click opens the month beside the panel, whole and
# in the screen; the button, Escape and a click elsewhere close it. Budgie's settings lead to
# the app's, and the app's tray icon steps aside for it. (What is in the month: panels.sh.)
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
  BUDGIE_APPLETS="Menu;Tray;Gahshomar;"
  . "$HERE/desktops/budgie-config.inc"
  export GDK_BACKEND=wayland
  WLR_BACKENDS=x11 WLR_RENDERER=pixman labwc --config-dir "$C" >>"$OUT/$name-desktop.log" 2>&1 & local wm=$!
  for _ in $(seq 100); do [ -S "$XDG_RUNTIME_DIR/wayland-0" ] && break; sleep 0.1; done
  export WAYLAND_DISPLAY=wayland-0
  wlr-randr --output X11-1 --custom-mode ${W}x$H
  dbus-update-activation-environment --all
  check() { # NAME COMMAND...: waits up to 5 s for it to succeed
    local what=$1 end=$((SECONDS + 6)); shift
    while [ $SECONDS -lt $end ]; do "$@" && { echo "ok: $name: $what"; return; }; sleep 0.1; done
    echo "FAIL $name: $what"; FAILS=$((FAILS + 1))
  }
  # The month's place (X Y WIDTH HEIGHT): what is not the black desktop off the panel, BAR thick.
  month() {
    local crop
    case $EDGE in
      top) crop=${W}x$((H - BAR))+0+$BAR ;; bottom) crop=${W}x$((H - BAR))+0+0 ;;
      left) crop=$((W - BAR))x$H+$BAR+0 ;; right) crop=$((W - BAR))x$H+0+0 ;;
    esac
    grim -t ppm - | convert - -crop "$crop" +repage -fuzz 12% -fill white +opaque black \
      -bordercolor black -border 1 -trim -format '%[fx:page.x-1] %[fx:page.y-1] %w %h\n' info: 2>/dev/null || true
  }
  open() { local w h; read -r _ _ w h < <(month) && [ "${w:-0}" -ge 300 ] && [ "$w" -lt 500 ] && [ "$h" -ge 400 ]; }
  shut() { ! open; }
  # The month is beside the panel and inside the screen.
  beside() {
    local x y w h
    read -r x y w h < <(month)
    [ "$x" -ge 0 ] && [ "$y" -ge 0 ] && [ $((x + w)) -le $W ] && [ $((y + h)) -le $H ] || return 1
    echo "$EDGE: month at $x $y, $w x $h" >>"$OUT/$name-desktop.log"
  }
  owned() { gdbus call --session -d org.freedesktop.DBus -o / -m org.freedesktop.DBus.NameHasOwner org.gahshomar.Gahshomar.Applet | grep -q true; }
  not_owned() { ! owned; }
  click() { xdotool mousemove "$1" "$2" sleep 0.3 click "${3:-1}"; sleep 0.5; }
  shot() { sleep 0.5; grim "$OUT/$name-$1.png"; }
  budgie-daemon >>"$OUT/$name-desktop.log" 2>&1 & local daemon=$!
  sleep 1
  local panel= uuid=
  for EDGE in bottom top left right; do
    if [ -n "$panel" ]; then
      uuid=$(gsettings get com.solus-project.budgie-panel panels | grep -o "[0-9a-f-]\{36\}" | head -1)
      dconf write "/com/solus-project/budgie-panel/panels/{$uuid}/location" "'$EDGE'"
      kill "$panel"
      check "$EDGE: without the panel, its name is free" not_owned
    fi
    budgie-panel >>"$OUT/$name.log" 2>&1 & panel=$!
    check "$EDGE: the applet is there" owned
    sleep 2.5
    # The date is the last thing on the panel.
    X=$((W - 40)) Y=$((H - 18)) BAR=36
    [ -n "$rtl" ] && X=40
    case $EDGE in top) Y=18 ;; left) X=18 Y=$((H - 20)) ;; right) X=$((W - 18)) Y=$((H - 20)) ;; esac
    shot "$EDGE-shut"
    click $X $Y
    check "$EDGE: a click opens the month" open
    check "$EDGE: inside the screen" beside
    shot "$EDGE"
    click $X $Y
    check "$EDGE: the button closes it" shut
  done
  kill "$panel"
  dconf write "/com/solus-project/budgie-panel/panels/{$uuid}/location" "'bottom'"
  check "the panel gone, its name is free" not_owned
  trays() { gdbus call --session -d org.freedesktop.DBus -o / -m org.freedesktop.DBus.ListNames | grep -c "org.kde.StatusNotifierItem-$tray" || true; }
  budgie-panel >>"$OUT/$name.log" 2>&1 & panel=$!
  check "the applet is back" owned
  sleep 2.5
  EDGE=bottom X=$((W - 40)) Y=$((H - 18)); [ -n "$rtl" ] && X=40
  click $X $Y
  check "it opens again" open
  xdotool key Escape
  check "Escape closes it" shut
  click $X $Y
  check "and again" open
  click $((W / 2)) 100
  check "a click elsewhere closes it" shut
  xdotool mousemove $X $Y sleep 0.2 mousemove_relative 0 2
  sleep 1.5
  shot tooltip
  tray_there() { [ "$(trays)" = 1 ]; }
  tray_gone() { [ "$(trays)" = 0 ]; }
  "$CLI" tray 2>>"$OUT/$name.log" & local tray=$!
  sleep 1
  check "no tray icon beside the date" tray_gone
  budgie-desktop-settings >>"$OUT/$name-desktop.log" 2>&1 & local settings=$!
  sleep 4
  # The panel's page, our applet in its list, and its button.
  at() { if [ -n "$rtl" ]; then echo $((1284 - $1)); else echo "$1"; fi; }
  click "$(at 316)" 424
  sleep 1
  click "$(at 588)" 360
  shot settings
  click "$(at 780)" 334
  check "Budgie's settings lead to the app's" grep -qsx "open --settings" "$GAHSHOMAR_HOME/opened"
  kill "$panel"
  check "the applet gone, the tray icon comes" tray_there
  kill "$tray" "$settings" "$daemon" "$wm" 2>/dev/null || true
  if grep -iE "gahshomar.*(critical|warning)|budgie-panel.*CRITICAL" "$OUT/$name.log"; then echo "FAIL $name: errors in the panel's log"; FAILS=$((FAILS + 1)); fi
  echo "$FAILS problem(s) in $name"
  [ "$FAILS" = 0 ]
}
if [ -n "$INNER" ]; then inner "$3" "$4"; exit; fi

mkdir -p /run/dbus
[ -S /run/dbus/system_bus_socket ] || dbus-daemon --system --fork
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
