#!/usr/bin/env python3
"""Copies the screenshots attached to an .xcresult bundle into a folder, named as the test named
them (XCTAttachment.name + .png). The macOS UI test runner is sandboxed and cannot write them itself.
Usage: xcresult-shots.py <bundle.xcresult> <out dir>"""
import json, os, shutil, subprocess, sys, tempfile

bundle, out = sys.argv[1], sys.argv[2]
if not os.path.exists(bundle):
    sys.exit(0)
os.makedirs(out, exist_ok=True)
tmp = tempfile.mkdtemp()
subprocess.run(['xcrun', 'xcresulttool', 'export', 'attachments', '--path', bundle, '--output-path', tmp], check=True)
manifest = json.load(open(os.path.join(tmp, 'manifest.json')))
n = 0
for test in manifest:
    for a in test.get('attachments', []):
        if not a['exportedFileName'].lower().endswith(('.png', '.jpg', '.jpeg', '.heic')):
            continue  # debug descriptions and other text
        name = a.get('suggestedHumanReadableName', a['exportedFileName'])
        # "main-fa-light_0_<uuid>.png" -> "main-fa-light.png"
        base = name.split('_0_')[0].rsplit('.', 1)[0]
        base = ''.join(c if c.isalnum() or c in '-_.' else '-' for c in base)
        shutil.copy(os.path.join(tmp, a['exportedFileName']), os.path.join(out, base + '.png'))
        n += 1
print(f'{n} screenshots in {out}')
