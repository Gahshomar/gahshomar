#!/usr/bin/env bash
# Film: COSMIC. Gahshomar's panel applet shows today's Persian date; clicking it opens the
# month, and from there the GTK app. See lib.sh for how to run it.
. "$(dirname "$0")/lib.sh"
mkdir -p /run/dbus
[ -S /run/dbus/system_bus_socket ] || dbus-daemon --system --fork
start_x
. "$(dirname "$0")/cosmic-config.inc"
WLR_BACKENDS=x11 WLR_RENDERER=pixman bg labwc
on_wayland
wlr-randr --output X11-1 --custom-mode "${W}x$H"
bg swaybg -c "$([ "$THEME" = dark ] && echo '#2b3440' || echo '#8fa3b8')"
bg cosmic-panel
sleep 7
hover 640 500
still panel
film_x
sleep 0.5
step "COSMIC: today's Persian date at the end of the panel; the desktop's own clock is in the middle" "COSMIC: تاریخ شمسی امروز در انتهای پنل؛ ساعت خود میزکار در وسط است"
sleep 3.5
# The date ends 53 from the screen's edge; the shortest (۱ آذر) is about 22 wide.
DATE=$((W - 62))
step "Clicking the date opens the month, your own events and what's coming" "با زدن تاریخ، ماه و رویدادهای خودتان و آنچه در پیش است باز می‌شود"
click "$DATE" 16
sleep 3.5
still popup
# The popup is 360 wide, at the end of the screen, 36 down. Places from its start edge
# (the left in English, the right in Persian).
at() { if [ "$LANGC" = fa ]; then echo $((W - $1)); else echo $((W - 360 + $1)); fi; }
step "The month button shows all twelve months" "دکمهٔ ماه هر دوازده ماه را نشان می‌دهد"
click "$(at 119)" 171
sleep 3
still months
key Escape
sleep 0.7
step "The same day in the Gregorian month, and back" "همان روز در ماه میلادی، و برگشت"
click "$(at 200)" 131
sleep 3
still gregorian
click "$(at 80)" 131
sleep 1.5
key Escape
sleep 0.7
step "Open Gahshomar starts the app (the GTK app on COSMIC)" "«باز کردن گاه‌شمار» برنامه را باز می‌کند (برنامهٔ GTK در COSMIC)"
click "$DATE" 16
sleep 1.5
# The menu is at the popup's end, which depends on how many weeks the month has.
f=$(mktemp --suffix .png); shot_root "$f"
END=$(python3 - "$f" "$W" <<'PY'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert('RGB'); x = int(sys.argv[2]) - 180
desk = im.getpixel((100, 500))
print(next(y for y in range(400, im.height) if im.getpixel((x, y)) == desk))
PY
)
click "$(at 60)" $((END - 63))
for _ in $(seq 100); do pgrep -x gahshomar-gtk >/dev/null && break; sleep 0.1; done
hover 640 560
sleep 3
which_ui
still app
step "It opens on today, with the user's own event and the cultural occasions" "روی امروز باز می‌شود، با رویداد خود کاربر و مناسبت‌ها"
sleep 4
key ctrl+q
sleep 1
step "COSMIC: the date in the panel, the month a click away, and the app" "COSMIC: تاریخ در پنل، ماه با یک کلیک، و برنامه"
sleep 2.5
stop_film
