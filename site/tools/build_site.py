#!/usr/bin/env python3
"""Builds the static gahshomar.org site into OUT.

The front page goes to OUT/index.html and each platform gets its own page
(OUT/android/index.html, ...). The same index.html serves all of them: the
build switches it from #android links (used by the preview) to real paths, and
gives each platform page <base href="../"> so relative files still load.
The web app is copied in separately (OUT/app) by the publish workflow. The front page
needs it there: it takes today's date and the occasions from the core in app/site-core.js,
and shows no date without it. preview.py puts both together on this machine.

usage: build_site.py OUT
"""
import re, shutil, sys
from pathlib import Path

SITE = Path(__file__).resolve().parent.parent
out = Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)

src = (SITE / 'index.html').read_text()
assert 'const PATHS = false;' in src
page = src.replace('const PATHS = false;', 'const PATHS = true;')
routes = re.findall(r": '([a-z]+)'", re.search(r'const ROUTE = \{(.*?)\};', src).group(1))

def with_base(html, base):
    return html.replace('<head>\n', '<head>\n<base href="' + base + '">\n', 1)

(out / 'index.html').write_text(page)
for r in routes:
    (out / r).mkdir(exist_ok=True)
    (out / r / 'index.html').write_text(with_base(page, '../'))
(out / '404.html').write_text(with_base(page, '/'))

shutil.copy(SITE / 'icon.svg', out / 'icon.svg')
for d in ('privacy', 'support', 'code-signing'):
    shutil.copytree(SITE / d, out / d, dirs_exist_ok=True)
# Inter and Vazirmatn are only here for windows/scripts/render-widgets.mjs
shutil.copytree(SITE / 'fonts', out / 'fonts', dirs_exist_ok=True, ignore=shutil.ignore_patterns('inter-*', 'vazirmatn-*', 'Inter-*', 'Vazirmatn-*'))
shutil.copytree(SITE / 'shots', out / 'shots', dirs_exist_ok=True)
print('built', out, 'pages:', ['/'] + ['/' + r + '/' for r in routes] + ['/privacy/', '/support/', '/code-signing/'])
