#!/usr/bin/env bash
# Film: LXQt. Gahshomar's panel plugin shows today's Persian date; clicking it opens the
# month, and from there the GTK app. See lib.sh for how to run it.
. "$(dirname "$0")/lib.sh"
start_x
. "$(dirname "$0")/lxqt-config.inc"
bg openbox
xsetroot -solid "$([ "$THEME" = dark ] && echo '#2b3440' || echo '#8fa3b8')"
sleep 1
bg lxqt-panel
sleep 5
bg gahshomar tray   # what /etc/xdg/autostart/gahshomar-tray.desktop starts: it steps aside
sleep 2
still panel
film_x
sleep 0.5
step "LXQt: the panel shows today's Persian date, beside the desktop's own clock" "LXQt: تاریخ شمسی امروز در پنل، کنار ساعت خود میزکار"
sleep 3.5
# The clock is at the panel's end and the date beside it.
if [ "$LANGC" = fa ]; then DATE=90; else DATE=$((W - 90)); fi
popup_geom() { sleep 0.5; eval "$(xdotool getwindowgeometry --shell "$(xdotool search --onlyvisible --name '^Gahshomar Persian Calendar$' | tail -1)")"; echo "$X $Y $WIDTH $HEIGHT"; }
step "Clicking the date opens the month, your own events and what's coming" "با زدن تاریخ، ماه و رویدادهای خودتان و آنچه در پیش است باز می‌شود"
click "$DATE" $((H - 16))
read -r PX PY PW PH < <(popup_geom)
sleep 3.5
still popup
# Places in the popup, from its start edge (the left in English, the right in Persian).
# Vazirmatn's lines are taller.
if [ "$LANGC" = fa ]; then SWITCH=101 PICK=138 GREG=185; else SWITCH=85 PICK=120 GREG=160; fi
at() { if [ "$LANGC" = fa ]; then echo $((PX + PW - $1)); else echo $((PX + $1)); fi; }
step "The month button shows all twelve months" "دکمهٔ ماه هر دوازده ماه را نشان می‌دهد"
click "$(at 90)" $((PY + PICK))
sleep 3
still months
key Escape
sleep 0.7
step "The same day in the Gregorian month, and back" "همان روز در ماه میلادی، و برگشت"
click "$(at $GREG)" $((PY + SWITCH))
sleep 3
still gregorian
click "$(at 60)" $((PY + SWITCH))
sleep 1.5
key Escape
sleep 0.7
step "Open Gahshomar starts the app (the GTK app on LXQt)" "«باز کردن گاه‌شمار» برنامه را باز می‌کند (برنامهٔ GTK در LXQt)"
click "$DATE" $((H - 16))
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
step "Right-clicking the date has the app's settings, under Configure" "راست‌کلیک روی تاریخ، تنظیمات برنامه را هم دارد"
click "$DATE" $((H - 16)) 3
sleep 3
still context-menu
key Escape
sleep 1
step "LXQt: the date in the panel, the month a click away, and the app" "LXQt: تاریخ در پنل، ماه با یک کلیک، و برنامه"
sleep 2.5
stop_film
