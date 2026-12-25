#!/usr/bin/env bash
# Film: Budgie. Gahshomar's panel applet shows today's Persian date; clicking it opens the
# month, and from there the GTK app. See lib.sh for how to run it.
. "$(dirname "$0")/lib.sh"
mkdir -p /run/dbus
[ -S /run/dbus/system_bus_socket ] || dbus-daemon --system --fork
start_x
. "$(dirname "$0")/budgie-config.inc"
WLR_BACKENDS=x11 WLR_RENDERER=pixman bg labwc --config-dir "$C"
on_wayland
wlr-randr --output X11-1 --custom-mode "${W}x$H"
dbus-update-activation-environment --all
bg budgie-daemon
sleep 1
bg budgie-panel
sleep 6
bg gahshomar tray   # what /etc/xdg/autostart/gahshomar-tray.desktop starts: it steps aside
sleep 2
still panel
film_x
sleep 0.5
step "Budgie: the panel shows today's Persian date, beside the desktop's own clock" "Budgie: تاریخ شمسی امروز در پنل، کنار ساعت خود میزکار"
sleep 3.5
# The clock is at the panel's end and the date beside it.
if [ "$LANGC" = fa ]; then DATE=80; else DATE=$((W - 105)); fi
step "Clicking the date opens the month, your own events and what's coming" "با زدن تاریخ، ماه و رویدادهای خودتان و آنچه در پیش است باز می‌شود"
click "$DATE" $((H - 18))
sleep 3.5
still popup
# Places in the popup: the month button, the two calendars, Open Gahshomar.
if [ "$LANGC" = fa ]; then MONTH="250 293" GREG="155 256" PERS="250 256" OPEN="280 690"; else MONTH="1010 317" GREG="1110 277" PERS="995 277" OPEN="1010 687"; fi
step "The month button shows all twelve months" "دکمهٔ ماه هر دوازده ماه را نشان می‌دهد"
click $MONTH
sleep 3
still months
key Escape
sleep 0.7
step "The same day in the Gregorian month, and back" "همان روز در ماه میلادی، و برگشت"
click $GREG
sleep 3
still gregorian
click $PERS
sleep 1.5
key Escape
sleep 0.7
step "Open Gahshomar starts the app (the GTK app on Budgie)" "«باز کردن گاه‌شمار» برنامه را باز می‌کند (برنامهٔ GTK در Budgie)"
click "$DATE" $((H - 18))
sleep 1.5
click $OPEN
for _ in $(seq 100); do pgrep -x gahshomar-gtk >/dev/null && break; sleep 0.1; done
hover 640 560
sleep 3
which_ui
still app
step "It opens on today, with the user's own event and the cultural occasions" "روی امروز باز می‌شود، با رویداد خود کاربر و مناسبت‌ها"
sleep 4
key ctrl+q
sleep 1
step "Budgie: the date in the panel, the month a click away, and the app" "Budgie: تاریخ در پنل، ماه با یک کلیک، و برنامه"
sleep 2.5
stop_film
