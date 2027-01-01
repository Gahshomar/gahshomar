// The top bar's settings with the app's service in another home folder, as an app that is
// a Flatpak has it (its settings under ~/.var/app, where the extension cannot read them):
// linux/tests/extension-settings.sh runs this on a private session bus, where D-Bus can
// start the service. ARGV[0] is that script's folder: desktop/ is the user's own home,
// app/ the app's.

import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import System from 'system';

import {APP_NAMES, AppSettings, BUS_NAME, OBJ_PATH, IFACE, rememberedFile} from '../gahshomar@gahshomar.org/settings.js';

const T = ARGV[0];
const OWN = `${T}/desktop/config/gahshomar/prefs.json`;
const APPS = `${T}/app/config/gahshomar/prefs.json`;
const bus = Gio.DBus.session;

let fails = 0;
const check = (ok, what) => {
    if (!ok)
        fails++;
    print(`${ok ? 'ok:' : 'FAIL'} ${what}`);
};
const sleep = ms => new Promise(done => GLib.timeout_add(GLib.PRIORITY_DEFAULT, ms, () => (done(), GLib.SOURCE_REMOVE)));
/// Waits up to `ms` for `cond`.
async function until(cond, ms = 8000) {
    for (let t = 0; t < ms && !cond(); t += 50)
        await sleep(50);
    return cond();
}
const write = (path, json) => GLib.file_set_contents(path, JSON.stringify(json));
const running = () => bus.call_sync('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus', 'NameHasOwner',
    new GLib.Variant('(s)', [BUS_NAME]), null, Gio.DBusCallFlags.NONE, -1, null).deep_unpack()[0];
const remembered = () => {
    try {
        return JSON.parse(new TextDecoder().decode(rememberedFile().load_contents(null)[1]));
    } catch (e) {
        return null;
    }
};
const stopService = async () => {
    const pid = Number(new TextDecoder().decode(GLib.file_get_contents(`${T}/service.pid`)[1]));
    GLib.spawn_command_line_sync(`kill ${pid}`);
    return until(() => !running());
};
const is = (p, want) => Object.entries(want).every(([k, v]) => p[k] === v);

async function run() {
    // Alone: the desktop's language, then the user's own file; nothing starts the service.
    let changes = 0;
    let s = new AppSettings(() => changes++);
    check(is(s.prefs, {lang: 'en', weekStart: 'monday', monthNames: 'iranian', occasions: true, panelStyle: 'short'}),
        `alone, without a file: the desktop's defaults (${JSON.stringify(s.prefs)})`);
    write(OWN, {lang: 'en', panelStyle: 'weekday'});
    check(await until(() => s.prefs.panelStyle === 'weekday') && changes === 1, 'alone: its own file is followed');
    await sleep(700);
    check(!running(), 'the settings do not start the service');
    check(remembered() === null, 'alone: nothing is remembered');

    // The menu opens: D-Bus starts the service, which lives in the other home.
    await new Promise((done, failed) => bus.call(BUS_NAME, OBJ_PATH, IFACE, 'Today', new GLib.Variant('(s)', ['']), null,
        Gio.DBusCallFlags.NONE, 10000, null, (c, r) => {
            try {
                done(c.call_finish(r));
            } catch (e) {
                failed(e);
            }
        }));
    const apps = {lang: 'fa', weekStart: 'sunday', monthNames: 'afghan', occasions: false, panelStyle: 'numeric'};
    check(await until(() => is(s.prefs, apps)), `the service in another home gives the app's settings (${JSON.stringify(s.prefs)})`);
    check(changes === 2, `one change is told (${changes - 1})`);
    check(remembered() !== null && is(remembered(), apps), 'they are remembered for the next login');

    // The app's settings change while everything runs.
    write(APPS, {lang: 'en', weekStart: 'saturday', panelStyle: 'date'});
    check(await until(() => is(s.prefs, {lang: 'en', weekStart: 'saturday', monthNames: 'iranian', occasions: true, panelStyle: 'date'})),
        `a later change in the app arrives (${JSON.stringify(s.prefs)})`);
    check(changes === 3 && is(remembered(), {lang: 'en', panelStyle: 'date'}), 'once, and it is remembered');
    // The user's own file is written while an app with settings elsewhere runs: the app's stay.
    write(OWN, {lang: 'fa', panelStyle: 'weekday'});
    await sleep(700);
    check(changes === 3 && is(s.prefs, {lang: 'en', panelStyle: 'date'}), 'the own file does not replace the settings of a running app');
    // Other things of the app change: its events, and a setting the top bar does not use.
    GLib.mkdir_with_parents(`${T}/app/data/gahshomar`, 0o700);
    GLib.file_set_contents(`${T}/app/data/gahshomar/events.json`, '{"app":"gahshomar","v":2,"events":[]}');
    write(APPS, {lang: 'en', weekStart: 'saturday', panelStyle: 'date', side: 400});
    await sleep(3500);
    check(changes === 3, 'changed events or pane widths are not a change of the settings');

    // A login later, the service not running yet: the remembered settings, and still no service.
    s.destroy();
    check(await stopService(), 'the service is stopped');
    write(APPS, {lang: 'fa'});
    await sleep(300);
    check(changes === 3, 'nothing arrives after destroy()');
    changes = 0;
    s = new AppSettings(() => changes++);
    check(is(s.prefs, {lang: 'en', weekStart: 'saturday', panelStyle: 'date'}), `at the next login the app's settings are there at once (${JSON.stringify(s.prefs)})`);
    await sleep(700);
    check(!running() && changes === 0, 'and the service is still not started');

    // The app is opened (its own name comes on the bus; the app itself never calls the
    // service): the service is started, and a setting changed in the app shows.
    const ownName = name => Gio.bus_own_name_on_connection(bus, name, Gio.BusNameOwnerFlags.NONE, null, null);
    let other = ownName('org.gahshomar.Gahshomar.KRunner');
    await sleep(700);
    check(!running(), 'the search of Plasma is not the app: the service is not started');
    Gio.bus_unown_name(other);
    check(APP_NAMES.length === 2, 'the GTK app and the KDE app are known');
    for (const [name, first, then] of [
        ['org.gahshomar.Gahshomar', {lang: 'fa', panelStyle: 'date'}, {lang: 'en', panelStyle: 'numeric'}],
        ['org.gahshomar.Gahshomar.Kde', {lang: 'fa', panelStyle: 'weekday'}, {lang: 'en', weekStart: 'sunday', panelStyle: 'date'}],
    ]) {
        write(APPS, first);
        const app = ownName(name);
        check(await until(() => is(s.prefs, first)) && running(), `${name} opens while the service is not running: its settings show (${JSON.stringify(s.prefs)})`);
        write(APPS, then);
        check(await until(() => is(s.prefs, then)) && is(remembered(), then), `a setting changed in it while it runs shows (${JSON.stringify(s.prefs)})`);
        Gio.bus_unown_name(app);
        if (running())
            await stopService();
        await sleep(700);
        check(!running(), 'the app is closed and the service stopped: it is not started again');
    }
    // The extension is turned on while the app runs already (the screen is unlocked, say).
    s.destroy();
    write(APPS, {lang: 'fa', panelStyle: 'numeric'});
    other = ownName(APP_NAMES[0]);
    s = new AppSettings(() => changes++);
    check(await until(() => is(s.prefs, {lang: 'fa', panelStyle: 'numeric'})), 'an app that runs already when the extension is turned on is asked too');
    Gio.bus_unown_name(other);
    s.destroy();
    if (running())
        await stopService();
    for (const name of APP_NAMES) {
        other = ownName(name);
        await sleep(500);
        Gio.bus_unown_name(other);
    }
    check(!running(), 'after destroy() an app that opens starts nothing');
    s = new AppSettings(() => changes++);

    // The user's own file is written after that (the app is no Flatpak any more): it wins, now and at the next login.
    write(OWN, {lang: 'fa', panelStyle: 'short'});
    check(await until(() => is(s.prefs, {lang: 'fa', weekStart: 'saturday', panelStyle: 'short'})), 'the own file written since is followed');
    s.destroy();
    s = new AppSettings(() => changes++);
    check(is(s.prefs, {lang: 'fa', panelStyle: 'short'}), 'also at the next login');

    // A service of an app that shares the file (no Flatpak): the same settings, nothing to remember.
    const launcher = new Gio.SubprocessLauncher({flags: Gio.SubprocessFlags.NONE});
    launcher.setenv('GAHSHOMAR_HOME', `${T}/desktop/config/gahshomar`, true);
    const own = launcher.spawnv([`${T}/gahshomar`, 'service']);
    check(await until(() => running()) && await until(() => remembered() === null), 'an app that shares the file leaves nothing remembered');
    check(is(s.prefs, {lang: 'fa', panelStyle: 'short'}), 'and the settings stay');
    own.force_exit();
    await until(() => !running());

    // An app from before the service had Settings: the name is there, the method is not.
    const old = Gio.bus_own_name_on_connection(bus, BUS_NAME, Gio.BusNameOwnerFlags.NONE, null, null);
    await until(() => running());
    await sleep(500);
    check(is(s.prefs, {lang: 'fa', panelStyle: 'short'}), 'a service without Settings changes nothing');
    Gio.bus_unown_name(old);
    await until(() => !running());
    s.destroy();

    // The app is removed: what was remembered of it is forgotten, and the top bar is alone again.
    rememberedFile().replace_contents(new TextEncoder().encode(JSON.stringify({lang: 'en', panelStyle: 'numeric'})), null, false,
        Gio.FileCreateFlags.REPLACE_DESTINATION, null);
    GLib.unlink(`${T}/share/dbus-1/services/${BUS_NAME}.service`);
    bus.call_sync('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus', 'ReloadConfig', null, null, Gio.DBusCallFlags.NONE, -1, null);
    s = new AppSettings(() => changes++);
    check(s.prefs.panelStyle === 'numeric', 'remembered settings are shown at first');
    check(await until(() => is(s.prefs, {lang: 'fa', panelStyle: 'short'})) && remembered() === null, 'without the app they are forgotten and the own file is followed');
    s.destroy();
}

const loop = new GLib.MainLoop(null, false);
run().catch(e => {
    fails++;
    print(`FAIL ${e}\n${e.stack}`);
}).finally(() => loop.quit());
loop.run();
print(`${fails} problem(s)`);
System.exit(fails ? 1 : 0);
