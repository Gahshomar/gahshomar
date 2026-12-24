#!/usr/bin/env python3
"""Makes the Control Center control's symbols: the Persian date, one for every day of the year.

iOS draws a control's icon only from a symbol inside the app, never from text or from a picture made
on the phone. So there is one symbol per day: the day's number over the month's name, without a
frame, in English and Persian and with the Iranian and the Afghan month names (366 x 4). They are
SVGs in Apple's symbol template, written to ios/GahshomarWidgets/DateSymbols.xcassets, which is not
committed. XcodeGen runs this first (preGenCommand in ios/project.yml).

The names must match GahshomarKit's Fmt.dateSymbol. outlines.json holds the shapes of the 31 day
numbers and of the month names, made by outlines.py.

Usage: ios/scripts/date-symbols/generate.py [FOLDER]
"""
import json
import pathlib
import shutil
import sys

HERE = pathlib.Path(__file__).resolve().parent
OUT = HERE.parents[1] / 'GahshomarWidgets' / 'DateSymbols.xcassets'
# Points in a symbol for 100 pt text, whose capitals are 70 high. Apple's own round symbols are 100 wide.
WIDTH = 180
DAY = 90
MONTH = {'en': 45, 'fa': 57}
GAP = 11
CENTRE_X, CAPLINE, BASELINE = 400, 276, 346

INFO = {'info': {'author': 'xcode', 'version': 1}}
TEMPLATE = '''<?xml version="1.0" encoding="UTF-8"?>
<svg version="1.1" xmlns="http://www.w3.org/2000/svg" width="800" height="600">
<g id="Notes"><text id="template-version" x="785" y="575">Template v.3.0</text></g>
<g id="Guides">
<path id="Capline-S" d="M18,76 l764,0"/><path id="Baseline-S" d="M18,146 l764,0"/>
<path id="Capline-M" d="M18,276 l764,0"/><path id="Baseline-M" d="M18,346 l764,0"/>
<path id="Capline-L" d="M18,476 l764,0"/><path id="Baseline-L" d="M18,546 l764,0"/>
<path id="left-margin-Regular-M" d="M{left:.1f},256 l0,110"/><path id="right-margin-Regular-M" d="M{right:.1f},256 l0,110"/>
</g>
<g id="Symbols"><g id="Regular-M">
<path d="{day}"/>
<path d="{month}"/>
</g></g>
</svg>
'''


def days_in(month):
    return 31 if month <= 6 else 30


def place(shape, scale, x, y):
    """The shape's path, scaled, with its box's centre at x and its box's top at y."""
    x0, y0, x1, _ = shape['box']
    dx, dy = x - scale * (x0 + x1) / 2, y - scale * y0
    out, number, axis = [], '', 0

    def flush():
        nonlocal number, axis
        if number:
            out.append((' ' if out and out[-1][-1].isdigit() else '')
                       + f'{float(number) * scale + (dy if axis else dx):.1f}')
            number, axis = '', 1 - axis
    command = ''
    for c in shape['path'] + ' ':
        if c.isalpha():
            flush()
            command, axis = c, 1 if c == 'V' else 0
            out.append(c)
        elif c in ' ,':
            flush()
            axis = {'H': 0, 'V': 1}.get(command, axis)
        elif c == '-' and number:
            flush()
            number = c
        else:
            number += c
    flush()
    return ''.join(out)


def symbol(lang, day, month):
    size = min(MONTH[lang] / 100, WIDTH / (month['box'][2] - month['box'][0]))
    number = DAY / 100
    # Same top and same line for every day: the digits 0 to 9 differ a little in height.
    high = {'en': 73, 'fa': 66.5}[lang] * number
    month_high = (month['box'][3] - month['box'][1]) * size
    top = (CAPLINE + BASELINE) / 2 - (high + GAP + month_high) / 2
    wide = max((s['box'][2] - s['box'][0]) * k for s, k in ((day, number), (month, size)))
    return TEMPLATE.format(
        left=CENTRE_X - wide / 2 - 4, right=CENTRE_X + wide / 2 + 4,
        day=place(day, number, CENTRE_X, top + high + day['box'][1] * number),
        month=place(month, size, CENTRE_X, top + high + GAP))


def main(folder):
    outlines = json.loads((HERE / 'outlines.json').read_text())
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    (folder / 'Contents.json').write_text(json.dumps(INFO))
    count = 0
    for lang, shapes in outlines.items():
        for names in ('iranian', 'afghan'):
            for m, month in enumerate(shapes[names], 1):
                for d in range(1, days_in(m) + 1):
                    name = f'date-{lang}-{names}-{m}-{d}'
                    one = folder / f'{name}.symbolset'
                    one.mkdir()
                    (one / f'{name}.svg').write_text(symbol(lang, shapes['days'][d - 1], month))
                    (one / 'Contents.json').write_text(
                        json.dumps({**INFO, 'symbols': [{'filename': f'{name}.svg', 'idiom': 'universal'}]}))
                    count += 1
    print(f'{count} date symbols in {folder}')


if __name__ == '__main__':
    main(pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else OUT)
