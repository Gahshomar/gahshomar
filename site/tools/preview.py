#!/usr/bin/env python3
"""Serves gahshomar.org on this machine as it is published: the website at / and the web app at /app/.

The publish workflow (in Gahshomar/gahshomar.github.io) builds the website with build_site.py and
copies the web app's build (web/dist) into app/. This does the same into a temporary folder and
serves it, so the front page finds the core beside it (app/site-core.js) as it does on the real
site. Build the web app first (see web/README.md). The web app's Playwright suite starts this for
the website's own test (web/e2e/site.spec.ts); it is also the way to look at a change to the site.

usage: preview.py [PORT]    (default 4174)
"""
import functools
import http.server
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
DIST = HERE.parent.parent / 'web' / 'dist'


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


if __name__ == '__main__':
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 4174
    with tempfile.TemporaryDirectory(prefix='gahshomar-site-') as tmp:
        assemble(Path(tmp))
        handler = functools.partial(Quiet, directory=tmp)
        with http.server.ThreadingHTTPServer(('127.0.0.1', port), handler) as server:
            print(f'http://localhost:{port}/', flush=True)
            try:
                server.serve_forever()
            except KeyboardInterrupt:
                pass
