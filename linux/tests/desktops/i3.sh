#!/usr/bin/env bash
# Film: i3 with Polybar (top: `gahshomar panel --watch` and the tray) and i3bar with
# i3blocks (bottom: `gahshomar panel --format i3blocks`). Clicking either date opens
# the GTK app. Polybar does not join Persian letters, so in Persian it shows the
# numeric style (see linux/README.md). Neither bar has a StatusNotifierItem tray,
# so the tray icon is filmed on Xfce and Sway. See lib.sh for how to run it.
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/i3-config.inc"
start_x
export XDG_CURRENT_DESKTOP=i3
bg i3
sleep 2
xsetroot -solid "#3d4a5c"   # i3 draws no wallpaper (and clears it at start): a plain one, not black
bg polybar top
sleep 2
sleep 2
still bars
mid() { echo $(( (${1%:*} + ${1#*:}) / 2 )); }
read -r -a TOP <<< "$(bar_items 0 30 14)"
read -r -a BOTTOM <<< "$(bar_items $((H - 20)) "$H" 14)"
echo "polybar: ${TOP[*]}  i3bar: ${BOTTOM[*]}"
PDATE=${TOP[0]} BDATE=${BOTTOM[$((${#BOTTOM[@]} - 2))]}
film_x
sleep 0.5
step "i3: Polybar at the top and i3blocks at the bottom show today's Persian date" "i3: تاریخ شمسی امروز در Polybar (بالا، به شکل عددی) و i3blocks (پایین)"
sleep 4
step "Clicking the date in Polybar opens Gahshomar (the GTK app)" "با زدن تاریخ در Polybar، گاه‌شمار باز می‌شود (برنامهٔ GTK)"
click "$(mid "$PDATE")" 15
win_geom gahshomar >/dev/null
sleep 3
which_ui
still app
sleep 1.5
key ctrl+q
sleep 1
step "Clicking the date in i3blocks opens the app too" "زدن تاریخ در i3blocks هم برنامه را باز می‌کند"
click "$(mid "$BDATE")" $((H - 10))
win_geom gahshomar >/dev/null
sleep 4
key ctrl+q
sleep 1
step "i3: the date in both bars, and the app a click away" "i3: تاریخ در هر دو نوار، و برنامه با یک کلیک"
sleep 2.5
stop_film
