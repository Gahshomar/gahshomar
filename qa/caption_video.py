#!/usr/bin/env python3
"""Adds the standard caption band to a recorded video (rule videos-captioned).

  python3 qa/caption_video.py IN.mp4 STEPS.json OUT.mp4 [--lang fa|en] [--font FONT.ttf]

STEPS.json is a list of steps, each the time it starts (seconds from the start of IN) and the
text that names it, in the video's language:

  [{"t": 0, "text": "Today in Persian and Gregorian"}, {"t": 4.5, "text": "Switch to Gregorian"}]

Each caption shows from its own t until the next one; the first starts at 0 whatever its t.
The band is added BELOW the picture (the app is never covered): solid #111, full width, 9% of
the height (at least 56 px), with the caption centred in light text. Persian text is shaped
and set right to left (Pillow with raqm). qa/media.py checks the result.

Needs ffmpeg and Pillow; Persian needs the Vazirmatn font (Ubuntu: fonts-vazirmatn) or --font.
"""
import argparse
import json
import os
import subprocess
import sys
import tempfile

from PIL import Image, ImageDraw, ImageFont, features

BAND = (17, 17, 17)
TEXT = (245, 245, 245)
RULE = (64, 64, 64)
FONTS = {
    'fa': ['/usr/share/fonts/truetype/vazirmatn/Vazirmatn-Medium.ttf', 'Vazirmatn-Medium.ttf', 'Vazirmatn-Regular.ttf'],
    'en': ['/usr/share/fonts/truetype/vazirmatn/Vazirmatn-Medium.ttf', '/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf',
           'DejaVuSans.ttf', 'Arial.ttf'],
}


def probe(path):
    r = subprocess.run(['ffprobe', '-v', 'error', '-select_streams', 'v:0', '-show_entries',
                        'stream=width,height:format=duration', '-of', 'json', path],
                       capture_output=True, text=True, check=True)
    j = json.loads(r.stdout)
    s = j['streams'][0]
    return s['width'], s['height'], float(j['format']['duration'])


def font(lang, size, path=None):
    for p in ([path] if path else []) + FONTS[lang]:
        try:
            return ImageFont.truetype(p, size, layout_engine=ImageFont.Layout.RAQM
                                      if features.check('raqm') else ImageFont.Layout.BASIC)
        except OSError:
            continue
    raise SystemExit(f'no font for {lang}: install fonts-vazirmatn or pass --font')


def render(text, w, h, lang, font_path):
    im = Image.new('RGB', (w, h), BAND)
    d = ImageDraw.Draw(im)
    # a lighter rule on top keeps the band apart from a dark picture (dark mode)
    # (at least 3 rows once qa/media.py scales the frame to 960 px wide)
    rule = max(4, round(h * 0.06), -(-3 * w // 960) + 1)
    d.rectangle((0, 0, w - 1, rule - 1), fill=RULE)
    size = int(h * 0.46)
    while True:
        f = font(lang, size, font_path)
        kw = {'direction': 'rtl', 'language': 'fa'} if lang == 'fa' and features.check('raqm') else {}
        box = d.textbbox((0, 0), text, font=f, **kw)
        if box[2] - box[0] <= w * 0.94 or size <= 12:
            break
        size -= 2
    x = (w - (box[2] - box[0])) / 2 - box[0]
    y = rule + (h - rule - (box[3] - box[1])) / 2 - box[1]
    d.text((x, y), text, font=f, fill=TEXT, **kw)
    return im


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('src')
    ap.add_argument('steps')
    ap.add_argument('out')
    ap.add_argument('--lang', choices=['fa', 'en'])
    ap.add_argument('--font')
    a = ap.parse_args()
    lang = a.lang or ('fa' if os.path.splitext(a.out)[0].endswith('-fa') else 'en')
    steps = sorted(json.load(open(a.steps)), key=lambda s: s['t'])
    if not steps:
        sys.exit('no steps')
    w, h, dur = probe(a.src)
    bh = max(56, round(h * 0.09)) // 2 * 2
    with tempfile.TemporaryDirectory() as tmp:
        inputs, chain = [], f'[0:v]pad={w}:{h + bh}:0:0:color=0x111111[v0]'
        last = 'v0'
        for i, s in enumerate(steps):
            start = 0 if i == 0 else s['t']
            end = steps[i + 1]['t'] if i + 1 < len(steps) else dur + 1
            png = os.path.join(tmp, f'{i}.png')
            render(s['text'], w, bh, lang, a.font).save(png)
            inputs += ['-i', png]
            chain += f';[{last}][{i + 1}:v]overlay=0:{h}:enable=\'between(t,{start:.3f},{end:.3f})\'[v{i + 1}]'
            last = f'v{i + 1}'
        cmd = ['ffmpeg', '-v', 'error', '-y', '-i', a.src, *inputs, '-filter_complex', chain, '-map', f'[{last}]',
               '-map', '0:a?', '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '23', '-movflags', '+faststart', a.out]
        subprocess.run(cmd, check=True)
    print(a.out)


if __name__ == '__main__':
    main()
