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
DATE=$(date_x $((H - 26)) $((H - 10)))
# The month is the panel's own, no window to ask for: its place, as "x y w h" down to the panel,
# is what differs from the picture of the desktop without it (waits up to 10 s).
month_geom() {
  local f x y w h end=$((SECONDS + 10)); f=$(mktemp --suffix .png)
  while [ "$SECONDS" -le "$end" ]; do
    sleep 0.2
    shot_root "$f"
    read -r x y w h < <(python3 - "$OUT/$NAME-panel.png" "$f" $((H - 48)) <<'PY'
import sys
from PIL import Image, ImageChops
a, b = (Image.open(p).convert('RGB') for p in sys.argv[1:3]); w, h = a.width, int(sys.argv[3])
r, g, b = ImageChops.difference(a, b).crop((0, 0, w, h)).split()
d = ImageChops.lighter(ImageChops.lighter(r, g), b).point(lambda v: v > 24).tobytes()
cols = [x for x in range(w) if sum(d[x::w]) > 200]
rows = [y for y in range(h) if sum(d[y * w:(y + 1) * w]) > 150]
print(*(cols[0], rows[0], cols[-1] + 1 - cols[0], h - rows[0]) if cols and rows else (0, 0, 0, 0))
PY
)
    [ "${w:-0}" -ge 250 ] && [ "$h" -ge 400 ] && { rm -f "$f"; echo "$x $y $w $h"; return 0; }
  done
  rm -f "$f"
  echo "FAIL: the month is not open: nothing new on the screen within 10 s of the click" >&2
  return 1
}
step "Clicking the date opens the month, your own events and what's coming" "با زدن تاریخ، ماه و رویدادهای خودتان و آنچه در پیش است باز می‌شود"
click "$DATE" $((H - 18))
read -r PX PY PW PH < <(month_geom)
sleep 3
still popup
# Places in the popup, from its start edge (the left in English, the right in Persian) and its top.
# Vazirmatn's lines are taller.
if [ "$LANGC" = fa ]; then SWITCH=89 PICK=129 GREG=168; else SWITCH=78 PICK=118 GREG=187; fi
at() { if [ "$LANGC" = fa ]; then echo $((PX + PW - $1)); else echo $((PX + $1)); fi; }
step "The month button shows all twelve months" "دکمهٔ ماه هر دوازده ماه را نشان می‌دهد"
click "$(at 80)" $((PY + PICK))
sleep 3
still months
key Escape
sleep 0.7
step "The same day in the Gregorian month, and back" "همان روز در ماه میلادی، و برگشت"
click "$(at $GREG)" $((PY + SWITCH))
sleep 3
still gregorian
# The month stands on the panel, so its top moves with the number of weeks.
read -r PX PY PW PH < <(month_geom)
click "$(at 75)" $((PY + SWITCH))
sleep 1.5
key Escape
sleep 0.7
step "Open Gahshomar starts the app (the GTK app on Budgie)" "«باز کردن گاه‌شمار» برنامه را باز می‌کند (برنامهٔ GTK در Budgie)"
click "$DATE" $((H - 18))
sleep 1.5
read -r PX PY PW PH < <(month_geom)
click "$(at 60)" $((H - 112))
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
