# The Linux desktops the films run on (linux/tests/desktops/*.sh): GNOME Shell, Xfce,
# Sway with Waybar, i3 with Polybar and i3blocks, on virtual screens.
#   docker build -t gahshomar-desktops linux/tests/desktops
FROM fedora:latest
RUN dnf -y -q install \
      gnome-shell gjs dbus-daemon dbus-x11 glib2 gtk4 libadwaita adwaita-icon-theme \
      xorg-x11-server-Xvfb xsetroot xdotool ImageMagick ffmpeg-free python3 python3-pillow \
      xfce4-panel xfwm4 xfdesktop xfce4-settings xfce4-genmon-plugin \
      sway waybar grim wf-recorder i3 i3blocks polybar \
      google-noto-sans-fonts google-noto-sans-mono-fonts vazirmatn-fonts \
      glibc-langpack-en glibc-langpack-fa \
 && dnf -q clean all
