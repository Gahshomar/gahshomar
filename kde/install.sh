#!/usr/bin/env bash
# Installs the KDE parts of Gahshomar: the app (gahshomar-kde, also the KRunner runner), the
# Plasma applet and the KRunner plugin files. The launcher (`gahshomar`, its D-Bus service and
# the .desktop file and icons) come from the Linux build (linux/).
#   kde/install.sh [path/to/gahshomar-kde]   with PREFIX (default /usr/local) and DESTDIR
set -euo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
BIN=${1:-$HERE/target/release/gahshomar-kde}
PREFIX=${PREFIX:-/usr/local}
DEST=${DESTDIR:-}$PREFIX
install -Dm755 "$BIN" "$DEST/bin/gahshomar-kde"
APPLET=$DEST/share/plasma/plasmoids/org.gahshomar.gahshomar.applet
rm -rf "$APPLET"
mkdir -p "$APPLET/contents/ui"
install -m644 "$HERE/plasmoid/org.gahshomar.gahshomar.applet/metadata.json" "$APPLET/"
install -m644 "$HERE"/plasmoid/org.gahshomar.gahshomar.applet/contents/ui/*.qml "$APPLET/contents/ui/"
install -Dm644 "$HERE/data/org.gahshomar.Gahshomar.KRunner.desktop" "$DEST/share/krunner/dbusplugins/org.gahshomar.Gahshomar.KRunner.desktop"
mkdir -p "$DEST/share/dbus-1/services"
sed "s|@BINDIR@|$PREFIX/bin|" "$HERE/data/org.gahshomar.Gahshomar.KRunner.service.in" > "$DEST/share/dbus-1/services/org.gahshomar.Gahshomar.KRunner.service"
echo "installed into $DEST"
