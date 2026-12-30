#!/usr/bin/env python3
"""The website's pictures of single widgets and panels (site/shots/w/), cut out of the apps' own CI screenshots.

  site/tools/fetch-apple-bezels.sh DIR
  APPLE_BEZELS=DIR python3 site/tools/cutouts.py RAW

RAW holds the unpacked artifacts of green master runs: RAW/ios = ios-screenshots-ui, RAW/android =
screenshots (android.yml), RAW/mac = mac-screenshots-ui,
RAW/windows = website-shots (windows.yml).

Not run by CI: the pieces are found by their place on the screen, which moves when a layout changes, so
somebody must look at the result. check_sync.py warns when these pictures are older than the apps. After a
run, set the commits of the cutouts groups in sources.json.
Shadows are part of the pictures: Safari shows a square around a picture with a CSS drop-shadow filter.
"""
import sys, os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from frame import *

RAW = sys.argv[1].rstrip('/') + '/'
OUT = SH + 'w/'
os.makedirs(OUT, exist_ok=True)
SCREENS = RAW + 'android/app/build/screenshots/'
IPH = 'Bezel-iPhone-18/PNG/iPhone 18 Pro/iPhone 18 Pro - Black - Portrait.png'
LANGS, SCHEMES = ('en', 'fa'), (('light', 'l'), ('dark', 'd'))

def rgb(path):
    return Image.open(path).convert('RGB')

def write(im, name, width=None, quality=88):
    if width and im.width > width:
        im = im.resize((width, round(im.height * width / im.width)), Image.LANCZOS)
    im.save(OUT + name + '.webp', quality=quality)
    print(name, im.size)

# ---- iPhone widgets ---------------------------------------------------------------------
# Cut and put together in frame.py, which the App Store pictures use too (ios/scripts/appstore-pictures.py).
ios = {}
for L in LANGS:
    for scheme, s in SCHEMES:
        screen = rgb(RAW + f'ios/widgets-{L}-{scheme}.png')
        for size in IOS_WIDGETS:
            ios[size, L, s] = ios_widget(screen, size, L == 'fa', s == 'd')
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
