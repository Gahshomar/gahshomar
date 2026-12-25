# Budgie on labwc: its menu, the tray, the date (Gahshomar's applet) and the clock on a
# panel at the bottom. Sourced by budgie.sh and linux/try/session.sh; needs THEME, XDG_*.
export XDG_CURRENT_DESKTOP=Budgie XDG_SESSION_DESKTOP=budgie-desktop XDG_SESSION_TYPE=wayland
export XDG_DATA_DIRS=/usr/share/budgie-desktop:/usr/local/share:/usr/share
C=$XDG_CONFIG_HOME/budgie-desktop/labwc
mkdir -p "$C"
cp /usr/share/budgie-desktop/labwc/{rc.xml,menu.xml} "$C/"
# Budgie reads its first layout from here only.
AS_ROOT=$([ "$(id -u)" = 0 ] || echo sudo)
$AS_ROOT mkdir -p /etc/budgie-desktop
$AS_ROOT tee /etc/budgie-desktop/panel.ini >/dev/null <<INI
[Panels]
Panels=Panel

[Panel]
Children=${BUDGIE_APPLETS:-Menu;Tasks;Tray;Gahshomar;Clock;}
Position=Bottom

[Menu]
ID=Budgie Menu
Module=budgiemenuapplet.so

[Tasks]
ID=Icon Task List
Module=icontasklistapplet.so

[Tray]
ID=System Tray
Module=trayapplet.so
Alignment=end

[Gahshomar]
ID=Gahshomar Persian Calendar
Module=gahshomar-applet-budgie.so
Alignment=end

[Clock]
ID=Clock
Module=clockapplet.so
Alignment=end
INI
gsettings set com.solus-project.budgie-panel dark-theme "$([ "$THEME" = dark ] && echo true || echo false)"
gsettings set org.gnome.desktop.interface color-scheme "$([ "$THEME" = dark ] && echo prefer-dark || echo default)"
