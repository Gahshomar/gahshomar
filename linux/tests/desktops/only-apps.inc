# The image also holds the other desktops: keeps their apps out of this one's menus. Sourced
# by gnome.sh and linux/try/session.sh; needs XDG_DATA_HOME.
only_apps() { # only_apps PREFIX...: Gahshomar and the launchers whose names start with these
  local f n p keep
  mkdir -p "$XDG_DATA_HOME/applications"
  for f in /usr/share/applications/*.desktop; do
    n=$(basename "$f") keep=
    for p in org.gahshomar. "$@"; do case "$n" in "$p"*) keep=1 ;; esac; done
    [ -n "$keep" ] || printf '[Desktop Entry]\nType=Application\nName=x\nNoDisplay=true\n' > "$XDG_DATA_HOME/applications/$n"
  done
}
