#!/usr/bin/env bash
# The Cinnamon applet's Open, New Event and Settings when the app is a Flatpak: no
# `gahshomar` command on PATH and nothing of the app running.
#   linux/tests/cinnamon-open.sh [path/to/gahshomar]
# The applet's own code for this (open.js) runs under gjs on a private session bus. The
# app is only reachable as a Flatpak's is: through a D-Bus service file and a launcher whose
# commands are whole paths. A stand-in for the app's window notes how it was started.
# (linux/tests/cinnamon.sh presses the same menu items in a real Cinnamon.)
set -euo pipefail
CLI=$(realpath "${1:-target/debug/gahshomar}")
HERE=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d)
trap 'kill "$(cat "$T/service.pid" 2>/dev/null)" 2>/dev/null || true; rm -rf "$T"' EXIT
mkdir -p "$T/app/bin" "$T/share/dbus-1/services" "$T/share/applications" "$T/home" "$T/run" "$T/path"
chmod 700 "$T/run"
# The app, where PATH does not reach: the command line, and a stand-in for the window beside it.
cp "$CLI" "$T/app/bin/gahshomar"
printf '#!/bin/sh\necho "app: $*" >> "%s/opened"\n' "$T" > "$T/app/bin/gahshomar-gtk"
# Its service starts slowly while `slow` holds a number of seconds, and not at all while `broken` is there.
cat > "$T/app/bin/service" <<SH
#!/bin/sh
if [ -e "$T/broken" ]; then exit 1; fi
if [ -e "$T/slow" ]; then sleep "\$(cat "$T/slow")"; fi
echo \$\$ > "$T/service.pid"
exec "$T/app/bin/gahshomar" service
SH
chmod +x "$T/app/bin/gahshomar-gtk" "$T/app/bin/service"
printf '[D-BUS Service]\nName=org.gahshomar.Gahshomar.Service\nExec=%s\n' "$T/app/bin/service" > "$T/share/dbus-1/services/org.gahshomar.Gahshomar.Service.service"
# The launcher, its commands as whole paths (a Flatpak's say `flatpak run ...`).
sed "s|^Exec=gahshomar |Exec=$T/app/bin/gahshomar |" "$HERE/../data/org.gahshomar.Gahshomar.desktop" > "$T/share/applications/org.gahshomar.Gahshomar.desktop"
grep -c "^Exec=$T/app/bin/gahshomar open" "$T/share/applications/org.gahshomar.Gahshomar.desktop" | grep -qx 3
# A PATH with only what the test itself runs, so no installed gahshomar is found.
for tool in gjs dbus-daemon kill sleep cat; do ln -s "$(type -P "$tool")" "$T/path/$tool"; done
BUS=$(command -v dbus-run-session)
env -u GAHSHOMAR_UI PATH="$T/path" HOME="$T/home" GAHSHOMAR_HOME="$T/home" XDG_RUNTIME_DIR="$T/run" \
  XDG_DATA_HOME="$T/home/data" XDG_DATA_DIRS="$T/share:/usr/local/share:/usr/share" XDG_CURRENT_DESKTOP=X-Cinnamon \
  LC_ALL=C.UTF-8 LANG=C.UTF-8 \
  "$BUS" -- gjs "$HERE/../cinnamon/tests/test-open.js" "$T" "$HERE/../cinnamon/gahshomar@gahshomar.org"
