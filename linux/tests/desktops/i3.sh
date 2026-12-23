#!/usr/bin/env bash
# Film: i3 with Polybar (top: `gahshomar panel --watch` and the tray) and i3bar with
# i3blocks (bottom: `gahshomar panel --format i3blocks`). Clicking either date opens
# the GTK app. Polybar does not join Persian letters, so in Persian it shows the
# numeric style (see linux/README.md). Neither bar has a StatusNotifierItem tray,
# so the tray icon is filmed on Xfce and Sway. See lib.sh for how to run it.
. "$(dirname "$0")/lib.sh"
C=$XDG_CONFIG_HOME
mkdir -p "$C/i3" "$C/polybar" "$C/i3blocks"
if [ "$THEME" = dark ]; then BAR_BG='#1e1e2e' BAR_FG='#e6e6e6'; else BAR_BG='#f6f5f4' BAR_FG='#241f31'; fi
cat > "$C/i3/config" <<CFG
font pango:Noto Sans, Vazirmatn 11
default_border pixel 1
focus_follows_mouse no
bar {
  position bottom
  status_command i3blocks -c ~/.config/i3blocks/config
  tray_output none
  colors {
    background $BAR_BG
    statusline $BAR_FG
  }
}
CFG
cat > "$C/i3blocks/config" <<'CFG'
separator=false
separator_block_width=40
[gahshomar]
command=[ -n "$button" ] && (gahshomar open >/dev/null 2>&1 &); gahshomar panel --format i3blocks
interval=60
[clock]
command=LC_ALL=C date '+%a %d %b  %H:%M'
interval=5
CFG
cat > "$C/polybar/config.ini" <<CFG
[bar/top]
width = 100%
height = 30
background = $BAR_BG
foreground = $BAR_FG
font-0 = Noto Sans:size=11;3
font-1 = Vazirmatn:size=11;3
padding = 2
module-margin = 2
modules-left = gahshomar
modules-right = clock
wm-restack = i3

[module/gahshomar]
type = custom/script
exec = gahshomar panel --watch \$GAHSHOMAR_POLYBAR_STYLE
tail = true
click-left = gahshomar open

[module/clock]
type = internal/date
interval = 5
date = %a %d %b  %H:%M
CFG
start_x
export XDG_CURRENT_DESKTOP=i3
bg i3
sleep 2
xsetroot -solid "#3d4a5c"   # i3 draws no wallpaper (and clears it at start): a plain one, not black
if [ "$LANGC" = fa ]; then export GAHSHOMAR_POLYBAR_STYLE="--style numeric"; else export GAHSHOMAR_POLYBAR_STYLE=; fi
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
