#!/usr/bin/env python3
"""The website's Windows tray picture (win-tray-<lang>.png, site/tools/sources.json): the tray
flyout, the same with its 3x4 months open, and the widgets, side by side on a light wallpaper.

  python3 windows/scripts/compose-tray.py <website-shots dir> <widget pictures dir>

Reads tray-<lang>.png and tray-months-<lang>.png (ScreenTests.Tray) and removes them, and the
light widget pictures of render-widgets.mjs (drawn at twice their size)."""
import os, sys
from PIL import Image, ImageDraw, ImageFilter

shots, widgets = sys.argv[1:3]
W, H, GAP, PAD = 1400, 614, 24, 24


def wallpaper(w, h):
    # a soft blue gradient, close to Windows 11's default light wallpaper
    top, bottom = (222, 233, 247), (183, 205, 238)
    im = Image.new('RGB', (w, h))
    d = ImageDraw.Draw(im)
    for y in range(h):
        t = y / (h - 1)
        d.line([(0, y), (w, y)], fill=tuple(round(a + (b - a) * t) for a, b in zip(top, bottom)))
    return im


def trim(im):
    # the window's rectangle includes its invisible resize border, where the desktop shows
    return im.crop((8, 1, im.width - 8, im.height - 8))


def fit(im, h):
    return im.resize((round(im.width * h / im.height), h), Image.LANCZOS)


def card(im):
    # a widget as the board shows it: rounded corners and a faint shadow
    im = im.convert('RGBA')
    mask = Image.new('L', im.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, im.width - 1, im.height - 1], 12, fill=255)
    im.putalpha(mask)
    out = Image.new('RGBA', (im.width + 24, im.height + 24), (0, 0, 0, 0))
    shadow = Image.new('RGBA', out.size, (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle([12, 14, im.width + 11, im.height + 13], 12, fill=(0, 0, 0, 40))
    out.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(6)))
    out.alpha_composite(im, (12, 12))
    return out


for lang in ['fa', 'en']:
    tray, months = (os.path.join(shots, f'{k}-{lang}.png') for k in ['tray', 'tray-months'])
    if not os.path.exists(tray):
        continue
    parts = [card(fit(trim(Image.open(tray).convert('RGB')), H - 2 * PAD))]
    if os.path.exists(months):
        parts.append(card(fit(trim(Image.open(months).convert('RGB')), H - 2 * PAD)))
    room = W - sum(p.width for p in parts) - GAP * len(parts) - PAD
    month = card(Image.open(os.path.join(widgets, f'widget-month-{lang}-light.png')))
    small = card(Image.open(os.path.join(widgets, f'widget-today-small-{lang}-light.png')))
    medium = card(Image.open(os.path.join(widgets, f'widget-today-medium-{lang}-light.png')))
    # the board: the large month widget beside a column of the small and medium ones
    board = Image.new('RGBA', (month.width + max(small.width, medium.width), max(month.height, small.height + medium.height)), (0, 0, 0, 0))
    board.alpha_composite(month, (0, 0))
    board.alpha_composite(small, (month.width, 0))
    board.alpha_composite(medium, (month.width, small.height))
    scale = min((H - 2 * PAD) / board.height, room / board.width)
    board = board.resize((round(board.width * scale), round(board.height * scale)), Image.LANCZOS)

    # the board at the left, the flyouts at the right, where the taskbar's tray is
    out = wallpaper(W, H)
    out.paste(board, (PAD, (H - board.height) // 2), board)
    x = W - PAD
    for p in parts:
        x -= p.width
        out.paste(p, (x, (H - p.height) // 2), p)
        x -= GAP
    out.save(os.path.join(shots, f'win-tray-{lang}.png'))
    os.remove(tray)
    if os.path.exists(months):
        os.remove(months)
    print(f'win-tray-{lang}.png', out.size)
