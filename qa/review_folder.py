"""Builds and checks a review folder, so that a reviewer never starts on a broken one.

    python3 qa/review_folder.py DIR           writes diff.patch, checks.txt and files.json, fills in
                                              the manifest's commit and base, then checks the folder
    python3 qa/review_folder.py --check DIR   only checks it (the reviewer's first step)

The builder puts the pictures and films in DIR and writes manifest.json (qa/review.md, section 1)
before running it. It runs qa/local-ci.sh on the commit (once: a run that passed on this commit is
kept), qa/media.py on videos/ and the private-name check on the folder. Exit status 0 means that a
reviewer can start; otherwise every problem is listed, and none of them is worth a reviewer.

When DIR holds a verdict that blocked only on the folder, the last line says whether the short
recheck of qa/review.md section 3 is enough.
"""
import glob
import hashlib
import io
import json
import os
import re
import subprocess
import sys

from PIL import Image

from ci_paths import RELEASES

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# Written by this script or by a reviewer, so never evidence.
OWN_FILES = {'manifest.json', 'checks.txt', 'diff.patch', 'files.json', 'filed.md'}
MEDIA_FOLDERS = ('shots', 'videos', 'store')
FILMS = ('.mp4', '.webm', '.mov')


def git(*args):
    return subprocess.run(['git', *args], cwd=ROOT, check=True, capture_output=True, text=True,
                          errors='replace').stdout


def is_app_file(path):
    """False for files that cannot change what a picture or film shows."""
    parts = path.split('/')
    # The TestFlight version files start the uploads; no build that is tested or filmed reads them.
    return not (parts[0] in ('qa', '.github') or path.endswith('.md')
                or any(path in files for files in RELEASES.values())
                or any(p.lower() in ('test', 'tests', 'e2e') or p.endswith('Tests') for p in parts[:-1]))


def changed_files(base, commit):
    return {f for f in git('diff', '--name-only', '--no-renames', base, commit).split('\n') if f}


def own_files(*commits):
    """Every file the change touches at any of these commits. Both ends count: an edit undone since
    the earlier one no longer differs from master, but the pictures still show it."""
    return set().union(*(changed_files(git('merge-base', c, 'origin/master').strip(), c) for c in commits))


def moved_since(old, new, files):
    """Which of `files` differ between two commits."""
    if not files or old == new:
        return []
    return [f for f in git('diff', '--name-only', '--no-renames', old, new, '--', *sorted(files)).split('\n') if f]


def ci_workflows(checks):
    """The workflows that local-ci.sh left to CI, in whole or in part."""
    return sorted(set(re.findall(r'^(?:CI ONLY|SKIPPED) .*\[([\w-]+\.yml)\]$', checks, re.M)))


def exits(checks):
    return {cmd: int(code) for cmd, code in re.findall(r'^== (.+) -> exit (\d+)$', checks, re.M)}


def evidence(folder):
    out = {}
    for d, _, names in os.walk(folder):
        for n in names:
            path = os.path.join(d, n)
            rel = os.path.relpath(path, folder)
            if rel in OWN_FILES or re.fullmatch(r'verdict.*\.(json|md)', rel):
                continue
            with open(path, 'rb') as f:
                data = f.read()
            if rel.endswith('.webp') and data:
                # The shared folder can store a .webp again without loss: compare what it shows.
                with Image.open(io.BytesIO(data)) as im:
                    data = repr(im.size).encode() + im.convert('RGBA').tobytes()
            out[rel] = hashlib.sha256(data).hexdigest()
    return out


def fingerprint(folder):
    """One value for the manifest and all evidence, to see that the checks were run on them."""
    return hashlib.sha256(json.dumps([read(folder, 'manifest.json'), sorted(evidence(folder).items())]).encode()).hexdigest()


def films(folder):
    return [f for f in evidence(folder) if f.startswith('videos' + os.sep) and f.endswith(FILMS)]


def read(folder, name):
    try:
        with open(os.path.join(folder, name), encoding='utf-8', errors='replace') as f:
            return f.read()
    except FileNotFoundError:
        return ''


def manifest_problems(m, folder, checks):
    """What is wrong with the manifest itself, without looking at git."""
    bad = [f'manifest.json: `{k}` is missing or empty' for k in ('release', 'builder', 'touched', 'claims') if not m.get(k)]
    bad += [f'manifest.json: `{k}` must be a list' for k in ('touched', 'claims', 'pending') if not isinstance(m.get(k, []), list)]
    if bad:
        return bad
    pending = json.dumps(m.get('pending', []))
    bad += [f'manifest.json: `pending` does not name {w}, which qa/local-ci.sh left to CI: say what it will make and for which claims'
            for w in ci_workflows(checks) if not re.search(r'(?<![\w-])' + re.escape(w), pending)]
    for claim in m['claims']:
        for ref in re.findall(r'(?<![\w/])(?:%s)/[\w*?./-]+' % '|'.join(MEDIA_FOLDERS), str(claim)):
            if not glob.glob(os.path.join(folder, ref.rstrip('.')) + '*'):  # shots/08 means shots/08-….png
                bad.append(f'manifest.json: a claim points to {ref}, which is not in the folder')
    return bad


def problems(folder):
    try:
        m = json.loads(read(folder, 'manifest.json'))
    except ValueError as e:
        return [f'manifest.json: missing or not JSON ({e})']
    checks = read(folder, 'checks.txt')
    bad = manifest_problems(m, folder, checks)
    bad += [f'{f}: empty file' for f in evidence(folder) if not os.path.getsize(os.path.join(folder, f))]

    commit, base = git('rev-parse', 'HEAD').strip(), git('merge-base', 'HEAD', 'origin/master').strip()
    if m.get('commit') != commit:
        bad.append(f'manifest.json: `commit` is {m.get("commit")}, but the repository is at {commit}')
    if m.get('base') != base:
        bad.append(f'manifest.json: `base` is {m.get("base")}, but the merge-base with origin/master is {base}')
    if read(folder, 'diff.patch') != git('diff', base, commit):
        bad.append('diff.patch: not the diff from the base to the commit')

    if not checks.startswith(f'== commit {commit}\n'):
        bad.append('checks.txt: not made on this commit')
    if f'\n== files {fingerprint(folder)}\n' not in checks:
        bad.append('checks.txt: the manifest or a file changed after the checks; run qa/review_folder.py again')
    done = exits(checks)
    wanted = ['qa/local-ci.sh', 'qa/check.py --private'] + (['qa/media.py videos'] if films(folder) else [])
    bad += [f'checks.txt: {c} was not run' for c in wanted if c not in done]
    bad += [f'checks.txt: {c} failed (exit {code})' for c, code in done.items() if code]

    # Pictures and films made earlier still count while the change's own app files are the same.
    # Only the builder knows when they were made, so the manifest has to say it.
    seen = m.get('evidence_commit')
    if not seen:
        if evidence(folder):
            bad.append('manifest.json: `evidence_commit` is missing: the commit the pictures and films were made at')
        return bad
    try:
        moved = [f for f in moved_since(seen, commit, own_files(seen, commit)) if is_app_file(f)]
        bad += [f'evidence made at {seen[:9]} is out of date: {f} changed after it' for f in moved]
    except subprocess.CalledProcessError:
        bad.append(f'manifest.json: `evidence_commit` {seen} is not a commit in this repository')
    return bad


def run(cmd, env=None):
    """Runs a command, shows its output as it comes, and returns (exit status, output)."""
    p = subprocess.Popen(cmd, cwd=ROOT, env={**os.environ, **(env or {})}, stdout=subprocess.PIPE,
                         stderr=subprocess.STDOUT, text=True, errors='replace')
    lines = []
    for line in p.stdout:
        print(line, end='', flush=True)
        lines.append(line)
    return p.wait(), ''.join(lines)


def build(folder):
    try:
        m = json.loads(read(folder, 'manifest.json'))
    except ValueError as e:
        return [f'manifest.json: write it first (qa/review.md, section 1): {e}']
    if git('status', '--porcelain', '--untracked-files=no').strip():
        return ['uncommitted changes: commit first, the review is of a commit']
    commit, base = git('rev-parse', 'HEAD').strip(), git('merge-base', 'HEAD', 'origin/master').strip()
    old = read(folder, 'checks.txt')
    keep = re.search(r'^== qa/local-ci\.sh -> exit 0\n.*?(?=^== |\Z)', old, re.M | re.S)
    if keep and old.startswith(f'== commit {commit}\n== base {base}\n'):
        print('qa/local-ci.sh already passed on this commit; keeping that run')
        local = keep.group(0)
    else:
        code, out = run(['bash', 'qa/local-ci.sh', base], {'OMP_THREAD_LIMIT': '1'})
        # A line of the log must not read as a section of this file.
        local = f'== qa/local-ci.sh -> exit {code}\n' + re.sub(r'^== ', '-- ', out, flags=re.M)

    m.update(commit=commit, base=base)
    verdict = previous_verdict(folder)
    if verdict:
        enough, _ = short_recheck(folder, m, verdict)
        m['recheck'] = changed_since_review(folder, m, verdict) if enough else []
    with open(os.path.join(folder, 'manifest.json'), 'w', encoding='utf-8') as f:
        json.dump(m, f, indent=1, ensure_ascii=False)
    with open(os.path.join(folder, 'diff.patch'), 'w', encoding='utf-8') as f:
        f.write(git('diff', base, commit))
    parts = [f'== commit {commit}\n== base {base}\n', f'== files {fingerprint(folder)}\n', local]
    with open(os.path.join(folder, 'checks.txt'), 'w', encoding='utf-8') as f:
        f.write(''.join(parts))  # read by the private-name check below
    more = [('qa/check.py --private', ['python3', 'qa/check.py', '--private', folder])]
    if films(folder):
        more.append(('qa/media.py videos', ['python3', 'qa/media.py', 'videos', os.path.join(folder, 'videos')]))
    for name, cmd in more:
        code, out = run(cmd, {'OMP_THREAD_LIMIT': '1'})
        parts.append(f'== {name} -> exit {code}\n' + re.sub(r'^== ', '-- ', out, flags=re.M))
    with open(os.path.join(folder, 'checks.txt'), 'w', encoding='utf-8') as f:
        f.write(''.join(parts))
    if not verdict:  # what the first reviewer sees; a recheck compares with it
        with open(os.path.join(folder, 'files.json'), 'w', encoding='utf-8') as f:
            json.dump({'claims': m.get('claims', []), 'files': evidence(folder)}, f, indent=1, ensure_ascii=False)
    return problems(folder)


def previous_verdict(folder):
    try:
        v = json.loads(read(folder, 'verdict.json'))
    except ValueError:
        return None
    return v if v.get('verdict') == 'block' else None


def changed_since_review(folder, m, verdict):
    """What the first reviewer has not seen: evidence that is new, changed or gone, new claims,
    and edits to the change's tests, scripts and documents."""
    first, now = json.loads(read(folder, 'files.json')), evidence(folder)
    before = first['files']
    return (sorted(f for f in before.keys() | now.keys() if before.get(f) != now.get(f))
            + [f'claim: {c}' for c in m['claims'] if c not in first['claims']]
            + [f'edit: git diff {verdict["commit"]} {m["commit"]} -- {f}'
               for f in moved_since(verdict['commit'], m['commit'], own_files(verdict['commit'], m['commit']))])



def short_recheck(folder, m, verdict):
    """(True/False, why): whether only the folder was at fault and the app is still the same."""
    blocks = [f for f in verdict.get('findings', []) if f.get('severity') == 'block']
    if not blocks or any(f.get('about') != 'folder' for f in blocks):
        return False, 'a finding is about the change itself'
    if not read(folder, 'files.json'):
        return False, 'files.json of the first review is missing'
    try:
        moved = [f for f in moved_since(verdict['commit'], m['commit'], own_files(verdict['commit'], m['commit'])) if is_app_file(f)]
    except (KeyError, subprocess.CalledProcessError):
        return False, 'the commit of the earlier verdict is not in this repository'
    if moved:
        return False, 'the app is different now: ' + ', '.join(moved[:5])
    return True, 'the app is the same and only the folder was at fault'


def main(argv):
    only_check = argv[:1] == ['--check']
    args = argv[1:] if only_check else argv
    if len(args) != 1 or not os.path.isdir(args[0]):
        print(__doc__)
        return 2
    folder = os.path.abspath(args[0])
    bad = problems(folder) if only_check else build(folder)
    print()
    if bad:
        print('\n'.join(bad))
        print(f'\n{len(bad)} problem(s): fix them before a reviewer starts.')
        return 1
    verdict = previous_verdict(folder)
    if verdict:
        enough, why = short_recheck(folder, json.loads(read(folder, 'manifest.json')), verdict)
        print(f'folder ok; {"short recheck" if enough else "full review in a new folder"}: {why}')
    else:
        print('folder ok')
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
