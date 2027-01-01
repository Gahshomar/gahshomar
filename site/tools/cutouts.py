#!/usr/bin/env python3
"""The website's pictures of widgets, the event editor and the front page's two phones (site/shots/w/), made of the apps' own CI screenshots.

  site/tools/fetch-apple-bezels.sh DIR
  APPLE_BEZELS=DIR python3 site/tools/cutouts.py RAW

RAW holds the unpacked artifacts of green master runs: RAW/ios = ios-screenshots-ui, RAW/android =
screenshots (android.yml), RAW/ios-system = ios-screenshots-newest-iphone-system.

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

# ---- Control Center, the iPhone's own screen with the app's two controls -------------------
# The simulator cannot turn its clock, so the controls show the real day of the run.
for L, name in (('en', '7-done'), ('fa', '8-persian')):
    control = apple(IPH, rgb(RAW + f'ios-system/newest/control-center-{name}.png'), 1240)
    for s in 'ld':
        write(control, f'control-{L}-{s}', 620)

# ---- an open foldable: the border between the two panes lies on the fold (FoldTest.kt) ------
for L in LANGS:
    im = rgb(SCREENS + f'fold/book-{L}-100.png')
    h = im.height + 110  # the status bar, which the camera stands in
    w = round(h * 2076 / 2152)
    screen = Image.new('RGB', (w, h), im.getpixel((4, 4)))
    screen.paste(im, ((w - im.width) // 2, 110))
    for s in 'ld':
        write(android('pixel_10_pro_fold/default', screen, 2000), f'fold-{L}-{s}', 1100)

# ---- the two phones at the top of the front page ------------------------------------------
def tall_on_pixel(im, bar=120):
    """A whole screen on a Pixel 9, nothing cut off: under a status bar, and as much wider as that needs."""
    h = im.height + bar
    w = max(im.width, round(h * 1080 / 2424))
    left = (w - im.width) // 2
    out = Image.new('RGB', (w, h), im.getpixel((4, 4)))
    for x, at, width in ((0, 0, left), (im.width - 1, left + im.width, w - im.width - left)):
        if width:
            out.paste(im.crop((x, 0, x + 1, im.height)).resize((width, im.height)), (at, bar))
    out.paste(im, (left, bar))
    return android('pixel_9', out, 560)

for L in LANGS:
    for scheme, s in SCHEMES:
        write(tall_on_pixel(rgb(SCREENS + f'phone-calendar-{L}-{scheme}.png')), f'lineup-android-{L}-{s}')
        write(apple(IPH, rgb(RAW + f'ios/main-{L}-{scheme}.png'), 560), f'lineup-iphone-{L}-{s}')
