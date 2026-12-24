# The Linux desktops the films run on (linux/tests/desktops/*.sh): GNOME Shell, Xfce, Cinnamon,
# Sway with Waybar, i3 with Polybar and i3blocks, on virtual screens.
#   docker build -t gahshomar-desktops linux/tests/desktops
# Target "try" adds Plasma, Gahshomar itself and a screen that opens in a browser, to use the
# desktops by hand (linux/try). .devcontainer builds it from the repository's root:
#   docker build -t gahshomar-try --target try -f linux/tests/desktops/Dockerfile .
FROM fedora:latest AS desktops
# The image leaves out every translation but English; a Persian desktop needs its own.
RUN echo '%_install_langs all' > /etc/rpm/macros.image-language-conf \
 && dnf -y -q install \
      gnome-shell gjs dbus-daemon dbus-x11 glib2 gtk4 libadwaita adwaita-icon-theme adwaita-sans-fonts \
      xorg-x11-server-Xvfb xsetroot xdotool ImageMagick ffmpeg-free python3 python3-pillow \
      xfce4-panel xfwm4 xfdesktop xfce4-settings xfce4-genmon-plugin \
      gcc meson json-glib-devel xfce4-panel-devel \
      cinnamon gcr3 \
      sway waybar grim wf-recorder i3 i3blocks polybar \
      google-noto-sans-fonts google-noto-sans-mono-fonts vazirmatn-fonts \
      glibc-langpack-en glibc-langpack-fa \
 && dnf -q clean all

FROM fedora:latest AS build
RUN dnf -y -q install cargo clang gcc-c++ lld gtk4-devel libadwaita-devel \
      meson json-glib-devel xfce4-panel-devel \
      qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtsvg-devel kf6-kirigami-devel \
 && dnf -q clean all
COPY . /src
WORKDIR /src
# lld: Fedora's own linker stops at an indirect use of Qt D-Bus in the KDE app.
RUN cargo build --release -p gahshomar-cli -p gahshomar-gtk \
 && cd kde && QMAKE=/usr/bin/qmake6 cargo rustc --release -p gahshomar-kde -- -C link-arg=-fuse-ld=lld \
 && cd .. && DESTDIR=/out PREFIX=/usr linux/install.sh && DESTDIR=/out PREFIX=/usr kde/install.sh \
 && meson setup /panels linux/panels --prefix=/usr && DESTDIR=/out meson install -C /panels

FROM desktops AS try
RUN dnf -y -q install git sudo procps-ng tigervnc-x11-server novnc python3-websockify \
      mutter-devkit setxkbmap pipewire wireplumber mesa-dri-drivers \
      plasma-desktop plasma-workspace plasma-integration kf6-kirigami kf6-kirigami-addons qqc2-desktop-style labwc wlr-randr \
 && dnf -q clean all
COPY --from=build /out /
COPY linux/try/gahshomar-try.xkb /usr/share/X11/xkb/symbols/gahshomar-try
COPY linux/try/evdev.xml /etc/xkb/rules/evdev.xml
# Containers refuse programs with file capabilities; the shell must not look for a login seat.
RUN setcap -r /usr/bin/sway 2>/dev/null; rm -rf /run/systemd/seats; \
    gtk4-update-icon-cache -q -f -t /usr/share/icons/hicolor; \
    useradd -m try && echo 'try ALL=(ALL) NOPASSWD: ALL' > /etc/sudoers.d/try
USER try

# The default: the films' image, without the above.
FROM desktops
