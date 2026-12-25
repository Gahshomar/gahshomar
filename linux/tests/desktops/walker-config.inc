# Walker with Omarchy 3's settings and look, and Gahshomar's results turned on as linux/README.md
# says. Sourced by walker.sh; needs THEME, C and HOME.
O=$HOME/.local/share/omarchy/default/walker/themes/omarchy-default
mkdir -p "$C/walker" "$C/omarchy/current/theme" "$O"
cp /usr/share/omarchy-walker/{style.css,layout.xml} "$O/"
sed 's/^  "desktopapplications",/  "desktopapplications", "menus:gahshomar",/; /^  "websearch",/d' \
  /usr/share/omarchy-walker/config.toml > "$C/walker/config.toml"
grep -q gahshomar "$C/walker/config.toml"
# Its Tokyo Night and Catppuccin Latte colours.
if [ "$THEME" = dark ]; then set -- '#7aa2f7' '#a9b1d6' '#1a1b26'; else set -- '#1e66f5' '#4c4f69' '#eff1f5'; fi
printf '@define-color %s %s;\n' selected-text "$1" text "$2" base "$3" border "$2" foreground "$2" background "$3" \
  > "$C/omarchy/current/theme/walker.css"
