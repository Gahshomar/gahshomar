# Only target the app on the private bus created by scripts/ui-env.sh.
: "${GAHSHOMAR_TEST_SESSION:?run under scripts/ui-env.sh}"
session_app_pid() {
    local reply
    reply=$(gdbus call --session -d org.freedesktop.DBus -o /org/freedesktop/DBus \
        -m org.freedesktop.DBus.GetConnectionUnixProcessID org.gahshomar.Gahshomar.Kde 2>/dev/null) || return 1
    [[ $reply =~ uint32[[:space:]]+([0-9]+) ]] || return 1
    local pid=${BASH_REMATCH[1]}
    grep -zFxq "XDG_RUNTIME_DIR=$GAHSHOMAR_TEST_SESSION" "/proc/$pid/environ" || return 1
    echo "$pid"
}
stop_session_app() {
    local pid
    if pid=$(session_app_pid); then kill "$pid" 2>/dev/null || true; fi
}
