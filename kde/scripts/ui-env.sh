#!/bin/bash
# Runs a command in a throwaway Plasma-like session for UI tests: Xvfb, a D-Bus session bus,
# the KDE platform theme with the Breeze style, and a fresh home whose kdeglobals sets the
# colour scheme and font size. Usage:
#   ui-env.sh <light|dark> <normal|large> <command...>
# GAHSHOMAR_TODAY defaults to 2026-12-19 (the day every picture of the project shows).
set -euo pipefail
scheme=$1 size=$2; shift 2
home=$(mktemp -d)
export HOME=$home XDG_CONFIG_HOME=$home/.config XDG_DATA_HOME=$home/.local/share XDG_STATE_HOME=$home/.local/state XDG_CACHE_HOME=$home/.cache
export XDG_RUNTIME_DIR=$home/run; mkdir -p "$XDG_RUNTIME_DIR" "$XDG_CONFIG_HOME"; chmod 700 "$XDG_RUNTIME_DIR"
export GAHSHOMAR_TODAY=${GAHSHOMAR_TODAY:-2026-12-19}
# The app's icon, as the package installs it (for About and the window).
mkdir -p "$XDG_DATA_HOME/icons"
cp -r "$(dirname "$0")/../../data/icons/hicolor" "$XDG_DATA_HOME/icons/"
# No desktop portal: it only adds daemons that outlive the session.
export QT_NO_XDG_DESKTOP_PORTAL=1 QT_QPA_PLATFORMTHEME=kde QT_QUICK_CONTROLS_STYLE=org.kde.desktop XDG_CURRENT_DESKTOP=KDE KDE_FULL_SESSION=true KDE_SESSION_VERSION=6
export LANG=${LANG:-en_US.UTF-8}
colors=/usr/share/color-schemes/Breeze$([ "$scheme" = dark ] && echo Dark || echo Light).colors
pt=$([ "$size" = large ] && echo 14 || echo 10)
{ cat "$colors"; printf '\n[General]\nColorScheme=Breeze%s\nfont=Noto Sans,%s,-1,5,400,0,0,0,0,0,0,0,0,0,0,1\nsmallestReadableFont=Noto Sans,%s,-1,5,400,0,0,0,0,0,0,0,0,0,0,1\ntoolBarFont=Noto Sans,%s,-1,5,400,0,0,0,0,0,0,0,0,0,0,1\nmenuFont=Noto Sans,%s,-1,5,400,0,0,0,0,0,0,0,0,0,0,1\n[KDE]\nwidgetStyle=Breeze\n[Icons]\nTheme=breeze%s\n' \
  "$([ "$scheme" = dark ] && echo Dark || echo Light)" "$pt" "$((pt-2))" "$pt" "$pt" "$([ "$scheme" = dark ] && echo -dark || true)"; } > "$XDG_CONFIG_HOME/kdeglobals"
# A display of its own (from this shell's process id), so several runs can go side by side.
n=$((100 + $$ % 5000)); while [ -e "/tmp/.X$n-lock" ]; do n=$((n + 1)); done
display=:$n
Xvfb "$display" -noreset -screen 0 2000x1200x24 -nolisten tcp >/dev/null 2>&1 &
xvfb=$!
# D-Bus-activated helpers can still be writing into the throwaway home when the session
# ends; a leftover temp dir must not fail the run.
trap 'kill $xvfb 2>/dev/null || true; rm -rf "$home" 2>/dev/null || true' EXIT
export DISPLAY=$display
for _ in $(seq 50); do [ -e "/tmp/.X11-unix/X$n" ] && break; sleep 0.1; done
# A plain grey desktop rather than X's black, so films show where windows end.
xsetroot -display "$display" -solid '#c8ccd1' 2>/dev/null || true
GAHSHOMAR_TEST_SESSION="$XDG_RUNTIME_DIR" dbus-run-session -- "$@"
