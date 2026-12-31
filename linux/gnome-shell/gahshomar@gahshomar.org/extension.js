// Gahshomar in the GNOME Shell top bar: today's Persian date as a label, and a
// menu with the Persian/Gregorian switch, month (3x4 grid) and year, the month,
// and what is coming up. It works on its own (dates and cultural occasions come
// from cal.js); with the Gahshomar app installed it also shows the user's yearly
// events, through the app's D-Bus service, and offers to open the app.

import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import GObject from 'gi://GObject';
import Pango from 'gi://Pango';
import Shell from 'gi://Shell';
import St from 'gi://St';

import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as PanelMenu from 'resource:///org/gnome/shell/ui/panelMenu.js';
import * as PopupMenu from 'resource:///org/gnome/shell/ui/popupMenu.js';

import * as C from './cal.js';

const APP_ID = 'org.gahshomar.Gahshomar';
const BUS_NAME = 'org.gahshomar.Gahshomar.Service';
const OBJ_PATH = '/org/gahshomar/Gahshomar/Service';
const IFACE = 'org.gahshomar.Gahshomar.Service1';
const COMING_DAYS = 60;
const COMING_SHOWN = 3;

/// The app's settings file (shared by the GTK and KDE apps and the command line).
function prefsFile() {
    const home = GLib.getenv('GAHSHOMAR_HOME');
    return home ? Gio.File.new_for_path(`${home}/prefs.json`)
        : Gio.File.new_for_path(GLib.build_filenamev([GLib.get_user_config_dir(), 'gahshomar', 'prefs.json']));
}

/// The desktop's language when the app has not saved one.
function localeLang() {
    const tag = (GLib.get_language_names()[0] || '').toLowerCase();
    const afghan = tag.startsWith('prs') || /^fa[_-]af/.test(tag);
    return {lang: /^(fa|per|prs)/.test(tag) ? 'fa' : 'en', afghan};
}

function readPrefs() {
    const loc = localeLang();
    const p = {lang: loc.lang, calendar: C.PERSIAN, weekStart: loc.lang === 'fa' ? 'saturday' : 'monday',
        monthNames: loc.afghan ? 'afghan' : 'iranian', occasions: true, panelStyle: 'short'};
    try {
        const [ok, bytes] = prefsFile().load_contents(null);
        if (ok) {
            const j = JSON.parse(new TextDecoder().decode(bytes));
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
        }
    } catch (e) {
        // No settings yet, or unreadable: the defaults above.
    }
    return p;
}

/// The app's service, if the app is installed (D-Bus starts it when needed).
function callService(method, args, cancellable = null) {
    return new Promise((resolve, reject) => {
        Gio.DBus.session.call(BUS_NAME, OBJ_PATH, IFACE, method, args, new GLib.VariantType('(s)'),
            Gio.DBusCallFlags.NONE, 2000, cancellable, (conn, res) => {
                try {
                    resolve(JSON.parse(conn.call_finish(res).deep_unpack()[0]));
                } catch (e) {
                    reject(e);
                }
            });
    });
}

/// Tags every text under `actor` with the menu's language, so Persian is shaped as
/// Persian (the digits ۴, ۵ and ۶ above all) on a desktop in another language too:
/// otherwise Pango picks fonts and shapes by the desktop's own language. The tag is
/// markup, because St replaces a text's attribute list whenever its style changes.
function setTextLang(actor, lang) {
    const tag = lang === 'fa' ? 'fa' : 'en';
    const walk = a => {
        if (a instanceof Clutter.Text) {
            const text = a.get_text();
            if (text && (a._gahshomarLang !== tag || a._gahshomarText !== text)) {
                a.set_markup(`<span lang="${tag}">${GLib.markup_escape_text(text, -1)}</span>`);
                a._gahshomarLang = tag;
                a._gahshomarText = a.get_text();
            }
        }
        for (const c of a.get_children())
            walk(c);
    };
    walk(actor);
}

// Today, or the day GAHSHOMAR_TODAY (YYYY-MM-DD) names, for the tests.
function today() {
    const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(GLib.getenv('GAHSHOMAR_TODAY') ?? '');
    return m ? C.today(new Date(+m[1], +m[2] - 1, +m[3])) : C.today();
}

const Indicator = GObject.registerClass(
class GahshomarIndicator extends PanelMenu.Button {
    _init(ext) {
        super._init(0.5, 'Gahshomar');
        this._ext = ext;
        this._prefs = readPrefs();
        this._today = today();
        this._label = new St.Label({y_align: Clutter.ActorAlign.CENTER, style_class: 'gahshomar-label'});
        this.add_child(this._label);
        this._serviceDays = null; // iso -> {events, occasions} for the month on screen, from the app
        this._coming = null; // items from the app
        this._buildMenu();
        this._resetView();
        this._updateLabel();
        this.menu.connect('open-state-changed', (_m, open) => {
            if (open) {
                this._resetView();
                this._refresh();
            }
        });
        // Midnight, a resume or a time-zone change: check every 30 s, cheaply.
        this._tick = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 30, () => {
            const t = today();
            if (t !== this._today) {
                this._today = t;
                this._updateLabel();
                if (this.menu.isOpen)
                    this._refresh();
            }
            return GLib.SOURCE_CONTINUE;
        });
        // The app's settings change: language, names, week start, panel style.
        try {
            const dir = prefsFile().get_parent();
            this._monitor = dir.monitor_directory(Gio.FileMonitorFlags.NONE, null);
            this._monitor.connect('changed', (_m, file) => {
                if (file.get_basename() === 'prefs.json')
                    this._prefsChanged();
            });
        } catch (e) {
            this._monitor = null;
        }
        // The app's events change.
        this._sub = Gio.DBus.session.signal_subscribe(BUS_NAME, IFACE, 'EventsChanged', OBJ_PATH, null,
            Gio.DBusSignalFlags.NONE, () => {
                if (this.menu.isOpen)
                    this._refresh();
            });
        this._app = Shell.AppSystem.get_default().lookup_app(`${APP_ID}.desktop`);
    }

    destroy() {
        if (this._tick)
            GLib.source_remove(this._tick);
        this._tick = 0;
        this._monitor?.cancel();
        if (this._sub)
            Gio.DBus.session.signal_unsubscribe(this._sub);
        this._sub = 0;
        this._cancel?.cancel();
        super.destroy();
    }

    _prefsChanged() {
        const before = JSON.stringify(this._prefs);
        this._prefs = readPrefs();
        if (JSON.stringify(this._prefs) === before)
            return;
        this._buildMenu();
        this._updateLabel();
        this._render();
    }

    get _lang() {
        return this._prefs.lang;
    }

    _s(key) {
        return C.str(this._lang, key);
    }

    _updateLabel() {
        const p = this._prefs;
        this._label.text = C.inRange(this._today) ? C.panelText(this._today, p.panelStyle, p.lang, p.monthNames) : '';
        setTextLang(this._label, p.lang);
    }

    /// Back to today's Persian month (glance surfaces open on the Persian date).
    _resetView() {
        this._sel = this._today;
        this._cal = C.PERSIAN;
        const p = C.ymd(this._today, this._cal);
        this._y = p.y;
        this._m = p.m;
        this._mode = 'days'; // or 'months', 'years'
        this._yearPage = p.y;
    }

    // ---- building ----

    _buildMenu() {
        this.menu.removeAll();
        const rtl = this._lang === 'fa';
        // A section, not a non-reactive menu item: the theme greys out the text of those.
        const section = new PopupMenu.PopupMenuSection();
        const box = new St.BoxLayout({orientation: Clutter.Orientation.VERTICAL, x_expand: true, style_class: 'gahshomar-box'});
        section.actor.add_child(box);
        this.menu.addMenuItem(section);
        this._box = box;

        // Header: the selected day's Persian date, and its Gregorian one under it.
        this._title = new St.Label({x_align: Clutter.ActorAlign.START, style_class: 'gahshomar-title'});
        this._other = new St.Label({x_align: Clutter.ActorAlign.START, style_class: 'gahshomar-other', opacity: 180});
        box.add_child(this._title);
        box.add_child(this._other);
        // Before 1304 a document of the time may differ by a day: the core's sentence, on a few lines.
        this._note = new St.Label({x_align: Clutter.ActorAlign.START, style_class: 'gahshomar-note', visible: false});
        this._note.clutter_text.line_wrap = true;
        box.add_child(this._note);

        // Card: calendar switch + Today, then arrows, month and year, then the grid.
        const card = new St.BoxLayout({orientation: Clutter.Orientation.VERTICAL, style_class: 'gahshomar-card'});
        box.add_child(card);
        const row1 = new St.BoxLayout({style_class: 'gahshomar-row'});
        const seg = new St.BoxLayout({style_class: 'gahshomar-segmented', x_expand: true});
        this._calButtons = [C.PERSIAN, C.GREGORIAN].map(cal => {
            const b = this._button(C.calendarName(cal, this._lang), 'gahshomar-seg', () => this._setCal(cal));
            b.x_expand = true;
            seg.add_child(b);
            return b;
        });
        row1.add_child(seg);
        this._todayBtn = this._button(this._s('today'), 'gahshomar-pill', () => {
            // Today, in the calendar on screen.
            this._sel = this._today;
            const t = C.ymd(this._today, this._cal);
            this._y = t.y;
            this._m = t.m;
            this._mode = 'days';
            this._refresh();
        });
        row1.add_child(this._todayBtn);
        card.add_child(row1);

        const row2 = new St.BoxLayout({style_class: 'gahshomar-row'});
        const icon = name => new St.Icon({icon_name: name, style_class: 'popup-menu-icon'});
        // On a right-to-left desktop St mirrors these icons itself, whatever the menu's language.
        const swap = rtl !== (Clutter.get_default_text_direction() === Clutter.TextDirection.RTL);
        const back = swap ? 'go-next-symbolic' : 'go-previous-symbolic';
        const fwd = swap ? 'go-previous-symbolic' : 'go-next-symbolic';
        this._prevBtn = this._button(null, 'gahshomar-arrow', () => this._step(-1), icon(back), this._s('prevMonth'));
        this._nextBtn = this._button(null, 'gahshomar-arrow', () => this._step(1), icon(fwd), this._s('nextMonth'));
        this._monthBtn = this._button('', 'gahshomar-pill gahshomar-picker', () => this._toggle('months'));
        this._yearBtn = this._button('', 'gahshomar-pill gahshomar-picker', () => this._toggle('years'));
        this._monthBtn.x_expand = this._yearBtn.x_expand = true;
        this._monthBtn.accessible_name = this._s('month');
        this._yearBtn.accessible_name = this._s('year');
        for (const w of [this._prevBtn, this._monthBtn, this._yearBtn, this._nextBtn])
            row2.add_child(w);
        card.add_child(row2);

        this._grid = new St.Widget({layout_manager: new Clutter.GridLayout({column_homogeneous: true, row_homogeneous: true}),
            style_class: 'gahshomar-grid', x_expand: true});
        card.add_child(this._grid);

        // Coming up.
        this._comingTitle = new St.Label({text: this._s('comingUp'), x_align: Clutter.ActorAlign.START, style_class: 'gahshomar-heading'});
        box.add_child(this._comingTitle);
        this._comingBox = new St.BoxLayout({orientation: Clutter.Orientation.VERTICAL, style_class: 'gahshomar-coming'});
        box.add_child(this._comingBox);

        // The app.
        this._appItems = [];
        this._appSep = new PopupMenu.PopupSeparatorMenuItem();
        this.menu.addMenuItem(this._appSep);
        const add = (text, fn) => {
            const it = new PopupMenu.PopupMenuItem(text);
            it.connect('activate', fn);
            this.menu.addMenuItem(it);
            this._appItems.push(it);
        };
        add(this._s('openApp'), () => this._openApp());
        add(this._s('newEvent'), () => this._appAction('new-event'));
        add(this._s('settings'), () => this._appAction('settings'));

        // Right to left in Persian.
        this._dir = rtl ? Clutter.TextDirection.RTL : Clutter.TextDirection.LTR;
        for (const a of [this.menu.box, box])
            a.set_text_direction(this._dir);
    }

    _button(text, cls, fn, child = null, accessible = null) {
        const b = new St.Button({style_class: `button ${cls}`, can_focus: true, toggle_mode: false});
        if (child)
            b.child = child;
        else
            b.label = text;
        if (accessible)
            b.accessible_name = accessible;
        b.connect('clicked', fn);
        return b;
    }

    // ---- state ----

    _setCal(cal) {
        if (cal === this._cal)
            return;
        this._cal = cal;
        const p = C.ymd(this._sel, cal);
        this._y = p.y;
        this._m = p.m;
        this._mode = 'days';
        this._refresh();
    }

    _toggle(mode) {
        this._mode = this._mode === mode ? 'days' : mode;
        this._yearPage = this._y;
        this._render();
    }

    _step(delta) {
        if (this._mode === 'years') {
            this._yearPage += 12 * delta;
            this._render();
            return;
        }
        const n = C.stepMonth(this._y, this._m, delta);
        if (!C.inRange(C.fromYmd(this._cal, n.y, n.m, 1)))
            return;
        this._y = n.y;
        this._m = n.m;
        this._mode = 'days';
        this._refresh();
    }

    _pick(u) {
        this._sel = u;
        this._render();
    }

    // ---- data ----

    /// Asks the app (when installed) for its events, then draws.
    async _refresh() {
        this._render();
        this._cancel?.cancel();
        const cancel = new Gio.Cancellable();
        this._cancel = cancel;
        const lang = this._lang;
        try {
            const [grid, coming] = await Promise.all([
                callService('MonthGrid', new GLib.Variant('(siys)', [this._cal, this._y, this._m, lang]), cancel),
                callService('ComingUp', new GLib.Variant('(us)', [COMING_DAYS, lang]), cancel),
            ]);
            if (cancel.is_cancelled())
                return;
            this._serviceDays = {};
            for (const c of grid.days)
                this._serviceDays[c.iso] = c;
            this._coming = coming;
        } catch (e) {
            if (cancel.is_cancelled())
                return;
            // No app: dates and occasions only.
            this._serviceDays = null;
            this._coming = null;
        }
        this._render();
    }

    _iso(u) {
        const g = C.gregorian(u);
        return `${g.y}-${String(g.m).padStart(2, '0')}-${String(g.d).padStart(2, '0')}`;
    }

    // ---- drawing ----

    _render() {
        const lang = this._lang, names = this._prefs.monthNames, p = this._prefs;
        const u = this._sel;
        this._title.text = `${C.weekdayName(u, lang)} ${C.longDate(u, C.PERSIAN, lang, names)}`;
        this._other.text = C.longDate(u, C.GREGORIAN, lang, names);
        this._note.text = C.dateNote(u, lang);
        this._note.visible = this._note.text !== '';
        this._calButtons.forEach((b, i) => {
            const on = (i === 0) === (this._cal === C.PERSIAN);
            b.checked = on;
            if (on)
                b.add_style_pseudo_class('checked');
            else
                b.remove_style_pseudo_class('checked');
        });
        this._monthBtn.label = `${C.monthName(this._cal, this._m, lang, names)} ${this._mode === 'months' ? '⌃' : '⌄'}`;
        this._yearBtn.label = `${C.digits(this._y, lang)} ${this._mode === 'years' ? '⌃' : '⌄'}`;
        for (const [b, on] of [[this._monthBtn, this._mode === 'months'], [this._yearBtn, this._mode === 'years']]) {
            if (on)
                b.add_style_class_name('gahshomar-open');
            else
                b.remove_style_class_name('gahshomar-open');
        }

        const grid = this._grid.layout_manager;
        this._grid.destroy_all_children();
        const rtl = lang === 'fa';
        const col = i => rtl ? 6 - i : i;
        if (this._mode === 'months' || this._mode === 'years') {
            grid.row_homogeneous = true;
            for (let i = 0; i < 12; i++) {
                const m = i + 1, y = this._yearPage - 4 + i;
                const isMonths = this._mode === 'months';
                const text = isMonths ? C.monthName(this._cal, m, lang, names) : C.digits(y, lang);
                const on = isMonths ? m === this._m : y === this._y;
                // The month this cell would show; years past the tables cannot be picked.
                const [ny, nm] = isMonths ? [this._y, m] : [y, this._m];
                const ok = C.inRange(C.fromYmd(this._cal, ny, nm, 1));
                const b = this._button(text, `gahshomar-cell${on ? ' gahshomar-on' : ''}`, () => {
                    if (!ok)
                        return;
                    this._y = ny;
                    this._m = nm;
                    const len = C.monthLength(this._cal, ny, nm);
                    this._sel = C.fromYmd(this._cal, ny, nm, Math.min(C.ymd(this._sel, this._cal).d, len));
                    this._mode = 'days';
                    this._refresh();
                });
                b.reactive = ok;
                if (!ok)
                    b.opacity = 90;
                grid.attach(b, rtl ? 2 - i % 3 : i % 3, Math.floor(i / 3), 1, 1);
            }
            this._renderComing();
            return;
        }
        // Days: the weekday row only as tall as its text.
        grid.row_homogeneous = false;
        C.weekdayHeads(p.weekStart, lang).forEach((h, i) => {
            grid.attach(new St.Label({text: h, style_class: 'gahshomar-wd', x_align: Clutter.ActorAlign.CENTER}), col(i), 0, 1, 1);
        });
        const occ = {};
        if (!this._serviceDays && p.occasions) {
            const cells = C.monthGrid(this._cal, this._y, this._m, p.weekStart, lang);
            for (const o of C.occasionsBetween(cells[0].u, cells[cells.length - 1].u))
                occ[o.u] = true;
        }
        C.monthGrid(this._cal, this._y, this._m, p.weekStart, lang).forEach((c, i) => {
            const cls = ['gahshomar-day'];
            if (!c.inMonth)
                cls.push('gahshomar-out');
            if (c.u === this._today)
                cls.push('gahshomar-today');
            else if (c.u === this._sel)
                cls.push('gahshomar-selected');
            const cell = new St.BoxLayout({orientation: Clutter.Orientation.VERTICAL, x_align: Clutter.ActorAlign.CENTER});
            const b = new St.Button({style_class: cls.join(' '), label: c.label, can_focus: true});
            b.accessible_name = `${C.longDate(c.u, C.PERSIAN, lang, names)}, ${C.longDate(c.u, C.GREGORIAN, lang, names)}`;
            b.connect('clicked', () => this._pick(c.u));
            cell.add_child(b);
            const dots = new St.BoxLayout({x_align: Clutter.ActorAlign.CENTER, style_class: 'gahshomar-dots'});
            const s = this._serviceDays?.[this._iso(c.u)];
            if (s?.events)
                dots.add_child(new St.Widget({style_class: 'gahshomar-dot gahshomar-event'}));
            if (s ? s.occasions : occ[c.u])
                dots.add_child(new St.Widget({style_class: 'gahshomar-dot gahshomar-occasion'}));
            cell.add_child(dots);
            grid.attach(cell, col(i % 7), 1 + Math.floor(i / 7), 1, 1);
        });
        this._renderComing();
    }

    _renderComing() {
        const lang = this._lang;
        this._comingBox.destroy_all_children();
        let items;
        if (this._coming) {
            items = this._coming.map(it => ({title: it.title, kind: it.kind, inText: it.inText}));
        } else if (this._prefs.occasions) {
            items = C.occasionsBetween(this._today, this._today + COMING_DAYS).map(o => ({
                title: C.occasionName(o.key, lang), kind: 'occasion', inText: C.countdown(o.u - this._today, lang),
            }));
        } else {
            items = [];
        }
        items = items.slice(0, COMING_SHOWN);
        this._comingTitle.visible = items.length > 0;
        for (const it of items) {
            const row = new St.BoxLayout({style_class: 'gahshomar-coming-row', x_expand: true});
            row.add_child(new St.Widget({style_class: `gahshomar-dot gahshomar-${it.kind === 'occasion' ? 'occasion' : 'event'}`,
                y_align: Clutter.ActorAlign.CENTER}));
            // Long names go on over more lines.
            const name = new St.Label({text: it.title, x_expand: true, x_align: Clutter.ActorAlign.START,
                style_class: 'gahshomar-coming-title', y_align: Clutter.ActorAlign.CENTER});
            name.clutter_text.set({line_wrap: true, line_wrap_mode: Pango.WrapMode.WORD_CHAR, ellipsize: Pango.EllipsizeMode.NONE});
            row.add_child(name);
            row.add_child(new St.Label({text: it.inText, style_class: 'gahshomar-countdown', y_align: Clutter.ActorAlign.CENTER}));
            this._comingBox.add_child(row);
        }
        // New rows take the menu's direction, so START is the right edge in Persian.
        this._comingBox.set_text_direction(this._dir);
        // The app's menu items only when the app is installed (it can come or go meanwhile).
        this._app = Shell.AppSystem.get_default().lookup_app(`${APP_ID}.desktop`);
        const app = this._app !== null;
        for (const it of [this._appSep, ...this._appItems])
            it.visible = app;
        setTextLang(this.menu.box, lang);
    }

    // ---- the app ----

    _openApp() {
        // The app's service opens it on the picked day; without it, plain launch.
        const iso = this._iso(this._sel);
        Gio.DBus.session.call(BUS_NAME, OBJ_PATH, IFACE, 'OpenApp', new GLib.Variant('(s)', [iso]), null,
            Gio.DBusCallFlags.NONE, 2000, null, (conn, res) => {
                try {
                    conn.call_finish(res);
                } catch (e) {
                    this._app?.activate();
                }
            });
    }

    _appAction(name) {
        // The launcher's actions (gahshomar open --new / --settings): they start
        // the app when it is closed and reach the open window when it is not.
        this._app?.launch_action(name, global.get_current_time(), -1);
    }
});

export default class GahshomarExtension extends Extension {
    enable() {
        this._indicator = new Indicator(this);
        // Just after the clock, which shows the Gregorian date.
        Main.panel.addToStatusArea(this.uuid, this._indicator, 1, 'center');
    }

    disable() {
        this._indicator?.destroy();
        this._indicator = null;
    }
}
