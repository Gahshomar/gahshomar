#!/usr/bin/env python3
"""The new day on a real clock, for every place of the Linux apps named on the command line: each is started as
people have it, without a made-up date, and is then left alone while the clock goes
  - over midnight, really waited for;
  - eight hours on at once, over a midnight, which is what these places see after a sleep: they only look at the
    clock, and their timers stand still while a computer sleeps;
  - to another time zone with another day, and back;
  - with `stopped` also over a midnight just before which the D-Bus service was ended, for the places that ask it
    and have a timer of their own: the GNOME extension and Plasma's widget.
Every place must show the old day before and the new day after, in time. Printed for each, in lines that start with
NEW DAY: how late it was; STALE with what was still old; or NOT CHECKED when it could not be looked at. The last two
both fail the test: a place nobody looked at has not passed.

    linux/tests/new-day.py OUT BIN PLACE...     in a container, started by linux/tests/new-day.sh, which moves the clock
    linux/tests/new-day.py --rehearse LIBFAKETIME OUT BIN PLACE...
                                                anywhere: only this test's own programs see the made-up time

BIN is the folder with gahshomar, gahshomar-gtk and gahshomar-kde. Places: see PLACES at the end.
It has a session bus of its own, and a home of its own unless kde/scripts/ui-env.sh has made one.
"""
import ast
import datetime
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
BUS, PATH, IFACE = 'org.gahshomar.Gahshomar.Service', '/org/gahshomar/Gahshomar/Service', 'org.gahshomar.Gahshomar.Service1'
EVENT = 'The day after'
HOME_ZONE, AWAY = 'Etc/UTC', 'Pacific/Honolulu'  # ten hours behind: just after midnight it is still the day before there

children = []


def env_of(**more):
    """The environment of the test's programs: in a rehearsal with the made-up time."""
    fake = {'LD_PRELOAD': os.environ['NEW_DAY_FAKETIME']} if REHEARSAL else {}
    return {**os.environ, **fake, **more}


def start(cmd, log, **env):
    """A program of the test, with its output in OUT/log."""
    p = subprocess.Popen(cmd, stdin=subprocess.DEVNULL, stdout=open(os.path.join(OUT, log), 'wb'), stderr=subprocess.STDOUT, env=env_of(**env))
    children.append(p)
    return p


def text(log):
    with open(os.path.join(OUT, log), encoding='utf-8', errors='replace') as f:
        return f.read()


def run(*cmd):
    r = subprocess.run(cmd, capture_output=True, text=True, timeout=10, env=env_of())
    if r.returncode:
        raise RuntimeError((r.stderr or r.stdout).strip().splitlines()[-1:])
    return r.stdout.strip()


def call(dest, path, method, *args):
    return run('gdbus', 'call', '--session', '-d', dest, '-o', path, '-m', method, *args)


def ask(method, *args):
    """A method of the D-Bus service: every answer is one string with JSON."""
    return json.loads(ast.literal_eval(call(BUS, PATH, f'{IFACE}.{method}', *args))[0])


def last(log, start_of_line):
    """The JSON of the last line that starts so: what is on screen now."""
    found = [ln.split(start_of_line, 1)[1] for ln in text(log).splitlines() if start_of_line in ln]
    if not found:
        raise RuntimeError(f'nothing in {log} yet')
    return json.loads(found[-1])


def alive(p, what):
    if p.poll() is not None:
        raise RuntimeError(f'{what} ended with status {p.returncode}')


def wait_for(what, ready, seconds=20):
    end = time.monotonic() + seconds
    while True:
        try:
            if ready():
                return
            why = 'not yet'
        except Exception as e:  # noqa: BLE001
            why = e
        if time.monotonic() > end:
            raise RuntimeError(f'{what} did not come up: {why}')
        time.sleep(0.1)


# ---- The places. `start` once, then `read` again and again: what it shows now, each part under a name of `facts`. ----

class Service:
    """The D-Bus service's answers, which every panel applet shows."""
    limit = 10

    def start(self, **env):
        Service.process = start([CLI, 'service'], 'service.log', **env)
        wait_for('the D-Bus service', lambda: call(BUS, PATH, 'org.freedesktop.DBus.Peer.Ping'))

    def read(self):
        today = ask('Today', 'en')
        grid = ask('MonthGrid', 'persian', str(today['persian']['y']), str(today['persian']['m']), 'en')
        return {'iso': today['iso'], 'text': today['text'], 'mark': ' '.join(d['iso'] for d in grid['days'] if d['today']),
                'left': ' '.join(i['inText'] for i in ask('ComingUp', '60', 'en') if i['title'] == EVENT)}


class Signal:
    """Its signal DayChanged, by which the applets of Xfce, MATE, Cinnamon, Budgie, LXQt, COSMIC and Omarchy turn."""
    limit = 10

    def start(self):
        start(['gdbus', 'monitor', '--session', '-d', BUS, '-o', PATH], 'signals.log')

    def read(self):
        days = re.findall(r"DayChanged \('([\d-]+)',\)", text('signals.log'))
        if not days:
            raise RuntimeError('no signal yet')
        return {'iso': days[-1]}


class Search:
    """What the service answers GNOME's Activities search."""
    limit = 10

    def start(self):
        pass

    def read(self):
        path, iface = '/org/gahshomar/Gahshomar/SearchProvider', 'org.gnome.Shell.SearchProvider2'
        ids = ast.literal_eval(call(BUS, path, f'{iface}.GetInitialResultSet', str([EVENT])))[0]
        metas = call(BUS, path, f'{iface}.GetResultMetas', str(ids[:1]))
        return {'left': re.search(r"'description': <'[^']* · ([^']*)'>", metas).group(1)}


class Panel:
    """`gahshomar panel --watch`, which Waybar, Polybar and other bars read."""
    limit = 40

    def start(self):
        self.p = start([CLI, 'panel', '--format', 'waybar', '--watch'], 'panel.log')

    def read(self):
        alive(self.p, 'gahshomar panel --watch')
        return bar(text('panel.log').splitlines()[-1])


def bar(line):
    d = json.loads(line)
    return {'iso': d['alt'], 'text': d['text'], 'tooltip in the bar': d['tooltip']}


class Tray:
    limit = 40

    def start(self, **env):
        self.p = start([CLI, 'tray'], 'tray.log', **env)
        self.name, self.drawn = f'org.kde.StatusNotifierItem-{self.p.pid}-1', {}
        wait_for('the tray icon', lambda: call(self.name, '/StatusNotifierItem', 'org.freedesktop.DBus.Peer.Ping'))
        start(['gdbus', 'monitor', '--session', '-d', self.name, '-o', '/StatusNotifierItem'], 'tray-signals.log')
        wait_for('the ear for its signals', lambda: 'is owned by' in text('tray-signals.log'))

    def read(self):
        alive(self.p, 'gahshomar tray')
        signals = text('tray-signals.log')

        def get(what):
            # As a panel: it asks once, and again only after the signal that this part is new.
            told = signals.count(f'StatusNotifierItem.New{what.removesuffix("Pixmap")} ')
            if self.drawn.get(what, (None,))[0] != told:
                self.drawn[what] = told, call(self.name, '/StatusNotifierItem', 'org.freedesktop.DBus.Properties.Get', 'org.kde.StatusNotifierItem', what)
            return self.drawn[what][1]
        return {'text': get('Title').strip("(<'>,)"), 'tooltip': get('ToolTip'), 'icon': hashlib.md5(get('IconPixmap').encode()).hexdigest()}


class Gtk:
    limit = 40

    def start(self):
        env = {'GAHSHOMAR_TEST': 'new-day', 'GDK_BACKEND': 'x11', 'GSK_RENDERER': 'cairo', 'GTK_A11Y': 'none', 'DISPLAY': display()}
        self.p = start([os.path.join(BIN, 'gahshomar-gtk')], 'gtk.log', **env)

    def read(self):
        alive(self.p, 'the GTK app')
        return last('gtk.log', 'DAY ')


class Shell:
    """The top bar and, left open, the menu of the extension in GNOME Shell, without a screen."""
    limit = alone = 40
    X = 'Main.panel.statusArea["gahshomar@gahshomar.org"]'
    READ = f"""(() => {{ const x = {X}, all = a => [a, ...a.get_children().flatMap(all)];
      const day = all(x._grid).find(a => a.has_style_class_name?.('gahshomar-today'));
      const row = x._comingBox.get_children().map(r => r.get_children()).find(r => r[1].text === '{EVENT}');
      return {{open: x.menu.isOpen, text: x._label.text, long: x._title.text, other: x._other.text, day: day?.label ?? '', left: row?.[2].text ?? ''}}; }})()"""

    def start(self):
        if os.getuid() == 0 and not os.path.exists('/run/dbus/system_bus_socket'):  # a bare container (see gnome-shell.sh)
            os.makedirs('/run/dbus', exist_ok=True)
            subprocess.run(['dbus-daemon', '--system', '--fork'], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            shutil.rmtree('/run/systemd/seats', ignore_errors=True)
        elif REHEARSAL:  # the computer's own system bus stays out of it
            os.environ['DBUS_SYSTEM_BUS_ADDRESS'] = os.environ['DBUS_SESSION_BUS_ADDRESS']
        shutil.copytree(os.path.join(HERE, '../gnome-shell/gahshomar@gahshomar.org'),
                        os.path.join(os.environ['XDG_DATA_HOME'], 'gnome-shell/extensions/gahshomar@gahshomar.org'))
        for key, value in (('enabled-extensions', "['gahshomar@gahshomar.org']"), ('disable-user-extensions', 'false'),
                           ('disable-extension-version-validation', 'true'), ('welcome-dialog-last-shown-version', '999')):
            run('gsettings', 'set', 'org.gnome.shell', key, value)
        run('gsettings', 'set', 'org.gnome.desktop.notifications', 'show-banners', 'false')
        run('gsettings', 'set', 'org.gnome.desktop.session', 'idle-delay', '0')
        self.p = start(['gnome-shell', '--headless', '--unsafe-mode', '--virtual-monitor', '1280x800', '--wayland-display', 'new-day'], 'shell.log')
        wait_for('GNOME Shell', lambda: self.eval('Main.layoutManager._startingUp === false') is True, 60)
        wait_for('the extension', lambda: self.eval("Main.extensionManager.lookup('gahshomar@gahshomar.org')?.state === 1") is True)
        self.eval("Main.overview.hide(); 'ok'")
        time.sleep(2)
        self.eval(f"{self.X}.menu.open(); 'ok'")

    def eval(self, js):
        r = call('org.gnome.Shell', '/org/gnome/Shell', 'org.gnome.Shell.Eval', js)
        if not r.startswith('(true, '):
            raise RuntimeError(r[:300])
        return json.loads(ast.literal_eval(r[len('(true, '):-1]))

    def read(self):
        alive(self.p, 'GNOME Shell')
        seen = self.eval(self.READ)
        if not seen.pop('open'):
            raise RuntimeError('its menu is not open')
        return seen


class Kde:
    limit = 15

    def start(self):
        self.p = start([os.path.join(BIN, 'gahshomar-kde')], 'kde-app.log', GAHSHOMAR_DRIVE=f'new-day:{OUT}', QT_FORCE_STDERR_LOGGING='1')

    def read(self):
        alive(self.p, 'the KDE app')
        seen = last('kde-app.log', '[drive] day ')
        return {'long': seen['date'], 'mark': seen['mark'], 'left': seen['left']}


class Plasma:
    """The widget in Plasma's own plasmoidviewer. A copy says what its texts are; nothing else in it is changed."""
    limit = 10
    alone = 310  # it asks again every five minutes, and D-Bus then starts the service
    PROBE = """
    // Only in the test's copy (linux/tests/new-day.py): the texts on screen.
    Timer {
        interval: 300; running: true; repeat: true
        property string seen: ""
        function named(name, from) { return all(from).find(it => it.objectName === name) ?? null }
        function all(from) { return from ? [from].concat(...Array.from(from.children, all)) : [] }
        onTriggered: {
            const full = root.fullRepresentationItem, panel = root.compactRepresentationItem ?? spare.item
            const day = all(full).find(it => it.objectName.startsWith("day-") && it.modelData.today)
            const row = all(full).find(it => it.objectName === "upTitle" && it.text === "%s")
            const now = JSON.stringify({
                text: named("panelDay", panel)?.text + " " + named("panelMonth", panel)?.text,
                other: named("headOther", full)?.text, mark: day?.objectName.slice(4),
                left: row ? named("upSub", row.parent).text.split(" · ").pop() : "" })
            if (now !== seen) { seen = now; console.warn("[day] " + now) }
        }
    }
    // On the desktop the widget is open: its form for a panel is made here as Plasma makes it.
    Loader { id: spare; active: true; sourceComponent: root.compactRepresentation; width: 48; height: 48; visible: false }
}
""" % EVENT

    def start(self):
        copy = os.path.join(OUT, 'applet')
        shutil.rmtree(copy, ignore_errors=True)
        shutil.copytree(os.path.join(ROOT, 'kde/plasmoid/org.gahshomar.gahshomar.applet'), copy)
        main = os.path.join(copy, 'contents/ui/main.qml')
        with open(main, encoding='utf-8') as f:
            qml = f.read().rstrip()
        with open(main, 'w', encoding='utf-8') as f:
            f.write(qml.removesuffix('}') + self.PROBE)
        self.p = start(['plasmoidviewer', '-a', copy, '-f', 'planar', '-s', '700X760'], 'plasma.log', QT_FORCE_STDERR_LOGGING='1')

    def read(self):
        alive(self.p, 'plasmoidviewer')
        return last('plasma.log', '[day] ')


PLACES = {
    'service': ('the D-Bus service', Service), 'signal': ('its signal DayChanged', Signal), 'search': ('GNOME search', Search),
    'panel': ('gahshomar panel --watch', Panel), 'tray': ('the tray icon', Tray), 'gtk': ('the GTK app', Gtk),
    'gnome-shell': ('the GNOME extension', Shell), 'kde': ('the KDE app', Kde), 'plasma': ('the Plasma widget', Plasma),
}


def display():
    """The X screen for the GTK app: the one there is, or one without a monitor."""
    if 'DISPLAY' not in os.environ:
        r, w = os.pipe()
        children.append(subprocess.Popen(['Xvfb', '-displayfd', str(w), '-screen', '0', '1280x1024x24', '-nolisten', 'tcp'],
                                         pass_fds=[w], stderr=subprocess.DEVNULL))
        os.environ['DISPLAY'] = ':' + os.read(r, 20).decode().strip()
    return os.environ['DISPLAY']


def facts(iso):
    """What each part has to say on a day: the same programs, started with that day given. A bus of its own."""
    # To files: a helper that D-Bus starts may outlive the bus and hold a pipe open.
    folder = os.path.join(OUT, 'day-' + iso)
    os.makedirs(folder, exist_ok=True)
    with open(os.path.join(folder, 'log'), 'w') as log:
        p = subprocess.run(['dbus-run-session', '--', sys.executable, os.path.abspath(__file__), '--facts', folder, BIN],
                           env={**os.environ, 'GAHSHOMAR_TODAY': iso}, stdin=subprocess.DEVNULL, stdout=log, stderr=log, timeout=60)
    if p.returncode:
        with open(log.name) as log:
            sys.exit(f'What {iso} should look like is not known:\n{log.read()}')
    with open(os.path.join(folder, 'facts.json')) as f:
        return json.load(f)


def write_facts():
    service, tray = Service(), Tray()
    service.start()
    tray.start()
    wait_for('the tray icon', tray.read)
    today = ask('Today', 'en')
    found = {**{k: today[k] for k in ('long', 'other', 'day')}, 'date': today['long'].split(' ', 1)[1],
             **service.read(), **tray.read(), **bar(run(CLI, 'panel', '--format', 'waybar'))}
    with open(os.path.join(OUT, 'facts.json'), 'w') as f:
        json.dump(found, f)


# ---- The clock ----

class Clock:
    """Moved from outside the container by new-day.sh, which waits for the file `ask` and answers with `done`."""

    def set(self, t):
        ask_, done = (os.path.join(OUT, 'clock', f) for f in ('ask', 'done'))
        with open(ask_ + '.part', 'w') as f:
            f.write(at(t) + '\n')
        os.rename(ask_ + '.part', ask_)
        wait_for('the other clock', lambda: os.path.exists(done), 30)
        os.remove(done)
        self.check_set(t)

    def now(self):
        return time.time()

    def check_set(self, t):
        self.wall, self.steady = self.now(), time.monotonic()
        if not -1 < self.wall - t < 5:
            sys.exit(f'NOT CHECKED: the clock was not set to {at(t)}: it is {at(self.wall)}')

    def held(self):
        """Whether nothing else has set the clock since (network time)."""
        return abs(self.now() - self.wall - (time.monotonic() - self.steady)) < 1.5


class Rehearsal(Clock):
    """libfaketime in this test's own programs: a file says how far their clock is from the right one."""

    off = 0.0

    def now(self):
        return time.time() + self.off

    def set(self, t):
        self.off = t - time.time()
        with open(os.environ['FAKETIME_TIMESTAMP_FILE'], 'w') as f:
            f.write(f'{self.off:+.3f}')
        self.check_set(t)


def at(t):
    return datetime.datetime.fromtimestamp(t, datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%SZ')


def set_zone(zone):
    """As the desktop's settings do (timedated): another link in place of the old one. Only in a container."""
    if not os.path.exists('/.dockerenv'):
        raise RuntimeError('this is no container: its time zone is somebody\'s')
    new = '/etc/localtime.new-day'
    if os.path.lexists(new):
        os.remove(new)
    os.symlink(f'/usr/share/zoneinfo/{zone}', new)
    os.rename(new, '/etc/localtime')


# ---- The test ----

lines, failed = [], []


def say(line, bad=False):
    lines.append(line)
    print(f'NEW DAY: {line}', flush=True)
    if bad:
        failed.append(line)


def differs(seen, want):
    def short(v):
        return repr(v if len(v or '') < 70 else v[:70] + '...')
    return ', '.join(f'{k} is {short(v)}, not {short(want[k])}' for k, v in seen.items() if v != want[k])


def look(place):
    try:
        return place.read(), None
    except Exception as e:  # noqa: BLE001  not a reason to stop: the others are looked at, and this one fails
        return None, e


def follow(what, places, want, since, limit='limit'):
    """Waits until every place shows the day `want`: {name: seconds after `since` (steady time)} for those that did.
    The others fail: on another day, or not to be seen."""
    todo, late = dict(places), {}
    while todo:
        for name, place in list(todo.items()):
            seen, error = look(place)
            after = time.monotonic() - since
            if seen and not differs(seen, want):
                late[name] = after
            elif after <= getattr(place, limit):
                continue
            elif seen:
                say(f'{what}: {PLACES[name][0]}: STALE after {after:.0f} s: {differs(seen, want)}', bad=True)
            else:
                say(f'{what}: {PLACES[name][0]}: NOT CHECKED: {error}', bad=True)
            del todo[name]
        time.sleep(0.2)
    return late


def phase(what, places, old, new, move):
    """`move` takes the clock into the new day and returns when that was. A place has to be on the old day first."""
    ready = follow(f'{what}, before', places, old, time.monotonic())
    places = {n: p for n, p in places.items() if n in ready}
    since = move(places)
    late = follow(what, places, new, since, 'alone' if what.endswith('stopped') else 'limit')
    if not clock.held():
        say(f'{what}: NOT CHECKED: something else set the clock meanwhile', bad=True)
        return
    for name, s in late.items():
        say(f'{what}: {PLACES[name][0]}: {new["long"]}, {max(s, 0):.1f} s late')


def main(names):
    global clock
    clock = Rehearsal() if REHEARSAL else Clock()
    DAY = 86400
    today = time.time() // DAY * DAY
    # The three days before the real one: a time in the future could end the runner's sign-in at GitHub.
    old, new, next_ = today - 3 * DAY, today - 2 * DAY, today - DAY
    stopped = 'stopped' in names
    names = [n for n in names if n != 'stopped']
    write_events(at(today)[:10])
    days = {t: facts(at(t)[:10]) for t in (old, new, next_)}
    for a, b in ((old, new), (new, next_)):
        same = [k for k in days[a] if days[a][k] == days[b][k]]
        if same:
            sys.exit(f'The days before and after look the same in {same}, which would show nothing')
    zones = os.path.exists('/.dockerenv')
    if zones:
        set_zone(HOME_ZONE)

    places = {}
    if 'service' not in names:  # whoever asks for the day needs it
        Service().start()
    for name in names:
        place = PLACES[name][1]()
        try:
            place.start()
            places[name] = place
        except Exception as e:  # noqa: BLE001
            say(f'{PLACES[name][0]}: NOT CHECKED: {e}', bad=True)

    def crossing(midnight):
        def move(places):
            time.sleep(max(0, midnight - 3 - clock.now()))
            early = {n: look(p)[0] for n, p in places.items()}
            for n, seen in early.items():
                if seen and clock.now() < midnight and differs(seen, days[midnight - DAY]):
                    say(f'midnight, before: {PLACES[n][0]}: not on the old day any more: {differs(seen, days[midnight - DAY])}', bad=True)
            return time.monotonic() + midnight - clock.now()
        return move

    clock.set(new - 75)
    phase('midnight', places, days[old], days[new], crossing(new))

    clock.set(next_ - 7.5 * 3600)

    def eight_hours(_):
        time.sleep(5)  # for a place that would turn too early
        asked = time.monotonic()
        clock.set(next_ + 1800 + 5)
        return asked
    phase('eight hours on at once', places, days[new], days[next_], eight_hours)

    def journey(zone):
        def move(_):
            set_zone(zone)
            return time.monotonic()
        return move
    if zones:
        phase(f'time zone {HOME_ZONE} to {AWAY}', places, days[next_], days[new], journey(AWAY))
        phase(f'time zone {AWAY} to {HOME_ZONE}', places, days[new], days[next_], journey(HOME_ZONE))
    else:
        say('time zone: NOT CHECKED: only in a container', bad=not REHEARSAL)

    if stopped:
        fake = f'/usr/bin/env LD_PRELOAD={os.environ["NEW_DAY_FAKETIME"]} ' if REHEARSAL else ''
        folder = os.path.join(os.environ['XDG_DATA_HOME'], 'dbus-1/services')
        os.makedirs(folder, exist_ok=True)
        with open(os.path.join(folder, BUS + '.service'), 'w') as f:
            f.write(f'[D-BUS Service]\nName={BUS}\nExec={fake}{CLI} service\n')
        clock.set(new - 75)
        places = {n: p for n, p in places.items() if hasattr(p, 'alone')}
        follow('service stopped, before', places, days[old], time.monotonic())

        def without_service(places):
            since = crossing(new)(places)
            # So late that hardly anything can ask for it, and so start it again, before midnight.
            time.sleep(max(0, new - 1.5 - clock.now()))
            Service.process.terminate()
            Service.process.wait(5)
            time.sleep(max(0, new - 0.3 - clock.now()))
            bus = 'org.freedesktop.DBus'
            if call(bus, '/org/freedesktop/DBus', f'{bus}.NameHasOwner', BUS) != '(false,)' or clock.now() >= new:
                say('midnight, service stopped: NOT CHECKED: the service was there again at midnight', bad=True)
            return since
        phase('midnight, service stopped', places, days[old], days[new], without_service)


def write_events(iso):
    """One yearly event on the real day: three days, two days and one day after the test's days."""
    g = json.loads(subprocess.run([CLI, 'panel', '--format', 'json'], env={**os.environ, 'GAHSHOMAR_TODAY': iso}, capture_output=True, text=True, check=True).stdout)
    event = {'id': 'n1', 'title': EVENT, 'cal': 'gregorian', 'm': g['gregorian']['m'], 'd': g['gregorian']['d'], 'alarm': -1, 'note': ''}
    for home, name, value in (('XDG_DATA_HOME', 'events.json', {'app': 'gahshomar', 'v': 2, 'events': [event]}),
                              ('XDG_CONFIG_HOME', 'prefs.json', {'lang': 'en', 'calendar': 'persian', 'occasions': False, 'tourSeen': True})):
        folder = os.path.join(os.environ[home], 'gahshomar')
        os.makedirs(folder, exist_ok=True)
        with open(os.path.join(folder, name), 'w', encoding='utf-8') as f:
            json.dump(value, f)


if __name__ == '__main__':
    args = sys.argv[1:]
    if args[:1] == ['--rehearse']:
        os.environ['FAKETIME_TIMESTAMP_FILE'] = os.path.join(tempfile.mkdtemp(), 'offset')
        with open(os.environ['FAKETIME_TIMESTAMP_FILE'], 'w') as f:
            f.write('+0')
        # Not for this script itself (Python's sleep does not work with it): see `start` and `run`.
        os.environ.update(NEW_DAY_FAKETIME=os.path.abspath(args[1]), FAKETIME_NO_CACHE='1', FAKETIME_DONT_FAKE_MONOTONIC='1')
        args = args[2:]
    REHEARSAL = 'FAKETIME_TIMESTAMP_FILE' in os.environ
    asked_for_facts = args[:1] == ['--facts']
    OUT, BIN = (os.path.abspath(a) for a in args[asked_for_facts:][:2])
    CLI = os.path.join(BIN, 'gahshomar')
    if 'NEW_DAY_STDERR' not in os.environ and not asked_for_facts:
        if 'GAHSHOMAR_TEST_SESSION' not in os.environ:
            home = tempfile.mkdtemp()
            os.environ.update(HOME=home, LC_ALL='C.UTF-8', XDG_RUNTIME_DIR=home + '/run', XDG_DATA_HOME=home + '/data',
                              XDG_CONFIG_HOME=home + '/config', XDG_STATE_HOME=home + '/state', XDG_CACHE_HOME=home + '/cache')
            os.mkdir(home + '/run', 0o700)
            for name in ('DISPLAY', 'WAYLAND_DISPLAY', 'XAUTHORITY'):
                os.environ.pop(name, None)
        for name in ('GAHSHOMAR_TODAY', 'GAHSHOMAR_HOME', 'TZ'):  # no date is made up, nor anybody's own events read
            os.environ.pop(name, None)
        if REHEARSAL and not os.path.exists('/.dockerenv'):
            os.environ['TZ'] = HOME_ZONE
        # What the bus and the programs that it starts say goes to a file; this script gets its own back.
        os.makedirs(OUT, exist_ok=True)
        os.dup2(2, 9)
        os.dup2(os.open(os.path.join(OUT, 'bus.log'), os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o644), 2)
        os.environ['NEW_DAY_STDERR'] = '9'
        os.execvp('dbus-run-session', ['dbus-run-session', '--', sys.executable, os.path.abspath(__file__), *args])
    if not asked_for_facts:
        os.dup2(9, 2)
    try:
        if asked_for_facts:
            write_facts()
        else:
            main(args[2:])
    finally:
        for p in children:
            p.kill()
    if not asked_for_facts:
        with open(os.path.join(OUT, 'new-day.txt'), 'w', encoding='utf-8') as f:
            f.writelines(f'{ln}\n' for ln in lines)
        print(f'{len(failed)} problem(s)')
        sys.exit(1 if failed else 0)
