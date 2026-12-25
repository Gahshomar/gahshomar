# COSMIC's panel: the clock in the middle, the date (Gahshomar's applet) and the status
# icons at the end. Sourced by cosmic.sh and linux/try/session.sh; needs THEME,
# XDG_CONFIG_HOME. The panel runs on labwc: COSMIC's own compositor needs a graphics card.
export XDG_CURRENT_DESKTOP=COSMIC XDG_SESSION_DESKTOP=cosmic XDG_SESSION_TYPE=wayland
cosmic_set() { # COMPONENT KEY VALUE
  mkdir -p "$XDG_CONFIG_HOME/cosmic/com.system76.$1/v1"
  printf '%s' "$3" > "$XDG_CONFIG_HOME/cosmic/com.system76.$1/v1/$2"
}
cosmic_set CosmicTheme.Mode is_dark "$([ "$THEME" = dark ] && echo true || echo false)"
cosmic_set CosmicPanel entries '["Panel"]'
cosmic_set CosmicPanel.Panel anchor "${COSMIC_EDGE:-Top}"
cosmic_set CosmicPanel.Panel plugins_center "Some([${COSMIC_CENTER-\"com.system76.CosmicAppletTime\"}])"
cosmic_set CosmicPanel.Panel plugins_wings "Some(([], [${COSMIC_APPLETS:-\"org.gahshomar.Gahshomar.CosmicApplet\", \"com.system76.CosmicAppletStatusArea\", \"com.system76.CosmicAppletPower\"}]))"
