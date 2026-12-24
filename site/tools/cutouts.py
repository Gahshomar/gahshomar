#!/usr/bin/env python3
"""The website's pictures of single widgets and panels (site/shots/w/), cut out of the apps' own CI screenshots.

  site/tools/fetch-apple-bezels.sh DIR
  APPLE_BEZELS=DIR python3 site/tools/cutouts.py RAW

RAW holds the unpacked artifacts of green master runs: RAW/ios = ios-screenshots-ui, RAW/android =
screenshots (android.yml), RAW/android-store = store-shots, RAW/mac = mac-screenshots-ui,
RAW/windows = website-shots (windows.yml).

Not run by CI: the pieces are found by their place on the screen, which moves when a layout changes, so
somebody must look at the result. check_sync.py warns when these pictures are older than the apps. After a
run, set the commits of the cutouts groups in sources.json.
Shadows are part of the pictures: Safari shows a square around a picture with a CSS drop-shadow filter.
"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from frame import *
import numpy as np

RAW = sys.argv[1].rstrip('/') + '/'
OUT = SH + 'w/'
os.makedirs(OUT, exist_ok=True)
SCREENS = RAW + 'android/app/build/screenshots/'
STORE = RAW + 'android-store/app/build/store-shots/%s/images/phoneScreenshots/%d.png'
IPH = 'Bezel-iPhone-18/PNG/iPhone 18 Pro/iPhone 18 Pro - Black - Portrait.png'
LANGS, SCHEMES = ('en', 'fa'), (('light', 'l'), ('dark', 'd'))

def rgb(path):
    return Image.open(path).convert('RGB')

def write(im, name, width=None, quality=88):
    if width and im.width > width:
        im = im.resize((width, round(im.height * width / im.width)), Image.LANCZOS)
    im.save(OUT + name + '.webp', quality=quality)
    print(name, im.size)

def rounded(im, r, inset=0):
    """im with round, smooth corners."""
    k = 4
    m = Image.new('L', (im.width * k, im.height * k), 0)
    ImageDraw.Draw(m).rounded_rectangle((inset * k, inset * k, m.width - 1 - inset * k, m.height - 1 - inset * k), r * k, fill=255)
    im = im.convert('RGBA')
    im.putalpha(m.resize(im.size, Image.LANCZOS))
    return im

# ---- iPhone widgets ---------------------------------------------------------------------
# The test screen has a coloured wallpaper that shines through the widgets.
BOXES = {'small': (53, 249, 510, 510), 'medium': (45, 813, 1089, 509), 'large': (44, 1376, 1092, 1147)}

def neutral(im, dark):
    """Takes the wallpaper's tint out: the card back to white or #1C1C1E, text and accents kept."""
    a = np.asarray(im.convert('RGB')).astype(np.float32)
    h, w, _ = a.shape
    y, x = np.mgrid[0:h, 0:w]
    y, x = y / h, x / w
    terms = lambda x, y: np.stack([np.ones_like(x), x, y, x * y, y * y], -1)
    ground = np.abs(a - np.median(a.reshape(-1, 3), 0)).max(-1) < 14
    ground[:, :30] = ground[:, -30:] = ground[:30] = ground[-30:] = False
    bg = terms(x, y) @ np.linalg.lstsq(terms(x[ground], y[ground])[::7], a[ground][::7], rcond=None)[0]
    if dark:
        card = np.array([28, 28, 30.])
        r = 255 - (255 - a) * (255 - card) / (255 - bg)
    else:
        card = 255.
        r = a * 255 / bg
    r = np.where(np.abs(a - bg).max(-1, keepdims=True) < 5, card, r)
    grey = r.max(-1, keepdims=True) - r.min(-1, keepdims=True) < 34
    r = np.where(grey, r.mean(-1, keepdims=True), r)
    return Image.fromarray(r.clip(0, 255).astype(np.uint8))

ios = {}
for L in LANGS:
    for scheme, s in SCHEMES:
        screen = rgb(RAW + f'ios/widgets-{L}-{scheme}.png')
        for size, (x, y, w, h) in BOXES.items():
            if L == 'fa':
                x = screen.width - x - w
            ios[size, L, s] = rounded(neutral(screen.crop((x, y, x + w, y + h)), s == 'd'), 80, 3)
            write(ios[size, L, s], f'ios-{size}-{L}-{s}', 784)

# all four together, with a soft shadow in light
for L in LANGS:
    for _, s in SCHEMES:
        group = Image.new('RGBA', (1092, 2238), (0, 0, 0, 0))
        group.alpha_composite(ios['small', L, s], (0, 0))
        group.alpha_composite(ios['small', 'fa' if L == 'en' else 'en', s], (582, 0))
        group.alpha_composite(ios['medium', L, s], (1, 546))
        group.alpha_composite(ios['large', L, s], (0, 1091))
        pad = 70
        out = Image.new('RGBA', (group.width + 2 * pad, group.height + 2 * pad), (0, 0, 0, 0))
        if s == 'l':
            shadow = Image.new('L', out.size, 0)
            shadow.paste(group.getchannel('A').point(lambda v: v * 30 // 255), (pad, pad + 14))
            out.putalpha(shadow.filter(ImageFilter.GaussianBlur(26)))
        out.alpha_composite(group, (pad, pad))
        write(out, f'widgets-{L}-{s}', 860)

# ---- Android widgets --------------------------------------------------------------------
for L in LANGS:
    for scheme, s in SCHEMES:
        for k in ('coming', 'month'):
            im = rgb(SCREENS + f'widget-{k}-{L}' + ('-dark' if s == 'd' else '') + '.png')
            write(rounded(im.crop((48, 48, im.width - 48, im.height - 48)), 84), f'and-{k}-{L}-{s}', 720)

# ---- the day in the menu bar (Mac, dark) and the notification area (Windows, light) -----
for L, box in (('en', (1581, 33, 1881, 562)), ('fa', (271, 33, 571, 538))):
    write(rounded(rgb(RAW + f'mac/mac/menubar-{L}-dark.png').crop(box), 16), f'pc-{L}-d')
for L in LANGS:
    write(rounded(rgb(RAW + f'windows/win-tray-{L}.png').crop((1017, 25, 1362, 588)), 8), f'pc-{L}-l', quality=90)

# ---- the event editor in its phone ------------------------------------------------------
def on_pixel(im):
    im = im.resize((1080, round(im.height * 1080 / im.width)), Image.LANCZOS)
    out = Image.new('RGB', (1080, 140 + im.height), im.getpixel((4, 4)))
    out.paste(im, (0, 140))
    return android('pixel_9', out.crop((0, 0, 1080, min(2424, out.height))), 1240)

write(on_pixel(rgb(SCREENS + 'phone-editor-en-light.png')), 'editor-en-l', 620)
write(apple(IPH, rgb(RAW + 'ios/editor-edit-en-dark.png'), 1240), 'editor-en-d', 620)
persian = on_pixel(rgb(SCREENS + 'phone-editor-fa-year-light.png'))
for s in 'ld':  # the dark Persian capture is an empty form
    write(persian, f'editor-fa-{s}', 620)

# ---- the pinned dates, large enough to read on a phone ----------------------------------
for name, path, box in (
    ('en-l', STORE % ('en-US', 2), (0, 1303, 1078, 1885)),
    ('en-d', SCREENS + 'phone-pinned-en-dark.png', (0, 1350, 1236, 2020)),
    ('fa-l', SCREENS + 'phone-pinned-fa-light.png', (0, 1350, 1236, 2100)),
    ('fa-d', SCREENS + 'phone-land-pinned-fa-dark.png', (0, 340, 1170, 1085)),
):
    im = rgb(path).crop(box)
    out = Image.new('RGB', (im.width, im.height + 30), im.getpixel((3, 3)))
    out.paste(im, (0, 20))
    write(rounded(out.resize((1000, round(out.height * 1000 / out.width)), Image.LANCZOS), 40), f'pins-{name}')
