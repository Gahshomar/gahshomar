# The MATE panel: its menu, the tray, the date (Gahshomar's applet) and the clock.
# Sourced by mate.sh and linux/try/session.sh, on the session's bus; needs THEME.
if [ "$THEME" = dark ]; then MATE_THEME=BlackMATE; else MATE_THEME=TraditionalOk; fi
dconf load /org/mate/ <<CONF
[desktop/interface]
gtk-theme='$MATE_THEME'
icon-theme='mate'

[marco/general]
theme='$MATE_THEME'

[panel/general]
toplevel-id-list=['top']
object-id-list=['menu', 'clock', 'gahshomar', 'tray']

[panel/toplevels/top]
expand=true
orientation='top'
size=28

[panel/objects/menu]
object-type='menu-bar'
toplevel-id='top'
position=0

[panel/objects/clock]
object-type='applet'
applet-iid='ClockAppletFactory::ClockApplet'
toplevel-id='top'
position=0
panel-right-stick=true

[panel/objects/gahshomar]
object-type='applet'
applet-iid='GahshomarAppletFactory::GahshomarApplet'
toplevel-id='top'
position=20
panel-right-stick=true

[panel/objects/tray]
object-type='applet'
applet-iid='NotificationAreaAppletFactory::NotificationArea'
toplevel-id='top'
position=40
panel-right-stick=true
CONF
