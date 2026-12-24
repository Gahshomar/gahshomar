#!/usr/bin/env python3
"""Captions for the Mac test recordings (rule videos-captioned, qa/caption_video.py).

  xcodebuild test ... | mac-captions.py stamp LOG       passes the output through, writing each
                                                        line to LOG with the time it was printed
  mac-captions.py steps LOG START STEPS.json            writes the caption steps for the video that
                                                        started at START (the file record-mac.sh wrote)
                                                        and prints where to cut it: start second, length
  mac-captions.py white VIDEO START LENGTH              prints how bright white is in that part (0 to 1)

A caption names the test that is running and its current step: the control it clicks, the key
it presses or the screenshot it takes.
"""
import json
import re
import subprocess
import sys
import time

TESTS = {
    'testAbout': 'The About window',
    'testAddEditDeleteEvent': 'Yearly event: add, edit, delete',
    'testCalendarSwitchAndMonths': 'Calendar switch and 3x4 months',
    'testExportSummary': 'Add to My Calendar',
    'testFirstLaunchFollowsLanguage': 'First launch in the system language',
    'testMenuBar': 'Menu bar date and panel',
    'testPins': 'Pinned dates',
    'testScreens': 'Every screen',
    'testHowTo': 'The steps of the how-to video',
    'testSelectingADayConverts': 'A day in both calendars',
    'testSettings': 'Settings',
    'testWidgets': 'Desktop widgets',
    'testKeptAfterReopening': 'Everything is kept after quitting',
    'testReorderPins': 'Pinned dates: change the order',
    'testLayouts': 'Window widths, 800 pt to 1920 pt',
    'testSystemDark': 'Menu bar and Dock, the whole Mac dark',
}

SHOT_WORDS = {'fa': 'Persian', 'en': 'English', 'main': 'main window', 'wide': 'wide window (3 panes)',
              'editor': 'event editor', 'export': 'Add to My Calendar', 'months': 'month picker',
              'menubar': 'menu bar panel', 'widgets': 'widgets', 'layout': 'layout',
              'years': 'list of years', 'before': 'before quitting', 'reopened': 'everything kept after reopening', 'pins': 'pinned dates',
              'howto': 'how-to step', 'switched': 'the other calendar', 'pinned': 'a pinned day', 'saved': 'the event is saved'}

NAMES = {
    'newEventSide': 'New Yearly Event', 'newEvent': 'New Yearly Event', 'save': 'Save', 'cancel': 'Cancel',
    'deleteEvent': 'Delete', 'export': 'Add to My Calendar', 'close': 'Close', 'clearAll': 'Clear All',
    'pinButton': 'Pin', 'monthButton': 'month', 'yearButton': 'year', 'today': 'Today',
    'tourAgain': 'Show the tour again', 'eventTitle': 'the title', 'eventMonth': 'month', 'eventYear': 'year', 'eventDay': 'day',
    'previousMonth': 'previous month', 'nextMonth': 'next month', 'calendarSwitch': 'calendar switch',
    'otherDate': 'the date in the other calendar', 'language': 'Language', 'monthNames': 'month names', 'weekStart': 'week starts on',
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
        name = m.group(1).replace('kept-after-reopening', 'reopened').replace('kept-before', 'before')
        return 'Screenshot: ' + ', '.join(SHOT_WORDS.get(w, w) for w in name.split('-'))
    m = re.match(r"Type '(.+)' key with modifiers '(.+?)'", action)
    if m:
        mods = m.group(2).replace('⌘', 'Cmd-').replace('⌥', 'Option-').replace('⇧', 'Shift-').replace('⌃', 'Ctrl-')
        return f'Press {mods}{m.group(1).upper()}'
    m = re.match(r"Type '(.+)' key \((\w+)\)", action)
    if m:
        return 'Press ' + {'XCUIKeyboardKeyEscape': 'Escape', 'XCUIKeyboardKeyReturn': 'Return'}.get(m.group(2), m.group(1))
    m = re.match(r"Type '(.+)' into", action)
    if m:
        return f'Type "{m.group(1)}"' if latin(m.group(1)) else 'Type a Persian title'
    m = re.match(r'Open the app: (.*)', action)
    if m:
        return 'Open the app: ' + m.group(1)
    m = re.match(r'(Drag .*)', action)
    if m:
        return m.group(1)
    if action.startswith('Terminate '):
        return 'Quit the app'
    m = re.match(r'Click "tour(Next|Done)"', action)
    if m:
        return f'Tour: {m.group(1)}'
    if action.startswith('Click StatusItem'):
        return 'Click the menu bar item'
    if action.startswith('Click MenuBarItem'):
        return 'Open the menu named after the app'
    if action.startswith('Click MenuItem (First Match)'):
        return 'Choose About Gahshomar'
    if action.startswith('Click Button (First Match)'):
        return 'Click the event in the list'
    m = re.match(r'(Click|Hover) (?:menu item )?"?([^"]*)"? MenuItem', action) or \
        re.match(r"(Click|Hover) menu item '([^']*)'", action)
    if m:
        return None if m.group(1) == 'Hover' else (f'Choose {m.group(2)}' if latin(m.group(2)) else 'Choose the Persian option')
    m = re.match(r'(Click|Double click) "([^"]+)"', action)
    if not m:
        return None
    click, ident = m.groups()
    if ident.startswith(('row-', 'exportEvent-')):
        return f'{click} the event'
    for pre, word in (('day-', 'day '), ('panelDay-', 'day '), ('pin-', 'pinned row '), ('unpin-', 'unpin '),
                      ('month-', 'month ')):
        if ident.startswith(pre):
            return f'{click} {word}{ident[len(pre):]}'
    return f'{click} ' + NAMES.get(ident, ident if latin(ident) else 'a button')


def steps(log, start_file, out):
    """Times come from XCTest's own clock: "Start Test at <local time>" and each step's "t = N s"
    (the log lines themselves reach the pipe late, in bursts)."""
    start = float(open(start_file).read().strip())
    test, began, ready, result = None, None, None, []
    for line in open(log, errors='replace'):
        _, _, text = line.partition(' ')
        m = re.search(r"Test Case '-\[\S+ (test\w+)\]' started", text)
        if m:
            test, began = TESTS.get(m.group(1), m.group(1)), None
            continue
        m = re.search(r'Start Test at (\d{4}-\d\d-\d\d \d\d:\d\d:\d\d)(\.\d+)?', text)
        if m and test:
            began = time.mktime(time.strptime(m.group(1), '%Y-%m-%d %H:%M:%S')) + float(m.group(2) or 0)
            result.append({'t': began - start, 'text': test, 'test': True})
            continue
        m = re.match(r'\s*t =\s+([\d.]+)s\s+(.*)', text)
        if test and began is not None and m:
            t = began + float(m.group(1)) - start
            if ready is None and 'Checking existence of `"grid"' in m.group(2):
                ready = t
            step = describe(m.group(2).strip())
            # Opening the app quits the one that is still open; the step is opening it.
            if step == 'Quit the app' and result and ': Open the app' in result[-1]['text'] and t - result[-1]['t'] < 1:
                continue
            if step:
                result.append({'t': t, 'text': f'{test}: {step}'})
    # The video starts when the first app's window is there (not on the empty desktop while it
    # launches); steps closer than a second keep the later one.
    first = max(0.0, ready if ready is not None else (result[0]['t'] if result else 0.0))
    shown = []
    for r in sorted(result, key=lambda r: r['t']):
        r = {'t': round(max(0.0, r['t'] - first), 1), 'text': r['text']}
        if shown and r['t'] - shown[-1]['t'] < 1.0:
            shown[-1] = {'t': shown[-1]['t'], 'text': r['text']}
        else:
            shown.append(r)
    json.dump(shown or [{'t': 0, 'text': 'Gahshomar for Mac'}], open(out, 'w'), indent=1)
    # The video ends 3 seconds after the last step (after it, the tests have ended).
    last = max((r['t'] for r in result), default=first)
    print(f'{first:.1f} {max(1.0, last - first + 3):.1f}')


def white(video, start, length):
    """macOS dims the screen to 40% under its "Automation Running" notice. The notice's own text and
    the mouse pointer stay bright, so the brightest point says nothing: this takes a level that at
    least 0.5% of the screen reaches, once a second, and the upper quartile of those. A dark
    screen has no white to measure, so anything darker than 40% counts as the known dimming."""
    import numpy as np
    w, h = 480, 270
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-ss', start, '-t', length, '-i', video, '-an', '-vf',
                          f'fps=1,scale={w}:{h}:flags=neighbor', '-f', 'rawvideo', '-pix_fmt', 'gray', '-'],
                         stdout=subprocess.PIPE, check=True).stdout
    frames = np.frombuffer(raw, np.uint8).reshape(-1, w * h)
    level = np.percentile(np.percentile(frames, 99.5, axis=1), 75) / 255 if len(frames) else 1
    print(f'{min(1.0, max(0.40, level)):.2f}')


if __name__ == '__main__':
    if sys.argv[1] == 'stamp':
        stamp(sys.argv[2])
    elif sys.argv[1] == 'white':
        white(*sys.argv[2:5])
    else:
        steps(*sys.argv[2:5])
