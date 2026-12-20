# The Xfce panel used by xfce.sh and firstrun.sh: the tray, the date (genmon) and
# the clock, kept apart by spacers so bar_items can tell them apart. Sourced.
P=$XDG_CONFIG_HOME/xfce4/xfconf/xfce-perchannel-xml
mkdir -p "$P" "$XDG_CONFIG_HOME/xfce4/panel"
DARK=$([ "$THEME" = dark ] && echo true || echo false)
cat > "$P/xfce4-panel.xml" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-panel" version="1.0">
  <property name="configver" type="int" value="2"/>
  <property name="panels" type="array">
    <value type="int" value="1"/>
    <property name="panel-1" type="empty">
      <property name="position" type="string" value="p=6;x=0;y=0"/>
      <property name="length" type="uint" value="100"/>
      <property name="position-locked" type="bool" value="true"/>
      <property name="dark-mode" type="bool" value="$DARK"/>
      <property name="size" type="uint" value="32"/>
      <property name="icon-size" type="uint" value="22"/>
      <property name="plugin-ids" type="array">
        <value type="int" value="1"/>
        <value type="int" value="2"/>
        <value type="int" value="5"/>
        <value type="int" value="3"/>
        <value type="int" value="6"/>
        <value type="int" value="4"/>
      </property>
    </property>
  </property>
  <property name="plugins" type="empty">
    <property name="plugin-1" type="string" value="separator">
      <property name="expand" type="bool" value="true"/>
      <property name="style" type="uint" value="0"/>
    </property>
    <property name="plugin-2" type="string" value="systray">
      <property name="square-icons" type="bool" value="true"/>
    </property>
    <property name="plugin-3" type="string" value="genmon">
      <property name="command" type="string" value="gahshomar panel --format genmon"/>
      <property name="use-label" type="bool" value="false"/>
      <property name="update-period" type="int" value="60000"/>
      <property name="enable-single-row" type="bool" value="true"/>
    </property>
    <property name="plugin-5" type="string" value="separator">
      <property name="style" type="uint" value="0"/>
    </property>
    <property name="plugin-6" type="string" value="separator">
      <property name="style" type="uint" value="0"/>
    </property>
    <property name="plugin-4" type="string" value="clock">
      <property name="mode" type="uint" value="2"/>
      <property name="digital-layout" type="uint" value="1"/>
      <property name="digital-date-format" type="string" value="%a %d %b"/>
      <property name="digital-time-format" type="string" value="%H:%M"/>
    </property>
  </property>
</channel>
XML
printf 'Command=gahshomar panel --format genmon\nUseLabel=0\nText=\nUpdatePeriod=60000\nFont=Sans 11\n' > "$XDG_CONFIG_HOME/xfce4/panel/genmon-3.rc"
start_x
export XDG_CURRENT_DESKTOP=XFCE XDG_SESSION_DESKTOP=xfce
bg xfwm4 --compositor=off
bg xfdesktop
bg xfce4-panel
sleep 4
