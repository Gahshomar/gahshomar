# Cinnamon's panel and theme: the menu, the tray, Gahshomar's applet and the clock. Sourced
# by cinnamon.sh and linux/try/session.sh, on a session bus; needs THEME.
export XDG_CURRENT_DESKTOP=X-Cinnamon XDG_SESSION_DESKTOP=cinnamon XDG_SESSION_TYPE=x11 LIBGL_ALWAYS_SOFTWARE=1
gsettings set org.cinnamon.theme name "$([ "$THEME" = dark ] && echo Mint-Y-Dark || echo Mint-Y)"
gsettings set org.cinnamon enabled-applets "['panel1:left:0:menu@cinnamon.org:0', 'panel1:right:0:xapp-status@cinnamon.org:1', 'panel1:right:1:gahshomar@gahshomar.org:2', 'panel1:right:2:calendar@cinnamon.org:3']"
