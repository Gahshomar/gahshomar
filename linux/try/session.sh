#!/usr/bin/env bash
# One Linux desktop with Gahshomar on it, on a VNC screen for linux/try/server.py:
#   linux/try/session.sh gnome|plasma|xfce|mate|cinnamon|budgie|lxqt|cosmic|omarchy4|sway|i3 fa|en light|dark WIDTH HEIGHT
# Runs until killed, as a normal user, in the image of linux/tests/desktops/Dockerfile (target
# "try"). Prints "ready" once the desktop is up. Nothing of Gahshomar is set beforehand: the
# first opening is the real first start. Each desktop and language keeps its own home.
set -euo pipefail
DESK=$1 LANGC=$2 THEME=$3 W=$4 H=$5
HERE=$(cd "$(dirname "$0")" && pwd)
FILMS=$HERE/../tests/desktops
export HOME=${TRY_HOMES:-$HOME/try}/$DESK-$LANGC
export XDG_CONFIG_HOME=$HOME/.config XDG_DATA_HOME=$HOME/.local/share XDG_CACHE_HOME=$HOME/.cache XDG_STATE_HOME=$HOME/.local/state
mkdir -p "$XDG_CONFIG_HOME/gtk-3.0" "$XDG_DATA_HOME" "$XDG_CACHE_HOME" "$XDG_STATE_HOME"
cd "$HOME"
XDG_RUNTIME_DIR=$(mktemp -d); export XDG_RUNTIME_DIR
if [ "$LANGC" = fa ]; then export LANG=fa_IR.UTF-8; else export LANG=en_US.UTF-8; fi
export LC_ALL=$LANG GSK_RENDERER=cairo LIBGL_ALWAYS_SOFTWARE=1
if [ "$THEME" = dark ]; then PREFER=1; else PREFER=0; fi
printf '[Settings]\ngtk-theme-name=Adwaita\ngtk-application-prefer-dark-theme=%s\n' "$PREFER" > "$XDG_CONFIG_HOME/gtk-3.0/settings.ini"

VNC=(-SecurityTypes None -localhost -AlwaysShared)
Xvnc :9 -geometry "${W}x$H" -depth 24 "${VNC[@]}" >/dev/null 2>&1 &
for _ in $(seq 50); do [ -e /tmp/.X11-unix/X9 ] && break; sleep 0.1; done
export DISPLAY=:9
# One keymap on the screen and in the desktops drawn onto it, with Persian on it.
setxkbmap gahshomar-try
export XKB_DEFAULT_LAYOUT=gahshomar-try
eval "$(dbus-launch --sh-syntax)"
gsettings set org.gnome.desktop.interface color-scheme "prefer-$THEME"
# The first Wayland socket, once it is there.
wayland() {
  local s
  for _ in $(seq 100); do
    s=$(cd "$XDG_RUNTIME_DIR" && ls -d wayland-? 2>/dev/null | head -1) && [ -n "$s" ] && { echo "$s"; return; }
    sleep 0.1
  done
  echo "no Wayland socket" >&2; return 1
}

. "$FILMS/only-apps.inc"
case $DESK in
  gnome)
    only_apps org.gnome.
    export XDG_CURRENT_DESKTOP=GNOME XDG_SESSION_TYPE=wayland
    gsettings set org.gnome.shell enabled-extensions "['gahshomar@gahshomar.org']"
    gsettings set org.gnome.shell disable-user-extensions false
    gsettings set org.gnome.shell welcome-dialog-last-shown-version 999
    gsettings set org.gnome.desktop.interface enable-hot-corners false   # the pointer starts there
    gsettings set org.gnome.desktop.notifications show-banners false   # "Screen Lock disabled"
    pipewire & wireplumber &
    sleep 1
    gsettings set org.gnome.desktop.input-sources sources "[('xkb', 'gahshomar-try')]"
    # GNOME Shell draws to a window (mutter-devkit, through PipeWire). The window's frame goes
    # past the edges of the screen; GTK allows that size only on a monitor that is as large.
    xrandr --setmonitor frame "$((W + 10))/300x$((H + 56))/200+0+0" VNC-0
    GDK_BACKEND=x11 gnome-shell --devkit --unsafe-mode &
    for _ in $(seq 200); do xdotool search --onlyvisible --class devkit >/dev/null 2>&1 && break; sleep 0.1; done
    # That window is an X11 one; what the shell starts from here on is not. And to the desktop,
    # past the overview the shell starts with.
    for _ in $(seq 100); do
      r=$(gdbus call --session -d org.gnome.Shell -o /org/gnome/Shell -m org.gnome.Shell.Eval "
        if (Main.layoutManager._startingUp) throw 1;
        imports.gi.GLib.unsetenv('GDK_BACKEND'); Main.overview.hide(); global.context.unsafe_mode = false" 2>&1) || true
      case $r in "(true,"*) break ;; esac
      sleep 0.2
    done
    # The window sizes itself while it starts, so again until the size stays.
    for _ in $(seq 25); do
      xdotool search --onlyvisible --class devkit windowmove -- -5 -51 windowsize $((W + 10)) $((H + 56))
      sleep 0.2
    done
    # The app's service, which opens the app from the top bar, starts on the bus: into the shell.
    dbus-update-activation-environment "WAYLAND_DISPLAY=$(wayland)" XDG_SESSION_TYPE XDG_CURRENT_DESKTOP
    ;;
  plasma)
    only_apps org.kde. systemsettings kcm
    # KWin draws only with a graphics card, so the real Plasma shell runs on labwc here.
    export XDG_CURRENT_DESKTOP=KDE KDE_FULL_SESSION=true KDE_SESSION_VERSION=6 XDG_MENU_PREFIX=plasma-
    export QT_QUICK_BACKEND=software
    [ "$THEME" = dark ] && scheme=BreezeDark || scheme=BreezeLight
    WLR_BACKENDS=x11 WLR_RENDERER=pixman labwc &
    WAYLAND_DISPLAY=$(wayland); export WAYLAND_DISPLAY XDG_SESSION_TYPE=wayland QT_QPA_PLATFORM=wayland
    wlr-randr --output X11-1 --custom-mode "${W}x$H"
    plasma-apply-colorscheme "$scheme" || true
    plasma-apply-desktoptheme "$([ "$THEME" = dark ] && echo breeze-dark || echo breeze-light)" || true
    dbus-update-activation-environment --all
    kwriteconfig6 --file plasma-welcomerc --group General --key LastSeenVersion 99.0
    # Plasma asks KWin where its first panel goes, so the panel is written here: the start
    # menu, the open windows, Gahshomar's applet, the tray and the clock.
    LAYOUT=$XDG_CONFIG_HOME/plasma-org.kde.plasma.desktop-appletsrc
    [ -e "$LAYOUT" ] || cat > "$LAYOUT" <<'RC'
[Containments][1]
activityId=
formfactor=0
immutability=1
lastScreen=0
location=0
plugin=org.kde.plasma.folder
wallpaperplugin=org.kde.image

[Containments][2]
activityId=
formfactor=2
immutability=1
lastScreen=0
location=4
plugin=org.kde.panel
wallpaperplugin=org.kde.image

[Containments][2][Applets][3]
immutability=1
plugin=org.kde.plasma.kickoff

[Containments][2][Applets][4]
immutability=1
plugin=org.kde.plasma.icontasks

[Containments][2][Applets][5]
immutability=1
plugin=org.kde.plasma.marginsseparator

[Containments][2][Applets][6]
immutability=1
plugin=org.gahshomar.gahshomar.applet

[Containments][2][Applets][7]
immutability=1
plugin=org.kde.plasma.systemtray

[Containments][2][Applets][8]
immutability=1
plugin=org.kde.plasma.digitalclock

[Containments][2][General]
AppletOrder=3;4;5;6;7;8
RC
    "$HERE/output_order.py" plasma-0 X11-1 &
    for _ in $(seq 50); do [ -S "$XDG_RUNTIME_DIR/plasma-0" ] && break; sleep 0.1; done
    export WAYLAND_DISPLAY=plasma-0; dbus-update-activation-environment WAYLAND_DISPLAY
    kded6 & plasmashell &
    sleep 6 ;;
  xfce)
    only_apps xfce thunar
    . "$FILMS/xfce-config.inc"
    export XDG_CURRENT_DESKTOP=XFCE XDG_SESSION_DESKTOP=xfce
    xfwm4 --compositor=off & xfdesktop & xfce4-panel &
    sleep 3
    gahshomar tray & ;; # steps aside for the plugin
  mate)
    only_apps caja mate
    . "$FILMS/mate-config.inc"
    export XDG_CURRENT_DESKTOP=MATE XDG_SESSION_DESKTOP=mate
    /usr/libexec/mate-settings-daemon & marco --no-composite & caja -n --force-desktop &
    sleep 1
    mate-panel &
    sleep 3
    gahshomar tray & ;; # steps aside for the applet
  cinnamon)
    only_apps nemo
    . "$FILMS/cinnamon-config.inc"
    gsettings set org.cinnamon favorite-apps "['org.gahshomar.Gahshomar.desktop', 'nemo.desktop']"
    cinnamon &
    sleep 4
    gahshomar tray & ;; # steps aside for the applet
  budgie)
    only_apps budgie
    . "$FILMS/budgie-config.inc"
    WLR_BACKENDS=x11 WLR_RENDERER=pixman labwc --config-dir "$C" &
    WAYLAND_DISPLAY=$(wayland); export WAYLAND_DISPLAY
    wlr-randr --output X11-1 --custom-mode "${W}x$H"
    dbus-update-activation-environment --all
    budgie-daemon & sleep 1
    budgie-panel &
    sleep 5
    gahshomar tray & ;; # steps aside for the applet
  lxqt)
    only_apps lxqt
    . "$FILMS/lxqt-config.inc"
    openbox & sleep 1
    xsetroot -solid "#3d4a5c"
    lxqt-panel &
    sleep 4
    gahshomar tray & ;; # steps aside for the plugin
  cosmic)
    . "$FILMS/cosmic-config.inc"
    WLR_BACKENDS=x11 WLR_RENDERER=pixman labwc &
    WAYLAND_DISPLAY=$(wayland); export WAYLAND_DISPLAY
    wlr-randr --output X11-1 --custom-mode "${W}x$H"
    dbus-update-activation-environment --all
    swaybg -c "#3d4a5c" &
    # Outside COSMIC's compositor a click beside an open popup cuts the panel off, but leaves it
    # running: started again then.
    while :; do
      cosmic-panel 2>&1 | grep -qm1 "Protocol error" || true
      pkill -x cosmic-panel || true
      sleep 0.3
    done &
    sleep 5 ;;
  omarchy4)
    . "$FILMS/omarchy4-config.inc"
    WLR_BACKENDS=x11 WLR_RENDERER=pixman labwc &
    WAYLAND_DISPLAY=$(wayland); export WAYLAND_DISPLAY
    wlr-randr --output X11-1 --custom-mode "${W}x$H"
    dbus-update-activation-environment --all
    # Its bar is only text on the desktop, dark in the light theme.
    swaybg -c "$([ "$THEME" = dark ] && echo "#2b3440" || echo "#c3cbd8")" &
    omarchy4 &
    sleep 5
    gahshomar tray & ;; # steps aside for the plugin
  sway)
    . "$FILMS/sway-config.inc"
    export XDG_CURRENT_DESKTOP=sway XDG_SESSION_TYPE=wayland
    WLR_BACKENDS=x11 WLR_RENDERER=pixman sway -c "$C/sway/config" &
    WAYLAND_DISPLAY=$(wayland); export WAYLAND_DISPLAY
    sleep 2
    gahshomar tray & ;;
  i3)
    . "$FILMS/i3-config.inc"
    export XDG_CURRENT_DESKTOP=i3
    i3 & sleep 1
    xsetroot -solid "#3d4a5c"
    polybar top & ;;
  *) echo "unknown desktop $DESK" >&2; exit 1 ;;
esac
sleep 1
echo ready
wait
