#!/usr/bin/env bash
# The Plasma applet's Open, New Event and Settings when the app is a Flatpak: neither `gahshomar`
# nor `gahshomar-kde` on PATH, and nothing of the app running. The app is only reachable as a
# Flatpak's is: through a D-Bus service file whose command is a whole path.
# Run inside scripts/ui-env.sh: tests/applet-open.sh <gahshomar> <gahshomar-kde>
# First the applet's own buttons are pressed (plasmoid/tests/tst_open.qml), with a stand-in for
# the app that notes how it was started; then the service starts the real app.
set -euo pipefail
CLI=$(realpath "$1") APP=$(realpath "$2")
here=$(cd "$(dirname "$0")/.." && pwd)
. "$here/tests/session-app.sh"
for c in gahshomar gahshomar-kde; do
    if command -v "$c" >/dev/null; then echo "FAIL: $c is on PATH, so this shows nothing about a Flatpak"; exit 1; fi
done
T=$(mktemp -d)
trap 'stop_session_app; kill "$(cat "$T/service.pid" 2>/dev/null)" 2>/dev/null || true; rm -rf "$T"' EXIT
mkdir -p "$T/app/bin" "$XDG_DATA_HOME/dbus-1/services" "$XDG_CONFIG_HOME/gahshomar"
echo '{"lang":"en"}' > "$XDG_CONFIG_HOME/gahshomar/prefs.json"
cp "$CLI" "$T/app/bin/gahshomar"
printf '#!/bin/sh\necho $$ > "%s/service.pid"\nexec "%s/app/bin/gahshomar" service\n' "$T" "$T" > "$T/app/bin/service"
cat > "$T/app/bin/gahshomar-kde" <<SH
#!/bin/sh
kill "\$(cat "$T/service.pid")"
echo "\${*:-(today)}" >> "$XDG_CONFIG_HOME/applet-starts"
SH
chmod +x "$T"/app/bin/*
: > "$XDG_CONFIG_HOME/applet-starts"
printf '[D-BUS Service]\nName=org.gahshomar.Gahshomar.Service\nExec=%s\n' "$T/app/bin/service" > "$XDG_DATA_HOME/dbus-1/services/org.gahshomar.Gahshomar.Service.service"

runner=$(command -v qmltestrunner6 || command -v qmltestrunner || echo /usr/lib/qt6/bin/qmltestrunner)
QML_XHR_ALLOW_FILE_READ=1 "$runner" -input "$here/plasmoid/tests/tst_open.qml"

# The real app, started by the service on a new event on a day.
rm "$T/app/bin/gahshomar-kde"
ln "$APP" "$T/app/bin/gahshomar-kde" 2>/dev/null || cp "$APP" "$T/app/bin/gahshomar-kde"
gdbus call --session -d org.gahshomar.Gahshomar.Service -o /org/gahshomar/Gahshomar/Service \
    -m org.gahshomar.Gahshomar.Service1.OpenApp "'--new=2026-12-21'" >/dev/null
for _ in $(seq 100); do if pid=$(session_app_pid); then break; fi; sleep 0.1; done
[ -n "${pid:-}" ] && grep -zFxq -- '--new=2026-12-21' "/proc/$pid/cmdline" || { echo "FAIL: the service did not start the KDE app with a new event on the day"; exit 1; }
echo "ok: the service starts the KDE app with a new event on the day"
