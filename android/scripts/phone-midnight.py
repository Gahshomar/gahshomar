#!/usr/bin/env python3
"""On a running phone emulator, with its real clock: does every place that shows today's date turn to the
new day by itself (rule android-turns-at-midnight)? The widgets, the launcher's shortcut, the Quick
Settings tile and the open app, in the APK that people install, and none of them touched.

  python3 scripts/phone-midnight.py <APK> <out dir> [--all]

Run from android/ after :homescreen:assembleDebug :homescreen:assembleDebugAndroidTest, whose test
(watchTheDay) holds the widgets and logs what each place says and when. --all goes on after a place
that stayed on the old day; without it the script stops there, as each one costs ten minutes.

The clock is set to 23:58:30 and midnight is waited for. It is never set to a time after midnight: Android
tells every app of a changed clock, and the app redraws then, whether or not its alarm works. A moved
clock also makes alarms of a few minutes' notice, which Android lets come sooner than one from the
evening before. So the alarms themselves are read at noon too.

How late a place may be is what Android's documentation allows, and no more:
- setWindow: "delivered within the specified time window", ten minutes at the least, unless a battery
  saving restriction is in effect (developer.android.com/develop/background-work/services/alarms).
- Doze holds such an alarm back until it ends; a screen that is turned on ends it
  (developer.android.com/training/monitoring-device-state/doze-standby).
- setAndAllowWhileIdle: for Doze and Battery Saver. An inexact alarm comes within an hour; in these two
  states the documentation gives no limit, so there the limit is the one that Android itself has
  written down for this alarm (dumpsys alarm).
The clock, the time zone and the other settings are put back at the end, however it ends.
"""
import datetime as dt
import os
import re
import signal
import subprocess
import sys
import threading
import time

APP, HOME = 'org.gahshomar.gahshomar', 'org.gahshomar.homescreen'
WINDOW = 10 * 60  # of the alarm for a phone in use, in seconds
ALARM = 5         # the alarms are set for 00:00:05
DRAWN = 30        # from the alarm to the widget on the screen, on a slow emulator
WIDGETS = ('today-icon', 'today', 'coming', 'month', 'cover')
MONTHS = 'Farvardin Ordibehesht Khordad Tir Mordad Shahrivar Mehr Aban Azar Dey Bahman Esfand'.split()
DAY = dt.timedelta(days=1)
# What the app lists for somebody without events of their own, as in core/src/occasions.rs and
# COMING_UP_DAYS (qa/test_qa.py compares them): {(month, day): name}. Not read from the app, whose list would
# then only be compared with itself, and not read once for all days: on most of them another comes into sight.
OCCASIONS = {(1, 1): 'Nowruz', (1, 13): 'Sizdah Bedar', (2, 1): 'Saadi Day', (2, 25): 'Ferdowsi Day', (2, 28): 'Khayyam Day', (4, 13): 'Tirgan', (7, 8): 'Rumi Day',
             (7, 10): 'Mehregan', (7, 20): 'Hafez Day', (9, 30): 'Yalda night', (11, 10): 'Sadeh', (11, 29): 'Sepandarmazgan'}
SURI = 'Chaharshanbe Suri (evening)'  # the day before the year's last Wednesday
AHEAD = 60        # days that Coming up looks ahead
UTC = dt.timezone.utc


def persian(day):
    """"14 Dey 1405". Computed here and not taken from the app."""
    gy2 = day.year + 1 if day.month > 2 else day.year
    days = 355666 + 365 * day.year + (gy2 + 3) // 4 - (gy2 + 99) // 100 + (gy2 + 399) // 400 + day.day + [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334][day.month - 1]
    year, days = -1595 + 33 * (days // 12053), days % 12053
    year, days = year + 4 * (days // 1461), days % 1461
    if days > 365:
        year, days = year + (days - 1) // 365, (days - 1) % 365
    month, left = (days // 31, days % 31) if days < 186 else (6 + (days - 186) // 30, (days - 186) % 30)
    return f'{left + 1} {MONTHS[month]} {year}'


def left(text):
    """The days left that a place says, or None for any other text."""
    m = re.fullmatch(r'(?:in )?(\d+)(?: days?|d)', text)
    return int(m[1]) if m else {'Today': 0, 'This day': 0, 'Tomorrow': 1}.get(text)


def coming(says):
    """The events that a place lists, in order: [(name, days left)]."""
    found = []
    # The Month widget has a button Today; its list starts after its heading, without which it is empty.
    listed = len(says) - says[::-1].index('Coming up') if 'Coming up' in says else len(says)
    for i, t in enumerate(says):
        parts = re.split('[ \xa0]· ', t)
        # "Sadeh · 10 Bahman · in 24 days"; in a month of six weeks the Month widget has no list, but "Sadeh · in 24 days" under the date.
        if len(parts) > 1 and left(parts[-1]) is not None:
            found.append((parts[0], left(parts[-1])))
        elif left(t) is not None and i >= 2 and re.fullmatch(r'(?:.* · )?Occasion', says[i - 1]):  # the app: name, "January 30 · Sat 10 Bahman · Occasion" (today: "Occasion"), days left
            found.append((says[i - 2], left(t)))
        elif re.fullmatch(r'\d+d|Tomorrow|Today', t) and i > listed:  # the Month widget: name, "24d"
            found.append((says[i - 1], left(t)))
    return found


def occasion(day):
    """The occasion on [day], or None."""
    def split(d):
        date, month, year = persian(d).split()
        return int(date), MONTHS.index(month) + 1, int(year)
    date, month, year = split(day)
    wednesday = day + DAY
    last = wednesday.weekday() == 2 and split(wednesday)[2] == year and split(wednesday + 7 * DAY)[2] > year
    return OCCASIONS.get((month, date)) or (SURI if last else None)


def first_event(day):
    """What Coming up has first on [day], and the days left; None when nothing is near enough."""
    return next(((occasion(day + n * DAY), n) for n in range(AHEAD + 1) if occasion(day + n * DAY)), None)


def wrong(place, says, day):
    """Why [says] is not right for [day], or None."""
    date, text = persian(day), ' | '.join(says)
    full = f'{day:%A} {date}'
    if place == 'shortcut':
        return None if says == [date.rsplit(' ', 1)[0]] else f'says {text!r}, not {date.rsplit(" ", 1)[0]!r}'
    if place == 'app':
        mark = [t for t in says if t.startswith('TODAY: ')]
        here = f'TODAY: {day:%A %B} {day.day}, {day.year}'
        if mark != [here]:
            return f'marks {mark}, not [{here!r}]'
        if date not in says:
            return f'has no {date!r}'
    elif full not in says:
        return f'says {text[:120]!r}, not {full!r}'
    if place in ('today-icon', 'tile'):
        return None
    if place in ('coming', 'cover') and 'New yearly event' not in says:
        return f'has no "+", so it is another widget: {text[:160]!r}'
    events, event = coming(says), first_event(day)
    return None if events[:1] == ([event] if event else []) else f'first coming up is {events[:1]}, not {event or "nothing"}'


class Phone:
    def __init__(self, out):
        self.out, self.log = out, os.path.join(out, 'midnight-places.txt')
        self.failed, self.watcher, self.reader = [], None, None
        self.shortcuts, self.done = [], threading.Event()

    def adb(self, *args, check=True, timeout=120):
        p = subprocess.run(['adb', *args], capture_output=True, text=True, timeout=timeout, encoding='utf-8', errors='replace')
        if check and p.returncode:
            raise RuntimeError(f'adb {" ".join(args)}: {p.stdout}{p.stderr}')
        return p.stdout.replace('\r', '').strip()

    def sh(self, *args, **kw):
        return self.adb('shell', *args, **kw)

    def root(self):
        for _ in range(5):  # right after a boot adbd can refuse, and it starts again for root
            self.adb('root', check=False)
            self.adb('wait-for-device')
            if self.sh('id -u', check=False) == '0':
                return
            time.sleep(3)
        raise RuntimeError('no root on this device')

    def now(self):
        return int(self.sh('date +%s%3N')) / 1000

    def clock(self, day, at):
        t = dt.datetime.combine(day, dt.time.fromisoformat(at), UTC)
        self.sh(f'cmd alarm set-time {int(t.timestamp()) * 1000}')

    def until(self, t):
        while self.now() < t:
            time.sleep(min(5, max(0.2, t - self.now())))

    def places(self):
        """Every place's texts as the log has them: {place: [(time, texts)]}."""
        said = {'shortcut': list(self.shortcuts)} if self.shortcuts else {}
        with open(self.log, encoding='utf-8', errors='replace') as f:
            for line in f:
                m = re.search(r'NewDay *\( *\d+\): ([\w-]+)\t(\d+)\t(.*)', line)
                if m:
                    said.setdefault(m[1], []).append((int(m[2]) / 1000, m[3].split(' | ')))
        return said

    def watch_shortcut(self):
        """Notes the launcher's shortcut, with the device's time, each time it says something else. Runs beside the rest."""
        while not self.done.wait(0.5):
            try:
                at, _, dump = self.sh('date +%s%3N; dumpsys shortcut', check=False).partition('\n')
                own = dump.partition(f'Package: {APP} ')[2].partition('\n  Package: ')[0]
                says = re.findall(r'id=today,.*?shortLabel=([^,]+)', own, re.S)[:1]
                if says and (not self.shortcuts or self.shortcuts[-1][1] != says):
                    self.shortcuts.append((int(at) / 1000, says))
            except (subprocess.SubprocessError, ValueError) as e:  # adb busy: asked again
                print('shortcut:', e)

    def alarms(self):
        """This app's alarms for the day's change: [(seconds after 00:00:00 UTC, window in seconds, allowed while idle)]."""
        dump = self.sh('dumpsys alarm').partition('Past-due non-wakeup alarms')[0]
        found = []
        for m in re.finditer(r'tag=\S*' + re.escape(APP) + r'/\S*DayChangeReceiver\n\s*type=(\S+) origWhen=\S+ (\S+) window=(\S+) .*? flags=(\S+)', dump):
            h, mi, s = m[2].split(':')
            units = {'d': 86400, 'h': 3600, 'm': 60, 's': 1, 'ms': 0.001}
            window = sum(int(n) * units[u] for n, u in re.findall(r'(\d+)(ms|d|h|m|s)', m[3]))
            found.append((int(h) * 3600 + int(mi) * 60 + float(s), window, bool(int(m[4], 16) & 0x6C), m[1]))
        return sorted(found, key=lambda a: a[1])

    def note(self, text):
        print(text, flush=True)

    def fail(self, text):
        self.note(f'::error::{text}')
        self.failed.append(text)

    def all_right(self, case, places, day, seconds, since=None, until=None, old=None):
        """Waits until all [places] are right for [day], for [seconds] at most (or [until] that time), and says how long after
        [since] each one was. [old]: it is not to count what a place said before that time."""
        since = since or self.now()
        limit = until or since + seconds
        when, why = {}, {}
        while True:
            now, said = self.now(), self.places()
            for p in [p for p in places if p not in when]:
                t, says = (said.get(p) or [(0, ['nothing'])])[-1]
                why[p] = wrong(p, says, day)
                if p in ('tile', 'app') and old and t < old:
                    why[p] = f'not seen since it was opened (before: {why[p] or "right"})'
                if why[p] is None:
                    when[p] = max(t, since)
            if len(when) == len(places) or now > limit:
                break
            time.sleep(0.5)
        for p in places:
            if p in when:
                self.note(f'  {case}: {p} right {when[p] - since:.1f} s after {"midnight" if until else "that"}')
            else:
                self.fail(f'{case}: {p} is still wrong {now - since:.0f} s after {"midnight" if until else "that"}: {why[p]}')
        if set(places) & set(WIDGETS):  # the Home Screen with the widgets to the front (NEW_TASK, REORDER_TO_FRONT), for the picture
            self.sh(f'am start -f 0x10020000 -n {HOME}/android.app.Activity')
            time.sleep(2)
        self.picture(case)
        return when

    def before(self, case, places, day):
        """The old day, just before midnight: else a place that never changes would pass."""
        said = self.places()
        for p in places:
            why = wrong(p, said.get(p, [(0, [])])[-1][1], day)
            if why:
                self.fail(f'{case}: before midnight {p} {why}')

    def picture(self, name):
        name = re.sub(r'\W+', '-', name)
        with open(os.path.join(self.out, f'midnight-{name}.png'), 'wb') as f:
            subprocess.run(['adb', 'exec-out', 'screencap', '-p'], stdout=f, timeout=60)


def midnight(day):
    """The start of the day after [day], in seconds."""
    return dt.datetime.combine(day + DAY, dt.time(), UTC).timestamp()


def run(phone, apk, everything):
    sh, note = phone.sh, phone.note
    first = dt.datetime.fromtimestamp(phone.now(), UTC).date() + DAY

    def go_on():
        if phone.failed and not everything:
            raise SystemExit(f'midnight on the phone: {len(phone.failed)} failed')

    phone.sh('logcat -G 16M')
    for pkg in (APP, HOME, HOME + '.test'):
        phone.adb('uninstall', pkg, check=False)
    for path in (apk, 'homescreen/build/outputs/apk/debug/homescreen-debug.apk', 'homescreen/build/outputs/apk/androidTest/debug/homescreen-debug-androidTest.apk'):
        phone.adb('install', path, timeout=300)
    awake(phone)
    open_app = f'am start -W -n {APP}/org.gahshomar.app.MainActivity'
    sh(open_app)
    time.sleep(6)
    sh('input keyevent KEYCODE_HOME')
    sh(f'cmd statusbar add-tile {APP}/org.gahshomar.app.TodayTileService')
    sh('logcat -c', check=False)
    phone.reader = subprocess.Popen(['adb', 'logcat', '-v', 'time', '-s', 'NewDay:I'], stdout=open(phone.log, 'w'))
    phone.watcher = subprocess.Popen(['adb', 'shell', 'am', 'instrument', '-w', '-e', 'class', f'{HOME}.ReleasedWidgetsTest#watchTheDay', f'{HOME}.test/androidx.test.runner.AndroidJUnitRunner'],
                                     stdout=open(os.path.join(phone.out, 'midnight-watcher.txt'), 'w'))

    threading.Thread(target=phone.watch_shortcut, daemon=True).start()

    note('== At noon: what Android has written down for the next midnight')
    for _ in range(90):
        if all(any(t[0] != 'loading' for _, t in phone.places().get(p, [])) for p in WIDGETS):
            break
        time.sleep(1)
    time.sleep(60)  # Glance has let go of the new widgets: what is wrong from here on is not because they were just drawn
    phone.clock(first, '12:00:00')
    time.sleep(10)
    note(f'  coming up first: {first_event(first)}')
    phone.all_right('noon', (*WIDGETS, 'shortcut'), first, DRAWN)
    alarms = phone.alarms()
    for at, window, idle, kind in alarms:
        note(f'  alarm at 00:00:{at:04.1f}, at most {window / 60:.0f} min later, {"also" if idle else "not"} in Doze and Battery Saver, {kind}')
    if not any(at < 60 and window <= WINDOW for at, window, idle, _ in alarms):
        phone.fail(f'noon: no alarm just after midnight that comes within {WINDOW // 60} minutes: the widgets may be later')
    if not any(at < 60 and window <= 3600 and idle for at, window, idle, _ in alarms):
        phone.fail('noon: no alarm just after midnight that Doze and Battery Saver let through')
    go_on()

    def evening(case, day, places):
        note(f'== {case}: midnight after {day}, {persian(day)}')
        phone.clock(day, '23:58:30')
        time.sleep(45)  # widgets redrawn, and a while alone
        phone.before(case, places, day)
        return day + DAY, midnight(day)

    case, closed = 'in use, app closed', (*WIDGETS, 'shortcut')
    day, zero = evening(case, first, closed)
    phone.all_right(case, closed, day, 0, since=zero, until=zero + ALARM + WINDOW + DRAWN)
    opened = phone.now()
    sh('cmd statusbar expand-settings')
    phone.all_right('Quick Settings opened after midnight', ('tile',), day, 15, since=opened, old=opened)
    sh('cmd statusbar collapse')
    go_on()

    # Whatever starts the app after midnight but before the alarms sets them for the next night: tonight's are gone.
    case = 'process ended, Quick Settings opened at midnight'
    day, zero = evening(case, day, closed)
    sh(f'am kill {APP}')
    time.sleep(2)
    if sh(f'pidof {APP}', check=False):  # Android does not always let it go; its alarms stay either way
        sh(f'kill -9 $(pidof {APP})', check=False)
        time.sleep(1)
    if sh(f'pidof {APP}', check=False) or not any(at < 60 for at, *_ in phone.alarms()):
        phone.fail(f'{case}: the process has not ended, or its alarms have')
    # After an update of the app the outer screen's widget can be missing in Glance's own list of them, by
    # chance. Without the list Glance makes it anew, and then that widget is always missing.
    sh(f'rm /data/data/{APP}/files/datastore/GlanceAppWidgetManager-{APP}.preferences_pb')
    phone.until(zero + 0.2)
    sh('cmd statusbar expand-settings')
    phone.all_right(case, ('tile',), day, 0, since=zero, until=zero + DRAWN, old=zero)
    sh('cmd statusbar collapse')
    phone.all_right(case, closed, day, 0, since=zero, until=zero + DRAWN)
    go_on()

    case = 'app and Quick Settings open'
    sh(open_app)
    time.sleep(3)
    day, zero = evening(case, day, ('app', 'shortcut'))
    sh('cmd statusbar expand-settings')
    time.sleep(4)
    phone.before(case, ('tile',), day - DAY)
    # The tile hears each minute, the app looks every 30 seconds.
    phone.all_right(case, ('tile',), day, 0, since=zero, until=zero + 15)
    sh('cmd statusbar collapse')
    phone.all_right(case, ('app',), day, 0, since=zero, until=zero + 60, old=zero)
    sh('input keyevent KEYCODE_HOME')
    phone.all_right(case, closed, day, 0, since=zero, until=zero + ALARM + WINDOW + DRAWN)
    go_on()

    case = 'Battery Saver'
    sh('dumpsys battery unplug')
    sh('cmd power set-mode 1')
    day, zero = evening(case, day, closed)
    if sh('settings get global low_power') != '1':
        phone.fail('Battery Saver is not on')
    longest = max([w for _, w, idle, _ in phone.alarms() if idle], default=WINDOW)
    note(f'  tonight Android allows this alarm {longest:.0f} s, from the evening before up to an hour')
    phone.all_right(case, closed, day, 0, since=zero, until=zero + ALARM + longest + DRAWN)
    sh('cmd power set-mode 0')
    sh('dumpsys battery reset')
    go_on()

    case = 'asleep in Doze, then woken'
    day, zero = evening(case, day, closed)
    sh('svc power stayon false')
    sh('dumpsys battery unplug')
    sh('input keyevent KEYCODE_SLEEP')
    time.sleep(3)
    sh('dumpsys deviceidle force-idle')
    if sh('dumpsys deviceidle get deep') != 'IDLE':
        phone.fail('the phone is not in Doze')
    phone.until(zero + 180)
    said = phone.places()
    for p in closed:
        why = wrong(p, said[p][-1][1], day)
        note(f'  asleep at 00:03: {p} ' + ('has the new day already' if why is None else 'still has the old day'))
    wake = phone.now()
    awake(phone)
    when = phone.all_right(case, closed, day, 0, since=zero, until=max(wake, zero + ALARM + WINDOW) + DRAWN)
    note(f'  {case}: the old day was seen for {max([0, *(t - wake for t in when.values())]):.1f} s after waking')
    go_on()

    case = 'time zone'
    note(f'== {case}: twice across the date line, the second time while the widgets were just redrawn')
    day = day + DAY
    phone.clock(day, '12:00:00')
    phone.all_right(case + ', UTC', closed, day, DRAWN)
    for zone, more in (('Pacific/Kiritimati', 1), ('Pacific/Honolulu', 0)):
        changed = phone.now()
        sh(f'cmd alarm set-timezone {zone}')
        phone.all_right(f'{case}, {zone}', closed, day + more * DAY, DRAWN, since=changed)
    opened = phone.now()
    sh(open_app)
    phone.all_right(f'{case}, app opened', ('app',), day, 30, since=opened, old=opened)
    changed = phone.now()
    sh('cmd alarm set-timezone Pacific/Kiritimati')
    phone.all_right(f'{case}, app open', ('app',), day + DAY, 60, since=changed)


def awake(phone):
    phone.sh('dumpsys deviceidle unforce')
    phone.sh('dumpsys battery reset')
    phone.sh('input keyevent KEYCODE_WAKEUP')
    phone.sh('wm dismiss-keyguard')
    phone.sh('svc power stayon true')


def main(apk, out, *options):
    os.makedirs(out, exist_ok=True)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit('stopped'))
    phone = Phone(out)
    phone.root()
    keys = ('auto_time', 'auto_time_zone')
    was = {k: phone.sh(f'settings get global {k}') for k in keys}
    zone = phone.sh('getprop persist.sys.timezone') or 'UTC'
    try:
        for k in keys:
            phone.sh(f'settings put global {k} 0')
        phone.sh('cmd alarm set-timezone UTC')
        run(phone, apk, '--all' in options)
    finally:
        def last(*args):
            try:
                return phone.sh(*args, check=False)
            except subprocess.SubprocessError as e:
                print(e)
        phone.done.set()
        for p in (phone.reader, phone.watcher):
            if p:
                p.terminate()
        last(f'am force-stop {HOME}')
        for command in ('cmd statusbar collapse', 'cmd power set-mode 0', 'dumpsys deviceidle unforce', 'dumpsys battery reset', f'cmd alarm set-timezone {zone}',
                        # The emulator runs on this machine: its time is the right one.
                        f'cmd alarm set-time {int(time.time()) * 1000}',
                        *(f'settings delete global {k}' if v == 'null' else f'settings put global {k} {v}' for k, v in was.items())):
            last(command)
        with open(os.path.join(out, 'midnight-logcat.txt'), 'w') as f:
            f.write(last('logcat -d') or '')
    if subprocess.run(['bash', 'scripts/no-crash.sh', os.path.join(out, 'midnight-logcat.txt')]).returncode:
        phone.failed.append('crashed')
    if phone.failed:
        sys.exit(f'midnight on the phone: {len(phone.failed)} failed')
    print('midnight on the phone: passed')


if __name__ == '__main__':
    main(*sys.argv[1:])
