#!/usr/bin/env bash
# Puts the version and, when given, the Store's package identity into the app manifest:
#   windows/scripts/store-identity.sh <Package.appxmanifest> <version a.b.c.0> [name publisher display-name]
# The repository keeps a placeholder identity (Gahshomar, CN=Gahshomar) for CI test builds.
set -euo pipefail
file=$1 version=$2 name=${3:-} publisher=${4:-} display=${5:-}
python3 - "$file" "$version" "$name" "$publisher" "$display" <<'PY'
import re, sys
path, version, name, publisher, display = sys.argv[1:]
s = open(path, encoding='utf-8').read()
def attr(tag, key, value):
    global s
    s, n = re.subn(rf'(<{tag}\b[^>]*\b{key}=")[^"]*(")', lambda m: m.group(1) + value + m.group(2), s, count=1)
    assert n == 1, f'{tag} {key} not found'
attr('Identity', 'Version', version)
if name: attr('Identity', 'Name', name)
if publisher: attr('Identity', 'Publisher', publisher)
if display:
    s, n = re.subn(r'<PublisherDisplayName>[^<]*</PublisherDisplayName>', f'<PublisherDisplayName>{display}</PublisherDisplayName>', s, count=1)
    assert n == 1
open(path, 'w', encoding='utf-8').write(s)
print(f'{path}: version {version}' + (f', identity {name}' if name else ''))
PY
