#!/usr/bin/env python3
"""Serves gahshomar.org on this machine as it is published: the website at / and the web app at /app/.

The publish workflow (in Gahshomar/gahshomar.github.io) builds the website with build_site.py and
copies the web app's build (web/dist) into app/. This does the same and serves the result, so the
front page finds the core beside it (app/site-core.js) as it does on the real site. Build the web
app first (see web/README.md). The web app's Playwright suite starts this for the website's own
test (web/e2e/site.spec.ts); it is also the way to look at a change to the site.

The copy is made in web/.site-preview/PORT (not in git), emptied at each start and removed at the
end. It is one fixed folder for a port, not a new temporary one each time, because the test runner
may stop this script without giving it the chance to tidy up: then one folder is left, which the
next start replaces, where a new folder every run would pile up (each holds the site's pictures
and the app, several megabytes).

usage: preview.py [PORT]    (default 4174)
"""
import functools
import http.server
import shutil
import signal
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
WEB = HERE.parent.parent / 'web'
DIST = WEB / 'dist'


def assemble(out):
    """The published tree: the site, with the web app's build under app/."""
    if not (DIST / 'site-core.js').exists():
        sys.exit(f'{DIST} has no build of the web app: run `npm run build` in web/ first')
    subprocess.run([sys.executable, str(HERE / 'build_site.py'), str(out)], check=True, stdout=subprocess.DEVNULL)
    shutil.copytree(DIST, out / 'app')


class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def end_headers(self):
        # Always the files of this build, also after the next one.
        self.send_header('Cache-Control', 'no-store')
        super().end_headers()


def stop(signum, frame):
    """SIGTERM (what `kill` and the test runner send) ends the script as Ctrl-C does, so the copy is removed."""
    raise KeyboardInterrupt


def main():
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 4174
    out = WEB / '.site-preview' / str(port)
    try:
        # The port first: if it is taken, another preview is serving from this very folder, which must stay.
        server = http.server.ThreadingHTTPServer(('127.0.0.1', port), functools.partial(Quiet, directory=str(out)))
    except OSError as e:
        sys.exit(f'cannot serve on port {port}: {e}')
    signal.signal(signal.SIGTERM, stop)
    try:
        shutil.rmtree(out, ignore_errors=True)
        assemble(out)
        print(f'http://localhost:{port}/', flush=True)
        # A request that came while the copy was made has waited until here.
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
        shutil.rmtree(out, ignore_errors=True)
        try:
            out.parent.rmdir()  # the last preview to end takes the folder above with it
        except OSError:
            pass


if __name__ == '__main__':
    main()
