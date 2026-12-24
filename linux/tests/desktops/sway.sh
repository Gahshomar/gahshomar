#!/usr/bin/env bash
# Film: Sway with Waybar, set up the way Omarchy does it: the `custom/gahshomar`
# module from linux/README.md beside the clock, and Waybar's tray with
# `gahshomar tray`. Clicking the date opens the GTK app. See lib.sh for how to run it.
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/sway-config.inc"
export XDG_CURRENT_DESKTOP=sway
start_sway "$C/sway/config"
sleep 4
bg gahshomar tray
sleep 4
still bar
mid() { echo $(( (${1%:*} + ${1#*:}) / 2 )); }
read -r -a ITEMS <<< "$(bar_items 0 30 20)"
echo "waybar: ${ITEMS[*]}"
n=${#ITEMS[@]}
DATE=${ITEMS[$((n-2))]} TRAY=${ITEMS[$((n-1))]}
# In Persian Waybar puts everything the other way round.
if [ "$LANGC" = fa ]; then DATE=${ITEMS[1]} TRAY=${ITEMS[0]}; fi
film_x
sleep 0.5
step "Sway with Waybar (as on Omarchy): today's Persian date beside the clock" "Sway با Waybar (مانند Omarchy): تاریخ شمسی امروز کنار ساعت"
sleep 4
step "Pointing at the date: the full date, the Gregorian date, the month and what's coming" "نشانگر روی تاریخ: تاریخ کامل، تاریخ میلادی و آنچه در پیش است"
hover "$(mid "$DATE")" 15
sleep 4
still tooltip
step "The tray icon shows today's day number; its menu lists what's coming" "نماد سینی سیستم شمارهٔ روز را نشان می‌دهد؛ منوی آن آنچه در پیش است را دارد"
click "$(mid "$TRAY")" 15 3
sleep 4
still tray-menu
key Escape
sleep 0.5
click 640 400
sleep 1
step "Clicking the date opens Gahshomar (the GTK app on Sway)" "با زدن تاریخ، گاه‌شمار باز می‌شود (برنامهٔ GTK در Sway)"
click "$(mid "$DATE")" 15
win_geom gahshomar >/dev/null
hover 640 560   # off the date, so its tooltip closes
sleep 3
which_ui
still app
sleep 2
key ctrl+q
sleep 1
step "Sway: the date in Waybar, the tray icon, and the app a click away" "Sway: تاریخ در Waybar، نماد سینی سیستم، و برنامه با یک کلیک"
sleep 2.5
stop_film
