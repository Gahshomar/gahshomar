#!/usr/bin/env bash
# Film: GNOME. The top-bar extension (today's Persian date, the month, occasions
# and the app's events), the app in the app grid, and the app itself. The
# extension on its own, without the app, is pictured by linux/tests/gnome-shell.sh. The headless shell has no mouse, so the steps are done
# through the shell's Eval, and the film is made of the shell's own screenshots
# (about 6 a second). See lib.sh for how to run it.
. "$(dirname "$0")/lib.sh"
EXT=gahshomar@gahshomar.org
if [ ! -S /run/dbus/system_bus_socket ]; then
  mkdir -p /run/dbus && dbus-daemon --system --fork
  rm -rf /run/systemd/seats   # no logind in a container: the shell uses its stand-in
fi
eval "$(dbus-launch --sh-syntax)"
PIDS+=("$DBUS_SESSION_BUS_PID")
export XDG_CURRENT_DESKTOP=GNOME XDG_SESSION_TYPE=wayland
gsettings set org.gnome.shell enabled-extensions "['$EXT']"
gsettings set org.gnome.shell disable-user-extensions false
gsettings set org.gnome.shell welcome-dialog-last-shown-version '999'
gsettings set org.gnome.desktop.interface clock-show-date true
# The shell follows the colour scheme.
if [ "$THEME" = dark ]; then gsettings set org.gnome.desktop.interface color-scheme prefer-dark
else gsettings set org.gnome.desktop.interface color-scheme prefer-light; fi
. "$(dirname "$0")/only-apps.inc"
only_apps org.gnome.
bg gnome-shell --headless --unsafe-mode --virtual-monitor "${W}x${H}" --wayland-display gs-film
ev() {
  local r
  r=$(gdbus call --session -d org.gnome.Shell -o /org/gnome/Shell -m org.gnome.Shell.Eval "$1")
  case "$r" in "(true,"*) ;; *) echo "Eval failed: $r" >&2; return 1 ;; esac
}
for _ in $(seq 150); do ev 'if (Main.layoutManager._startingUp) throw 1' 2>/dev/null && break; sleep 0.3; done
ev 'Main.overview.hide()'
# Running as root in a container: drop the shell's "privileged user" notice.
ev 'Main.messageTray.getSources().forEach(s => s.destroy())'
shot_root() {
  gdbus call --session -d org.gnome.Shell.Screenshot -o /org/gnome/Shell/Screenshot \
    -m org.gnome.Shell.Screenshot.Screenshot false false "$1" >/dev/null
}
FRAMES=$(mktemp -d)
film_x() {
  ( i=0; while :; do
      i=$((i + 1)); f=$(printf '%s/%06d.png' "$FRAMES" "$i")
      shot_root "$f" 2>/dev/null && echo "$(date +%s.%N) $f" >> "$FRAMES/list"
      sleep 0.08
    done ) & FILM=$!
  T0=$(date +%s.%N)
}
stop_film() {
  sleep 1.5
  kill "$FILM" 2>/dev/null || true; wait "$FILM" 2>/dev/null || true
  python3 - "$FRAMES/list" "$T0" > "$FRAMES/concat" <<'PY'
import sys
rows = [l.split() for l in open(sys.argv[1])]
for i, (t, f) in enumerate(rows):
    nxt = float(rows[i + 1][0]) if i + 1 < len(rows) else float(t) + 0.2
    print(f"file '{f}'\nduration {nxt - float(t):.3f}")
print(f"file '{rows[-1][1]}'")
PY
  # The first picture is taken a moment after T0: start the steps' clock there.
  FIRST=$(head -1 "$FRAMES/list" | cut -d' ' -f1)
  ffmpeg -loglevel error -y -f concat -safe 0 -i "$FRAMES/concat" -vf "fps=15,format=yuv420p" -c:v ffv1 "$OUT/$NAME.raw.mkv"
  (IFS=,; echo "[${STEPS[*]}]") | python3 -c '
import json, sys
shift = float(sys.argv[1]) - float(sys.argv[2])
print(json.dumps([{"t": max(0, round(s["t"] - shift, 2)), "text": s["text"]} for s in json.load(sys.stdin)], ensure_ascii=False))' "$FIRST" "$T0" > "$OUT/$NAME.steps.json"
  rm -rf "$FRAMES"
  echo "film: $OUT/$NAME.raw.mkv"
}
X="Main.panel.statusArea['$EXT']"
sleep 2
film_x
sleep 0.5
step "GNOME: the extension shows today's Persian date in the top bar, beside the clock" "گنوم: افزونه تاریخ شمسی امروز را در نوار بالا، کنار ساعت نشان می‌دهد"
sleep 4
step "Its menu: today, the Persian month, your own events and the occasions coming up" "منوی آن: امروز، ماه شمسی، رویدادهای خودتان و مناسبت‌های پیش رو"
ev "$X.menu.open()"
sleep 4.5
still menu
step "Switch to Gregorian, then back to today" "رفتن به میلادی و برگشت به امروز"
ev "$X._calButtons[1].emit('clicked', 1)"
sleep 2.5
ev "$X._todayBtn.emit('clicked', 1)"
ev "$X._calButtons[0].emit('clicked', 1)"
sleep 2
step "The month button opens all twelve months" "دکمهٔ ماه هر دوازده ماه را باز می‌کند"
ev "$X._monthBtn.emit('clicked', 1)"
sleep 3
ev "$X._monthBtn.emit('clicked', 1)"
ev "$X.menu.close()"
sleep 1
step "The Gahshomar app in the app grid" "برنامهٔ گاه‌شمار در فهرست برنامه‌ها"
ev 'Main.overview.showApps()'
sleep 4.5
still app-grid
step "Opening it: on GNOME, the GTK app" "باز کردن آن: در گنوم، برنامهٔ GTK"
ev "Shell.AppSystem.get_default().lookup_app('org.gahshomar.Gahshomar.desktop').activate()"
sleep 1
ev 'Main.overview.hide()'
for _ in $(seq 100); do ev "if (!global.display.focus_window?.get_wm_class()?.toLowerCase().includes('gahshomar')) throw 1" 2>/dev/null && break; sleep 0.1; done
sleep 3
which_ui
still app
sleep 2
step "Closing the app; the date stays in the top bar" "بستن برنامه؛ تاریخ در نوار بالا می‌ماند"
ev 'global.display.focus_window?.delete(global.get_current_time())'
sleep 2.5
step "Search in Activities finds your events, the occasions and typed dates" "جستجوی گنوم رویدادهای شما، مناسبت‌ها و تاریخ‌ها را پیدا می‌کند"
ev 'Main.overview.show()'
sleep 1
D="Main.overview.searchController._searchResults._providers.find(p => p.id === 'org.gahshomar.Gahshomar.desktop').display"
type_() { local i; for ((i = 1; i <= ${#1}; i++)); do ev "Main.overview.searchEntry.set_text('${1:0:i}')"; sleep 0.15; done; }
clear_() { ev "Main.overview.searchEntry.set_text('')"; sleep 0.5; }
if [ "$LANGC" = fa ]; then type_ سارا; else type_ sara; fi
sleep 2.5
still search-event
clear_
if [ "$LANGC" = fa ]; then type_ نوروز; else type_ nowruz; fi
sleep 2.5
still search
step "A Gregorian date is shown in Persian, a Persian one in Gregorian" "تاریخ میلادی به شمسی نشان داده می‌شود و تاریخ شمسی به میلادی"
clear_
type_ 2026-12-21
sleep 2.5
still search-gregorian
clear_
type_ 1405/10/11
sleep 2.5
still search-date
step "A result opens the app on its day" "هر نتیجه برنامه را روی همان روز باز می‌کند"
ev "$D._content.get_children()[0].activate()"
for _ in $(seq 100); do ev "if (!global.display.focus_window?.get_wm_class()?.toLowerCase().includes('gahshomar')) throw 1" 2>/dev/null && break; sleep 0.1; done
sleep 3.5
still search-opened
ev 'global.display.focus_window?.delete(global.get_current_time())'
sleep 1.5
step "GNOME: the date in the top bar, the month a click away, and the app" "گنوم: تاریخ در نوار بالا، ماه با یک کلیک، و برنامه"
sleep 2.5
stop_film
