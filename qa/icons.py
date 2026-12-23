"""App icon checks for qa/check.py (rules icon-same-everywhere and touch-icons-full-bleed).

The one Gahshomar icon is data/icons/hicolor/scalable/apps/org.gahshomar.Gahshomar.svg: an
orange header band over a light page with the handwritten wordmark. Every platform's icon is a
rendering of it, cropped or padded for that platform's mask. So a platform icon passes when

  - its dark ink (the wordmark) has the same shape as the reference's, compared as blurred
    images of the ink cropped to its own box (correlation >= MIN_SIMILAR), whatever the size,
    padding or mask; and
  - a full-colour variant also shows the orange band.

A made-up glyph (a letter in a circle, a calendar sign) has a different ink shape and fails.
Sizes under MIN_SIDE px are hand-simplified and skipped. SVG icons must contain the wordmark's
own path data.
"""
import fnmatch
import os
import re

import numpy as np
from PIL import Image, ImageFilter

REF_SVG = 'data/icons/hicolor/scalable/apps/org.gahshomar.Gahshomar.svg'
REF_PNG = 'data/icons/hicolor/256x256/apps/org.gahshomar.Gahshomar.png'
MIN_SIDE = 56
MIN_SIMILAR = 0.6  # real renderings score 0.70-0.96, a letter in a circle about 0.16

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

# Icons the OS masks itself: must be opaque, edge to edge, orange band at the top corners.
MASKED = [
    'ios/*/Assets.xcassets/AppIcon.appiconset/AppIcon.png',
    'web/public/apple-touch-icon.png', 'web/public/icon-maskable-*.png',
    'fastlane/metadata/android/*/images/icon.png',
]
# Opaque layers (no band check): Android adaptive backgrounds.
OPAQUE = ['android/*/src/main/res/mipmap-*/ic_launcher_background.png']

NOT_ICON = ('ic_launcher_background',)       # a plain layer, no wordmark
INK_ONLY = ('_foreground', '_monochrome', 'unplated')  # layers or plates without the band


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


def ink_vector(im, alpha_only=False):
    a = np.asarray(im).astype(np.float32)
    al = a[..., 3] / 255
    if alpha_only:
        w = al
    else:
        lum = a[..., :3] @ np.array([.299, .587, .114], dtype=np.float32)
        sat = a[..., :3].max(-1) - a[..., :3].min(-1)
        w = al * np.clip((190 - lum) / 140, 0, 1) * (sat < 60)
    ys, xs = np.nonzero(w > 0.5)
    if len(xs) < 20:
        return None
    crop = w[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    small = Image.fromarray((crop * 255).astype('uint8')).resize((128, 80), Image.LANCZOS)
    v = np.asarray(small.filter(ImageFilter.GaussianBlur(2.5))).astype(np.float64).ravel()
    v -= v.mean()
    n = np.linalg.norm(v)
    return v / n if n else None


def orange_share(im):
    a = np.asarray(im).astype(int)
    r, g, b, al = a[..., 0], a[..., 1], a[..., 2], a[..., 3]
    orange = (al > 200) & (r > 190) & (g > 70) & (g < 160) & (b < 90)
    return orange.sum() / max(int((al > 200).sum()), 1)  # of the opaque area (wide tiles are mostly transparent)


def similarity(ref, path):
    im = _load(path)
    v = ink_vector(im, alpha_only='_monochrome' in path)
    return None if v is None else float(ref @ v), im


def check_same(root, files):
    bad = []
    ref = ink_vector(_load(os.path.join(root, REF_PNG)))
    svg = open(os.path.join(root, REF_SVG), encoding='utf-8').read()
    wordmark = max(re.findall(r'\sd="([^"]+)"', svg), key=len)
    for p in files:
        full = os.path.join(root, p)
        if _match(p, APP_ICON_SVGS) and p != REF_SVG:
            if wordmark not in open(full, encoding='utf-8', errors='replace').read():
                bad.append(f'{p}: does not contain the Gahshomar wordmark from {REF_SVG}')
            continue
        if not _match(p, APP_ICONS) or any(s in p for s in NOT_ICON):
            continue
        im = _load(full)
        if min(im.size) < MIN_SIDE:
            continue
        v = ink_vector(im, alpha_only='_monochrome' in p)
        score = None if v is None else float(ref @ v)
        if score is None or score < MIN_SIMILAR:
            bad.append(f'{p}: not the Gahshomar icon (wordmark similarity {score if score is None else round(score, 2)}, '
                       f'needs {MIN_SIMILAR}); render it from {REF_SVG}')
            continue
        if not any(s in p for s in INK_ONLY) and orange_share(im) < 0.04:
            bad.append(f'{p}: the orange header band of the Gahshomar icon is missing')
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
            for name, patch in (('top-left', a[:k, :k]), ('top-right', a[:k, -k:])):
                r, g, b = (patch[..., i].mean() for i in range(3))
                if not (r > 180 and 70 < g < 170 and b < 100):
                    bad.append(f'{p}: {name} corner is rgb({r:.0f},{g:.0f},{b:.0f}), not the orange band: '
                               'the icon has its own margin or corners, which shows as a frame once the OS masks it')
                    break
    return bad
