#!/usr/bin/env python3
"""Downloads each app's newest website pictures (artifact `website-shots` of the newest successful
master run of its workflow) into $CAPTURE, and records in sources.json which commit they show.

The contract with the app workflows (ios.yml, android.yml, garmin.yml): on master they upload an
artifact named `website-shots` holding PNGs named exactly as the pictures in sources.json
(iphone-fa.png, tablet-en.png, ...); Garmin's go in a garmin/ folder as simulator window pictures.
An app whose workflow has no such artifact yet keeps its pictures, and check_sync.py says so."""
import json, os, subprocess, sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.environ['GITHUB_REPOSITORY']
CAP = os.environ.get('CAPTURE', '/tmp/shots')
path = os.path.join(HERE, 'sources.json')
src = json.load(open(path))

def gh(*a):
    return subprocess.run(['gh', *a], capture_output=True, text=True)

done = {}
for name, g in src['groups'].items():
    wf = g.get('workflow')
    if not wf or wf in done:
        if wf in done and done[wf]:
            g['commit'] = done[wf]
        continue
    done[wf] = None
    runs = json.loads(gh('api', f'repos/{REPO}/actions/workflows/{wf}/runs?branch=master&status=success&per_page=10').stdout or '{}').get('workflow_runs', [])
    for run in runs:
        arts = json.loads(gh('api', f"repos/{REPO}/actions/runs/{run['id']}/artifacts").stdout or '{}').get('artifacts', [])
        if not any(a['name'] == 'website-shots' and not a['expired'] for a in arts):
            continue
        r = gh('run', 'download', str(run['id']), '-R', REPO, '-n', 'website-shots', '-D', CAP)
        if r.returncode:
            print(f'{wf}: download failed: {r.stderr.strip()}'); break
        done[wf] = run['head_sha']
        g['commit'] = run['head_sha']
        print(f"{wf}: pictures from {run['head_sha'][:7]}")
        break
    else:
        print(f'{wf}: no website-shots artifact on master yet; keeping its pictures')

json.dump(src, open(path, 'w'), indent=2, ensure_ascii=False)
open(path, 'a').write('\n')
