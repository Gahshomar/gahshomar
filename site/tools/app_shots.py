#!/usr/bin/env python3
"""Downloads each app's newest website pictures (artifact `website-shots` of the newest successful
master run of its workflow) into $CAPTURE, and records in sources.json which commit they show.

The contract with the app workflows (ios.yml, android.yml, garmin.yml): on master they upload an
artifact named `website-shots` holding PNGs named exactly as the pictures in sources.json
(iphone-fa.png, tablet-en.png, ...); Garmin's go in a garmin/ folder as simulator window pictures.
An app whose workflow has no such artifact yet keeps its pictures, and check_sync.py says so."""
import hashlib, json, os, shutil, subprocess, sys, tempfile
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.environ['GITHUB_REPOSITORY']
CAP = os.environ.get('CAPTURE', '/tmp/shots')
path = os.path.join(HERE, 'sources.json')
src = json.load(open(path))

def gh(*a):
    return subprocess.run(['gh', *a], capture_output=True, text=True)

def duplicates(root):
    """Names of the pictures under root whose pixels equal another picture's there."""
    seen, same = {}, []
    for d, _, files in os.walk(root):
        for f in sorted(files):
            if not f.endswith('.png'):
                continue
            p = os.path.join(d, f)
            with Image.open(p) as im:  # pixels, not bytes: metadata can differ on one picture
                im = im.convert('RGBA')
                h = hashlib.sha256(repr(im.size).encode() + im.tobytes()).hexdigest()
            if h in seen:
                same += [seen[h], os.path.relpath(p, root)]
            else:
                seen[h] = os.path.relpath(p, root)
    return sorted(set(same))

done = {}
for name, g in src['groups'].items():
    wf = g.get('workflow')
    if g.get('review'):
        continue  # cut-outs: see cutouts.py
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
        # A verified capture may be newer than the last fully green workflow.
        # Never replace it with an older build while another job is failing.
        current = g.get('commit')
        if current and current != run['head_sha']:
            comparison = gh('api', f"repos/{REPO}/compare/{current}...{run['head_sha']}?per_page=1",
                            '--jq', '.status')
            if comparison.returncode or comparison.stdout.strip() != 'ahead':
                print(f"::warning::{wf}: cannot confirm a newer build than {current[:7]}; keeping its pictures")
                break
        tmp = tempfile.mkdtemp()
        r = gh('run', 'download', str(run['id']), '-R', REPO, '-n', 'website-shots', '-D', tmp)
        if r.returncode:
            print(f'{wf}: download failed: {r.stderr.strip()}'); break
        same = duplicates(tmp)
        if same:
            # Two pictures of different screens with the same pixels mean the app's capture got stuck
            # (the Garmin simulator once photographed one half-drawn screen for every page).
            print(f"::warning::{wf}: pictures from {run['head_sha'][:7]} repeat the same screen "
                  f"({', '.join(same)}); keeping the current website pictures")
            shutil.rmtree(tmp); break
        shutil.copytree(tmp, CAP, dirs_exist_ok=True); shutil.rmtree(tmp)
        done[wf] = run['head_sha']
        g['commit'] = run['head_sha']
        print(f"{wf}: pictures from {run['head_sha'][:7]}")
        break
    else:
        print(f'{wf}: no website-shots artifact on master yet; keeping its pictures')

json.dump(src, open(path, 'w'), indent=2, ensure_ascii=False)
open(path, 'a').write('\n')
