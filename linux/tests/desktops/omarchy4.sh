#!/usr/bin/env bash
# Film: Omarchy 4. Gahshomar's plugin shows today's Persian date after the clock on Omarchy's
# own bar; clicking it opens the month, and from there the GTK app. See lib.sh for how to run it.
. "$(dirname "$0")/lib.sh"
start_x
. "$(dirname "$0")/omarchy4-config.inc"
WLR_BACKENDS=x11 WLR_RENDERER=pixman bg labwc
on_wayland
wlr-randr --output X11-1 --custom-mode "${W}x$H"
bg swaybg -c "$([ "$THEME" = dark ] && echo '#2b3440' || echo '#c3cbd8')"
bg omarchy4
sleep 7
hover 640 740
still bar
film_x
sleep 0.5
step "Omarchy 4: today's Persian date after the clock on its bar" "Omarchy 4: تاریخ شمسی امروز پس از ساعت در نوار آن"
sleep 3.5
# On the date whatever the weekday in the clock before it and the length of the month's name.
DATE=$((W / 2 + 57))
step "Clicking the date opens the month, your own events and what's coming" "با زدن تاریخ، ماه و رویدادهای خودتان و آنچه در پیش است باز می‌شود"
click "$DATE" 13
sleep 0.7
hover 640 740
sleep 3
still month
# The month is 408 wide, in the middle, 31 down. Places from its start edge (the left in
# English, the right in Persian); the Persian letters are taller, and a long date has two lines.
at() { if [ "$LANGC" = fa ]; then echo $((W / 2 + 204 - $1)); else echo $((W / 2 - 204 + $1)); fi; }
DOWN=0
if [ "$LANGC" = fa ]; then DOWN=13; elif [ "$(jq_ "len(long)")" -gt 22 ]; then DOWN=37; fi
low() { echo $((31 + DOWN + $1)); }
step "The month button shows all twelve months" "دکمهٔ ماه هر دوازده ماه را نشان می‌دهد"
click "$(at 150)" "$(low 127)"
sleep 3
still months
key Escape
sleep 0.7
step "The same day in the Gregorian month, and back" "همان روز در ماه میلادی، و برگشت"
click "$(at 110)" "$(low 90)"
sleep 3
still gregorian
click "$(at 50)" "$(low 90)"
sleep 1.5
step "The arrow keys pick another day; its Persian date is on top" "کلیدهای جهت‌نما روز دیگری را برمی‌گزینند؛ تاریخ شمسی آن در بالاست"
key Down
sleep 1
key Up
sleep 1
key t
sleep 1.5
step "Open Gahshomar starts the app (the GTK app on Omarchy)" "«باز کردن گاه‌شمار» برنامه را باز می‌کند (برنامهٔ GTK در Omarchy)"
# The menu is at the month's end, which depends on how much is coming up.
f=$(mktemp --suffix .png); shot_root "$f"
END=$(python3 - "$f" "$W" <<'PY'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert('RGB'); x = int(sys.argv[2]) // 2
desk = im.getpixel((100, 500))
print(next(y for y in range(400, im.height) if im.getpixel((x, y)) == desk))
PY
)
click "$(at 60)" $((END - 60))
for _ in $(seq 100); do pgrep -x gahshomar-gtk >/dev/null && break; sleep 0.1; done
hover 640 780
sleep 3
which_ui
still app
step "It opens on today, with the user's own event and the cultural occasions" "روی امروز باز می‌شود، با رویداد خود کاربر و مناسبت‌ها"
sleep 4
key ctrl+q
sleep 1
step "Omarchy 4: the date on the bar, the month a click away, and the app" "Omarchy 4: تاریخ در نوار، ماه با یک کلیک، و برنامه"
sleep 2.5
stop_film
