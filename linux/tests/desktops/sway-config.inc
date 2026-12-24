# Sway with Waybar as Omarchy sets it up. Sourced by sway.sh and linux/try/session.sh;
# needs THEME, W, H and XDG_CONFIG_HOME.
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
