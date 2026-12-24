#!/usr/bin/env python3
"""Makes outlines.json: the shapes of the day numbers 1 to 31 and of the month names, for generate.py.

Run it again only when a month's name or a font changes. The fonts are the web app's (Inter and
Vazirmatn, SIL Open Font License) and the names are the core's (core/src/format.rs). It needs
`npm ci` in web/ and `pip install fonttools uharfbuzz brotli skia-pathops`.

Usage: ios/scripts/date-symbols/outlines.py
"""
import io
import json
import pathlib
import re

import uharfbuzz as hb
from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.ttLib import TTFont
from fontTools.ttLib.removeOverlaps import removeOverlaps
from fontTools.varLib.instancer import instantiateVariableFont

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parents[2]
FONTS = ROOT / 'web/node_modules/@fontsource-variable'
NAMES = (ROOT / 'core/src/format.rs').read_text()


def month_names(const):
    return re.findall(r'"([^"]+)"', re.search(const + r': \[&str; 12\] =\s*\[(.*?)\];', NAMES, re.S)[1])


def load(file, weight):
    font = TTFont(FONTS / file)
    font.flavor = None
    font = instantiateVariableFont(font, {'wght': weight})
    removeOverlaps(font)
    data = io.BytesIO()
    font.save(data)
    return font, data.getvalue()


def number(v):
    return f'{v:.1f}'.rstrip('0').rstrip('.') if abs(v) >= 0.05 else '0'


def shape(text, font, data, direction):
    """The text's outline at 100 points, on a baseline at y = 0, and its box."""
    buffer = hb.Buffer()
    buffer.add_str(text)
    buffer.guess_segment_properties()
    # Numbers run left to right in Persian too.
    buffer.direction = direction
    hb.shape(hb.Font(hb.Face(data)), buffer)
    glyphs, scale, x = font.getGlyphSet(), 100 / font['head'].unitsPerEm, 0
    path, box = SVGPathPen(glyphs, ntos=number), BoundsPen(glyphs)
    for info, at in zip(buffer.glyph_infos, buffer.glyph_positions):
        assert info.codepoint, f'the font has no shape for {text}'
        glyph = glyphs[font.getGlyphName(info.codepoint)]
        move = (scale, 0, 0, -scale, (x + at.x_offset) * scale, -at.y_offset * scale)
        glyph.draw(TransformPen(path, move))
        glyph.draw(TransformPen(box, move))
        x += at.x_advance
    return {'text': text, 'path': path.getCommands(), 'box': [round(v, 1) for v in box.bounds]}


def main():
    out = {}
    for lang, file, digits, direction, iranian, afghan in [
        ('en', 'inter/files/inter-latin-wght-normal.woff2', '0123456789', 'ltr', 'IR_EN', 'AF_EN'),
        ('fa', 'vazirmatn/files/vazirmatn-arabic-wght-normal.woff2', '۰۱۲۳۴۵۶۷۸۹', 'rtl', 'IR_FA', 'AF_FA'),
    ]:
        day, month = load(file, 600), load(file, 650)
        out[lang] = {
            'days': [shape(''.join(digits[int(c)] for c in str(n)), *day, 'ltr') for n in range(1, 32)],
            'iranian': [shape(n, *month, direction) for n in month_names(iranian)],
            'afghan': [shape(n, *month, direction) for n in month_names(afghan)],
        }
    (HERE / 'outlines.json').write_text(json.dumps(out, ensure_ascii=False, indent=0) + '\n')


if __name__ == '__main__':
    main()
