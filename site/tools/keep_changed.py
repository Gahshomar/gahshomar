#!/usr/bin/env python3
"""After re-framing: keeps only the pictures that really changed. A picture that differs from the
committed one by less than 0.2% of its pixels (encoder or anti-aliasing noise) is put back, so a
rebuild that changes nothing visible makes no commit. Prints the pictures that changed."""
import io, subprocess, sys
from PIL import Image, ImageChops

out = subprocess.run(['git', 'status', '--porcelain', '--untracked-files=all', '--', 'site/shots'], capture_output=True, text=True, check=True).stdout
changed = []
for line in out.splitlines():
    path = line[3:]
    if not path.endswith(('.webp', '.png')):
        continue
    if line.startswith('??'):
        changed.append(path); continue
    old = subprocess.run(['git', 'show', 'HEAD:' + path], capture_output=True, check=True).stdout
    a, b = Image.open(io.BytesIO(old)).convert('RGBA'), Image.open(path).convert('RGBA')
    if a.size == b.size:
        diff = ImageChops.difference(a, b).convert('L').point(lambda v: 255 if v > 24 else 0)
        if sum(diff.histogram()[255:]) / (a.width * a.height) < 0.002:
            subprocess.run(['git', 'checkout', '--', path], check=True); continue
    changed.append(path)
if changed:
    print('\n'.join(changed))
