#!/usr/bin/env bash
# Puts the Store version into the app manifest:
#   windows/scripts/store-version.sh <Package.appxmanifest> <version a.b.c.0>
set -euo pipefail
"$(command -v python3 || command -v python)" - "$1" "$2" <<'PY'
import re, sys
path, version = sys.argv[1:]
s = open(path, encoding='utf-8').read()
s, n = re.subn(r'(<Identity\b[^>]*\bVersion=")[^"]*(")', lambda m: m.group(1) + version + m.group(2), s, count=1)
assert n == 1, 'Identity Version not found'
open(path, 'w', encoding='utf-8').write(s)
print(f'{path}: version {version}')
PY
