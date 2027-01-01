#!/usr/bin/env bash
# The top-bar extension in a real, headless GNOME Shell:
#   linux/tests/gnome-shell.sh OUT_DIR path/to/gahshomar [--no-service]
# Without the app (dates and occasions only), then with the app's D-Bus service
# running on the same bus (events, and its results in the Activities search), in English and
# Persian, then with that service in a home of its own, as a Flatpak's (its settings are
# followed). The extension and
# the shell's clock both use the real date, so every picture shows one today;
# the expected texts come from `gahshomar panel --format json`. Each step is checked
# through the shell's Eval and photographed; the pictures are also joined into a
# short film (OUT_DIR/gnome-shell.webm). Run inside dbus-run-session.
set -euo pipefail
# The shell needs a system bus too; a bare container has none.
if [ ! -S /run/dbus/system_bus_socket ] && [ "$(id -u)" = 0 ]; then
  mkdir -p /run/dbus && dbus-daemon --system --fork
  # No logind in a container: without this folder the shell uses its stand-in.
  rm -rf /run/systemd/seats
fi
OUT=$(realpath -m "${1:?output dir}")
CLI=$(realpath "${2:?path to the gahshomar CLI}")
NO_SERVICE=${3:-}
HERE=$(cd "$(dirname "$0")" && pwd)
EXT_SRC="$HERE/../gnome-shell/gahshomar@gahshomar.org"
mkdir -p "$OUT"
rm -f "$OUT"/*.png   # no pictures left from an earlier run
# A fresh home and session bus, so the settings below reach the shell.
if [ -z "${GS_TEST_INNER:-}" ]; then
  export HOME=$(mktemp -d) XDG_RUNTIME_DIR=$(mktemp -d) GS_TEST_INNER=1
  chmod 700 "$XDG_RUNTIME_DIR"
  exec dbus-run-session -- "$0" "$OUT" "$CLI" "$NO_SERVICE"
fi
# The real date, fixed for the whole run (the shell's clock shows the real time).
export GAHSHOMAR_TODAY=${GAHSHOMAR_TODAY:-$(date +%F)}
J=$(GAHSHOMAR_HOME=$(mktemp -d) "$CLI" --lang en panel --format json)
jq_() { python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(eval(sys.argv[2], {}, d))' "$J" "$1"; }
TEXT=$(jq_ text) LONG=$(jq_ long) OTHER=$(jq_ other) ISO=$(jq_ iso) PM=$(jq_ "persian['m']") PD=$(jq_ "persian['d']")
PMONTH=$(jq_ "text.split()[1]") GY=$(jq_ "gregorian['y']") GM=$(jq_ "gregorian['m']")
NY=$(jq_ "gregorian['y'] + (gregorian['m'] == 12)") NM=$(jq_ "gregorian['m'] % 12 + 1")
FA_WEEKDAY=$(GAHSHOMAR_HOME=$(mktemp -d) "$CLI" --lang fa panel --style weekday)
echo "today: $ISO = $LONG"
export GAHSHOMAR_HOME="$HOME/gahshomar"
mkdir -p "$GAHSHOMAR_HOME" "$HOME/.local/share/gnome-shell/extensions"
cp -r "$EXT_SRC" "$HOME/.local/share/gnome-shell/extensions/"
echo '{"lang":"en"}' > "$GAHSHOMAR_HOME/prefs.json"
gsettings set org.gnome.shell enabled-extensions "['gahshomar@gahshomar.org']"
gsettings set org.gnome.shell disable-user-extensions false
gsettings set org.gnome.shell welcome-dialog-last-shown-version '999'
gsettings set org.gnome.desktop.notifications show-banners false   # "Logged in as a privileged user"
# Where the app's launcher and its search provider go later, as linux/install.sh puts them.
APP="$HOME/app"
mkdir -p "$APP/bin" "$APP/share/applications" "$APP/share/gnome-shell/search-providers"
export PATH="$APP/bin:$PATH" XDG_DATA_DIRS="$APP/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
gnome-shell --headless --unsafe-mode --virtual-monitor 1280x800 --wayland-display gs-test > "$OUT/shell.log" 2>&1 & SHELL_PID=$!
SVC_PID=
trap 'kill $SHELL_PID $SVC_PID 2>/dev/null || true' EXIT

ev() { # Eval JS in the shell; prints the result, fails when the JS throws.
  local r
  r=$(gdbus call --session -d org.gnome.Shell -o /org/gnome/Shell -m org.gnome.Shell.Eval "$1")
  case "$r" in "(true,"*) python3 -c 'import ast,sys; print(ast.literal_eval(sys.argv[1][len("(true,"):-1].strip()))' "$r" ;;
    *) echo "Eval failed: $r" >&2; return 1 ;; esac
}
for _ in $(seq 100); do ev 'Main.layoutManager._startingUp === false' 2>/dev/null | grep -q true && break; sleep 0.3; done
ev 'Main.overview.hide(); "ok"' >/dev/null
sleep 1
FAILS=0
N=0
check() { # check NAME JS-EXPECTING-"true"
  if [ "$(ev "$2" 2>&1)" != "true" ]; then echo "FAIL $1: $(ev "$2" 2>&1)"; FAILS=$((FAILS+1)); else echo "ok: $1"; fi
}
shot() {
  N=$((N+1)); local f; f=$(printf '%s/%02d-%s.png' "$OUT" "$N" "$1")
  sleep 0.6
  gdbus call --session -d org.gnome.Shell.Screenshot -o /org/gnome/Shell/Screenshot -m org.gnome.Shell.Screenshot.Screenshot false false "$f" >/dev/null
  echo "picture: $f"
}
X='Main.panel.statusArea["gahshomar@gahshomar.org"]'
# The shell's clock can only show the real date: on another date it is hidden.
[ "$GAHSHOMAR_TODAY" = "$(date +%F)" ] || ev "Main.panel.statusArea.dateMenu.container.hide(); 'ok'" >/dev/null
check "extension is on" "Main.extensionManager.lookup('gahshomar@gahshomar.org')?.state === 1"
check "top bar shows the Persian date" "$X._label.text === '$TEXT'"
ev "$X.menu.open(); 'ok'" >/dev/null
check "menu opens on today's Persian month, with both dates" "$X._title.text === '$LONG' && $X._other.text === '$OTHER' && $X._monthBtn.label.startsWith('$PMONTH')"
check "occasions are coming up (no app)" "$X._comingBox.get_children().length > 0"
check "app items hidden without the app" "[$X._appSep, ...$X._appItems].every(i => !i.visible)"
shot en-alone
ev "$X._monthBtn.emit('clicked', 1); 'ok'" >/dev/null
check "month button shows 12 months" "$X._grid.get_n_children() === 12"
shot en-months
ev "$X._grid.get_children().find(b => b.label === 'Farvardin').emit('clicked', 1); 'ok'" >/dev/null
check "picking a month shows it" "$X._monthBtn.label.startsWith('Farvardin') && $X._y === 1405"
check "the chosen day is marked" "$X._grid.get_children().map(c => c.get_first_child()).filter(b => b?.has_style_class_name?.('gahshomar-selected') && b.get_theme_node().get_border_width(0) === 2 && Math.round(b.width) >= 32).length === 1"
shot en-farvardin
ev "$X._calButtons[1].emit('clicked', 1); 'ok'" >/dev/null
check "Gregorian switch" "$X._cal === 'gregorian'"
ev "$X._todayBtn.emit('clicked', 1); 'ok'" >/dev/null
check "Today goes back" "$X._m === $GM && $X._y === $GY"
shot en-gregorian
ev "$X._nextBtn.emit('clicked', 1); 'ok'" >/dev/null
check "next month" "$X._m === $NM && $X._y === $NY"
ev "$X._yearBtn.emit('clicked', 1); for (let i = 0; i < 20; i++) $X._nextBtn.emit('clicked', 1); 'ok'" >/dev/null
check "years past the tables cannot be picked" "$X._grid.get_children().every(b => !b.reactive)"
ev "$X._grid.get_children()[0].emit('clicked', 1); 'ok'" >/dev/null
check "picking one changes nothing" "$X._y === $NY && $X._mode === 'years'"
ev "$X._yearBtn.emit('clicked', 1); 'ok'" >/dev/null
check "back to the month" "$X._mode === 'days' && $X._grid.get_n_children() > 30"
# 32 Khordad 1302 (22 June 1923): a date before 1304 says that a document may differ by a day.
ev "$X._pick(-16995); 'ok'" >/dev/null
check "a date of 1302 has the note" "$X._title.text === 'Friday 32 Khordad 1302' && $X._note.visible && $X._note.text.includes('may differ by a day')"
check "the note wraps inside the menu" "$X._note.clutter_text.get_layout().get_line_count() > 1 && $X._note.width <= $X._box.width"
shot en-old-date
ev "$X._todayBtn.emit('clicked', 1); 'ok'" >/dev/null
check "today has no note" "$X._title.text === '$LONG' && !$X._note.visible"
ev "$X.menu.close(); 'ok'" >/dev/null

# Persian, through the app's settings file.
echo '{"lang":"fa","panelStyle":"weekday"}' > "$GAHSHOMAR_HOME/prefs.json"
sleep 1.5
check "settings change follows (fa, weekday style)" "$X._label.text === '$FA_WEEKDAY'"
ev "$X.menu.open(); 'ok'" >/dev/null
check "Persian menu is right to left" "$X._box.get_text_direction() === 2"
shot fa-alone
ev "$X._monthBtn.emit('clicked', 1); 'ok'" >/dev/null
shot fa-months
ev "$X.menu.close(); 'ok'" >/dev/null

# With the app: its service brings the user's events.
if [ -z "$NO_SERVICE" ]; then
  cat > "$GAHSHOMAR_HOME/events.json" <<JSON
{"app":"gahshomar","v":2,"events":[{"id":"sara","title":"تولد سارا","cal":"persian","m":$PM,"d":$PD,"y":1371,"alarm":1,"note":""},
{"id":"baba","title":"سالگرد ازدواج پدربزرگ و مادربزرگ، همراه با همهٔ خانواده","cal":"persian","m":$((PM % 12 + 1)),"d":1,"alarm":1,"note":""}]}
JSON
  cp "$CLI" "$APP/bin/gahshomar"   # a copy: `gahshomar open` looks for the app beside itself
  # Stands in for the app: notes the day it is asked to open.
  printf '#!/bin/sh\necho "$@" > "%s/opened"\n' "$HOME" > "$APP/bin/gahshomar-gtk"
  chmod +x "$APP/bin/gahshomar-gtk"
  cp -r "$HERE/../../data/icons" "$APP/share/icons"
  cp "$HERE/../data/org.gahshomar.Gahshomar.search-provider.ini" "$APP/share/gnome-shell/search-providers/"
  cp "$HERE/../data/org.gahshomar.Gahshomar.desktop" "$APP/share/applications/"
  "$APP/bin/gahshomar" service & SVC_PID=$!
  for _ in $(seq 50); do gdbus introspect --session -d org.gahshomar.Gahshomar.Service -o /org/gahshomar/Gahshomar/Service >/dev/null 2>&1 && break; sleep 0.1; done
  ev "$X.menu.open(); 'ok'" >/dev/null
  sleep 1
  check "a long event name is whole, on lines of its own, in a menu as wide as before" "(() => {
    const names = $X._comingBox.get_children().map(r => r.get_children()[1]).filter(t => t.text.startsWith('سالگرد ازدواج'));
    const layout = names[0].clutter_text.get_layout();
    return !layout.is_ellipsized() && layout.get_line_count() > 1 && $X.menu.actor.width < 360; })()"
  check "events from the app" "$X._comingBox.get_children().some(r => r.get_children()[1].text === 'تولد سارا')"
  check "event dot on today" "$X._serviceDays?.['$ISO']?.events === 1"
  shot fa-with-app
  ev "$X.menu.close(); 'ok'" >/dev/null
  echo '{"lang":"en"}' > "$GAHSHOMAR_HOME/prefs.json"
  sleep 1.5
  # The shell itself takes a few seconds to notice a new launcher.
  for _ in $(seq 100); do ev "Shell.AppSystem.get_default().lookup_app('org.gahshomar.Gahshomar.desktop') !== null" | grep -q true && break; sleep 0.1; done
  ev "$X.menu.open(); 'ok'" >/dev/null
  sleep 1
  check "app items appear once the app is installed" "[$X._appSep, ...$X._appItems].every(i => i.visible)"
  shot en-with-app
  ev "$X._appItems[0].activate(null); 'ok'" >/dev/null
  for _ in $(seq 50); do [ -s "$HOME/opened" ] && break; sleep 0.1; done
  if [ "$(cat "$HOME/opened" 2>&1)" = "$ISO" ]; then echo "ok: Open Gahshomar opens the app on the day"
  else echo "FAIL: Open Gahshomar: $(cat "$HOME/opened" 2>&1)"; FAILS=$((FAILS+1)); fi
  ev "$X.menu.close(); 'ok'" >/dev/null

  # The Activities search, asked through the shell as a user would type.
  D="Main.overview.searchController._searchResults._providers.find(p => p.id === 'org.gahshomar.Gahshomar.desktop')?.display"
  R="$D?._content?.get_children()[0]?.metaInfo"   # its first result
  search() { # search NAME TEXT EXPECTED-FIRST-RESULT
    ev "Main.overview.searchEntry.set_text(''); 'ok'" >/dev/null
    ev "Main.overview.searchEntry.set_text('$2'); 'ok'" >/dev/null
    for _ in $(seq 50); do [ "$(ev "$D?.visible && $R?.name === '$3'" 2>/dev/null)" = true ] && break; sleep 0.1; done
    check "search: $2" "$D?.visible && $R?.name === '$3'"
    check "search: $2 has its day as the icon" "$R.createIcon(24).gicon !== null"
    shot "$1"
  }
  ev 'Main.overview.show(); "ok"' >/dev/null
  sleep 1
  search en-search yalda 'Yalda night'
  search en-search-date 1405/10/11 'Friday January 1, 2027'
  search en-search-gregorian 2026-12-21 'Monday 30 Azar 1405'
  search en-search-event سارا 'تولد سارا'
  echo '{"lang":"fa"}' > "$GAHSHOMAR_HOME/prefs.json"
  sleep 2.5
  search fa-search یلدا 'شب یلدا'
  search fa-search-gregorian 2026-12-21 'دوشنبه ۳۰ آذر ۱۴۰۵'
  search fa-search-event سارا 'تولد سارا'
  ev 'Main.overview.searchEntry.set_text(""); Main.overview.hide(); "ok"' >/dev/null

  # The app as a Flatpak: its service has a home of its own, whose settings file the shell
  # cannot read. The top bar follows that service's settings, and a change of them.
  kill $SVC_PID
  for _ in $(seq 50); do gdbus introspect --session -d org.gahshomar.Gahshomar.Service -o /org/gahshomar/Gahshomar/Service >/dev/null 2>&1 || break; sleep 0.1; done
  EN_NUMERIC=$(GAHSHOMAR_HOME=$(mktemp -d) "$CLI" --lang en panel --style numeric)
  FA_DATE=$(GAHSHOMAR_HOME=$(mktemp -d) "$CLI" --lang fa panel --style date)
  mkdir -p "$HOME/flatpak"
  echo '{"lang":"en","panelStyle":"numeric"}' > "$HOME/flatpak/prefs.json"
  GAHSHOMAR_HOME="$HOME/flatpak" "$APP/bin/gahshomar" service & SVC_PID=$!
  label_is() { for _ in $(seq 80); do [ "$(ev "$X._label.text === '$1'" 2>/dev/null)" = true ] && break; sleep 0.1; done; }
  label_is "$EN_NUMERIC"
  check "the top bar follows the settings of an app in another home (a Flatpak)" "$X._label.text === '$EN_NUMERIC'"
  echo '{"lang":"fa","panelStyle":"date"}' > "$HOME/flatpak/prefs.json"
  label_is "$FA_DATE"
  check "and a change of them" "$X._label.text === '$FA_DATE'"
  ev "$X.menu.open(); 'ok'" >/dev/null
  sleep 1
  check "its menu is in that language" "$X._box.get_text_direction() === 2 && $X._todayBtn.label === 'امروز'"
  shot fa-flatpak-settings
  ev "$X.menu.close(); 'ok'" >/dev/null
fi
check "extension had no errors" "Main.extensionManager.lookup('gahshomar@gahshomar.org').error === ''"
if grep -iE "gahshomar.*(error|exception)|JS ERROR" "$OUT/shell.log" \
   || grep -A4 -E "Gjs-(WARNING|CRITICAL)" "$OUT/shell.log" | grep -q "gahshomar@gahshomar.org"; then echo "FAIL: errors in the shell log"; FAILS=$((FAILS+1)); fi
# A short film of the pictures, 2 s each.
if command -v ffmpeg >/dev/null; then
  ffmpeg -loglevel error -y -framerate 0.5 -pattern_type glob -i "$OUT/[0-9]*.png" -vf "scale=1280:-2,format=yuv420p" \
    -c:v libvpx-vp9 -b:v 0 -crf 36 -r 15 "$OUT/gnome-shell.webm" || true
fi
echo "$FAILS problem(s)"
[ "$FAILS" = 0 ]
