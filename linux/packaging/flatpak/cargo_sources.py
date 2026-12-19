#!/usr/bin/env python3
"""Writes cargo-sources.json from the workspace's Cargo.lock: every crate as a download that
flatpak-builder checks by its crates.io checksum, unpacked into cargo/vendor, and a cargo
config that builds from there offline (Flathub builds have no network). Same scheme as
kde/flatpak/cargo_sources.py.
  python3 linux/packaging/flatpak/cargo_sources.py            write it
  python3 linux/packaging/flatpak/cargo_sources.py --check    fail when it is out of date (CI)"""
import json, os, sys, tomllib

HERE = os.path.dirname(os.path.abspath(__file__))
lock = tomllib.load(open(os.path.join(HERE, '..', '..', '..', 'Cargo.lock'), 'rb'))
sources = []
for p in lock['package']:
    if not p.get('source', '').startswith('registry+'):
        continue  # the workspace's own crates come from the repository
    name, ver, sha = p['name'], p['version'], p['checksum']
    dest = f'cargo/vendor/{name}-{ver}'
    sources.append({'type': 'archive', 'archive-type': 'tar-gzip',
                    'url': f'https://static.crates.io/crates/{name}/{name}-{ver}.crate',
                    'sha256': sha, 'dest': dest})
    sources.append({'type': 'inline', 'contents': json.dumps({'package': sha, 'files': {}}),
                    'dest': dest, 'dest-filename': '.cargo-checksum.json'})
sources.append({'type': 'inline', 'dest': 'cargo', 'dest-filename': 'config.toml',
                'contents': '[source.crates-io]\nreplace-with = "vendored-sources"\n\n'
                            '[source.vendored-sources]\ndirectory = "cargo/vendor"\n'})
text = json.dumps(sources, indent=2) + '\n'
path = os.path.join(HERE, 'cargo-sources.json')
if '--check' in sys.argv:
    if not os.path.exists(path) or open(path).read() != text:
        sys.exit('linux/packaging/flatpak/cargo-sources.json is out of date: run python3 linux/packaging/flatpak/cargo_sources.py')
    print('cargo-sources.json matches Cargo.lock')
else:
    open(path, 'w').write(text)
