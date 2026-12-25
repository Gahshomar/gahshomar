# LXQt: its menu, windows, the tray, the date (Gahshomar's plugin) and the clock on a panel
# at the bottom. Sourced by lxqt.sh and linux/try/session.sh; needs THEME, XDG_CONFIG_HOME.
export XDG_CURRENT_DESKTOP=LXQt XDG_SESSION_DESKTOP=lxqt
export QT_QPA_PLATFORMTHEME=lxqt
export XDG_CONFIG_DIRS=/etc/xdg:/usr/share
mkdir -p "$XDG_CONFIG_HOME/lxqt"
LXQT_THEME=$([ "$THEME" = dark ] && echo dark || echo light)
{
  printf '[General]\ntheme=%s\nicon_theme=%s\n\n[Qt]\nstyle=Fusion\n\n' "$LXQT_THEME" "$([ "$THEME" = dark ] && echo breeze-dark || echo breeze)"
  # LXQt's own colours for the theme.
  cat "/usr/share/lxqt/palettes/${LXQT_THEME^}"
} > "$XDG_CONFIG_HOME/lxqt/lxqt.conf"
cat > "$XDG_CONFIG_HOME/lxqt/panel.conf" <<CONF
panels=panel1

[panel1]
plugins=${LXQT_PLUGINS:-fancymenu,taskbar,statusnotifier,gahshomar,worldclock}
position=${LXQT_EDGE:-Bottom}
desktop=0

[fancymenu]
type=fancymenu
alignment=Left

[taskbar]
type=taskbar
buttonWidth=220

[statusnotifier]
type=statusnotifier
alignment=Right

[gahshomar]
type=gahshomar
alignment=Right

[worldclock]
type=worldclock
alignment=Right
CONF
