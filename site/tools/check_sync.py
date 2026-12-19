#!/usr/bin/env python3
"""Fails when a website picture is older than what it shows.

  python3 site/tools/check_sync.py                      app pictures vs the app code (CI runs this)
  python3 site/tools/check_sync.py --canvas files.json  design pictures vs the mockups canvas, where
                                                        files.json is the canvas's file list (path, sha256)

Every picture the website uses must be listed in sources.json and exist in site/shots/ (framed ones in shots/f/).
An app picture is out of date when the app's screens changed (a commit touching its paths) after the
commit it was taken from. A design picture is out of date when its canvas board changed.
"""
import json, os, re, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
src = json.load(open(os.path.join(HERE, 'sources.json')))['groups']
problems = []

def git(*a):
    return subprocess.run(['git', '-C', ROOT, *a], capture_output=True, text=True).stdout.strip()

# 1. every picture the page asks for is accounted for and exists
page = open(os.path.join(ROOT, 'site', 'index.html'), encoding='utf-8').read()
used = set(re.findall(r"\['([a-z0-9-]+)', '(?:laptop|wall|atab|aphone|fold|card|wear|iphone|ipad|awatch|garmin)", page))
listed = {s.rsplit('-', 1)[0] if s.rsplit('-', 1)[1] in ('fa', 'en') else s for g in src.values() for s in g['shots']}
listed |= {s.rsplit('-', 2)[0] for g in src.values() for s in g['shots'] if s.endswith(('-light', '-dark'))}
for u in sorted(used - listed):
    problems.append(f'{u}: shown on the website but not in sources.json')
for g in src.values():
    if 'workflow' in g and not g.get('commit'):
        continue  # an app whose CI has not delivered its first pictures yet
    for s in g['shots']:
        # framed pictures are in shots/f/, small "card" pictures are shown unframed from shots/
        if not any(os.path.exists(os.path.join(ROOT, 'site', 'shots', d, s + '.webp')) for d in ('f', '.')):
            problems.append(f'{s}: listed but site/shots/(f/){s}.webp is missing')

# 2. app pictures vs app code
for name, g in src.items():
    if 'paths' not in g or not g.get('commit'):
        continue
    newer = git('log', '--format=%h %s', f"{g['commit']}..HEAD", '--', *g['paths'])
    if newer:
        problems.append(f"{name}: the app changed after its website pictures were taken ({g['commit'][:7]}):\n    "
                        + '\n    '.join(newer.splitlines()[:8])
                        + f"\n  -> refresh {', '.join(g['shots'][:3])}… from {g['from']} and set its commit in sources.json")

# 3. design pictures vs the canvas (only when its file list is given)
if '--canvas' in sys.argv:
    files = json.load(open(sys.argv[sys.argv.index('--canvas') + 1]))
    files = files.get('files', files)
    now = {f['path'].removeprefix('project/'): f['sha256'] for f in files if f.get('sha256')}
    for board, sha in src['design']['canvas'].items():
        if now.get(board) != sha:
            problems.append(f'design: canvas board {board} changed since its website pictures were rendered')
    for board, sha in json.load(open(os.path.join(HERE, 'sources.json')))['webDesign']['canvas'].items():
        if now.get(board) != sha:
            problems.append(f'web: canvas board {board} changed since the web app was last built to it: update the web app and the demo')

if problems:
    print('Website pictures out of date:\n- ' + '\n- '.join(problems))
    sys.exit(1)
print('Website pictures are in sync with the apps' + (' and the canvas.' if '--canvas' in sys.argv else '.'))
