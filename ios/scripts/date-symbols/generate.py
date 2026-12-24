#!/usr/bin/env python3
"""Makes the symbols of the Control Center controls: the Persian date, one for every day of the year.

iOS draws a control's icon only from a symbol inside the app, never from text or from a picture made
on the phone. So there is one symbol per day: the day's number over the month's name, without a
frame, in English and Persian and with the Iranian and the Afghan month names (366 x 4). The large
control has the day's number alone, as wide as the widest date (31 x 2). They are
SVGs in Apple's symbol template, written to ios/GahshomarWidgets/DateSymbols.xcassets, which is not
committed. XcodeGen runs this first (preGenCommand in ios/project.yml).

The names must match GahshomarKit's Fmt.dateSymbol and daySymbol. outlines.json holds the shapes of the 31 day
numbers and of the month names, made by outlines.py.

Usage: ios/scripts/date-symbols/generate.py [FOLDER]
"""
import json
import pathlib
import shutil
import sys

HERE = pathlib.Path(__file__).resolve().parent
OUT = HERE.parents[1] / 'GahshomarWidgets' / 'DateSymbols.xcassets'
# In Apple's small scale, points for 100 pt text, whose capitals are 70 high. Its round symbols are 78 wide.
WIDTH = 141
DAY = 70
MONTH = {'en': 35, 'fa': 44.5}
GAP = 8.5
CAPLINE, BASELINE = 76, 146
# The three weights that Xcode makes all the others from; the date looks the same in each. With one
# weight only, Control Center shows an empty button (iOS 18.5), though the app shows the symbol.
WEIGHTS = {'Ultralight': 265, 'Regular': 465, 'Black': 665}

INFO = {'info': {'author': 'xcode', 'version': 1}}
# Drawn in one colour, which the system chooses.
PLAIN = {'properties': {'symbol-rendering-intent': 'template'}}
TEMPLATE = '''<?xml version="1.0" encoding="UTF-8"?>
<svg version="1.1" xmlns="http://www.w3.org/2000/svg" width="800" height="600">
<g id="Notes"><text id="template-version" x="785" y="575">Template v.3.0</text></g>
<g id="Guides">
<path id="Capline-S" d="M18,76 l800,0"/>
<path id="H-reference" d="M85,145.755 L87.685,145.755 L113.369,79.287 L114.052,79.287 L114.052,76 L112.148,76 L85,145.755 Z M95.693,121.536 L130.996,121.536 L130.263,119.313 L96.474,119.313 L95.693,121.536 Z M139.15,145.755 L141.787,145.755 L114.638,76 L113.466,76 L113.466,79.287 L139.15,145.755 Z"/>
<path id="Baseline-S" d="M18,146 l800,0"/>
<path id="Capline-M" d="M18,276 l800,0"/><path id="Baseline-M" d="M18,346 l800,0"/>
<path id="Capline-L" d="M18,476 l800,0"/><path id="Baseline-L" d="M18,546 l800,0"/>
{margins}
</g>
<g id="Symbols">
{symbols}
</g>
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
    return template(wide, [(day, number, top + high + day['box'][1] * number), (month, size, top + high + GAP)])


def day_symbol(day, days):
    """The day's number alone; the same size for every day, so that the widest one has the full width."""
    scale = WIDTH / max(s['box'][2] - s['box'][0] for s in days)
    highest = min(s['box'][1] for s in days)
    top = (CAPLINE + BASELINE) / 2 + highest * scale / 2
    return template((day['box'][2] - day['box'][0]) * scale, [(day, scale, top + (day['box'][1] - highest) * scale)])


def template(wide, parts):
    """The parts (shape, scale, top) under each other, in each weight."""
    margins, symbols = [], []
    for weight, x in WEIGHTS.items():
        for side, at in ('left', x - wide / 2 - 4), ('right', x + wide / 2 + 4):
            margins.append(f'<path id="{side}-margin-{weight}-S" d="M{at:.1f},56 l0,110"/>')
        paths = ''.join(f'<path d="{place(shape, scale, x, top)}"/>' for shape, scale, top in parts)
        symbols.append(f'<g id="{weight}-S">{paths}</g>')
    return TEMPLATE.format(margins='\n'.join(margins), symbols='\n'.join(symbols))


def write(folder, name, svg, look=PLAIN):
    one = folder / f'{name}.symbolset'
    one.mkdir()
    (one / f'{name}.svg').write_text(svg)
    (one / 'Contents.json').write_text(
        json.dumps({**INFO, **look, 'symbols': [{'filename': f'{name}.svg', 'idiom': 'universal'}]}))


def main(folder):
    outlines = json.loads((HERE / 'outlines.json').read_text())
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    (folder / 'Contents.json').write_text(json.dumps(INFO))
    count = 0
    for lang, shapes in outlines.items():
        for d, day in enumerate(shapes['days'], 1):
            write(folder, f'day-{lang}-{d:02}', day_symbol(day, shapes['days']))
            count += 1
        for names in ('iranian', 'afghan'):
            for m, month in enumerate(shapes[names], 1):
                for d in range(1, days_in(m) + 1):
                    write(folder, f'date-{lang}-{names}-{m:02}-{d:02}', symbol(lang, shapes['days'][d - 1], month))
                    count += 1
    print(f'{count} date symbols in {folder}')


if __name__ == '__main__':
    main(pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else OUT)
