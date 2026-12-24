#!/usr/bin/env python3
"""The widget picker's pictures, cut from the screenshots of the real widgets.

Run after `./gradlew :app:recordRoborazziPlayDebug --tests '*WidgetPreviews'` whenever a widget's look changes."""
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

APP = Path(__file__).resolve().parent.parent / "app"
WIDTH_DP = {"today": 170, "coming": 360, "month": 360}

for lang, folder in (("en", "drawable-nodpi"), ("fa", "drawable-fa-nodpi")):
    out = APP / "src/main/res" / folder
    out.mkdir(parents=True, exist_ok=True)
    for name, width in WIDTH_DP.items():
        im = Image.open(APP / f"build/screenshots/preview-{name}-{lang}.png").convert("RGBA")
        scale = im.width / (width + 32)  # 16 dp of wallpaper on each side
        pad = round(16 * scale)
        im = im.crop((pad, pad, im.width - pad, im.height - pad))
        mask = Image.new("L", (im.width * 4, im.height * 4), 0)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, mask.width - 1, mask.height - 1), 24 * scale * 4, fill=255)
        im.putalpha(ImageChops.multiply(im.getchannel("A"), mask.resize(im.size, Image.LANCZOS)))
        if im.width > 600:
            im = im.resize((600, round(im.height * 600 / im.width)), Image.LANCZOS)
        im.save(out / f"widget_{name}_preview.png")
