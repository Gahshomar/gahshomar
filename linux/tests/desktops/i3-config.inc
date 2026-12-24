# i3 with Polybar and i3blocks. Sourced by i3.sh and linux/try/session.sh; needs THEME,
# LANGC and XDG_CONFIG_HOME.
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
if [ "$LANGC" = fa ]; then export GAHSHOMAR_POLYBAR_STYLE="--style numeric"; else export GAHSHOMAR_POLYBAR_STYLE=; fi
