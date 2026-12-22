#!/usr/bin/env bash
# Film: Xfce. The panel shows today's Persian date through Generic Monitor (genmon)
# running `gahshomar panel --format genmon`, and the tray icon; clicking the date
# opens the GTK app. See lib.sh for how to run it.
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/xfce-panel.inc"
bg gahshomar tray   # what /etc/xdg/autostart/gahshomar-tray.desktop starts on Xfce
sleep 3
still panel
film_x
sleep 0.5
step "Xfce: the panel shows today's Persian date, beside the desktop's own clock" "Xfce: تاریخ شمسی امروز در پنل، کنار ساعت خود میزکار"
sleep 3.5
# Left to right: the tray icon, the date (genmon), the clock (spacers keep them apart).
read -r -a ITEMS <<< "$(bar_items 0 32 9)"
echo "panel items: ${ITEMS[*]}"
n=${#ITEMS[@]}
TRAY=${ITEMS[$((n-3))]} DATE=${ITEMS[$((n-2))]}
mid() { echo $(( (${1%:*} + ${1#*:}) / 2 )); }
step "Pointing at the date: the weekday, the Gregorian date and what's coming" "نشانگر روی تاریخ: روز هفته، تاریخ میلادی و آنچه در پیش است"
hover "$(mid "$DATE")" 16
sleep 4
still tooltip
step "The tray icon shows today's day number; its menu lists what's coming" "نماد سینی سیستم شمارهٔ روز را نشان می‌دهد؛ منوی آن آنچه در پیش است را دارد"
click "$(mid "$TRAY")" 16 3
sleep 4
still tray-menu
key Escape
sleep 1
step "Clicking the date opens the Gahshomar app (the GTK app on Xfce)" "با زدن تاریخ، برنامهٔ گاه‌شمار باز می‌شود (برنامهٔ GTK در Xfce)"
click "$(mid "$DATE")" 16
read -r WX WY WW WH < <(win_geom gahshomar)
sleep 3
which_ui
still app
step "It opens on today, with the user's own event and the cultural occasions" "روی امروز باز می‌شود، با رویداد خود کاربر و مناسبت‌ها"
sleep 4
key ctrl+q
sleep 1
step "Xfce: date in the panel, tray icon, and the app a click away" "Xfce: تاریخ در پنل، نماد سینی سیستم، و برنامه با یک کلیک"
sleep 2.5
stop_film
