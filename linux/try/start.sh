#!/usr/bin/env bash
# Starts linux/try/server.py in the container of .devcontainer. With --link: says where it is.
set -euo pipefail
cd "$(dirname "$0")"
URL=http://localhost:6080/
[ -z "${CODESPACE_NAME:-}" ] || URL=https://$CODESPACE_NAME-6080.${GITHUB_CODESPACES_PORT_FORWARDING_DOMAIN:-app.github.dev}/
if [ "${1:-}" = --link ]; then
  printf '\n  Open the Linux desktops:\n\n  %s\n\n' "$URL"
  exit
fi
# The system bus that GNOME Shell needs; without this folder it uses its stand-in for a login.
# A stopped container leaves the old bus's files behind.
pgrep -f 'dbus-daemon --system' >/dev/null || { sudo rm -rf /run/dbus; sudo mkdir -p /run/dbus; sudo dbus-daemon --system --fork; }
sudo rm -rf /run/systemd/seats
pgrep -f try/server.py >/dev/null || setsid nohup "$PWD/server.py" 6080 > /tmp/gahshomar-try-server.log 2>&1 &
sleep 1
