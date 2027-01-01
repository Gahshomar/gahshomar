#!/usr/bin/env python3
"""Builds Gahshomar's Persian bitmap fonts for Garmin watches.

Garmin's system fonts have no Persian letters, and Connect IQ draws custom
fonts glyph by glyph with no shaping. So this script renders every Persian
letter in each of its joined forms (isolated, final, initial, medial) and the
lam-alef ligatures with Vazirmatn, through HarfBuzz (Pillow + raqm), and stores
them at Private Use Area code points so that no firmware bidi step touches
them. The watch then shapes text itself (source/Fa.mc) with the table this
script writes to source/FaGlyphs.mc.

Usage: fonts.py VAZIRMATN_TTF_DIR
Writes resources-round-WxH/fonts/* and source/FaGlyphs.mc next to this folder.
Needs Pillow with raqm (python3 -c "from PIL import features; print(features.check('raqm'))").
"""
import os
import sys
import unicodedata

from PIL import Image, ImageDraw, ImageFont, features

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# Screen widths of the round watches in the manifest (see manifest.xml).
WIDTHS = [218, 240, 260, 280, 360, 390, 416, 454, 466]
# name: (fraction of the screen width, minimum px, weight)
SIZES = {
    "xl": (0.18, 30, "Bold"),
    "l": (0.082, 18, "Bold"),
    "m": (0.068, 16, "SemiBold"),
    "s": (0.058, 14, "Medium"),
    # The date in the glance, as large as the watch's own English there. They hold only the
    # letters dates need (GLANCE).
    "g": (0.1, 22, "Bold"),
    "k": (0.084, 18, "Bold"),  # for longer dates
    "h": (0.072, 14, "Bold"),  # for the longest dates
    # Where the round edge leaves the row little room (watches without a Down button) and the
    # longest dates do not fit in "h": about 70% of "g", and lighter, which is narrower.
    "j": (0.069, 14, "Regular"),
}
PUA = 0xE000
ZWJ = "\u200d"
LETTERS = "ءآأؤإئابةتثجحخدذرزسشصضطظعغفقلمنهوپچژکگیۀ"
# What the glance fonts can be asked to draw: numbers with the months of both name sets
# (CoreTables.mc).
GLANCE = {
    "g": "فروردین اردیبهشت خرداد تیر مرداد شهریور مهر آبان آذر دی بهمن اسفند "
         "حمل ثور جوزا سرطان اسد سنبله میزان عقرب قوس جدی دلو حوت ۰۱۲۳۴۵۶۷۸۹",
}
GLANCE["k"] = GLANCE["h"] = GLANCE["j"] = GLANCE["g"]
# The largest font also draws only dates, on Today and as the converter's first try. All other
# letters would cost a lot of memory.
GLANCE["xl"] = GLANCE["g"] + "ژانویه فوریه مارس آوریل مه ژوئن ژوئیه اوت سپتامبر اکتبر نوامبر دسامبر"
LAM_ALEF = "آأإا"  # lam + these join into one glyph


def forms():
    """{letter: {"isolated": cp, "final": cp, "initial": cp, "medial": cp}} from Unicode data."""
    out = {}
    for cp in list(range(0xFB50, 0xFE00)) + list(range(0xFE70, 0xFF00)):
        d = unicodedata.decomposition(chr(cp)).split()
        if len(d) == 2 and d[0].startswith("<"):
            out.setdefault(chr(int(d[1], 16)), {})[d[0][1:-1]] = cp
    return {ch: out[ch] for ch in LETTERS}


def glyph_list():
    """[(pua codepoint, text to render, kind)] plus the table the watch needs."""
    items = []
    table = []  # (letter cp, iso, fin, ini, med) with 0 where a form does not exist
    nxt = PUA

    def add(text):
        nonlocal nxt
        items.append((nxt, text))
        nxt += 1
        return nxt - 1

    for ch, f in forms().items():
        iso = add(ch)
        fin = add(ZWJ + ch) if "final" in f else 0
        ini = add(ch + ZWJ) if "initial" in f else 0
        med = add(ZWJ + ch + ZWJ) if "medial" in f else 0
        table.append((ord(ch), iso, fin, ini, med))
    lamalef = []
    for a in LAM_ALEF:
        lamalef.append((ord(a), add("ل" + a), add(ZWJ + "ل" + a)))
    digit0 = nxt
    for i in range(10):
        add(chr(0x06F0 + i))
    comma = add("،")
    return items, table, lamalef, digit0, comma


def render(ttf_dir, width, name, items):
    frac, minimum, weight = SIZES[name]
    size = max(minimum, round(width * frac))
    font = ImageFont.truetype(os.path.join(ttf_dir, f"Vazirmatn-{weight}.ttf"), size,
                              layout_engine=ImageFont.Layout.RAQM)
    ascent, descent = font.getmetrics()
    glyphs = []
    for cp, text, direction in items:
        l, t, r, b = font.getbbox(text, direction=direction, anchor="ls")
        adv = round(font.getlength(text, direction=direction))
        w, h = max(0, r - l), max(0, b - t)
        img = Image.new("L", (w + 2, h + 2), 0)
        if w and h:
            ImageDraw.Draw(img).text((1 - l, 1 - t), text, font=font, fill=255, direction=direction, anchor="ls")
        glyphs.append((cp, img, l - 1, ascent + t - 1, adv))
    # Pack rows into a sheet.
    sheet_w = 512
    x = y = row_h = 0
    placed = []
    for cp, img, xo, yo, adv in glyphs:
        if x + img.width > sheet_w:
            x, y, row_h = 0, y + row_h + 1, 0
        placed.append((cp, x, y, img, xo, yo, adv))
        x += img.width + 1
        row_h = max(row_h, img.height)
    sheet_h = y + row_h + 1
    # White letters on black, without transparency: Garmin's compiler takes the smoothing from
    # the brightness and makes any half transparent pixel fully white (jagged, too bold letters).
    sheet = Image.new("L", (sheet_w, sheet_h), 0)
    for cp, px, py, img, *_ in placed:
        sheet.paste(img, (px, py))
    base = f"fa_{name}"
    lines = [
        f'info face="Vazirmatn" size={size} bold=0 italic=0 charset="" unicode=1 stretchH=100 smooth=1 aa=1 padding=0,0,0,0 spacing=1,1',
        f"common lineHeight={ascent + descent} base={ascent} scaleW={sheet_w} scaleH={sheet_h} pages=1 packed=0",
        f'page id=0 file="{base}.png"',
        f"chars count={len(placed)}",
    ]
    for cp, px, py, img, xo, yo, adv in placed:
        lines.append(f"char id={cp} x={px} y={py} width={img.width} height={img.height} "
                     f"xoffset={xo} yoffset={yo} xadvance={adv} page=0 chnl=15")
    return base, sheet, "\n".join(lines) + "\n"


def main():
    if not features.check("raqm"):
        sys.exit("Pillow was built without raqm: Persian letters would not join.")
    ttf_dir = sys.argv[1]
    items, table, lamalef, digit0, comma = glyph_list()
    to_render = [(cp, t, "rtl") for cp, t in items]
    to_render += [(c, chr(c), "ltr") for c in range(0x20, 0x7F)]
    # Ellipsis for text cut to fit (Txt.fit) and the middle dot of English lines.
    to_render += [(c, chr(c), "ltr") for c in (0x2026, 0xB7)]
    # The base folder serves round screens without a folder of their own.
    for w, folder in [(260, "resources")] + [(w, f"resources-round-{w}x{w}") for w in WIDTHS]:
        d = os.path.join(ROOT, folder, "fonts")
        os.makedirs(d, exist_ok=True)
        xml = ["<fonts>"]
        for name in SIZES:
            wanted = [i for i in to_render if name not in GLANCE or set(i[1]) - {ZWJ} <= set(GLANCE[name])]
            base, sheet, fnt = render(ttf_dir, w, name, wanted)
            sheet.save(os.path.join(d, base + ".png"))
            with open(os.path.join(d, base + ".fnt"), "w") as f:
                f.write(fnt)
            xml.append(f'    <font id="Fa{name.upper()}" filename="{base}.fnt" antialias="true" scope="glance" />')
        xml.append("</fonts>")
        with open(os.path.join(d, "fonts.xml"), "w") as f:
            f.write("\n".join(xml) + "\n")
    flat = []
    for row in table:
        flat += row
    # Row of each letter (1-based, 0 = not a letter), indexed by code point - FIRST:
    # a byte lookup instead of a search through FORMS for every character.
    first = min(row[0] for row in table)
    rows = [0] * (max(row[0] for row in table) - first + 1)
    for n, row in enumerate(table):
        rows[row[0] - first] = n + 1
    assert len(table) < 256
    la = []
    for row in lamalef:
        la += row
    src = f"""// Generated by tools/fonts.py. Do not edit.
// Persian glyphs live in the Private Use Area of the Fa* fonts.
import Toybox.Lang;

(:glance)
module FaGlyphs {{
    // letter, isolated, final, initial, medial (0 = the form does not exist)
    const FORMS = {flat} as Array<Number>;
    const FIRST = {first};
    const ROW = [{", ".join(map(str, rows))}]b;
    // alef variant, lam-alef isolated, lam-alef final
    const LAM_ALEF = {la} as Array<Number>;
    const DIGIT_0 = {digit0};
    const COMMA = {comma};
}}
"""
    with open(os.path.join(ROOT, "source", "FaGlyphs.mc"), "w") as f:
        f.write(src)


if __name__ == "__main__":
    main()
