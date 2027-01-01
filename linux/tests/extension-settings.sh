#!/usr/bin/env bash
# The GNOME extension's settings with the app as a Flatpak has it: the app's D-Bus service
# in another home folder, started by D-Bus on a private session bus.
#   linux/tests/extension-settings.sh [path/to/gahshomar]
# The extension's own settings code (settings.js) runs under gjs: alone it follows the
# user's own file and starts nothing; once the service runs it shows that service's
# settings, follows a change of them, and has them at the next login before the service runs.
# When the GTK or the KDE app opens (its bus name appears) it starts the service, so that a
# setting changed in the app shows; with no app running it starts nothing.
set -euo pipefail
CLI=$(realpath "${1:-target/debug/gahshomar}")
HERE=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d)
trap 'kill "$(cat "$T/service.pid" 2>/dev/null)" 2>/dev/null || true; rm -rf "$T"' EXIT
# desktop/: the user's own home, with no settings of the app. app/: the app's own folders,
# as a Flatpak's under ~/.var/app; its settings are only there.
mkdir -p "$T/desktop/config/gahshomar" "$T/desktop/cache" "$T/app/home" "$T/app/config/gahshomar" "$T/app/data" \
  "$T/share/dbus-1/services" "$T/run"
chmod 700 "$T/run"
echo '{"lang":"fa","weekStart":"sunday","monthNames":"afghan","occasions":false,"panelStyle":"numeric"}' > "$T/app/config/gahshomar/prefs.json"
ln -s "$CLI" "$T/gahshomar"
cat > "$T/service" <<SH
#!/bin/sh
echo \$\$ > "$T/service.pid"
exec env -u GAHSHOMAR_HOME HOME="$T/app/home" XDG_CONFIG_HOME="$T/app/config" XDG_DATA_HOME="$T/app/data" "$CLI" service
SH
chmod +x "$T/service"
printf '[D-BUS Service]\nName=org.gahshomar.Gahshomar.Service\nExec=%s\n' "$T/service" > "$T/share/dbus-1/services/org.gahshomar.Gahshomar.Service.service"
env -u GAHSHOMAR_HOME -u LANGUAGE HOME="$T/desktop" XDG_CONFIG_HOME="$T/desktop/config" XDG_CACHE_HOME="$T/desktop/cache" \
  XDG_DATA_HOME="$T/desktop/data" XDG_DATA_DIRS="$T/share:/usr/local/share:/usr/share" XDG_RUNTIME_DIR="$T/run" \
  LC_ALL=C.UTF-8 LANG=C.UTF-8 \
  dbus-run-session -- gjs -m "$HERE/../gnome-shell/tests/test-settings.js" "$T"
