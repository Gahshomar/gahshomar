"""App icon checks for qa/check.py (rules icon-same-everywhere and touch-icons-full-bleed).

The one Gahshomar icon is data/icons/hicolor/scalable/apps/org.gahshomar.Gahshomar.svg: an ibex
whose round horn is the Persian year (red mark at the top) around a ring, the Gregorian year (blue
mark), on a sand-coloured ground. data/icons/build.mjs writes every platform's icon from the same
drawing, cropped or padded for that platform's mask. So a platform icon passes when

  - its ink (the ibex, the horn and the ring) has the same shape as the reference's, compared as
    blurred images of the ink cropped to its own box (correlation >= MIN_SIMILAR), whatever the
    size, padding or mask; and
  - a full-colour variant also shows the red and blue New Year marks.

A made-up glyph (a letter in a circle, a calendar sign) has a different ink shape and fails.
Sizes under MIN_SIDE px use a simpler drawing and are skipped. SVG icons must contain the
ibex's own path data.
"""
import fnmatch
import os
import re

import numpy as np
from PIL import Image, ImageFilter

REF_SVG = 'data/icons/hicolor/scalable/apps/org.gahshomar.Gahshomar.svg'
REF_PNG = 'data/icons/hicolor/256x256/apps/org.gahshomar.Gahshomar.png'
MIN_SIDE = 56
MIN_SIMILAR = 0.85  # real renderings score 0.98 or more, a letter in a circle or the old icon under 0.2

# Every file that is an app icon somewhere. A new platform adds its icon paths here.
APP_ICONS = [
    'data/icons/hicolor/*/apps/org.gahshomar.Gahshomar.png',
    'ios/*/Assets.xcassets/AppIcon.appiconset/*.png',
    'web/public/icon*.png', 'web/public/apple-touch-icon.png', 'web/public/favicon.ico',
    'android/*/src/main/res/mipmap-*/ic_launcher*.png',
    'fastlane/metadata/android/*/images/icon.png', 'fastlane/metadata/windows/icon.png',
    'garmin/resources*/drawables/launcher_icon.png', 'garmin/store/icon.png',
    'windows/*/Assets/Square*Logo*.png', 'windows/*/Assets/StoreLogo*.png', 'windows/*/Assets/Wide*Logo*.png',
    'windows/*/Assets/*.ico',
    'kde/**/icons/**/*gahshomar*.png', 'linux/**/icons/**/*Gahshomar*.png',
]
APP_ICON_SVGS = ['site/icon.svg', 'web/public/icon*.svg', 'kde/**/*Gahshomar*.svg', 'linux/**/*Gahshomar*.svg',
                 'kde/**/*gahshomar*.svg', 'linux/**/*gahshomar*.svg']

# Icons the OS masks itself: must be opaque, edge to edge, the icon's own ground in the top corners.
MASKED = [
    'ios/*/Assets.xcassets/AppIcon.appiconset/AppIcon*.png',
    'web/public/apple-touch-icon.png', 'web/public/icon-maskable-*.png',
    'fastlane/metadata/android/*/images/icon.png',
]
# Opaque layers (no corner check): Android adaptive backgrounds.
OPAQUE = ['android/*/src/main/res/mipmap-*/ic_launcher_background.png']

NOT_ICON = ('ic_launcher_background',)       # a plain layer, no drawing
LIGHT_INK = ('-dark', '-tinted')             # iOS dark and tinted icons: light ink on a dark ground
NO_MARKS = ('-tinted', '_monochrome')        # drawn in one colour or in greys


def _match(path, patterns):
    for p in patterns:
        if fnmatch.fnmatch(path, p):
            return True
        if '**/' in p and fnmatch.fnmatch(path, p.replace('**/', '')):
            return True
    return False


def _load(path):
    im = Image.open(path)
    if getattr(im, 'format', '') == 'ICO':
        im.size = max(im.info.get('sizes', [im.size]))
    return im.convert('RGBA')


def ink_vector(im, path=''):
    a = np.asarray(im).astype(np.float32)
    w = a[..., 3] / 255
    if '_monochrome' in path:
        w = np.clip(w * 2, 0, 1)  # the horn is half see-through
    else:
        # Only solid pixels: a tile's soft edge over its shadow is dark too.
        lum = a[..., :3] @ np.array([.299, .587, .114], dtype=np.float32)
        w = (w > 0.98) * np.clip((lum - 70) / 40 if any(x in path for x in LIGHT_INK) else (170 - lum) / 40, 0, 1)
    ys, xs = np.nonzero(w > 0.5)
    if len(xs) < 20:
        return None
    crop = w[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    small = Image.fromarray((crop * 255).astype('uint8')).resize((96, 120), Image.LANCZOS)
    v = np.asarray(small.filter(ImageFilter.GaussianBlur(2.5))).astype(np.float64).ravel()
    v -= v.mean()
    n = np.linalg.norm(v)
    return v / n if n else None


def marks(im):
    """How much of the opaque area is the red (Nowruz) and the blue (1 January) mark."""
    a = np.asarray(im).astype(int)
    r, g, b, al = a[..., 0], a[..., 1], a[..., 2], a[..., 3]
    red = (al > 200) & (r > 190) & (g < 135) & (b < 90)
    blue = (al > 200) & (b > 150) & (r < 130) & (b - r > 60)
    n = max(int((al > 200).sum()), 1)
    return red.sum() / n, blue.sum() / n


def check_same(root, files):
    bad = []
    ref = ink_vector(_load(os.path.join(root, REF_PNG)))
    svg = open(os.path.join(root, REF_SVG), encoding='utf-8').read()
    ibex = re.search(r'\sd="([^"]+)"', svg).group(1)  # the first path is the body
    for p in files:
        full = os.path.join(root, p)
        if _match(p, APP_ICON_SVGS) and p != REF_SVG:
            if ibex not in open(full, encoding='utf-8', errors='replace').read():
                bad.append(f'{p}: does not contain the ibex of {REF_SVG}')
            continue
        if not _match(p, APP_ICONS) or any(s in p for s in NOT_ICON):
            continue
        im = _load(full)
        if min(im.size) < MIN_SIDE:
            continue
        v = ink_vector(im, p)
        score = None if v is None else float(ref @ v)
        if score is None or score < MIN_SIMILAR:
            bad.append(f'{p}: not the Gahshomar icon (similarity {score if score is None else round(score, 2)}, '
                       f'needs {MIN_SIMILAR}); write it with data/icons/build.mjs')
            continue
        if not any(s in p for s in NO_MARKS) and min(marks(im)) < 0.003:
            bad.append(f'{p}: the red or the blue New Year mark of the Gahshomar icon is missing')
    return bad


def check_full_bleed(root, files):
    bad = []
    for p in files:
        masked, opaque = _match(p, MASKED), _match(p, OPAQUE)
        if not (masked or opaque):
            continue
        a = np.asarray(_load(os.path.join(root, p))).astype(int)
        if (a[..., 3] < 255).any():
            bad.append(f'{p}: has transparent pixels; the OS masks this icon itself, so it must be opaque edge to edge')
            continue
        if masked:
            h, w = a.shape[:2]
            k = max(2, w // 64)
            dark = any(x in p for x in LIGHT_INK)
            for name, patch in (('top-left', a[:k, :k]), ('top-right', a[:k, -k:])):
                r, g, b = (patch[..., i].mean() for i in range(3))
                if not (max(r, g, b) < 70 if dark else r > 225 and 200 < g < 235 and 160 < b < 205):
                    bad.append(f'{p}: {name} corner is rgb({r:.0f},{g:.0f},{b:.0f}), not the icon\'s ground: '
                               'the icon has its own margin or corners, which shows as a frame once the OS masks it')
                    break
    return bad
