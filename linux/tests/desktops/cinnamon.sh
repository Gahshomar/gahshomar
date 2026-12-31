#!/usr/bin/env bash
# Film: Cinnamon. Gahshomar's panel applet shows today's Persian month over its day; clicking it
# opens the month, and from there the GTK app. See lib.sh for how to run it.
. "$(dirname "$0")/lib.sh"
mkdir -p /run/dbus
[ -S /run/dbus/system_bus_socket ] || dbus-daemon --system --fork
start_x
. "$(dirname "$0")/cinnamon-config.inc"
bg cinnamon
A="imports.ui.appletManager.getRunningInstancesForUuid('gahshomar@gahshomar.org')[0]"
ev() { gdbus call --session -d org.Cinnamon -o /org/Cinnamon -m org.Cinnamon.Eval "$1" 2>/dev/null || true; }
for _ in $(seq 150); do case "$(ev "!!$A?._today")" in *true*) break ;; esac; sleep 0.2; done
bg gahshomar tray   # what /etc/xdg/autostart/gahshomar-tray.desktop starts: it steps aside
sleep 3
# Clicks the middle of something in the shell, found by its place in the applet.
press() { # JS-ACTOR [BUTTON]
  local x y
  read -r x y < <(ev "(() => { const a = $1, [x, y] = a.get_transformed_position(), [w, h] = a.get_transformed_size(); return Math.round(x + w / 2) + ' ' + Math.round(y + h / 2); })()" | grep -oE '[0-9]+ [0-9]+')
  click "$x" "$y" "${2:-1}"
}
still panel
film_x
sleep 0.5
step "Cinnamon: the panel shows today's Persian month and day, beside the desktop's own clock" "Cinnamon: روز و ماه شمسی امروز در پنل، کنار ساعت خود میزکار"
sleep 3.5
step "Pointing at it shows the whole date" "با بردن موشواره روی آن، تاریخ کامل دیده می‌شود"
read -r IX IY < <(ev "(() => { const a = $A.actor, [x, y] = a.get_transformed_position(), [w, h] = a.get_transformed_size(); return Math.round(x + w / 2) + ' ' + Math.round(y + h / 2); })()" | grep -oE '[0-9]+ [0-9]+')
hover "$IX" "$IY"
sleep 3
still tooltip
step "Clicking it opens the month, your own events and what's coming" "با زدن آن، ماه و رویدادهای خودتان و آنچه در پیش است باز می‌شود"
press "$A.actor"
sleep 3.5
still menu
step "The month button shows all twelve months" "دکمهٔ ماه هر دوازده ماه را نشان می‌دهد"
press "$A._monthButton"
sleep 3
still months
press "$A._monthButton"
sleep 0.7
step "The same day in the Gregorian month, and back" "همان روز در ماه میلادی، و برگشت"
press "$A._switch.gregorian"
sleep 3
still gregorian
press "$A._switch.persian"
sleep 1.5
step "Open Gahshomar starts the app (the GTK app on Cinnamon)" "«باز کردن گاه‌شمار» برنامه را باز می‌کند (برنامهٔ GTK در Cinnamon)"
press "$A.menu._getMenuItems().slice(-2)[0].actor"
read -r WX WY WW WH < <(win_geom gahshomar)
sleep 3
which_ui
still app
step "It opens on today, with the user's own event and the cultural occasions" "روی امروز باز می‌شود، با رویداد خود کاربر و مناسبت‌ها"
sleep 4
key ctrl+q
sleep 1
step "Right-clicking the date has the app's settings" "راست‌کلیک روی تاریخ، تنظیمات برنامه را هم دارد"
press "$A.actor" 3
sleep 3
still context-menu
key Escape
sleep 1
step "Cinnamon: the date in the panel, the month a click away, and the app" "Cinnamon: تاریخ در پنل، ماه با یک کلیک، و برنامه"
sleep 2.5
stop_film
