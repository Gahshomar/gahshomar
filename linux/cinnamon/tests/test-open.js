// The Cinnamon applet's Open, New Event and Settings with the app as a Flatpak has it: no
// `gahshomar` on PATH, and nothing of the app running. linux/tests/cinnamon-open.sh runs
// this under gjs on a private session bus. ARGV: that script's folder (its `opened` file
// is where the stand-in for the app notes how it was started), and the applet's folder.

const Gio = imports.gi.Gio;
const GLib = imports.gi.GLib;
const System = imports.system;

imports.searchPath.unshift(ARGV[1]);
const Open = imports.open;

const T = ARGV[0];
const NAME = 'org.gahshomar.Gahshomar.Service';
const bus = Gio.DBus.session;
const loop = new GLib.MainLoop(null, false);

let fails = 0;
function check(ok, what) {
    if (!ok)
        fails++;
    print(`${ok ? 'ok:' : 'FAIL'} ${what}`);
}
const sleep = ms => new Promise(done => GLib.timeout_add(GLib.PRIORITY_DEFAULT, ms, () => (done(), GLib.SOURCE_REMOVE)));
async function until(cond, ms = 8000) {
    for (let t = 0; t < ms && !cond(); t += 50)
        await sleep(50);
    return cond();
}
const running = () => bus.call_sync('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus', 'NameHasOwner',
    new GLib.Variant('(s)', [NAME]), null, Gio.DBusCallFlags.NONE, -1, null).deep_unpack()[0];
const read = path => {
    try {
        return new TextDecoder().decode(GLib.file_get_contents(path)[1]).trim();
    } catch (e) {
        return null;
    }
};
/// How the app was started since the last time, a line for each start: waits for the stand-in's note and takes it away.
async function opened() {
    await until(() => read(`${T}/opened`) !== null);
    const how = read(`${T}/opened`);
    if (how !== null)
        GLib.unlink(`${T}/opened`);
    return how;
}

async function run() {
    const errors = [];
    const failed = e => errors.push(e.message);
    check(GLib.find_program_in_path('gahshomar') === null, 'no gahshomar command on PATH');
    check(!running(), 'the app\'s service is not running');

    Open.openDay('2026-12-12', null, failed);
    check(await opened() === 'app: 2026-12-12', 'Open starts the app on the picked day');
    check(running(), 'through its service, which D-Bus started');

    Open.launch('new-event', null, failed);
    check(await opened() === 'app: --new', 'New Event starts the app with the new event');
    Open.launch('settings', null, failed);
    check(await opened() === 'app: --settings', 'Settings starts the app on its settings');

    // The first start of a Flatpak can take long: the app opens once, on the picked day.
    GLib.spawn_command_line_sync(`kill ${read(`${T}/service.pid`)}`);
    check(await until(() => !running()), 'the service is stopped');
    GLib.file_set_contents(`${T}/slow`, '7');
    Open.openDay('2026-12-12', null, failed);
    await until(() => running(), 15000);
    await sleep(1500);
    check(await opened() === 'app: 2026-12-12', 'a service that takes 7 seconds to start: the app opens once, on the picked day');
    GLib.unlink(`${T}/slow`);
    // No answer in time, or the service gone before it answered: it may have opened the app.
    const error = (domain, code) => new GLib.Error(domain, code, 'test');
    check(Open.mayStillOpen(error(Gio.IOErrorEnum, Gio.IOErrorEnum.TIMED_OUT)) && Open.mayStillOpen(error(Gio.DBusError, Gio.DBusError.NO_REPLY)),
        'without an answer the launcher does not open the app too');
    check([Gio.DBusError.SERVICE_UNKNOWN, Gio.DBusError.SPAWN_CHILD_EXITED, Gio.DBusError.TIMED_OUT, Gio.DBusError.UNKNOWN_METHOD, Gio.DBusError.FAILED]
        .every(code => !Open.mayStillOpen(error(Gio.DBusError, code))), 'a service that cannot start or refuses leaves it to the launcher');

    // An app whose service cannot open it (one from before OpenApp, say): the launcher does.
    GLib.spawn_command_line_sync(`kill ${read(`${T}/service.pid`)}`);
    check(await until(() => !running()), 'the service is stopped');
    const old = Gio.bus_own_name_on_connection(bus, NAME, Gio.BusNameOwnerFlags.NONE, null, null);
    await until(() => running());
    Open.openDay('2026-12-12', null, failed);
    check(await opened() === 'app:', 'a service that cannot open the app: the launcher opens it');
    Gio.bus_unown_name(old);
    await until(() => !running());
    // A service that cannot be started (D-Bus says so at once).
    GLib.file_set_contents(`${T}/broken`, '');
    Open.openDay('2026-12-12', null, failed);
    check(await opened() === 'app:', 'a service that cannot be started: the launcher opens the app');
    check(errors.length === 0, `nothing failed (${errors.join('; ')})`);
}

run().catch(e => {
    fails++;
    print(`FAIL ${e}\n${e.stack}`);
}).finally(() => loop.quit());
loop.run();
print(`${fails} problem(s)`);
System.exit(fails ? 1 : 0);
