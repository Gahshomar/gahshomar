#!/usr/bin/env bash
# Film: Sway with Waybar, set up the way Omarchy does it: the `custom/gahshomar`
# module from linux/README.md beside the clock, and Waybar's tray with
# `gahshomar tray`. Clicking the date opens the GTK app. See lib.sh for how to run it.
. "$(dirname "$0")/lib.sh"
C=$XDG_CONFIG_HOME
mkdir -p "$C/sway" "$C/waybar"
cat > "$C/sway/config" <<CFG
output X11-1 resolution ${W}x${H} bg #3d4a5c solid_color
default_border pixel 2
bar swaybar_command waybar
seat seat0 hide_cursor 0
CFG
cat > "$C/waybar/config.jsonc" <<'CFG'
{
  "layer": "top",
  "position": "top",
  "height": 30,
  "modules-left": ["sway/workspaces"],
  "modules-center": ["clock", "custom/gahshomar"],
  "modules-right": ["tray"],
  "clock": { "format": "{:%a %d %b  %H:%M}", "locale": "C" },
  "tray": { "icon-size": 18, "spacing": 10 },
  "custom/gahshomar": {
    "exec": "gahshomar panel --format waybar --watch",
    "return-type": "json",
    "on-click": "gahshomar open"
  }
}
CFG
if [ "$THEME" = dark ]; then BAR_BG='#1e1e2e' BAR_FG='#e6e6e6'; else BAR_BG='#f6f5f4' BAR_FG='#241f31'; fi
cat > "$C/waybar/style.css" <<CSS
* { font-family: "Noto Sans", Vazirmatn; font-size: 14px; }
window#waybar { background: $BAR_BG; color: $BAR_FG; }
#clock, #custom-gahshomar, #tray { padding: 0 14px; }
CSS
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
