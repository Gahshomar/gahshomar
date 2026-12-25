#!/usr/bin/env python3
"""The Linux desktops with Gahshomar, in a browser: linux/try/server.py [PORT]

One port (default 6080) serves the page that picks a desktop (index.html), starts it
(session.sh, one at a time) and shows its screen (noVNC, over websockify). Meant for the
container in .devcontainer, where GitHub Codespaces keeps the port private to its owner.
"""
import fcntl
import json
import os
import signal
import subprocess
import sys
import time
from pathlib import Path

from websockify.websocketproxy import ProxyRequestHandler, WebSocketProxy

HERE = Path(__file__).resolve().parent
DESKTOPS = ("gnome", "plasma", "xfce", "mate", "cinnamon", "budgie", "lxqt", "cosmic", "omarchy4", "sway", "i3")
LOG = Path(os.environ.get("TRY_LOG", "/tmp/gahshomar-try.log"))
MARK = "GAHSHOMAR_TRY_SESSION"


def session_processes():
    """Everything the last desktop started, D-Bus services included: they inherit MARK."""
    for proc in Path("/proc").glob("[0-9]*"):
        try:
            if f"{MARK}=".encode() in (proc / "environ").read_bytes():
                yield int(proc.name)
        except OSError:
            pass


def stop():
    for sig in (signal.SIGTERM, signal.SIGKILL):
        for pid in session_processes():
            try:
                os.kill(pid, sig)
            except ProcessLookupError:
                pass
        for _ in range(20):
            if not any(session_processes()):
                break
            time.sleep(0.1)
    for left in ("/tmp/.X9-lock", "/tmp/.X11-unix/X9"):
        Path(left).unlink(missing_ok=True)


def start(want):
    desk, lang, theme = want["desktop"], want["lang"], want["theme"]
    if desk not in DESKTOPS or lang not in ("fa", "en") or theme not in ("light", "dark"):
        raise ValueError("unknown desktop, language or theme")
    width = min(max(int(want["width"]), 640), 2560)
    height = min(max(int(want["height"]), 480), 1600)
    stop()
    env = {**os.environ, MARK: "1"}
    with LOG.open("w") as log:
        session = subprocess.Popen(
            [HERE / "session.sh", desk, lang, theme, str(width), str(height)],
            env=env, stdin=subprocess.DEVNULL, stdout=log, stderr=log, start_new_session=True)
    for _ in range(600):
        if "ready" in LOG.read_text(errors="replace").splitlines():
            return
        if session.poll() is not None:
            break
        time.sleep(0.1)
    raise RuntimeError("the desktop did not start:\n" + LOG.read_text(errors="replace")[-1500:])


class Handler(ProxyRequestHandler):
    def do_GET(self):
        if self.path in ("/", "/index.html"):
            return self.reply(200, "text/html; charset=utf-8", (HERE / "index.html").read_bytes())
        return super().do_GET()

    def do_POST(self):
        if self.path != "/start":
            return self.reply(404, "text/plain", b"")
        try:
            want = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            # Each request has a process of its own: one desktop starts at a time.
            with open("/tmp/gahshomar-try.lock", "w") as lock:
                fcntl.flock(lock, fcntl.LOCK_EX)
                start(want)
        except (KeyError, ValueError, RuntimeError) as e:
            return self.reply(500, "text/plain; charset=utf-8", str(e).encode())
        return self.reply(200, "text/plain", b"ready")

    def reply(self, status, kind, body):
        self.send_response(status)
        self.send_header("Content-Type", kind)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 6080
    WebSocketProxy(RequestHandlerClass=Handler, listen_host="0.0.0.0", listen_port=port,
                   target_host="127.0.0.1", target_port=5909, web="/usr/share/novnc",
                   heartbeat=30).start_server()
