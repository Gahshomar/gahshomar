#!/usr/bin/env bash
# Installs the Linux parts of Gahshomar: `gahshomar` (command line, tray, D-Bus service),
# the GTK app, the launcher, icons, app info, the D-Bus service file, GNOME's search
# provider file, the tray's autostart file, the GNOME Shell extension and Omarchy's plugin. The Plasma app
# comes from kde/install.sh.
#   linux/install.sh [BIN_DIR]   with PREFIX (default /usr/local), DESTDIR,
#   SYSCONFDIR (default /etc; "" skips the tray autostart and Walker's menu) and NO_EXTENSION=1 (Flatpak).
# BIN_DIR holds the built gahshomar and gahshomar-gtk (default target/release), and
# gahshomar-cosmic-applet if COSMIC's panel applet is wanted (linux/cosmic).
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(dirname "$HERE")
BIN=${1:-$ROOT/target/release}
PREFIX=${PREFIX:-/usr/local}
SYSCONFDIR=${SYSCONFDIR-/etc}
DEST=${DESTDIR:-}$PREFIX
ID=org.gahshomar.Gahshomar
install -Dm755 "$BIN/gahshomar" "$DEST/bin/gahshomar"
install -Dm755 "$BIN/gahshomar-gtk" "$DEST/bin/gahshomar-gtk"
install -Dm644 "$HERE/data/$ID.desktop" "$DEST/share/applications/$ID.desktop"
install -Dm644 "$HERE/data/$ID.metainfo.xml" "$DEST/share/metainfo/$ID.metainfo.xml"
if [ -e "$BIN/gahshomar-cosmic-applet" ]; then
  install -Dm755 "$BIN/gahshomar-cosmic-applet" "$DEST/bin/gahshomar-cosmic-applet"
  install -Dm644 "$HERE/cosmic/$ID.CosmicApplet.desktop" "$DEST/share/applications/$ID.CosmicApplet.desktop"
fi
mkdir -p "$DEST/share/dbus-1/services"
sed "s|@BINDIR@|$PREFIX/bin|" "$HERE/data/$ID.Service.service.in" > "$DEST/share/dbus-1/services/$ID.Service.service"
install -Dm644 "$HERE/data/$ID.search-provider.ini" "$DEST/share/gnome-shell/search-providers/$ID.search-provider.ini"
for dir in "$ROOT"/data/icons/hicolor/*/apps; do
  size=$(basename "$(dirname "$dir")")
  for f in "$dir/$ID".svg "$dir/$ID".png; do
    [ -e "$f" ] && install -Dm644 "$f" "$DEST/share/icons/hicolor/$size/apps/$(basename "$f")"
  done
done
install -Dm644 "$ROOT/data/icons/HighContrast/scalable/apps/$ID.svg" "$DEST/share/icons/HighContrast/scalable/apps/$ID.svg"
# The icon has its own terms, not the code's MIT licence.
install -Dm644 "$ROOT/data/icons/LICENSE" "$DEST/share/licenses/gahshomar/LICENSE.icon"
if [ -n "$SYSCONFDIR" ]; then
  install -Dm644 "$HERE/data/gahshomar-tray.desktop" "${DESTDIR:-}$SYSCONFDIR/xdg/autostart/gahshomar-tray.desktop"
  # For the Walker launcher: read by Elephant, its data provider.
  install -Dm644 "$HERE/walker/gahshomar.lua" "${DESTDIR:-}$SYSCONFDIR/xdg/elephant/menus/gahshomar.lua"
fi
if [ -z "${NO_EXTENSION:-}" ]; then
  EXT=$DEST/share/gnome-shell/extensions/gahshomar@gahshomar.org
  rm -rf "$EXT"
  mkdir -p "$EXT"
  install -m644 "$HERE"/gnome-shell/gahshomar@gahshomar.org/*.{js,json,css} "$EXT/"
fi
APPLET=$DEST/share/cinnamon/applets/gahshomar@gahshomar.org
if [ -z "${NO_EXTENSION:-}" ]; then
  rm -rf "$APPLET"
  mkdir -p "$APPLET"
  install -m644 "$HERE"/cinnamon/gahshomar@gahshomar.org/*.{js,json,css} "$APPLET/"
fi
# Omarchy copies its plugins into the user's own settings: this is where the README copies from.
PLUGIN=$DEST/share/gahshomar/omarchy/$ID
if [ -z "${NO_EXTENSION:-}" ]; then
  rm -rf "$PLUGIN"
  mkdir -p "$PLUGIN"
  install -m644 "$HERE/omarchy/$ID"/*.{qml,json} "$PLUGIN/"
fi
echo "installed into $DEST"
