#!/usr/bin/env bash
# Checks Plasma's search (KRunner) with the installed Flatpak: that Flatpak exported the plugin and
# its D-Bus service to the desktop, and that a search is answered when nothing of the app runs yet.
#   kde/flatpak/krunner-smoke.sh [exports folder]   (default: the user's installation)
# It starts a session bus of its own. Needs dbus-run-session, gdbus and the Flatpak installed.
set -euo pipefail
NAME=org.gahshomar.Gahshomar.KRunner
if [ "${1:-}" != --inner ]; then
  T=$(mktemp -d)
  trap 'rm -rf "$T"' EXIT
  exports=${1:-${XDG_DATA_HOME:-$HOME/.local/share}/flatpak/exports}/share
  # The bus and KRunner find exported files through XDG_DATA_DIRS. The date and the language are fixed.
  XDG_RUNTIME_DIR=$T XDG_DATA_DIRS=$exports:/usr/local/share:/usr/share LANG=C.UTF-8 LC_ALL=C.UTF-8 \
    GAHSHOMAR_TODAY=2026-12-18 timeout 180 dbus-run-session -- "$0" --inner "$exports"
  exit
fi
plugin=$2/krunner/dbusplugins/$NAME.desktop service=$2/dbus-1/services/$NAME.service
for f in "$plugin" "$service"; do [ -e "$f" ] || { echo "FAIL: not exported: $f"; exit 1; }; done
echo "ok: the plugin and its D-Bus service are exported"
grep -qx "X-Plasma-DBusRunner-Service=$NAME" "$plugin" && grep -qx "X-Plasma-DBusRunner-Path=/runner" "$plugin" && grep -qx "Name=$NAME" "$service" \
  || { echo "FAIL: the plugin does not name its service"; cat "$plugin" "$service"; exit 1; }
grep -q "^Exec=.*flatpak run .*gahshomar-kde.* --krunner$" "$service" || { echo "FAIL: the service does not start the app in its sandbox"; cat "$service"; exit 1; }
echo "ok: the service starts the app in its sandbox"
bus() { gdbus call --session -d org.freedesktop.DBus -o /org/freedesktop/DBus -m "org.freedesktop.DBus.$1" "${@:2}"; }
trap 'flatpak kill org.gahshomar.Gahshomar 2>/dev/null || true' EXIT
[ "$(bus NameHasOwner "$NAME")" = "(false,)" ] || { echo "FAIL: the runner runs already"; exit 1; }
answer=$(gdbus call --session --timeout 60 -d "$NAME" -o /runner -m org.kde.krunner1.Match yalda)
for want in "'2026-12-21', 'Yalda night'" "Mon 30 Azar 1405 · in 3 days"; do
  case $answer in *"$want"*) ;; *) echo "FAIL: no \"$want\" in the answer: ${answer:0:400}"; exit 1 ;; esac
done
echo "ok: a search for yalda is answered: Yalda night, Mon 30 Azar 1405"
