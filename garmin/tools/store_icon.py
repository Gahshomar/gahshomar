#!/usr/bin/env python3
"""The Connect IQ Store icon: the launcher icon's ring and "ش", drawn at 500 px.

Usage: store_icon.py TTF_DIR OUT.png   (TTF_DIR holds Vazirmatn-Medium.ttf, as for fonts.py)
White on black only, so the same icon suits 64-colour and AMOLED watches.
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

S = 500
SCALE = 4  # drawn large, then scaled down for smooth edges


def main():
    ttf_dir, out = sys.argv[1], sys.argv[2]
    n = S * SCALE
    im = Image.new("RGB", (n, n), "black")
    d = ImageDraw.Draw(im)
    # Ring: the launcher icon's proportions (4..76 of 80, stroke 4).
    m, w = n * 4 // 80, n * 4 // 80
    d.ellipse([m, m, n - m, n - m], outline="white", width=w)
    font = ImageFont.truetype(os.path.join(ttf_dir, "Vazirmatn-Medium.ttf"), n * 44 // 100,
                              layout_engine=ImageFont.Layout.RAQM)
    l, t, r, b = d.textbbox((0, 0), "ش", font=font, direction="rtl")
    d.text(((n - (r - l)) / 2 - l, (n - (b - t)) / 2 - t), "ش", font=font, fill="white", direction="rtl")
    im.resize((S, S), Image.LANCZOS).save(out)


if __name__ == "__main__":
    main()
