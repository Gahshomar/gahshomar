#!/usr/bin/env python3
"""Store screenshots: the watch screen cut out of simulator window pictures.

    store-shots.py INDIR OUTDIR DEVICE...

Takes INDIR/DEVICE-*.png from ci-shots.sh, keeps only the display (round,
transparent outside) and writes OUTDIR/DEVICE-*.png.
"""
import glob
import json
import os
import sys

from PIL import Image, ImageDraw

MENU_BAR = 24  # as in sim-button.py

indir, outdir, devices = sys.argv[1], sys.argv[2], sys.argv[3:]
os.makedirs(outdir, exist_ok=True)
for device in devices:
    sim = json.load(open(os.path.expanduser(f"~/.Garmin/ConnectIQ/Devices/{device}/simulator.json")))
    d = sim["display"]["location"]
    box = (d["x"], d["y"] + MENU_BAR, d["x"] + d["width"], d["y"] + MENU_BAR + d["height"])
    mask = Image.new("L", (d["width"] * 4, d["height"] * 4), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, mask.width - 1, mask.height - 1], fill=255)
    mask = mask.resize((d["width"], d["height"]), Image.LANCZOS)
    for path in sorted(glob.glob(os.path.join(indir, f"{device}-*.png"))):
        if any(part in path for part in ("-empty-", "-language", "-switched")):
            continue  # test pictures, not for the listing
        im = Image.open(path).convert("RGBA").crop(box)
        im.putalpha(mask)
        im.save(os.path.join(outdir, os.path.basename(path)))
        print(os.path.basename(path))
