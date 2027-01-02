"""Which files each CI workflow depends on, checked against the workflows' `paths:` filters.

The repository is a monorepo: a workflow runs only when a file it depends on changes. This
module is the map of those dependencies, and `missing()` reports every workflow whose master push
`paths:` would miss a change that can break it. Run by qa/check.py on master.

A workflow depends on:
  - the Rust crates it builds, and every local crate they use (read from `cargo metadata`,
    so a new path dependency is picked up without editing this file), with that workspace's
    Cargo.toml and Cargo.lock;
  - every local action (`uses: ./.github/actions/X`) and script (`.github/scripts/X`) it runs;
  - its own workflow file;
  - the other files listed in WORKFLOWS below (things outside Rust that its build or tests read).

Two workflows leave app sources to a weekly run, because each app's own workflow tests them on
every change (exception of rule ci-runs-what-changed): devices.yml and linux-packages.yml. Their
`crates` are empty on purpose.
"""
import fnmatch
import json
import os
import re
import subprocess
import sys
import tomllib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

# workflow file -> crates it builds (directories of their Cargo.toml) and other files it reads.
WORKFLOWS = {
    'core.yml': {'crates': ['core', 'wasm', 'ffi', 'mcp', 'linux/cli'], 'reads': ['rustfmt.toml', 'deny.toml']},
    'ics.yml': {'crates': ['core'], 'reads': []},
    # Its Playwright suite also opens the website with the built app under /app/ (web/e2e/site.spec.ts):
    # the front page takes its date from the app's build. The website's pictures are not part of that.
    'web.yml': {'crates': ['wasm'], 'reads': ['web/**', 'site/index.html', 'site/icon.svg', 'site/fonts/**', 'site/privacy/**',
                                             'site/support/**', 'site/code-signing/**', 'site/tools/build_site.py',
                                             'site/tools/preview.py']},
    'ios.yml': {'crates': ['ffi'], 'reads': ['ios/Gahshomar/**', 'ios/GahshomarKit/**', 'ios/GahshomarWidgets/**',
                                            'ios/GahshomarWatch/**', 'ios/GahshomarWatchWidgets/**',
                                            'ios/GahshomarUITests/**', 'ios/GahshomarWatchUITests/**',
                                            'ios/project.yml', 'ios/scripts/date-symbols/**',
                                            'qa/caption_video.py', 'qa/media.py']},
    # The Mac app shares some of the iPhone app's sources (ios/mac.yml).
    'macos.yml': {'crates': ['ffi'], 'reads': ['ios/GahshomarMac/**', 'ios/GahshomarMacWidgets/**',
                                              'ios/GahshomarMacUITests/**', 'ios/GahshomarKit/**', 'ios/mac.yml',
                                              'ios/GahshomarWidgets/Views/**', 'ios/Gahshomar/Intents.swift',
                                              'ios/Gahshomar/en.lproj/**', 'ios/Gahshomar/fa.lproj/**',
                                              'ios/Gahshomar/PrivacyInfo.xcprivacy',
                                              'ios/GahshomarWidgets/PrivacyInfo.xcprivacy',
                                              'qa/caption_video.py']},
    'android.yml': {'crates': ['ffi'], 'reads': ['android/**', 'qa/caption_video.py', 'qa/media.py']},
    # Weekly only: android.yml and ios.yml test the apps on every change.
    'devices.yml': {'crates': [], 'reads': []},
    # Packs gahshomar-cli.exe into the MSIX and films it; captions on Linux.
    'windows.yml': {'crates': ['ffi', 'linux/cli'], 'reads': ['windows/**', '.cargo/config.toml', 'qa/caption_video.py', 'qa/media.py',
                                                             '.github/scripts/windows-clock/**']},
    # Takes the package windows.yml built, so app changes do not start it.
    'windows-widgets.yml': {'crates': [], 'reads': ['.github/scripts/widgets-board/**', '.github/scripts/windows-clock/**']},
    # The terminal command on macOS: Homebrew formula and films.
    'cli.yml': {'crates': ['linux/cli'], 'reads': ['HomebrewFormula/**', 'qa/caption_video.py', 'qa/media.py']},
    'linux.yml': {'crates': ['linux/cli', 'linux/gtk'], 'reads': ['linux/**', 'rustfmt.toml', 'web/e2e/real-clock.sh']},
    # The Plasma applet talks to the D-Bus service of linux/cli, built in the same job.
    'kde.yml': {'crates': ['kde/app', 'linux/cli'], 'reads': ['kde/**', 'linux/dbus/**', 'linux/data/**', 'linux/tests/new-day.py',
                                                            'linux/tests/new-day.sh', 'web/e2e/real-clock.sh']},
    # What shapes a package; weekly for the rest (linux.yml and kde.yml test the apps on every change).
    'linux-packages.yml': {'crates': [],
                           'reads': ['linux/packaging/**', 'linux/install.sh', 'linux/data/**', 'linux/dbus/**',
                                     'linux/gnome-shell/**', 'linux/panels/**', 'linux/cinnamon/**', 'linux/walker/**', 'linux/omarchy/**', 'linux/cosmic/**', 'kde/flatpak/**', 'kde/install.sh', 'kde/data/**',
                                     'kde/plasmoid/**', 'data/icons/**', 'Cargo.lock', 'kde/Cargo.lock']},
    # The watch has no Rust: its date tables are generated by a core example.
    'garmin.yml': {'crates': ['core'], 'reads': ['garmin/**']},
    # The App Store page of the iPhone app: the listing in ios/appstore (a change to submit.txt in it
    # hands a version to App Review), the scripts that send it, and what draws the store pictures.
    'ios-submit.yml': {'crates': [], 'reads': ['ios/appstore/**', 'ios/scripts/asc-sign.py', 'site/tools/frame.py',
                                              'site/tools/fetch-apple-bezels.sh',
                                              'site/fonts/estedad-latin-wght-normal.woff2']},
    # Website pictures: builds the web app; the app pictures come from the app workflows.
    'site.yml': {'crates': ['wasm'], 'reads': ['web/src/**', 'web/public/**', 'web/index.html',
                                              'web/package.json', 'web/package-lock.json',
                                              'web/vite.config.ts', 'web/tsconfig.json', 'site/**']},
}

# Release workflows start only when their version file changes, not on every change to the app.
RELEASES = {'ios-release.yml': ['ios/testflight-version.txt'],
            'mac-release.yml': ['ios/mac-testflight-version.txt'],
            # Pictures for the how-to videos, taken only when the walk through the app changes.
            'ios-howto.yml': ['qa/howto/iphone.swift', 'qa/howto/ipad.swift'],
            'mac-howto.yml': ['qa/howto/mac.swift']}

WORKSPACES = ['.', 'kde']  # directories holding a Cargo workspace (Cargo.toml + Cargo.lock)


def _metadata(ws):
    out = subprocess.run(['cargo', 'metadata', '--no-deps', '--offline', '--format-version', '1'],
                         cwd=os.path.join(ROOT, ws), capture_output=True, text=True, check=True)
    return json.loads(out.stdout)


def crate_graph():
    """{crate dir: (workspace dir, [local crate dirs it uses])}, paths relative to the root."""
    graph = {}
    for ws in WORKSPACES:
        for pkg in _metadata(ws)['packages']:
            d = os.path.relpath(os.path.dirname(pkg['manifest_path']), ROOT)
            deps = [os.path.relpath(dep['path'], ROOT) for dep in pkg['dependencies'] if dep.get('path')]
            graph[d] = (ws, deps)
    return graph


def _closure(crates, graph):
    seen, todo = set(), list(crates)
    while todo:
        c = todo.pop()
        if c in seen:
            continue
        seen.add(c)
        todo += graph.get(c, (None, []))[1]
    return seen


def _ws_files(ws):
    p = '' if ws == '.' else ws + '/'
    return [p + 'Cargo.toml', p + 'Cargo.lock']


def required(name, text, graph):
    """Every file or glob that a change to must run the workflow `name`."""
    spec = WORKFLOWS[name]
    need = {'.github/workflows/' + name, *spec['reads']}
    for c in _closure(spec['crates'], graph):
        need.add(c + '/**')
        need.update(_ws_files(graph[c][0]) if c in graph else [])
    need.update('.github/actions/' + a + '/**' for a in re.findall(r'uses:\s*\./\.github/actions/([\w.-]+)', text))
    need.update(re.findall(r'\bios/scripts/[\w.-]+\.(?:sh|py)\b', text))
    for s in re.findall(r'\.github/scripts/([\w.-]+)', text):
        s = '.github/scripts/' + s
        need.add(s + '/**' if os.path.isdir(os.path.join(ROOT, s)) else s)
    need.update(re.findall(r'\bqa/[\w-]+\.py\b', text))
    return need


def _covered(path, patterns):
    """Does a `paths:` list match path? As on GitHub, the last matching pattern decides, and
    one that starts with '!' excludes."""
    probe = path[:-3] + '/x' if path.endswith('/**') else path
    covered = False
    for p in patterns:
        exclude, p = p.startswith('!'), p.removeprefix('!')
        if fnmatch.fnmatchcase(probe, p) or p == path or (p.endswith('/**') and probe.startswith(p[:-2])):
            covered = not exclude
    return covered


def missing():
    """['workflow: event paths miss X', ...] for every workflow in WORKFLOWS."""
    graph = crate_graph()
    problems = []
    for name in sorted(WORKFLOWS):
        path = os.path.join(ROOT, '.github/workflows', name)
        if not os.path.exists(path):
            problems.append(f'qa/ci_paths.py names {name}, which does not exist')
            continue
        text = open(path, encoding='utf-8').read()
        import yaml
        on = yaml.safe_load(text).get(True) or {}  # YAML reads the `on:` key as True
        need = required(name, text, graph)
        paths = (on.get('push') or {}).get('paths')
        if paths is not None:
            for n in sorted(need):
                if not _covered(n, paths):
                    problems.append(f'.github/workflows/{name}: push paths miss {n}')
    filtered = {os.path.basename(p) for p in os.listdir(os.path.join(ROOT, '.github/workflows'))
                if p.endswith(('.yml', '.yaml'))}
    for f in sorted(filtered - set(WORKFLOWS)):
        text = open(os.path.join(ROOT, '.github/workflows', f), encoding='utf-8').read()
        import yaml
        on = yaml.safe_load(text).get(True) or {}
        if f in RELEASES:
            if on['push'].get('paths') != RELEASES[f]:
                problems.append(f'.github/workflows/{f} must start only on {RELEASES[f]}')
        elif 'paths' in (on.get('push') or {}):
            problems.append(f'.github/workflows/{f} filters by paths but is not in qa/ci_paths.py WORKFLOWS')
    return problems


# ---- Is a pull request's Cargo change relevant to a workflow? ---------------------------
# Path filters see only that Cargo.lock or the root Cargo.toml changed, not what changed in
# them, so adding a crate (such as gahshomar-mcp) would run every app. `affected` answers
# precisely: the workflow's slow jobs wait for it (`changes` job, `--affected`).

def _git(*args):
    return subprocess.run(['git', *args], cwd=ROOT, capture_output=True, text=True, check=True).stdout


def _show(rev, path):
    try:
        return _git('show', f'{rev}:{path}')
    except subprocess.CalledProcessError:
        return ''


def _package_name(crate_dir, rev):
    return tomllib.loads(_show(rev, crate_dir + '/Cargo.toml') or '[package]\nname=""')['package']['name']


def _tree(rev, packages):
    """What cargo builds for these packages at rev: every crate, version and enabled feature.
    `cargo tree -p` resolves features for the selected packages only, as their build does, so
    a crate added elsewhere in the workspace does not show up here."""
    import shutil
    import tempfile
    tmp = tempfile.mkdtemp(prefix='ci-paths-')
    try:
        _git('worktree', 'add', '--detach', '-q', tmp, rev)
        args = ['cargo', 'tree', '-q', '--locked', '-e', 'normal,build,dev', '--target', 'all',
                '-f', '{p} {f}', '--prefix', 'none']
        for p in packages:
            args += ['-p', p]
        out = subprocess.run(args, cwd=tmp, capture_output=True, text=True, check=True).stdout
        return sorted(set(ln.replace(tmp, '.') for ln in out.splitlines()))
    finally:
        _git('worktree', 'remove', '--force', tmp)
        shutil.rmtree(tmp, ignore_errors=True)


def _without_members(text):
    return re.sub(r'(?m)^\s*(default-)?members\s*=.*$', '', text)


def affected(name, base, head='HEAD'):
    """(True/False, why): whether the change base...head can affect workflow `name`."""
    if name not in WORKFLOWS:
        return True, f'{name} is not in the map'
    changed = [f for f in _git('diff', '--name-only', f'{base}...{head}').split('\n') if f]
    graph = crate_graph()
    text = open(os.path.join(ROOT, '.github/workflows', name), encoding='utf-8').read()
    need = required(name, text, graph)
    cargo = {'Cargo.toml', 'Cargo.lock'}
    for f in changed:
        if f not in cargo and _covered(f, need):
            return True, f'{f} changed'
    if 'Cargo.toml' in changed:
        if _without_members(_show(base, 'Cargo.toml')) != _without_members(_show(head, 'Cargo.toml')):
            return True, 'Cargo.toml changed beyond the list of members'
    if 'Cargo.lock' in changed:
        crates = [c for c in _closure(WORKFLOWS[name]['crates'], graph) if graph.get(c, ('.',))[0] == '.']
        roots = [r for r in (_package_name(c, head) for c in crates) if r]
        try:
            same = _tree(base, roots) == _tree(head, roots)
        except subprocess.CalledProcessError as e:
            return True, 'cargo tree failed, so running to be safe: ' + (e.stderr or '').strip()[-200:]
        if not same:
            return True, 'Cargo.lock changed what ' + ', '.join(sorted(roots)) + ' build with'
    return False, 'nothing it depends on changed'


if __name__ == '__main__':
    if sys.argv[1:2] == ['--list-affected']:
        # python3 qa/ci_paths.py --list-affected BASE [HEAD]: every mapped workflow the change
        # can break, one per line (qa/local-ci.sh runs their local checks).
        for wf in sorted(WORKFLOWS):
            run, why = affected(wf, *sys.argv[2:4])
            print(f'{wf}\t{"run" if run else "skip"}\t{why}')
        sys.exit(0)
    if sys.argv[1:2] == ['--affected']:
        # python3 qa/ci_paths.py --affected WORKFLOW BASE [HEAD]: prints run=true|false for
        # $GITHUB_OUTPUT, and why on stderr.
        run, why = affected(sys.argv[2], *sys.argv[3:5])
        print(f'run={str(run).lower()}')
        print(f'{sys.argv[2]}: {"run" if run else "skip"} ({why})', file=sys.stderr)
        sys.exit(0)
    out = missing()
    print('\n'.join(out) or 'every workflow runs when what it depends on changes')
    sys.exit(1 if out else 0)
