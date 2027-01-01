// The settings the top bar follows: language, first day of the week, month names,
// occasions and how the date is written.
//
// Without the app they are the desktop's language and this user's own settings file,
// if there is one. With the app they are the app's, asked from its D-Bus service
// (Settings) and followed while it runs (SettingsChanged): an app that is a Flatpak
// keeps its settings file where the extension cannot read it. The service, not the app,
// says that a setting changed, so it is started when the app opens (APP_NAMES); nothing
// else here starts it, so a login starts no program. So that the top bar is right from the
// login on, settings of the app that differ from the file's are remembered in the user's
// cache folder until the service says otherwise, or the app is removed.

import Gio from 'gi://Gio';
import GLib from 'gi://GLib';

import * as C from './cal.js';

export const BUS_NAME = 'org.gahshomar.Gahshomar.Service';
/// The names the running app has on the bus: the GTK app's, and the KDE app's. A Flatpak's are the same.
export const APP_NAMES = ['org.gahshomar.Gahshomar', 'org.gahshomar.Gahshomar.Kde'];
export const OBJ_PATH = '/org/gahshomar/Gahshomar/Service';
export const IFACE = 'org.gahshomar.Gahshomar.Service1';

/// The settings file of an app that is not a Flatpak (the GTK and KDE apps and the command line share it).
export function prefsFile() {
    const home = GLib.getenv('GAHSHOMAR_HOME');
    return home ? Gio.File.new_for_path(`${home}/prefs.json`)
        : Gio.File.new_for_path(GLib.build_filenamev([GLib.get_user_config_dir(), 'gahshomar', 'prefs.json']));
}

/// Where the app's settings, as its service last gave them, are remembered.
export function rememberedFile() {
    return Gio.File.new_for_path(GLib.build_filenamev([GLib.get_user_cache_dir(), 'gahshomar', 'top-bar-settings.json']));
}

/// The desktop's language when the app has not saved one.
function localeLang() {
    const tag = (GLib.get_language_names()[0] || '').toLowerCase();
    const afghan = tag.startsWith('prs') || /^fa[_-]af/.test(tag);
    return {lang: /^(fa|per|prs)/.test(tag) ? 'fa' : 'en', afghan};
}

/// Settings from `j` (the file's or the service's JSON, already parsed) over the desktop's defaults.
export function prefsFrom(j) {
    const loc = localeLang();
    const p = {lang: loc.lang, calendar: C.PERSIAN, weekStart: loc.lang === 'fa' ? 'saturday' : 'monday',
        monthNames: loc.afghan ? 'afghan' : 'iranian', occasions: true, panelStyle: 'short'};
    if (j === null || typeof j !== 'object')
        return p;
    if (j.lang === 'fa' || j.lang === 'en') {
        p.lang = j.lang;
        p.weekStart = j.lang === 'fa' ? 'saturday' : 'monday';
    }
    if (['saturday', 'sunday', 'monday'].includes(j.weekStart))
        p.weekStart = j.weekStart;
    if (j.monthNames === 'afghan' || j.monthNames === 'iranian')
        p.monthNames = j.monthNames;
    if (typeof j.occasions === 'boolean')
        p.occasions = j.occasions;
    if (C.PANEL_STYLES.includes(j.panelStyle))
        p.panelStyle = j.panelStyle;
    return p;
}

function readJson(file) {
    try {
        const [ok, bytes] = file.load_contents(null);
        return ok ? JSON.parse(new TextDecoder().decode(bytes)) : null;
    } catch (e) {
        // Not there, or unreadable.
        return null;
    }
}

/// When `file` was last written, in microseconds; 0 when it is not there.
function written(file) {
    try {
        const info = file.query_info('time::modified,time::modified-usec', Gio.FileQueryInfoFlags.NONE, null);
        return info.get_attribute_uint64('time::modified') * 1e6 + info.get_attribute_uint32('time::modified-usec');
    } catch (e) {
        return 0;
    }
}

/// The user's own settings file, or the desktop's defaults without one.
export function readPrefs() {
    return prefsFrom(readJson(prefsFile()));
}

const same = (a, b) => JSON.stringify(a) === JSON.stringify(b);

/// The settings to show, kept current. `changed` is called whenever `prefs` is another.
export class AppSettings {
    constructor(changed) {
        this._changed = changed;
        this._bus = Gio.DBus.session;
        this._cancel = new Gio.Cancellable();
        // What the app's service last said, if that was not what the file says and the
        // file has not been written since.
        const remembered = written(rememberedFile()) >= written(prefsFile()) ? readJson(rememberedFile()) : null;
        this.prefs = remembered ? prefsFrom(remembered) : readPrefs();
        if (remembered)
            this._forgetWithoutApp();
        // The user's own file changes (an app that is not a Flatpak, or the command line). A
        // running service is asked first: it may be one that keeps its settings elsewhere.
        try {
            this._monitor = prefsFile().get_parent().monitor_directory(Gio.FileMonitorFlags.NONE, null);
            this._monitor.connect('changed', (_m, file) => {
                if (file.get_basename() === 'prefs.json')
                    this._ask(() => this._set(readPrefs()));
            });
        } catch (e) {
            this._monitor = null;
        }
        // The app's service: ask it whenever it comes, and when it says that a setting changed.
        this._signal = this._bus.signal_subscribe(BUS_NAME, IFACE, 'SettingsChanged', OBJ_PATH, null,
            Gio.DBusSignalFlags.NONE, () => this._ask());
        this._watch = Gio.bus_watch_name_on_connection(this._bus, BUS_NAME, Gio.BusNameWatcherFlags.NONE,
            () => this._ask(), null);
        // The app opens, or runs already: its service must run too, to tell what is changed in it.
        this._apps = APP_NAMES.map(name => Gio.bus_watch_name_on_connection(this._bus, name, Gio.BusNameWatcherFlags.NONE,
            () => this._ask(null, true), null));
    }

    destroy() {
        this._cancel.cancel();
        this._monitor?.cancel();
        this._monitor = null;
        if (this._signal)
            this._bus.signal_unsubscribe(this._signal);
        if (this._watch)
            Gio.bus_unwatch_name(this._watch);
        this._signal = this._watch = 0;
        this._apps.forEach(id => Gio.bus_unwatch_name(id));
        this._apps = [];
    }

    _set(prefs) {
        if (same(prefs, this.prefs))
            return;
        this.prefs = prefs;
        this._changed();
    }

    /// Asks the service, which is started for this only with `start`: then the app runs, and a
    /// Flatpak's service can take long to come up. `otherwise` is called when it does not answer.
    _ask(otherwise = null, start = false) {
        const cancel = this._cancel;
        this._bus.call(BUS_NAME, OBJ_PATH, IFACE, 'Settings', null, new GLib.VariantType('(s)'),
            start ? Gio.DBusCallFlags.NONE : Gio.DBusCallFlags.NO_AUTO_START, start ? 60000 : 2000, cancel, (bus, result) => {
                let prefs;
                try {
                    prefs = prefsFrom(JSON.parse(bus.call_finish(result).deep_unpack()[0]));
                } catch (e) {
                    // Not running, just ended, or from before it had Settings.
                    if (!cancel.is_cancelled())
                        otherwise?.();
                    return;
                }
                if (cancel.is_cancelled())
                    return;
                this._remember(prefs);
                this._set(prefs);
            });
    }

    /// The app was removed since (D-Bus knows no service of it): the top bar is alone again.
    _forgetWithoutApp() {
        const cancel = this._cancel;
        const names = method => new Promise((done, failed) => this._bus.call('org.freedesktop.DBus', '/org/freedesktop/DBus',
            'org.freedesktop.DBus', method, null, new GLib.VariantType('(as)'), Gio.DBusCallFlags.NO_AUTO_START, 5000, cancel, (bus, result) => {
                try {
                    done(bus.call_finish(result).deep_unpack()[0]);
                } catch (e) {
                    failed(e);
                }
            }));
        Promise.all([names('ListActivatableNames'), names('ListNames')]).then(lists => {
            if (cancel.is_cancelled() || lists.flat().includes(BUS_NAME))
                return;
            rememberedFile().delete(null);
            this._set(readPrefs());
        }).catch(() => {
            // No answer, or destroyed meanwhile: as it was.
        });
    }

    /// Keeps the app's settings for the next login, when they are not what the file says.
    _remember(prefs) {
        const file = rememberedFile();
        try {
            if (same(prefs, readPrefs())) {
                if (file.query_exists(null))
                    file.delete(null);
            } else if (written(file) <= written(prefsFile()) || !same(prefs, prefsFrom(readJson(file)))) {
                GLib.mkdir_with_parents(file.get_parent().get_path(), 0o700);
                file.replace_contents(new TextEncoder().encode(JSON.stringify(prefs)), null, false,
                    Gio.FileCreateFlags.REPLACE_DESTINATION, null);
            }
        } catch (e) {
            // A cache that cannot be written: the top bar follows the service all the same.
        }
    }
}
