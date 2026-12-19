#!/usr/bin/env python3
"""Captions for the Mac test recordings (rule videos-captioned, qa/caption_video.py).

  xcodebuild test ... | mac-captions.py stamp LOG       passes the output through, writing each
                                                        line to LOG with the time it was printed
  mac-captions.py steps LOG START STEPS.json            writes the caption steps for the video that
                                                        started at START (the file record-mac.sh wrote)
                                                        and prints the second the first test starts

A caption names the test that is running and its current step: the control it clicks, the key
it presses or the screenshot it takes.
"""
import json
import re
import sys
import time

TESTS = {
    'testAddEditDeleteEvent': 'Yearly event: add, edit, delete',
    'testCalendarSwitchAndMonths': 'Calendar switch and 3x4 months',
    'testExportSummary': 'Add to My Calendar',
    'testFirstLaunchFollowsLanguage': 'First launch in the system language',
    'testMenuBar': 'Menu bar date and panel',
    'testPins': 'Pinned dates',
    'testScreens': 'Every screen',
    'testSelectingADayConverts': 'A day in both calendars',
    'testSettings': 'Settings',
    'testWidgets': 'Desktop widgets',
    'testLayouts': 'Window widths, 800 pt to 1920 pt',
}

SHOT_WORDS = {'fa': 'Persian', 'en': 'English', 'main': 'main window', 'wide': 'wide window (3 panes)',
              'editor': 'event editor', 'export': 'Add to My Calendar', 'months': 'month picker',
              'menubar': 'menu bar panel', 'widgets': 'widgets', 'layout': 'layout'}

NAMES = {
    'newEventSide': 'New Yearly Event', 'newEvent': 'New Yearly Event', 'save': 'Save', 'cancel': 'Cancel',
    'deleteEvent': 'Delete', 'export': 'Add to My Calendar', 'close': 'Close', 'clearAll': 'Clear All',
    'pinButton': 'Pin', 'monthButton': 'month', 'yearButton': 'year', 'today': 'Today',
    'previousMonth': 'previous month', 'nextMonth': 'next month', 'calendarSwitch': 'calendar switch',
    'otherDate': 'the date in the other calendar', 'language': 'Language', 'monthNames': 'month names',
    'occasions': 'cultural occasions', 'panelNext': 'next month', 'panelPrevious': 'previous month',
    'panelToday': 'Today', 'panelOpen': 'Open Gahshomar', 'panelMonth': 'month', 'panelYear': 'year',
}


def stamp(log):
    with open(log, 'w') as out:
        for line in sys.stdin:
            sys.stdout.write(line)
            sys.stdout.flush()
            out.write(f'{time.time():.2f} {line}')


def latin(text):
    return all(ord(c) < 0x250 or c in '’…' for c in text)


def describe(action):
    """A step of the test log in words, or None. Persian text is named, not shown (the band's font
    is Latin)."""
    m = re.match(r"Added attachment named '([^']+)'", action)
    if m:
        return 'Screenshot: ' + ', '.join(SHOT_WORDS.get(w, w) for w in m.group(1).split('-'))
    m = re.match(r"Type '(.+)' key with modifiers '(.+?)'", action)
    if m:
        mods = m.group(2).replace('⌘', 'Cmd-').replace('⌥', 'Option-').replace('⇧', 'Shift-').replace('⌃', 'Ctrl-')
        return f'Press {mods}{m.group(1).upper()}'
    m = re.match(r"Type '(.+)' key \((\w+)\)", action)
    if m:
        return 'Press ' + {'XCUIKeyboardKeyEscape': 'Escape'}.get(m.group(2), m.group(1))
    m = re.match(r"Type '(.+)' into", action)
    if m:
        return f'Type "{m.group(1)}"' if latin(m.group(1)) else 'Type a Persian title'
    if action.startswith('Click StatusItem'):
        return 'Click the menu bar item'
    m = re.match(r'(Click|Hover) (?:menu item )?"?([^"]*)"? MenuItem', action) or \
        re.match(r"(Click|Hover) menu item '([^']*)'", action)
    if m:
        return None if m.group(1) == 'Hover' else (f'Choose {m.group(2)}' if latin(m.group(2)) else 'Choose the Persian option')
    m = re.match(r'Click "([^"]+)"', action)
    if not m:
        return None
    ident = m.group(1)
    for pre, word in (('day-', 'day '), ('panelDay-', 'day '), ('pin-', 'pinned row '), ('unpin-', 'unpin '),
                      ('month-', 'month '), ('row-', 'event '), ('exportEvent-', 'event ')):
        if ident.startswith(pre):
            return f'Click {word}{ident[len(pre):]}'
    return 'Click ' + NAMES.get(ident, ident if latin(ident) else 'a button')


def steps(log, start_file, out):
    start = float(open(start_file).read().strip())
    test, first, result = None, None, []
    for line in open(log, errors='replace'):
        ts, _, text = line.partition(' ')
        t = float(ts) - start
        m = re.search(r"Test Case '-\[\S+ (test\w+)\]' started", text)
        if m:
            test = TESTS.get(m.group(1), m.group(1))
            first = t if first is None else first
            result.append({'t': t, 'text': test})
            continue
        m = re.match(r'\s*t =\s+[\d.]+s\s+(.*)', text)
        if test and m:
            step = describe(m.group(1).strip())
            if step:
                result.append({'t': t, 'text': f'{test}: {step}'})
    first = first or 0.0
    # The video is cut to start with the first test; steps closer than a second keep the last.
    shown = []
    for s in result:
        s = {'t': round(max(0.0, s['t'] - first), 1), 'text': s['text']}
        if shown and s['t'] - shown[-1]['t'] < 1.0:
            shown[-1] = {'t': shown[-1]['t'], 'text': s['text']}
        else:
            shown.append(s)
    json.dump(shown or [{'t': 0, 'text': 'Gahshomar for Mac'}], open(out, 'w'), indent=1)
    print(f'{max(0.0, first):.1f}')


if __name__ == '__main__':
    if sys.argv[1] == 'stamp':
        stamp(sys.argv[2])
    else:
        steps(*sys.argv[2:5])
