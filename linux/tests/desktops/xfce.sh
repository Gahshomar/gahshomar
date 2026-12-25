#!/usr/bin/env bash
# Film: Xfce. Gahshomar's panel plugin shows today's Persian date; clicking it opens the
# month, and from there the GTK app. The tray icon is there too. See lib.sh for how to
# run it. (XFCE_DATE=genmon shows the date through Generic Monitor instead.)
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/xfce-panel.inc"
bg gahshomar tray   # what /etc/xdg/autostart/gahshomar-tray.desktop starts on Xfce
sleep 3
still panel
film_x
sleep 0.5
step "Xfce: the panel shows today's Persian date, beside the desktop's own clock" "Xfce: تاریخ شمسی امروز در پنل، کنار ساعت خود میزکار"
sleep 3.5
# Left to right: the tray icon, the date (the plugin), the clock (spacers keep them apart).
read -r -a ITEMS <<< "$(bar_items 0 32 9)"
echo "panel items: ${ITEMS[*]}"
n=${#ITEMS[@]}
TRAY=${ITEMS[$((n-3))]} DATE=${ITEMS[$((n-2))]}
popup_geom() { sleep 0.5; eval "$(xdotool getwindowgeometry --shell "$(xdotool search --onlyvisible --name '^Gahshomar Persian Calendar$' | tail -1)")"; echo "$X $Y $WIDTH $HEIGHT"; }
mid() { echo $(( (${1%:*} + ${1#*:}) / 2 )); }
step "Clicking the date opens the month, your own events and what's coming" "با زدن تاریخ، ماه و رویدادهای خودتان و آنچه در پیش است باز می‌شود"
click "$(mid "$DATE")" 16
read -r PX PY PW PH < <(popup_geom)
sleep 3.5
still popup
# Places in the popup, from its start edge (the left in English, the right in Persian).
at() { if [ "$LANGC" = fa ]; then echo $((PX + PW - $1)); else echo $((PX + $1)); fi; }
step "The month button shows all twelve months" "دکمهٔ ماه هر دوازده ماه را نشان می‌دهد"
click "$(at 90)" $((PY + 120))
sleep 3
still months
key Escape
sleep 0.7
step "The same day in the Gregorian month, and back" "همان روز در ماه میلادی، و برگشت"
click "$(at 160)" $((PY + 85))
sleep 3
still gregorian
click "$(at 60)" $((PY + 85))
sleep 1.5
key Escape
sleep 0.7
step "The tray icon shows today's day number; its menu lists what's coming" "نماد سینی سیستم شمارهٔ روز را نشان می‌دهد؛ منوی آن آنچه در پیش است را دارد"
click "$(mid "$TRAY")" 16 3
sleep 4
still tray-menu
key Escape
sleep 1
step "Open Gahshomar starts the app (the GTK app on Xfce)" "«باز کردن گاه‌شمار» برنامه را باز می‌کند (برنامهٔ GTK در Xfce)"
click "$(mid "$DATE")" 16
sleep 1.5
read -r PX PY PW PH < <(popup_geom)
click "$(at 60)" $((PY + PH - 65))
read -r WX WY WW WH < <(win_geom gahshomar)
sleep 3
which_ui
still app
step "It opens on today, with the user's own event and the cultural occasions" "روی امروز باز می‌شود، با رویداد خود کاربر و مناسبت‌ها"
sleep 4
key ctrl+q
sleep 1
step "Xfce: the date in the panel, the month a click away, the tray icon and the app" "Xfce: تاریخ در پنل، ماه با یک کلیک، نماد سینی سیستم و برنامه"
sleep 2.5
stop_film
