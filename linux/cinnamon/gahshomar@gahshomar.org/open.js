// Opening the Gahshomar app from the panel without a `gahshomar` command on PATH: an app
// that is a Flatpak puts none there. A day is opened through the app's D-Bus service,
// which D-Bus starts when needed; New Event and Settings are actions of the app's
// launcher, as in the GNOME extension. Only Gio and GLib are used here, so that
// linux/tests/cinnamon-open.sh can run this file under gjs.

const Gio = imports.gi.Gio;
const GLib = imports.gi.GLib;

const LAUNCHER = 'org.gahshomar.Gahshomar.desktop';
const SERVICE = ['org.gahshomar.Gahshomar.Service', '/org/gahshomar/Gahshomar/Service', 'org.gahshomar.Gahshomar.Service1'];

// How long to wait for the service to open the app, in milliseconds: the first start of a
// Flatpak can take many seconds on a slow disk.
const PATIENCE = 60000;

/// Starts the app from its launcher, with one of its actions ('new-event', 'settings') or
/// plainly. `failed` gets the error when the app is not installed or cannot be started.
function launch(action, context, failed) {
    try {
        // Found among the installed apps, not by the class's name: newer GLib has moved that class.
        const app = Gio.AppInfo.get_all().find(a => a.get_id() === LAUNCHER);
        if (!app)
            throw new Error(`${LAUNCHER} is not installed`);
        if (action)
            app.launch_action(action, context);
        else
            app.launch([], context);
    } catch (e) {
        failed(e);
    }
}

/// Whether the service may still open the app, or has, after this error: no answer came in
/// time, or the service ended before it answered. Any other error says that it could not be
/// started or that it refuses.
function mayStillOpen(e) {
    return e.matches(Gio.IOErrorEnum, Gio.IOErrorEnum.TIMED_OUT) || e.matches(Gio.DBusError, Gio.DBusError.NO_REPLY);
}

/// Opens the app on a day (YYYY-MM-DD) through its service. When the service cannot be
/// started or refuses (an app from before it could, or none), the launcher starts the app on
/// today; never while the service may still open it, or the app opens twice, or on the wrong day.
function openDay(iso, context, failed) {
    Gio.DBus.session.call(...SERVICE, 'OpenApp', new GLib.Variant('(s)', [iso]), null,
        Gio.DBusCallFlags.NONE, PATIENCE, null, (bus, result) => {
            try {
                bus.call_finish(result);
            } catch (e) {
                if (mayStillOpen(e))
                    failed(e);
                else
                    launch(null, context, failed);
            }
        });
}
