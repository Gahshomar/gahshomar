# Starts the Xfce desktop used by xfce.sh and firstrun.sh. Sourced.
. "$(dirname "${BASH_SOURCE[0]}")/xfce-config.inc"
start_x
export XDG_CURRENT_DESKTOP=XFCE XDG_SESSION_DESKTOP=xfce
bg xfwm4 --compositor=off
bg xfdesktop
bg xfce4-panel
sleep 4
