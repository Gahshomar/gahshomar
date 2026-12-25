# Omarchy 4's shell as on a fresh install, with Gahshomar's plugin after the clock. Sourced
# by omarchy4.sh and linux/tests/omarchy4.sh; needs THEME, HOME, XDG_CONFIG_HOME. It runs on
# labwc: Omarchy's compositor, Hyprland, isn't in Fedora, so the workspaces are missing.
export OMARCHY_PATH=/usr/share/omarchy PATH=/usr/share/omarchy/bin:$PATH
export QT_QPA_PLATFORM=wayland QT_QUICK_BACKEND=software XDG_CURRENT_DESKTOP=Hyprland XDG_SESSION_TYPE=wayland
mkdir -p "$XDG_CONFIG_HOME/fontconfig" "$XDG_CONFIG_HOME/omarchy/plugins"
cp "$OMARCHY_PATH/fonts.conf" "$XDG_CONFIG_HOME/fontconfig/fonts.conf"
cp -r "${OMARCHY_PLUGIN:-/usr/share/gahshomar/omarchy/org.gahshomar.Gahshomar}" "$XDG_CONFIG_HOME/omarchy/plugins/"
# Without the parts that need a network, a battery or Hyprland.
jq --arg edge "${OMARCHY_EDGE:-top}" --arg clock "${OMARCHY_CLOCK:-}" '.bar.position = $edge | .bar.layout |= {
    left: [{id: "omarchy.menu"}], centerBegin: [], centerEnd: [], tray: [],
    center: [(.center[] | select(.id == "omarchy.clock") | if $clock == "" then . else .format = $clock end), {id: "org.gahshomar.Gahshomar"}],
    right: [{id: "omarchy.tray"}, {id: "omarchy.audio"}, {id: "omarchy.power"}]}' \
  "$OMARCHY_PATH/config/omarchy/shell.json" > "$XDG_CONFIG_HOME/omarchy/shell.json"
OMARCHY_THEME_HEADLESS=1 omarchy-theme-set "$([ "$THEME" = dark ] && echo tokyo-night || echo catppuccin-latte)"
omarchy4() { exec qs -p "$OMARCHY_PATH/shell"; }
