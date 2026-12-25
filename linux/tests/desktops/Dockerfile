# The Linux desktops the films run on (linux/tests/desktops/*.sh): GNOME Shell, Xfce, MATE, Cinnamon,
# Budgie, LXQt, COSMIC's panel, Sway with Waybar and Walker, i3 with Polybar and i3blocks, on virtual screens.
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
      gcc gcc-c++ cmake meson json-glib-devel xfce4-panel-devel mate-panel-devel budgie-desktop-devel \
      lxqt-panel-devel liblxqt-devel lxqt-build-tools \
      cinnamon gcr3 \
      budgie-desktop lxqt-panel lxqt-themes lxqt-qtplugin lxqt-config breeze-icon-theme openbox labwc wlr-randr swaybg \
      cosmic-panel cosmic-applets cosmic-settings cosmic-icon-theme \
      mate-panel marco caja mate-settings-daemon mate-themes mate-icon-theme \
      sway waybar grim wf-recorder i3 i3blocks polybar \
      google-noto-sans-fonts google-noto-sans-mono-fonts vazirmatn-fonts \
      glibc-langpack-en glibc-langpack-fa \
 && dnf -q clean all

# Walker with its data provider, and the look Omarchy 3 gives it. curl tries again for about two
# minutes when GitHub answers with an error of its own (503).
RUN dnf -y -q install gtk4-layer-shell poppler-glib librsvg2 && dnf -q clean all \
 && echo 'retry = 7' > ~/.curlrc \
 && mkdir -p /tmp/w /etc/xdg/elephant/providers /etc/xdg/walker/themes /usr/share/omarchy-walker && cd /tmp/w \
 && W=https://github.com/abenz1267/walker/releases/download/v2.17.2 E=https://github.com/abenz1267/elephant/releases/download/v2.22.1 \
 && curl -fsSLO $W/walker-v2.17.2-x86_64-unknown-linux-gnu.tar.gz && curl -fsSLO $E/elephant-linux-amd64.tar.gz \
 && curl -fsSLO $E/menus-linux-amd64.tar.gz && curl -fsSLO $E/desktopapplications-linux-amd64.tar.gz \
 && curl -fsSL -o src.tar.gz https://github.com/abenz1267/walker/archive/refs/tags/v2.17.2.tar.gz \
 && printf '%s\n' \
      '57e68d1f9f14782f1ae0f1c704509749a545a92531b8788b76b16bc29fcc5c19  walker-v2.17.2-x86_64-unknown-linux-gnu.tar.gz' \
      '53098cd67fbd0eb256d02594b06ef6817031ed93e93911126bea9904b33ad775  elephant-linux-amd64.tar.gz' \
      '1c0542ca22a3bf580f5d0e39d8b964622f58b45bb4aeb8b1feb9a319490f15a6  menus-linux-amd64.tar.gz' \
      'a185897cae065c036a2b2a5beac08201e0a233ad51587b9a553428434225c75a  desktopapplications-linux-amd64.tar.gz' | sha256sum -c \
 && for f in *.tar.gz; do tar xf $f; done \
 && install -m755 walker /usr/bin/walker && install -m755 elephant-linux-amd64 /usr/bin/elephant \
 && install -m755 menus-linux-amd64.so desktopapplications-linux-amd64.so /etc/xdg/elephant/providers/ \
 && cp -r walker-2.17.2/resources/config.toml walker-2.17.2/resources/themes /etc/xdg/walker/ \
 && O=https://raw.githubusercontent.com/basecamp/omarchy/8fcc9d6048af4cb0e3af8512c78049857a3b53dd && cd /usr/share/omarchy-walker \
 && curl -fsSLO $O/config/walker/config.toml \
 && curl -fsSLO $O/default/walker/themes/omarchy-default/style.css \
 && curl -fsSLO $O/default/walker/themes/omarchy-default/layout.xml && rm -rf /tmp/w

# Omarchy 4's own shell (a bar for Quickshell), two of its themes, and its fonts. The pragma
# asks for a load option that only Omarchy's build of Quickshell has.
RUN dnf -y -q install quickshell qt6-qt5compat jq socat && dnf -q clean all \
 && mkdir -p /tmp/o /usr/share/omarchy /usr/share/fonts/jetbrains-mono-nerd && cd /tmp/o \
 && curl -fsSL -o o.tar.gz https://codeload.github.com/omacom/omarchy/tar.gz/refs/tags/v4.6.3 \
 && curl -fsSLO https://github.com/ryanoasis/nerd-fonts/releases/download/v3.4.0/JetBrainsMono.tar.xz \
 && echo 'ef552a3e638f25125c6ad4c51176a6adcdce295ab1d2ffacf0db060caf8c1582  JetBrainsMono.tar.xz' | sha256sum -c \
 && tar xf o.tar.gz --strip-components=1 -C /usr/share/omarchy --wildcards '*/shell' '*/bin' '*/config' '*/default' '*/version' \
      '*/themes/tokyo-night' '*/themes/catppuccin-latte' \
 && tar xf JetBrainsMono.tar.xz -C /usr/share/fonts/jetbrains-mono-nerd JetBrainsMonoNerdFont-Regular.ttf JetBrainsMonoNerdFont-Bold.ttf \
 && cp /usr/share/omarchy/default/fonts/omarchy/omarchy.ttf /usr/share/fonts/jetbrains-mono-nerd/ \
 && sed -i '/pragma OmarchyLoadPatch/d' /usr/share/omarchy/shell/shell.qml \
 && printf '%s\n' '<fontconfig><alias binding="strong"><family>monospace</family><prefer><family>JetBrainsMono Nerd Font</family></prefer></alias></fontconfig>' \
      > /usr/share/omarchy/fonts.conf && rm -rf /tmp/o

FROM fedora:latest AS build
RUN dnf -y -q install cargo clang gcc-c++ git lld gtk4-devel libadwaita-devel libxkbcommon-devel \
      cmake meson json-glib-devel xfce4-panel-devel mate-panel-devel budgie-desktop-devel lxqt-panel-devel liblxqt-devel lxqt-build-tools \
      qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtsvg-devel kf6-kirigami-devel \
 && dnf -q clean all
COPY . /src
WORKDIR /src
# lld: Fedora's own linker stops at an indirect use of Qt D-Bus in the KDE app.
RUN cargo build --release -p gahshomar-cli -p gahshomar-gtk \
 && cargo build --release --manifest-path linux/cosmic/Cargo.toml --target-dir target \
 && cd kde && QMAKE=/usr/bin/qmake6 cargo rustc --release -p gahshomar-kde -- -C link-arg=-fuse-ld=lld \
 && cd .. && DESTDIR=/out PREFIX=/usr linux/install.sh && DESTDIR=/out PREFIX=/usr kde/install.sh \
 && meson setup /panels linux/panels --prefix=/usr && DESTDIR=/out meson install -C /panels

FROM desktops AS try
RUN dnf -y -q install git sudo procps-ng tigervnc-x11-server novnc python3-websockify \
      mutter-devkit setxkbmap pipewire wireplumber mesa-dri-drivers \
      plasma-desktop plasma-workspace plasma-integration kf6-kirigami kf6-kirigami-addons qqc2-desktop-style \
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
