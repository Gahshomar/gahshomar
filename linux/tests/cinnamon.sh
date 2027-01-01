#!/usr/bin/env bash
# The panel applet in a real Cinnamon, on virtual X screens, with the app's D-Bus service:
#   linux/tests/cinnamon.sh OUT_DIR path/to/gahshomar
# In English and Persian, in the theme's dark and light form, and Persian on an English
# desktop. The app is there as a Flatpak's is: not on PATH, opened through its D-Bus service
# and its launcher. The app's tray icon must step aside for the applet. Every control is pressed through the shell's Eval, checked and photographed;
# fails on cut text, on anything sticking out, and on any error of the applet in the log.
# Runs as root in the image of linux/tests/desktops/Dockerfile (needs cinnamon, Xvfb,
# ImageMagick). The date is fixed: 2026-12-18, 27 Azar 1405.
set -euo pipefail
INNER=; [ "${1:-}" = --inner ] && { INNER=1; shift; }
OUT=$(realpath -m "${1:?output dir}")
CLI=$(realpath "${2:?path to the gahshomar CLI}")
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$OUT"
[ -S /run/dbus/system_bus_socket ] || { mkdir -p /run/dbus && dbus-daemon --system --fork; }

inner() { # LANG THEME, on a session bus and screen of its own
  local lang=$1 name=$1-$2 theme=$3
  FAILS=0
  gsettings set org.cinnamon.theme name "$theme"
  gsettings set org.cinnamon enabled-applets "['panel1:right:0:gahshomar@gahshomar.org:1', 'panel1:right:1:calendar@cinnamon.org:2']"
  cinnamon > "$OUT/$name.log" 2>&1 &
  local shell=$!
  ev() { # JS in the shell; prints its result as JSON
    local r
    r=$(gdbus call --session -d org.Cinnamon -o /org/Cinnamon -m org.Cinnamon.Eval "$1" 2>&1) || true
    case "$r" in "(true,"*) python3 -c 'import ast,sys; print(ast.literal_eval(sys.argv[1][len("(true,"):-1].strip()))' "$r" ;;
      *) echo "Eval failed: $r" ;; esac
  }
  local A="imports.ui.appletManager.getRunningInstancesForUuid('gahshomar@gahshomar.org')[0]"
  local TEXTS="(function f(a) { return (a.get_text && !a.clutter_text ? [a] : []).concat(...a.get_children().map(f)); })($A.menu.actor)"
  w() { if [ "$lang" = fa ]; then echo "$2"; else echo "$1"; fi; }
  check() { # NAME JS: waits up to 5 s for it to be true
    local r
    for _ in $(seq 50); do r=$(ev "$2"); [ "$r" = true ] && { echo "ok: $name: $1"; return; }; sleep 0.1; done
    echo "FAIL $name: $1: $r"; FAILS=$((FAILS + 1))
  }
  press() { check "press $1" "(() => { const b = $2; if (!b) return false; b.emit('clicked', 1); return true; })()"; }
  day() { echo "$A._table.get_children().map(c => c.get_first_child()).find(b => b?._gahshomarIso === '$1')"; }
  cell() { echo "$A._table.get_children().find(b => b.label === '$1')"; }
  whole() {
    check "$1: no text is cut" "$TEXTS.filter(t => t.mapped && t.get_layout().is_ellipsized()).map(t => t.text).join() || true"
    check "$1: nothing sticks out" "(() => { const [x, y] = $A.menu.actor.get_transformed_position(), [w, h] = $A.menu.actor.get_transformed_size();
      return $TEXTS.filter(t => t.mapped).every(t => { const [a, b] = t.get_transformed_position(), [c, d] = t.get_transformed_size();
        return a >= x && b >= y && a + c <= x + w + 1 && b + d <= y + h + 1; }) && y >= 0; })()"
  }
  shot() { sleep 0.7; import -window root -crop 480x800+$( [ "$RTL_DESKTOP" = 1 ] && echo 0 || echo 800 )+0 +repage "$OUT/$name-$1.png"; }

  check "the applet runs" "!!$A"
  if [ "$GAHSHOMAR_TODAY" = 2026-05-21 ]; then
    sleep 2 # the shell's own start animation
    # The longest month name, on panels of Cinnamon's sizes at the bottom and at a side: the
    # month over the day, and the day alone where the name has no room.
    panel() { # NAME EDGE HEIGHT MONTH
      gsettings set org.cinnamon panels-enabled "['1:0:$2']"
      gsettings set org.cinnamon panels-height "['1:$3']"
      check "$1" "$A._panelHeight === $3 && $A._today.day === '$(w 31 ۳۱)' && $A._today.month === '$(w Ordibehesht اردیبهشت)' && $A._withMonth === $4 && $A._date.width >= $5"
      sleep 1
      import -window root "$OUT/$name-panel-$2-$3.png"
    }
    panel "a panel as Cinnamon sets it up" bottom 40 true 30
    panel "a tall panel" bottom 60 true 45
    panel "a thin panel" bottom 24 false 14
    panel "a wide side panel" left 60 true 60
    panel "a side panel" left 40 "$(w false true)" 30
    gsettings set org.cinnamon panels-enabled "['1:0:bottom']"
    gsettings set org.cinnamon panels-height "['1:40']"
    sleep 1
    ev "$A.on_applet_clicked(); 1" >/dev/null
    check "the longest date" "$A._title.text === '$(w "Thursday 31 Ordibehesht 1405" "پنجشنبه ۳۱ اردیبهشت ۱۴۰۵")' && $A._other.text === '$(w "May 21, 2026" "۲۱ مه ۲۰۲۶")'"
    whole "the longest date"
    shot menu
    kill "$shell"
    echo "$FAILS problem(s) in $name"
    [ "$FAILS" = 0 ]; return
  fi
  check "the panel has the month over the day" "$A._withMonth === true && $A._today.month === '$(w Azar آذر)' && $A._today.day === '$(w 27 ۲۷)' && $A._date.width > 14"
  check "the tooltip is the Persian date" "$A._applet_tooltip_text.includes('$(w "Friday 27 Azar 1405" "جمعه ۲۷ آذر ۱۴۰۵")')"
  sleep 1.5 # the shell's own start animation
  ev "$A.on_applet_clicked(); 1" >/dev/null
  check "a click opens the menu on today" "$A.menu.isOpen && $A._title.text === '$(w "Friday 27 Azar 1405" "جمعه ۲۷ آذر ۱۴۰۵")' && $A._other.text === '$(w "December 18, 2026" "۱۸ دسامبر ۲۰۲۶")'"
  check "on the Persian month" "$A._monthButton.label.startsWith('$(w Azar آذر)') && $A._yearButton.label.startsWith('$(w 1405 ۱۴۰۵)')"
  check "what is coming up" "$A._coming.get_n_children() === 3 && $TEXTS.some(t => t.text === '$(w "Yalda night" "شب یلدا")')"
  check "with its date and countdown" "$TEXTS.some(t => t.text === '$(w "30 Azar · in 3 days" "۳۰ آذر، ۳ روز دیگر")')"
  check "in the language's direction" "$A._box.get_text_direction() === $(w 1 2)"
  whole menu
  shot 01-menu
  press "a day" "$(day 2026-12-12)"
  check "it shows its Persian and Gregorian dates" "$A._title.text === '$(w "Saturday 21 Azar 1405" "شنبه ۲۱ آذر ۱۴۰۵")' && $A._other.text === '$(w "December 12, 2026" "۱۲ دسامبر ۲۰۲۶")'"
  shot 02-day
  press Gregorian "$A._switch.gregorian"
  check "the same day's Gregorian month" "$A._monthButton.label.startsWith('$(w December دسامبر)')"
  whole Gregorian
  shot 03-gregorian
  press "next month" "$A._next"
  press "next month" "$A._next"
  check "across the year" "$A._monthButton.label.startsWith('$(w February فوریه)') && $A._yearButton.label.startsWith('$(w 2027 ۲۰۲۷)')"
  press Persian "$A._switch.persian"
  check "back to the picked day's month" "$A._monthButton.label.startsWith('$(w Azar آذر)')"
  press "the month button" "$A._monthButton"
  check "twelve months" "$A._table.get_n_children() === 12"
  whole months
  shot 04-months
  press Farvardin "$(cell "$(w Farvardin فروردین)")"
  check "the same day of that month" "$A._title.text === '$(w "Friday 21 Farvardin 1405" "جمعه ۲۱ فروردین ۱۴۰۵")'"
  press "the year button" "$A._yearButton"
  whole years
  shot 05-years
  press 1408 "$(cell "$(w 1408 ۱۴۰۸)")"
  check "that year" "$A._yearButton.label.startsWith('$(w 1408 ۱۴۰۸)')"
  # The service hangs: a day pressed meanwhile is shown once it answers.
  kill -STOP "$(cat "$GAHSHOMAR_HOME/service.pid")"
  ev "$A._reset(); $A._table.get_children()[20].get_first_child().emit('clicked', 1); $A._monthButton.emit('clicked', 1); 1" >/dev/null
  sleep 0.5
  kill -CONT "$(cat "$GAHSHOMAR_HOME/service.pid")"
  ev "$A.menu.close(); 1" >/dev/null
  sleep 0.5
  ev "$A.on_applet_clicked(); 1" >/dev/null
  check "opens on today again after the service hung" "$A.menu.isOpen && $A._title.text === '$(w "Friday 27 Azar 1405" "جمعه ۲۷ آذر ۱۴۰۵")' && $A._mode === 'days'"
  opens() { # NAME MENU-ITEM EXPECTED
    rm -f "$GAHSHOMAR_HOME/opened"
    ev "$A.menu.open(); $2.activate(); 1" >/dev/null
    for _ in $(seq 50); do [ -s "$GAHSHOMAR_HOME/opened" ] && break; sleep 0.1; done
    if [ "$(cat "$GAHSHOMAR_HOME/opened" 2>&1)" = "$3" ]; then echo "ok: $name: $1"; else echo "FAIL $name: $1: $(cat "$GAHSHOMAR_HOME/opened" 2>&1)"; FAILS=$((FAILS + 1)); fi
  }
  press "a day" "$(day 2026-12-12)"
  check "the day is picked" "$A._title.text === '$(w "Saturday 21 Azar 1405" "شنبه ۲۱ آذر ۱۴۰۵")'"
  if command -v gahshomar >/dev/null; then echo "FAIL $name: gahshomar is on PATH, so opening the app shows nothing about a Flatpak"; FAILS=$((FAILS + 1)); fi
  opens "the app opens on the picked day, with no gahshomar on PATH" "$A.menu._getMenuItems().slice(-2)[0]" "2026-12-12"
  opens "opened again, on today" "$A.menu._getMenuItems().slice(-2)[0]" "2026-12-18"
  check "and the menu closes" "!$A.menu.isOpen"
  opens "a new event" "$A.menu._getMenuItems().slice(-1)[0]" "--new"
  opens "its settings" "$A._settings" "--settings"
  # The app's language changes; then the service stops, as in an update.
  echo "{\"lang\":\"$(w fa en)\"}" > "$GAHSHOMAR_HOME/prefs.json"
  check "a changed language shows at once" "$A._applet_tooltip_text.includes('$(w "جمعه ۲۷ آذر ۱۴۰۵" "Friday 27 Azar 1405")')"
  sleep 1
  ev "$A.on_applet_clicked(); 1" >/dev/null
  whole "the other language"
  shot 06-other-language
  echo "{\"lang\":\"$lang\"}" > "$GAHSHOMAR_HOME/prefs.json"
  kill "$(cat "$GAHSHOMAR_HOME/service.pid")"
  check "a stopped service is started again" "$A._title.text === '$(w "Friday 27 Azar 1405" "جمعه ۲۷ آذر ۱۴۰۵")'"
  ev "$A.menu.close(); 1" >/dev/null
  # The tray icon is only there while the applet is not.
  trays() { gdbus call --session -d org.freedesktop.DBus -o / -m org.freedesktop.DBus.ListNames | grep -c "org.kde.StatusNotifierItem-$1" || true; }
  tray_is() { # NAME COUNT
    for _ in $(seq 50); do [ "$(trays "$tray")" = "$2" ] && { echo "ok: $name: $1"; return; }; sleep 0.1; done
    echo "FAIL $name: $1"; FAILS=$((FAILS + 1))
  }
  "$CLI" tray 2>>"$OUT/$name.log" & local tray=$!
  sleep 1
  tray_is "no tray icon beside the applet" 0
  gsettings set org.cinnamon enabled-applets "['panel1:right:1:calendar@cinnamon.org:2']"
  tray_is "the applet removed, the tray icon comes" 1
  gsettings set org.cinnamon enabled-applets "['panel1:right:0:gahshomar@gahshomar.org:3', 'panel1:right:1:calendar@cinnamon.org:2']"
  tray_is "the applet back, the tray icon goes" 0
  kill "$tray"
  if grep -iE "gahshomar.*(error|exception|warning)|JS ERROR.*|gahshomar@gahshomar.org/applet.js" "$OUT/$name.log"; then echo "FAIL $name: errors in the shell's log"; FAILS=$((FAILS + 1)); fi
  kill "$shell"
  echo "$FAILS problem(s) in $name"
  [ "$FAILS" = 0 ]
}

one() { # LANG NAME THEME DESKTOP-LOCALE SCREEN [DATE]
  local h x ok=0
  h=$(mktemp -d)
  mkdir -p "$h/app/bin" "$h/run" "$h/gahshomar" "$h/.local/share/cinnamon/applets" "$h/share/dbus-1/services" "$h/share/applications"
  chmod 700 "$h/run"
  cp -r "$HERE/../cinnamon/gahshomar@gahshomar.org" "$h/.local/share/cinnamon/applets/"
  # The app as a Flatpak has it: no command on PATH, only a D-Bus service file and a launcher
  # whose commands are whole paths. Beside the command line, a stand-in for the app's window
  # notes how it is started.
  cp "$CLI" "$h/app/bin/gahshomar"
  printf '#!/bin/sh\necho $$ > "%s/gahshomar/service.pid"\nexec "%s/app/bin/gahshomar" service\n' "$h" "$h" > "$h/app/bin/service"
  printf '#!/bin/sh\necho "$@" > "%s/gahshomar/opened"\n' "$h" > "$h/app/bin/gahshomar-gtk"
  chmod +x "$h"/app/bin/*
  printf '[D-BUS Service]\nName=org.gahshomar.Gahshomar.Service\nExec=%s\n' "$h/app/bin/service" > "$h/share/dbus-1/services/org.gahshomar.Gahshomar.Service.service"
  sed "s|^Exec=gahshomar |Exec=$h/app/bin/gahshomar |" "$HERE/../data/org.gahshomar.Gahshomar.desktop" > "$h/share/applications/org.gahshomar.Gahshomar.desktop"
  echo "{\"lang\":\"$1\"}" > "$h/gahshomar/prefs.json"
  local sara="Sara\\u0027s birthday" long="Grandfather\\u0027s and grandmother\\u0027s wedding anniversary, with the whole family"
  if [ "$1" = fa ]; then sara="تولد سارا" long="سالگرد ازدواج پدربزرگ و مادربزرگ، همراه با همهٔ خانواده"; fi
  cat > "$h/gahshomar/events.json" <<JSON
{"app":"gahshomar","v":2,"events":[{"id":"sara","title":"$sara","cal":"persian","m":9,"d":28,"y":1371,"alarm":1,"note":""},
{"id":"long","title":"$long","cal":"persian","m":10,"d":3,"alarm":1,"note":""}]}
JSON
  Xvfb ":$5" -screen 0 1280x800x24 -nolisten tcp >/dev/null 2>&1 & x=$!
  for _ in $(seq 50); do [ -e "/tmp/.X11-unix/X$5" ] && break; sleep 0.1; done
  env HOME="$h" XDG_RUNTIME_DIR="$h/run" GAHSHOMAR_HOME="$h/gahshomar" GAHSHOMAR_TODAY="${6:-2026-12-18}" LANG="$4" LC_ALL="$4" \
    XDG_DATA_DIRS="$h/share:/usr/local/share:/usr/share" DISPLAY=":$5" XDG_CURRENT_DESKTOP=X-Cinnamon \
    XDG_SESSION_TYPE=x11 LIBGL_ALWAYS_SOFTWARE=1 NO_AT_BRIDGE=1 RTL_DESKTOP="$( [ "$4" = fa_IR.UTF-8 ] && echo 1 || echo 0)" \
    timeout 150 dbus-run-session -- "$0" --inner "$OUT" "$CLI" "$1" "$2" "$3" 2>"$h/bus.log" || ok=1
  kill "$x"
  return $ok
}
if [ -n "$INNER" ]; then inner "$3" "$4" "$5"; exit; fi
# Each has its own bus, screen and home.
one en dark Mint-Y-Dark en_US.UTF-8 95 & P1=$!
one fa light Mint-Y fa_IR.UTF-8 96 & P2=$!
one fa dark-on-english Mint-Y-Dark en_US.UTF-8 97 & P3=$!
one en light Mint-Y en_US.UTF-8 98 & P4=$!
FAILS=0
for p in $P1 $P2 $P3 $P4; do wait "$p" || FAILS=$((FAILS + 1)); done
# Thursday 31 Ordibehesht 1405, the longest date.
one en light-long Mint-Y en_US.UTF-8 95 2026-05-21 & P1=$!
one fa dark-long Mint-Y-Dark fa_IR.UTF-8 96 2026-05-21 & P2=$!
for p in $P1 $P2; do wait "$p" || FAILS=$((FAILS + 1)); done
echo "$FAILS run(s) with problems"
[ "$FAILS" = 0 ]
