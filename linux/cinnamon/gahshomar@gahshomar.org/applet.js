// Gahshomar on the Cinnamon panel: today's Persian month over its day, and a menu
// with the month, the Persian/Gregorian switch, the 3x4 months, the years and what is
// coming up. All dates, events and words come from the app's D-Bus service
// (linux/dbus/org.gahshomar.Gahshomar.Service1.xml), which D-Bus starts when needed; the app
// is opened through that service and its launcher (open.js), so also when it is a Flatpak.

const Applet = imports.ui.applet;
const Cairo = imports.cairo;
const Clutter = imports.gi.Clutter;
const Gio = imports.gi.Gio;
const GLib = imports.gi.GLib;
const Pango = imports.gi.Pango;
const PangoCairo = imports.gi.PangoCairo;
const PopupMenu = imports.ui.popupMenu;
const St = imports.gi.St;

const Open = require('./open');

const BUS_NAME = 'org.gahshomar.Gahshomar.Service';
const OBJECT_PATH = '/org/gahshomar/Gahshomar/Service';
const INTERFACE = 'org.gahshomar.Gahshomar.Service1';
/// While this name is owned, the app's own tray icon steps aside.
const APPLET_NAME = 'org.gahshomar.Gahshomar.Applet';
const COMING_DAYS = 60;
const COMING_SHOWN = 3;
const RETRY_SECONDS = 30;
/// Themes set the size of their calendar's days for their own layout; a style on the actor wins.
const DAY_SIZE = 'width: 2.5em; height: 2.3em; padding: 0; margin: 0;';
const HEAD_SIZE = 'width: auto; height: 1.6em; padding: 0; margin: 0;';
const CELL_SIZE = 'width: auto; height: 2.6em; padding: 0; margin: 0;';

/// How many of these applets are on the panels, and their claim to APPLET_NAME.
let applets = 0;
let claim = 0;

/// Asks the service; `done` gets its answer, and `failed` (when given) the error.
function ask(method, args, cancel, done, failed) {
    Gio.DBus.session.call(BUS_NAME, OBJECT_PATH, INTERFACE, method, args, new GLib.VariantType('(s)'),
        Gio.DBusCallFlags.NONE, 5000, cancel, (bus, result) => {
            let text;
            try {
                [text] = bus.call_finish(result).deep_unpack();
            } catch (e) {
                if (!cancel.is_cancelled() && failed)
                    failed(e);
                return;
            }
            done(text);
        });
}

class GahshomarApplet extends Applet.Applet {
    constructor(metadata, orientation, panelHeight, instanceId) {
        super(orientation, panelHeight, instanceId);
        this.setAllowedLayout(Applet.AllowedLayout.BOTH);
        this._cancel = new Gio.Cancellable(); // the applet's life
        this._monthCall = null; // the month being fetched
        this._words = null;
        this._months = {}; // the month on screen, from the service
        this._side = orientation;
        // A calendar until the service answers, then the date.
        this._icon = new St.Icon({icon_name: 'x-office-calendar', icon_type: St.IconType.SYMBOLIC, style_class: 'system-status-icon',
            icon_size: this.getPanelIconSize(St.IconType.SYMBOLIC)});
        this._date = new St.DrawingArea({visible: false});
        this._date.connect('repaint', () => this._paint());
        this._date.connect('style-changed', () => this._fit());
        this.actor.add_actor(this._icon);
        this.actor.add_actor(this._date);

        this.menuManager = new PopupMenu.PopupMenuManager(this);
        this.menu = new Applet.AppletPopupMenu(this, orientation);
        this.menuManager.addMenu(this.menu);
        this.menu.connect('open-state-changed', (_menu, open) => {
            if (open)
                this._reset();
        });

        this._settings = new PopupMenu.PopupIconMenuItem('', 'xsi-preferences', St.IconType.SYMBOLIC);
        this._settings.connect('activate', () => this._open('settings'));
        this._applet_context_menu.addMenuItem(this._settings);
        this._settings.actor.hide();

        this._signal = Gio.DBus.session.signal_subscribe(BUS_NAME, INTERFACE, null, OBJECT_PATH, null,
            Gio.DBusSignalFlags.NONE, () => this._reload());
        // The service ended (an update, a crash): asking it starts it again.
        this._watch = Gio.DBus.session.watch_name(BUS_NAME, Gio.BusNameWatcherFlags.NONE, () => this._reload(),
            () => this._retryIn(2));
        if (applets++ === 0)
            claim = Gio.bus_own_name_on_connection(Gio.DBus.session, APPLET_NAME, Gio.BusNameOwnerFlags.NONE, null, null);
        this._reload();
    }

    on_applet_clicked() {
        if (this._words)
            this.menu.toggle();
        else
            this._reload();
    }

    on_panel_height_changed() {
        this._fit();
    }

    on_orientation_changed(orientation) {
        this._side = orientation;
        this._fit();
    }

    on_applet_removed_from_panel() {
        this._cancel.cancel();
        this._monthCall?.cancel();
        Gio.DBus.session.signal_unsubscribe(this._signal);
        Gio.DBus.session.unwatch_name(this._watch);
        if (this._retry)
            GLib.source_remove(this._retry);
        this._retry = 0;
        if (--applets === 0)
            Gio.bus_unown_name(claim);
        this.menu.destroy();
    }

    // ---- data ----

    /// Words and today again: at the start, on a new day, on changed events or settings.
    _reload() {
        const lang = new GLib.Variant('(s)', ['']);
        ask('Labels', lang, this._cancel, text => {
            const words = JSON.parse(text);
            if (JSON.stringify(words) !== JSON.stringify(this._words)) {
                this._words = words;
                this._build();
            }
            ask('Today', lang, this._cancel, today => {
                const before = this._today;
                this._today = JSON.parse(today);
                this._setTooltip();
                this._icon.hide();
                this._date.show();
                this._fit();
                if (!before || !this.menu.isOpen || (this._iso === before.iso && before.iso !== this._today.iso))
                    this._reset();
                else
                    this._goTo(this._iso);
            });
        }, e => {
            global.logWarning(`Gahshomar: ${e.message}`);
            this._retryIn(RETRY_SECONDS);
        });
    }

    _retryIn(seconds) {
        if (this._retry)
            return;
        this._retry = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, seconds, () => {
            this._retry = 0;
            this._reload();
            return GLib.SOURCE_REMOVE;
        });
    }

    // ---- on the panel ----

    /// The date in the panel's own font and colour: `text` as a layout, with its width.
    _layout(cr, text, size, weight) {
        const layout = PangoCairo.create_layout(cr);
        const font = this._date.get_theme_node().get_font().copy();
        font.set_absolute_size(size * Pango.SCALE);
        font.set_weight(weight);
        // The app's language: Persian digits get their Persian shapes on any desktop.
        layout.get_context().set_language(Pango.Language.from_string(this._words.rtl ? 'fa' : 'en'));
        layout.set_font_description(font);
        layout.set_text(text, -1);
        return layout;
    }

    /// The month over the day, a long name smaller on a panel at the side; the day alone,
    /// larger, where the month would be too small to read.
    _parts(cr) {
        const thick = this._panelHeight;
        let size = thick * 0.25;
        let month = this._layout(cr, this._today.month, size, Pango.Weight.MEDIUM);
        const wide = month.get_pixel_size()[0], room = thick - 4;
        if ((this._side === St.Side.LEFT || this._side === St.Side.RIGHT) && wide > room) {
            size = Math.floor(size * room / wide);
            month = this._layout(cr, this._today.month, size, Pango.Weight.MEDIUM);
        }
        this._withMonth = size >= 8 * global.ui_scale;
        const day = this._layout(cr, this._today.day, thick * (this._withMonth ? 0.5 : 0.7), Pango.Weight.SEMIBOLD);
        return this._withMonth ? [month, day] : [day];
    }

    /// As wide as the date.
    _fit() {
        if (!this._today || !this._date.get_stage())
            return;
        const cr = new Cairo.Context(new Cairo.ImageSurface(Cairo.Format.ARGB32, 1, 1));
        const width = Math.max(...this._parts(cr).map(l => l.get_pixel_size()[0]));
        cr.$dispose();
        const across = this._side === St.Side.LEFT || this._side === St.Side.RIGHT;
        this._date.set_size(across ? this._panelHeight : width, across ? Math.round(this._panelHeight * 0.9) : this._panelHeight);
        this._date.queue_repaint();
    }

    _paint() {
        if (!this._today)
            return;
        const cr = this._date.get_context();
        const [width, height] = this._date.get_surface_size();
        Clutter.cairo_set_source_color(cr, this._date.get_theme_node().get_foreground_color());
        const parts = this._parts(cr);
        const put = (layout, baseline) => {
            cr.moveTo((width - layout.get_pixel_size()[0]) / 2, baseline - layout.get_baseline() / Pango.SCALE);
            PangoCairo.show_layout(cr, layout);
        };
        if (parts.length === 2) {
            // By their baselines, so that no font's line height moves them.
            const middle = height / 2, unit = this._panelHeight / 40;
            put(parts[0], middle - 6 * unit);
            put(parts[1], middle + 14 * unit);
        } else {
            const [ink] = parts[0].get_pixel_extents();
            put(parts[0], (height - ink.height) / 2 - ink.y + parts[0].get_baseline() / Pango.SCALE);
        }
        cr.$dispose();
    }

    _setTooltip() {
        const lang = this._words.rtl ? 'fa' : 'en';
        this.set_applet_tooltip(`<span lang="${lang}">${GLib.markup_escape_text(this._today.long, -1)}</span>`, true);
    }

    /// Back to today's Persian month: a glance surface opens on the Persian date.
    _reset() {
        if (!this._today)
            return;
        this._calendar = 'persian';
        this._goTo(this._today.iso);
    }

    /// Selects a day and shows its month in the calendar on screen.
    _goTo(iso) {
        this._mode = 'days';
        this._select(iso, dates => {
            this._year = dates[this._calendar].y;
            this._month = dates[this._calendar].m;
            this._refresh();
        });
    }

    _select(iso, then) {
        this._iso = iso;
        ask('Day', new GLib.Variant('(sss)', [iso, 'persian', '']), this._cancel, text => {
            if (iso !== this._iso)
                return; // another day was picked meanwhile
            this._dates = JSON.parse(text);
            this._drawHeader();
            then?.(this._dates);
        });
    }

    _refresh() {
        this._monthCall?.cancel();
        this._monthCall = new Gio.Cancellable();
        ask('MonthGrid', new GLib.Variant('(siys)', [this._calendar, this._year, this._month, '']), this._monthCall, text => {
            this._grid = JSON.parse(text);
            this._pickDay();
            this._draw();
        }, () => {
            // Past the years the calendar knows: stay on the month on screen.
            if (this._grid) {
                this._year = this._grid.year;
                this._month = this._grid.month;
            }
        });
        ask('ComingUp', new GLib.Variant('(us)', [COMING_DAYS, '']), this._cancel, text => this._drawComing(JSON.parse(text)));
    }

    /// After a month or year was picked: the same day of the month there, or its last.
    _pickDay() {
        if (!this._keepDay)
            return;
        const days = this._grid.days.filter(d => d.inMonth);
        const day = days[Math.min(this._keepDay, days.length) - 1];
        this._keepDay = 0;
        this._select(day.iso);
    }

    // ---- the menu ----

    _word(key) {
        return this._words[key] ?? '';
    }

    _build() {
        this.menu.removeAll();
        const rtl = this._words.rtl;
        this._settings.label.set_text(this._word('settings'));
        this._settings.actor.show();

        const section = new PopupMenu.PopupMenuSection();
        this.menu.addMenuItem(section);
        const box = new St.BoxLayout({vertical: true, style_class: 'gahshomar-box'});
        section.actor.add_actor(box);
        this._box = box;

        this._title = new St.Label({style_class: 'gahshomar-title', x_align: Clutter.ActorAlign.START});
        this._other = new St.Label({style_class: 'gahshomar-small', x_align: Clutter.ActorAlign.START, opacity: 165});
        // The two dates close together.
        const dates = new St.BoxLayout({vertical: true});
        dates.add_actor(this._title);
        dates.add_actor(this._other);
        box.add_actor(dates);

        const row = () => {
            const r = new St.BoxLayout({style_class: 'gahshomar-row'});
            box.add_actor(r);
            return r;
        };
        const top = row();
        this._switch = {};
        for (const calendar of ['persian', 'gregorian']) {
            const b = this._button(this._word(calendar), () => this._setCalendar(calendar));
            b.x_expand = true;
            this._switch[calendar] = b;
            top.add_actor(b);
        }
        top.add_actor(this._button(this._word('today'), () => this._goTo(this._today.iso)));

        const nav = row();
        // On a right-to-left desktop St turns these two icons round itself, whatever the menu's language.
        const turn = rtl !== (Clutter.get_default_text_direction() === Clutter.TextDirection.RTL);
        const [back, on] = turn ? ['next', 'previous'] : ['previous', 'next'];
        this._previous = this._button(null, () => this._step(-1), `xsi-go-${back}`, 'previousMonth');
        this._next = this._button(null, () => this._step(1), `xsi-go-${on}`, 'nextMonth');
        this._monthButton = this._button('', () => this._toggle('months'), null, 'month');
        this._yearButton = this._button('', () => this._toggle('years'), null, 'year');
        this._monthButton.x_expand = this._yearButton.x_expand = true;
        for (const b of [this._previous, this._monthButton, this._yearButton, this._next])
            nav.add_actor(b);

        this._table = new St.Widget({layout_manager: new Clutter.GridLayout({column_homogeneous: true}),
            style_class: 'gahshomar-grid', x_expand: true});
        box.add_actor(this._table);

        this._comingTitle = new St.Label({text: this._word('comingUp'), style_class: 'gahshomar-heading',
            x_align: Clutter.ActorAlign.START});
        box.add_actor(this._comingTitle);
        this._coming = new St.BoxLayout({vertical: true, style_class: 'gahshomar-coming'});
        box.add_actor(this._coming);

        this.menu.addMenuItem(new PopupMenu.PopupSeparatorMenuItem());
        const item = (key, what) => {
            const i = new PopupMenu.PopupMenuItem(this._word(key));
            i.connect('activate', () => this._open(what()));
            this.menu.addMenuItem(i);
        };
        item('openApp', () => this._iso);
        item('newEvent', () => 'new-event');

        this._dress(this.menu.actor);
        this._dress(this._settings.actor);
    }

    _button(text, clicked, icon = null, name = null) {
        const b = new St.Button({style_class: 'notification-button gahshomar-button', can_focus: true, reactive: true});
        if (icon)
            b.child = new St.Icon({icon_name: icon, icon_type: St.IconType.SYMBOLIC, style_class: 'popup-menu-icon'});
        else
            b.label = text;
        if (name)
            b.get_accessible().set_name(this._word(name));
        b.connect('clicked', clicked);
        return b;
    }

    /// The app's language on everything under `actor`: its direction, and the texts' language,
    /// so that Persian digits get their Persian shapes on a desktop in another language too.
    _dress(actor) {
        const {rtl} = this._words;
        const language = Pango.Language.from_string(rtl ? 'fa' : 'en');
        const walk = a => {
            if (a instanceof St.Widget)
                a.set_direction(rtl ? St.TextDirection.RTL : St.TextDirection.LTR);
            if (a instanceof Clutter.Text) {
                a.ellipsize = Pango.EllipsizeMode.NONE; // nothing is ever cut
                a.get_pango_context().set_language(language);
                // Drawn anew: a text keeps the layout it made before.
                a.set_markup(GLib.markup_escape_text(a.get_text(), -1));
            }
            a.get_children().forEach(walk);
        };
        walk(actor);
        actor.set_text_direction(rtl ? Clutter.TextDirection.RTL : Clutter.TextDirection.LTR);
    }

    // ---- what is pressed ----

    _setCalendar(calendar) {
        this._calendar = calendar;
        this._goTo(this._iso);
    }

    _toggle(mode) {
        if (!this._grid)
            return;
        this._mode = this._mode === mode ? 'days' : mode;
        this._firstYear = this._year - 4;
        this._draw();
    }

    _step(by) {
        if (!this._grid)
            return;
        if (this._mode === 'years') {
            this._firstYear += 12 * by;
            this._draw();
            return;
        }
        this._mode = 'days';
        const months = this._year * 12 + this._month - 1 + by;
        this._year = Math.floor(months / 12);
        this._month = months % 12 + 1;
        this._refresh();
    }

    _pickMonth(year, month) {
        this._keepDay = this._dates?.[this._calendar].d;
        this._year = year;
        this._month = month;
        this._mode = 'days';
        this._refresh();
    }

    /// Opens the app on a day (YYYY-MM-DD), or with its launcher's action `what`.
    _open(what) {
        this.menu.close();
        const context = global.create_app_launch_context();
        const failed = e => global.logError(`Gahshomar: cannot open the app: ${e.message}`);
        if (/^\d{4}-\d{2}-\d{2}$/.test(what))
            Open.openDay(what, context, failed);
        else
            Open.launch(what, context, failed);
    }

    // ---- drawing ----

    _drawHeader() {
        const d = this._dates;
        this._title.set_text(`${d.weekday} ${d.long}`);
        this._other.set_text(d.other);
        this._dress(this._title);
        this._dress(this._other);
    }

    _digits(n) {
        const s = String(n);
        return this._words.rtl ? s.replace(/\d/g, c => String.fromCharCode(0x06F0 + Number(c))) : s;
    }

    _draw() {
        const grid = this._grid, layout = this._table.layout_manager;
        const arrow = mode => this._mode === mode ? '⌃' : '⌄';
        this._monthButton.label = `${grid.monthName} ${arrow('months')}`;
        this._yearButton.label = `${grid.yearLabel} ${arrow('years')}`;
        this._table.destroy_all_children();
        this._accent = null;
        if (this._mode === 'days')
            this._drawDays(layout);
        else
            this._drawPicker(layout);
        this._dress(this._monthButton);
        this._dress(this._yearButton);
        this._dress(this._table);
        this._drawSwitch();
    }

    /// The switch's pressed side in the colours the theme gives today in its calendar.
    _drawSwitch() {
        const node = this._accent?.get_theme_node();
        for (const [calendar, b] of Object.entries(this._switch)) {
            const on = calendar === this._calendar;
            b.change_style_pseudo_class('checked', on);
            const css = c => `rgba(${c.red}, ${c.green}, ${c.blue}, ${c.alpha / 255})`;
            if (!on)
                b.set_style(null);
            else if (node)
                b.set_style(`background-color: ${css(node.get_background_color())}; color: ${css(node.get_foreground_color())};`);
        }
    }

    _drawDays(layout) {
        const grid = this._grid;
        grid.weekdaysNarrow.forEach((text, i) => {
            const l = new St.Label({text, style_class: 'calendar-day-base calendar-day-heading', style: HEAD_SIZE,
                x_align: Clutter.ActorAlign.CENTER});
            layout.attach(l, this._column(i, 7), 0, 1, 1);
        });
        grid.days.forEach((d, i) => {
            const day = ['calendar-day-base', 'calendar-day', 'calendar-work-day'];
            day.push(d.today ? 'calendar-today' : d.inMonth ? 'calendar-not-today' : 'calendar-other-month-day');
            const b = new St.Button({label: d.label, style_class: day.join(' '), style: DAY_SIZE, can_focus: true});
            b.get_accessible().set_name(d.name ?? d.label);
            b.connect('clicked', () => {
                this._select(d.iso);
                this._mark(d.iso);
            });
            b._gahshomarIso = d.iso;
            if (d.today)
                this._accent = b;
            const dots = new St.BoxLayout({style_class: 'gahshomar-dots', x_align: Clutter.ActorAlign.CENTER,
                y_align: Clutter.ActorAlign.END, y_expand: true});
            for (const [n, kind] of [[d.events, 'event'], [d.occasions, 'occasion']]) {
                if (n)
                    dots.add_actor(new St.Widget({style_class: `gahshomar-dot gahshomar-${kind}`}));
            }
            // The dots lie over the day, as in Cinnamon's own calendar.
            const cell = new St.Widget({layout_manager: new Clutter.BinLayout(), x_align: Clutter.ActorAlign.CENTER});
            cell.add_actor(b);
            cell.add_actor(dots);
            layout.attach(cell, this._column(i % 7, 7), 1 + Math.floor(i / 7), 1, 1);
        });
        this._mark(this._iso);
    }

    /// Clutter's grid keeps its columns from left to right in Persian too.
    _column(i, columns) {
        return this._words.rtl ? columns - 1 - i : i;
    }

    /// Marks the selected day.
    _mark(iso) {
        for (const cell of this._table.get_children()) {
            const b = cell.get_first_child();
            if (b?._gahshomarIso)
                b.change_style_pseudo_class('selected', b._gahshomarIso === iso);
        }
    }

    _drawPicker(layout) {
        const months = this._mode === 'months';
        for (let i = 0; i < 12; i++) {
            const year = months ? this._year : this._firstYear + i, month = months ? i + 1 : this._month;
            const on = months ? month === this._grid.month : year === this._grid.year;
            const b = new St.Button({label: months ? this._grid.months[i] : this._digits(year), can_focus: true, x_expand: true,
                style_class: `calendar-day-base calendar-work-day ${on ? 'calendar-today' : 'calendar-not-today'}`});
            b.set_style(CELL_SIZE);
            b.connect('clicked', () => this._pickMonth(year, month));
            if (on)
                this._accent = b;
            layout.attach(b, this._column(i % 3, 3), Math.floor(i / 3), 1, 1);
        }
    }

    _drawComing(items) {
        this._coming.destroy_all_children();
        items = items.slice(0, COMING_SHOWN);
        this._comingTitle.set_text(this._word(items.length ? 'comingUp' : 'nothingComingUp'));
        for (const it of items) {
            const row = new St.BoxLayout({style_class: 'gahshomar-coming-row'});
            const kind = it.kind === 'occasion' ? 'occasion' : 'event';
            row.add_actor(new St.Widget({style_class: `gahshomar-dot gahshomar-large gahshomar-${kind}`,
                y_align: Clutter.ActorAlign.CENTER}));
            // Long names go on over more lines.
            const name = new St.Label({text: it.title, x_expand: true,
                x_align: Clutter.ActorAlign.START, y_align: Clutter.ActorAlign.CENTER});
            name.clutter_text.set({line_wrap: true, line_wrap_mode: Pango.WrapMode.WORD_CHAR, ellipsize: Pango.EllipsizeMode.NONE});
            row.add_actor(name);
            const when = it.inDays === 0 ? it.inText : `${it.date}${this._word('separator')}${it.inText}`;
            row.add_actor(new St.Label({text: when, style_class: 'gahshomar-small', y_align: Clutter.ActorAlign.CENTER, opacity: 165}));
            this._coming.add_actor(row);
        }
        this._dress(this._comingTitle);
        this._dress(this._coming);
    }
}

function main(metadata, orientation, panelHeight, instanceId) {
    return new GahshomarApplet(metadata, orientation, panelHeight, instanceId);
}
