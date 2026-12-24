#!/usr/bin/env python3
"""Fails when a website picture is older than what it shows.

  python3 site/tools/check_sync.py                      app pictures vs the app code (CI runs this)
  python3 site/tools/check_sync.py --canvas files.json  design pictures vs the mockups canvas, where
                                                        files.json is the canvas's file list (path, sha256)

Every picture the website uses must be listed in sources.json and exist in site/shots/ (framed ones in shots/f/).
An app picture is out of date when the app's screens changed (a commit touching its paths) after the
commit it was taken from. New pictures come from the app's own CI run on master, so while that run is
queued or running, or finished less than 30 minutes ago (site.yml then frames and commits them), this
only warns; once it has finished, pictures that are still old fail. A run whose unfinished jobs GitHub
dropped for lack of a machine counts as still waiting for a day, so that it can be restarted. site.yml, which has just taken
the pictures, passes --taken-at <seconds since 1970> instead of the 30 minutes: only a run that
finished after that moment is still waited for. Without access to GitHub, old pictures fail. A
design picture is out of date when its canvas board changed. A group marked `review`
(cut-outs, store pictures) is made by hand and only warns.
"""
import datetime, json, os, re, subprocess, sys, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
src = json.load(open(os.path.join(HERE, 'sources.json')))['groups']
problems = []
warnings = []

def git(*a):
    return subprocess.run(['git', '-C', ROOT, *a], capture_output=True, text=True).stdout.strip()

def master_runs(workflow):
    """The workflow's newest runs on master; None when GitHub can't be asked."""
    repo = os.environ.get('GITHUB_REPOSITORY')
    if not repo or not os.environ.get('GH_TOKEN'):
        return None
    r = subprocess.run(['gh', 'api', f'repos/{repo}/actions/workflows/{workflow}/runs?branch=master&per_page=20'],
                       capture_output=True, text=True)
    return json.loads(r.stdout)['workflow_runs'] if r.returncode == 0 else None

def no_machine(run):
    """Whether the run ended only because GitHub had no machine for some jobs (Macs, mostly)."""
    r = subprocess.run(['gh', 'api', f"repos/{os.environ['GITHUB_REPOSITORY']}/actions/runs/{run['id']}/jobs?per_page=100"],
                       capture_output=True, text=True)
    jobs = json.loads(r.stdout)['jobs'] if r.returncode == 0 else []
    missed = [j for j in jobs if j['conclusion'] not in ('success', 'skipped')]
    return bool(missed) and all(j['conclusion'] == 'cancelled' and not j['runner_name'] for j in missed)

def waiting(runs, change, grace, no_machine=no_machine):
    """What the pictures of `change` (a commit) still wait for, or None when nothing will bring them."""
    now = datetime.datetime.now(datetime.timezone.utc)
    def age(at):
        return (now - datetime.datetime.fromisoformat(at.replace('Z', '+00:00'))).total_seconds() / 60
    def has_change(run):
        # A commit this checkout does not know yet is newer than it.
        known = subprocess.run(['git', '-C', ROOT, 'cat-file', '-e', run['head_sha'] + '^{commit}'], capture_output=True)
        return known.returncode != 0 or subprocess.run(
            ['git', '-C', ROOT, 'merge-base', '--is-ancestor', change, run['head_sha']]).returncode == 0
    mine = [r for r in runs if has_change(r)]
    done = [r for r in mine if r['status'] == 'completed']
    if any(r['conclusion'] == 'success' and age(r['updated_at']) >= grace for r in done):
        return None  # its pictures were there to take
    for r in mine:
        if r['status'] != 'completed':
            return f"{r['html_url']} is still {r['status'].replace('_', ' ')}"
    if done:
        if age(done[0]['updated_at']) < grace:
            return f"{done[0]['html_url']} has just finished"
        if done[0]['conclusion'] != 'success' and age(done[0]['updated_at']) < 24 * 60 and no_machine(done[0]):
            return f"GitHub had no machine for {done[0]['html_url']}: restart its cancelled jobs"
        return None
    if age(git('show', '-s', '--format=%cI', change)) < 30:
        return 'its run has not started yet'
    return None

def main():
    # 1. every picture the page asks for is accounted for and exists
    page = open(os.path.join(ROOT, 'site', 'index.html'), encoding='utf-8').read()
    used = set(re.findall(r"\['([a-z0-9-]+)', '(?:laptop|wall|atab|aphone|fold|card|wear|iphone|ipad|awatch|garmin)", page))
    listed = {s.rsplit('-', 1)[0] if s.rsplit('-', 1)[1] in ('fa', 'en') else s for g in src.values() for s in g['shots']}
    listed |= {s.rsplit('-', 2)[0] for g in src.values() for s in g['shots'] if s.endswith(('-light', '-dark'))}
    for u in sorted(used - listed):
        problems.append(f'{u}: shown on the website but not in sources.json')
    # cut-outs are shown in both languages, in light (l) and dark (d)
    cut = set(re.findall(r'data-w="([a-z-]+)"', page)) | set(re.findall(r"\['([a-z0-9-]+)', 'cut", page))
    for u in sorted(cut - {'watch'}):  # the watch is a framed picture
        for s in (f'w/{u}-{lang}-{m}' for lang in ('fa', 'en') for m in 'ld'):
            if not any(s in g['shots'] for g in src.values()):
                problems.append(f'{s}: shown on the website but not in sources.json')
    for g in src.values():
        if 'workflow' in g and not g.get('commit'):
            continue  # an app whose CI has not delivered its first pictures yet
        for s in g['shots']:
            # framed pictures are in shots/f/, small "card" pictures are shown unframed from shots/
            if not any(os.path.exists(os.path.join(ROOT, 'site', 'shots', d, s + '.webp')) for d in ('f', '.')):
                problems.append(f'{s}: listed but site/shots/(f/){s}.webp is missing')

    # 2. app pictures vs app code
    grace = 30
    if '--taken-at' in sys.argv:
        grace = (time.time() - int(sys.argv[sys.argv.index('--taken-at') + 1])) / 60
    for name, g in src.items():
        if 'paths' not in g or not g.get('commit'):
            continue
        newer = git('log', '--format=%h %s', f"{g['commit']}..HEAD", '--', *g['paths'])
        if newer and g.get('review'):
            warnings.append(f"{name}: the app changed after these pictures were made; make them again and look at them ({g['from']}):\n    "
                            + '\n    '.join(newer.splitlines()[:8]))
            continue
        if newer:
            runs = master_runs(g['workflow'])
            wait = waiting(runs, newer.split()[0], grace) if runs is not None else None
            if wait:
                warnings.append(f"{name}: new website pictures are on their way: {wait}")
                continue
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

    for w in warnings:
        print(f'::warning::{w}')
    if problems:
        print('Website pictures out of date:\n- ' + '\n- '.join(problems))
        sys.exit(1)
    if warnings:
        print('Every other website picture is in sync.')
        return
    print('Website pictures are in sync with the apps' + (' and the canvas.' if '--canvas' in sys.argv else '.'))

if __name__ == '__main__':
    main()
