//! The window: building it for the window's width, redrawing it from the
//! state, and the actions every part calls.

use std::cell::{Cell, RefCell};
use std::rc::{Rc, Weak};

use adw::prelude::*;
use gahshomar_core::{CalendarKind, Day, Lang, Month};
use gahshomar_linux::i18n::{strings, Strings};
use gtk::{gio, glib};

use crate::app::St;
use crate::grid::{Controls, GridMode, MonthGrid};
use crate::pins::PinsView;
use crate::side::SideView;

/// The three layouts.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Mode {
    /// Below 720 sp: Calendar and Pinned views, switched at the bottom.
    Narrow,
    /// The month and pinned dates, and a side column for the selected day.
    Two,
    /// From 1360 sp: month | pinned dates | selected day.
    Three,
}

pub const NARROW_MAX: &str = "max-width: 719sp";
/// Short windows (a phone on its side): a tighter month grid so all six weeks fit.
pub const SHORT_MAX: &str = "max-height: 479sp";
pub const THREE_MIN: &str = "min-width: 1360sp";

/// What `refresh` updates.
pub struct Parts {
    pub controls: Vec<Controls>,
    pub grids: Vec<MonthGrid>,
    pub pins: Vec<PinsView>,
    pub sides: Vec<SideView>,
    /// Phone view stack (Calendar, Pinned).
    pub stack: Option<adw::ViewStack>,
    pub menu_buttons: Vec<gtk::MenuButton>,
    pub pins_tab: Option<gtk::Widget>,
}

pub struct Ui {
    pub st: Rc<RefCell<St>>,
    pub win: adw::ApplicationWindow,
    pub toasts: adw::ToastOverlay,
    /// Over the whole window: the guided tour draws its spotlight and card here.
    pub layer: gtk::Overlay,
    pub parts: RefCell<Option<Parts>>,
    pub mode: Cell<Mode>,
    pub me: RefCell<Weak<Ui>>,
    /// One empty page per layout; the breakpoints switch pages while the window is
    /// being resized, so the old layout never has to squeeze into the new width.
    /// The page on screen is then filled (and the others emptied) on idle.
    pages: gtk::Stack,
    /// Set while widgets are being filled in, so their change signals do nothing.
    pub filling: Cell<bool>,
    /// A pane's width was changed and is not in the settings file yet.
    unsaved: Cell<bool>,
    /// The window is short (landscape phone): the Pinned tab's grid shows one week.
    pub short: Cell<bool>,
    /// There, the user asked for the whole month.
    pub whole_month: Cell<bool>,
}

pub fn t(st: &St) -> &'static Strings {
    strings(st.prefs.lang)
}

pub fn load_css() {
    let css = gtk::CssProvider::new();
    css.load_from_string(include_str!("style.css"));
    if let Some(d) = gtk::gdk::Display::default() {
        gtk::style_context_add_provider_for_display(&d, &css, gtk::STYLE_PROVIDER_PRIORITY_APPLICATION);
        // Other desktops' icon themes may lack some of ours (MATE's has no pin and no grip) and
        // would show "missing image": then all icons come from libadwaita's own theme.
        let icons = gtk::IconTheme::for_display(&d);
        if ["list-drag-handle-symbolic", "view-pin-symbolic"].iter().any(|i| !icons.has_icon(i)) {
            gtk::Settings::for_display(&d).set_gtk_icon_theme_name(Some("Adwaita"));
        }
    }
}

thread_local! {
    static UI: RefCell<Option<Rc<Ui>>> = const { RefCell::new(None) };
}

/// Shows the window (one per app), on `day` when given.
pub fn present(app: &adw::Application, day: Option<Day>) {
    if let Some(ui) = UI.with(|u| u.borrow().clone()) {
        if let Some(d) = day {
            ui.act(|st| st.select(d));
        }
        ui.win.present();
        return;
    }
    let st = Rc::new(RefCell::new(St::load(day)));
    let ui = Ui::new(app, st);
    UI.with(|u| *u.borrow_mut() = Some(ui.clone()));
    ui.win.present();
    if crate::testing::run_if_asked(&ui) {
        return;
    }
    if !ui.st.borrow().prefs.tour_seen {
        let u = ui.clone();
        glib::timeout_add_local_once(std::time::Duration::from_millis(400), move || crate::tour::start(&u));
    }
}

impl Ui {
    fn new(app: &adw::Application, st: Rc<RefCell<St>>) -> Rc<Ui> {
        let win = adw::ApplicationWindow::builder()
            .application(app)
            .default_width(1180)
            .default_height(760)
            .width_request(360)
            .height_request(300)
            .build();
        let toasts = adw::ToastOverlay::new();
        win.set_content(Some(&toasts));
        let pages = gtk::Stack::builder().hhomogeneous(false).vhomogeneous(false).build();
        for name in ["narrow", "two", "three"] {
            pages.add_named(&gtk::Box::new(gtk::Orientation::Vertical, 0), Some(name));
        }
        pages.set_visible_child_name("two");
        let layer = gtk::Overlay::builder().child(&pages).build();
        toasts.set_child(Some(&layer));
        // Only one breakpoint applies at a time (the last that matches), so the short
        // ones also carry the layout their width calls for.
        let short_two = format!("min-width: 720sp and {SHORT_MAX}");
        let short_narrow = format!("{NARROW_MAX} and {SHORT_MAX}");
        let mut shorts = vec![];
        for (cond, name, short) in [
            (NARROW_MAX, "narrow", false),
            (THREE_MIN, "three", false),
            (short_two.as_str(), "two", true),
            (short_narrow.as_str(), "narrow", true),
        ] {
            let bp = adw::Breakpoint::new(adw::BreakpointCondition::parse(cond).unwrap());
            bp.add_setter(&pages, "visible-child-name", Some(&name.to_value()));
            if short {
                shorts.push(bp.clone());
            }
            win.add_breakpoint(bp);
        }
        for short in shorts {
            let w1 = win.downgrade();
            short.connect_apply(move |_| {
                if let Some(w) = w1.upgrade() {
                    w.add_css_class("gs-short");
                }
            });
            let w2 = win.downgrade();
            short.connect_unapply(move |_| {
                if let Some(w) = w2.upgrade() {
                    w.remove_css_class("gs-short");
                }
            });
        }
        let ui = Rc::new(Ui {
            st,
            win,
            toasts,
            layer,
            parts: RefCell::new(None),
            mode: Cell::new(Mode::Two),
            me: RefCell::new(Weak::new()),
            pages,
            filling: Cell::new(false),
            unsaved: Cell::new(false),
            short: Cell::new(false),
            whole_month: Cell::new(false),
        });
        *ui.me.borrow_mut() = Rc::downgrade(&ui);
        ui.install();
        let w = Rc::downgrade(&ui);
        ui.pages.connect_visible_child_name_notify(move |_| {
            if let Some(ui) = w.upgrade() {
                // Rebuild after the breakpoint has finished applying.
                let u = ui.clone();
                glib::idle_add_local_once(move || u.rebuild_if_needed());
            }
        });
        // A short window shows one week on the phone's Pinned tab: redraw when that changes.
        let w = Rc::downgrade(&ui);
        ui.win.connect_notify_local(Some("css-classes"), move |win, _| {
            let short = win.has_css_class("gs-short");
            let Some(ui) = w.upgrade() else { return };
            if ui.short.replace(short) != short {
                glib::idle_add_local_once(move || ui.refresh());
            }
        });
        // The date changes at midnight (or after a resume or time-zone change) without a restart.
        let w = Rc::downgrade(&ui);
        glib::timeout_add_seconds_local(30, move || {
            let Some(ui) = w.upgrade() else { return glib::ControlFlow::Break };
            let now = gahshomar_linux::clock::today();
            if now != ui.st.borrow().today {
                ui.act(|st| {
                    let follow = st.sel == st.today;
                    st.today = now;
                    if follow {
                        st.select(now);
                    }
                });
            }
            glib::ControlFlow::Continue
        });
        ui.rebuild();
        ui
    }

    pub fn rc(&self) -> Rc<Ui> {
        self.me.borrow().upgrade().expect("ui alive")
    }

    fn wanted_mode(&self) -> Mode {
        match self.pages.visible_child_name().as_deref() {
            Some("narrow") => Mode::Narrow,
            Some("three") => Mode::Three,
            _ => Mode::Two,
        }
    }

    fn rebuild_if_needed(&self) {
        if self.wanted_mode() != self.mode.get() {
            self.rebuild();
        }
    }

    /// Builds the window's content for its width and language.
    pub fn rebuild(&self) {
        let mode = self.wanted_mode();
        self.mode.set(mode);
        let rtl = self.st.borrow().prefs.rtl();
        gtk::Widget::set_default_direction(if rtl { gtk::TextDirection::Rtl } else { gtk::TextDirection::Ltr });
        let (root, parts) = match mode {
            Mode::Narrow => self.build_narrow(),
            Mode::Two => self.build_two(),
            Mode::Three => self.build_three(),
        };
        for name in ["narrow", "two", "three"] {
            if let Some(page) = self.pages.child_by_name(name).and_downcast::<gtk::Box>() {
                while let Some(c) = page.first_child() {
                    page.remove(&c);
                }
                if name == self.pages.visible_child_name().as_deref().unwrap_or("two") {
                    root.set_vexpand(true);
                    page.append(&root);
                }
            }
        }
        *self.parts.borrow_mut() = Some(parts);
        self.refresh();
    }

    /// Redraws everything from the state.
    pub fn refresh(&self) {
        let st = self.st.borrow();
        self.win.set_title(Some(t(&st).app_full));
        self.filling.set(true);
        if let Some(p) = self.parts.borrow().as_ref() {
            for c in &p.controls {
                c.refresh(&st);
            }
            for g in &p.grids {
                g.refresh(&st);
            }
            for v in &p.pins {
                v.refresh(&st);
            }
            for s in &p.sides {
                s.refresh(&st);
                // A short window (a phone on its side) packs the column tighter, so its
                // buttons are on screen.
                s.root.set_spacing(if self.short.get() { 4 } else { 10 });
            }
        }
        self.filling.set(false);
    }

    /// Changes the state, saves it and redraws.
    pub fn act(&self, f: impl FnOnce(&mut St)) {
        {
            let mut st = self.st.borrow_mut();
            f(&mut st);
            st.save();
        }
        self.refresh();
    }

    /// Writes a pane's width once the handle, or the key that moves it, is let go of.
    fn save_dragged(&self) {
        if self.unsaved.replace(false) {
            self.st.borrow().save();
        }
    }

    pub fn toast(&self, text: &str) {
        self.toasts.add_toast(adw::Toast::builder().title(text).timeout(2).build());
    }

    // ---- actions shared by every layout ----

    pub fn select(&self, d: Day) {
        self.act(|st| st.select(d));
    }

    pub fn set_cal(&self, c: CalendarKind) {
        if self.st.borrow().cal() != c {
            self.act(|st| st.set_cal(c));
        }
    }

    pub fn show_month(&self, m: Month) {
        self.act(|st| st.show_month(m));
    }

    pub fn step_month(&self, delta: i32) {
        let m = self.st.borrow().view;
        let next = if delta > 0 { m.next() } else { m.prev() };
        if let Ok(n) = next {
            self.show_month(n);
        }
    }

    pub fn go_today(&self) {
        let d = self.st.borrow().today;
        self.select(d);
    }

    pub fn toggle_pin(&self, d: Day) {
        self.act(|st| st.toggle_pin(d));
    }

    pub fn set_lang(&self, lang: Lang) {
        if self.st.borrow().prefs.lang == lang {
            return;
        }
        self.act(|st| {
            let keep = st.prefs.clone();
            st.prefs = gahshomar_linux::Prefs::for_lang(lang, keep.month_names == gahshomar_core::MonthNames::Afghan);
            st.prefs.occasions = keep.occasions;
            st.prefs.tour_seen = keep.tour_seen;
            st.prefs.panel_style = keep.panel_style;
            st.prefs.side = keep.side;
            st.prefs.month3 = keep.month3;
            st.prefs.side3 = keep.side3;
            let sel = st.sel;
            st.select(sel);
        });
        self.rebuild();
    }

    /// Installs the app actions (needs `me`).
    pub fn install(&self) {
        let app = self.win.application().and_downcast::<adw::Application>().expect("app");
        type Action = (&'static str, &'static [&'static str], fn(&Ui));
        let actions: [Action; 9] = [
            ("new-event", &["<Control>n"], |ui| crate::dialogs::new_event(ui)),
            ("export", &["<Control>e"], |ui| crate::dialogs::export(ui)),
            ("preferences", &["<Control>comma"], |ui| crate::dialogs::preferences(ui)),
            ("tour", &[], |ui| crate::tour::start(&ui.rc())),
            ("about", &[], |ui| crate::dialogs::about(ui)),
            ("today", &["<Control>t"], |ui| ui.go_today()),
            ("pin", &["<Control>p"], |ui| {
                let d = ui.st.borrow().sel;
                ui.toggle_pin(d)
            }),
            ("prev-month", &["Page_Up"], |ui| ui.step_month(-1)),
            ("next-month", &["Page_Down"], |ui| ui.step_month(1)),
        ];
        for (name, accels, f) in actions {
            let a = gio::SimpleAction::new(name, None);
            let w = self.me.borrow().clone();
            a.connect_activate(move |_, _| {
                if let Some(ui) = w.upgrade() {
                    f(&ui);
                }
            });
            app.add_action(&a);
            app.set_accels_for_action(&format!("app.{name}"), accels);
        }
        let quit = gio::SimpleAction::new("quit", None);
        let a2 = app.clone();
        quit.connect_activate(move |_, _| a2.quit());
        app.add_action(&quit);
        app.set_accels_for_action("app.quit", &["<Control>q"]);
        app.set_accels_for_action("window.close", &["<Control>w"]);
    }

    /// The main menu (Settings, tour, about).
    pub fn menu_button(&self, st: &St) -> gtk::MenuButton {
        let t = t(st);
        let menu = gio::Menu::new();
        let s1 = gio::Menu::new();
        s1.append(Some(t.settings), Some("app.preferences"));
        s1.append(Some(t.tour_again), Some("app.tour"));
        menu.append_section(None, &s1);
        let s2 = gio::Menu::new();
        s2.append(Some(t.about), Some("app.about"));
        menu.append_section(None, &s2);
        let b = gtk::MenuButton::builder()
            .icon_name("open-menu-symbolic")
            .menu_model(&menu)
            .primary(true)
            .tooltip_text(t.main_menu)
            .build();
        b.update_property(&[gtk::accessible::Property::Label(t.main_menu)]);
        b
    }

    /// A header bar without the window title (the panes say what they are).
    fn header(&self) -> adw::HeaderBar {
        let hb = adw::HeaderBar::new();
        hb.set_title_widget(Some(&gtk::Box::new(gtk::Orientation::Horizontal, 0)));
        hb
    }

    fn side_pane(&self, st: &St, parts: &mut Parts, header: bool) -> gtk::Widget {
        let side = SideView::new(self, st, false);
        let w: gtk::Widget = if header {
            let tv = adw::ToolbarView::new();
            let hb = self.header();
            let t = t(st);
            let plus = gtk::Button::builder()
                .icon_name("list-add-symbolic")
                .tooltip_text(t.new_ev)
                .action_name("app.new-event")
                .build();
            plus.update_property(&[gtk::accessible::Property::Label(t.new_ev)]);
            hb.pack_start(&plus);
            let mb = self.menu_button(st);
            hb.pack_end(&mb);
            parts.menu_buttons.push(mb);
            tv.add_top_bar(&hb);
            // The whole column scrolls when the window is short (a phone on its side).
            let scroll = gtk::ScrolledWindow::builder()
                .hscrollbar_policy(gtk::PolicyType::Never)
                .child(&side.root)
                .vexpand(true)
                .build();
            tv.set_content(Some(&scroll));
            tv.add_css_class("gs-side");
            tv.upcast()
        } else {
            side.root.clone().upcast()
        };
        parts.sides.push(side);
        w
    }

    fn empty_parts() -> Parts {
        Parts {
            controls: vec![],
            grids: vec![],
            pins: vec![],
            sides: vec![],
            stack: None,
            menu_buttons: vec![],
            pins_tab: None,
        }
    }

    /// A draggable split. `start_size` / `end_size` read the remembered width of the
    /// pane that keeps its size; `save` stores it after the user drags the handle.
    /// The handle is placed again whenever the split's own width changes.
    fn paned(
        &self,
        start: &impl IsA<gtk::Widget>,
        end: &impl IsA<gtk::Widget>,
        keep_end: bool,
        size: fn(&gahshomar_linux::Prefs) -> i32,
        save: fn(&mut gahshomar_linux::Prefs, i32),
    ) -> gtk::Paned {
        let p = gtk::Paned::builder()
            .orientation(gtk::Orientation::Horizontal)
            .start_child(start)
            .end_child(end)
            .resize_start_child(keep_end)
            .resize_end_child(!keep_end)
            .shrink_start_child(false)
            .shrink_end_child(false)
            .build();
        let w = self.me.borrow().clone();
        let last = Rc::new(Cell::new(0));
        let placing = Rc::new(Cell::new(false));
        let (l2, pl2, w2) = (last.clone(), placing.clone(), w.clone());
        // The split's width changed (max-position follows it): place the handle again,
        // once this layout pass is over.
        p.connect_max_position_notify(move |p| {
            let (p, l2, pl2, w2) = (p.downgrade(), l2.clone(), pl2.clone(), w2.clone());
            glib::idle_add_local_once(move || {
                let Some(p) = p.upgrade() else { return };
                let total = p.width();
                if total > 0 && total != l2.get() {
                    l2.set(total);
                    if let Some(ui) = w2.upgrade() {
                        let want = size(&ui.st.borrow().prefs);
                        pl2.set(true);
                        p.set_position(if keep_end { total - want } else { want });
                        pl2.set(false);
                    }
                }
            });
        });
        p.connect_position_notify(move |p| {
            if placing.get() || last.get() == 0 || p.width() != last.get() {
                return;
            }
            let v = if keep_end { p.width() - p.position() } else { p.position() };
            if let Some(ui) = w.upgrade() {
                if !ui.filling.get() {
                    save(&mut ui.st.borrow_mut().prefs, v);
                    ui.unsaved.set(true);
                }
            }
        });
        // The mouse button, the finger or the key (F8, then the arrows) lets go of the handle:
        // the width is written now, not with the next thing the user does, so it is kept when
        // the app is closed right after.
        let released = gtk::EventControllerLegacy::new();
        released.set_propagation_phase(gtk::PropagationPhase::Capture);
        let w = self.me.borrow().clone();
        released.connect_event(move |_, event| {
            use gtk::gdk::EventType::{ButtonRelease, KeyRelease, TouchEnd};
            if matches!(event.event_type(), ButtonRelease | TouchEnd | KeyRelease) {
                if let Some(ui) = w.upgrade() {
                    ui.save_dragged();
                }
            }
            glib::Propagation::Proceed
        });
        p.add_controller(released);
        p
    }

    fn build_two(&self) -> (gtk::Widget, Parts) {
        let st = self.st.borrow();
        let mut parts = Self::empty_parts();
        let controls = Controls::new(self, &st, false);
        let hb = self.header();
        hb.set_show_end_title_buttons(false);
        hb.set_title_widget(Some(&gtk::Box::new(gtk::Orientation::Horizontal, 0)));
        // The calendar switch and Today in the header bar; month, year and the arrows
        // right above the month, so the board fits from tablets in portrait up.
        hb.pack_start(&controls.cal_box);
        hb.pack_end(&controls.today_btn);
        let nav = gtk::Box::new(gtk::Orientation::Horizontal, 6);
        nav.append(&controls.nav_box);
        let sp = gtk::Box::new(gtk::Orientation::Horizontal, 0);
        sp.set_hexpand(true);
        nav.append(&sp);
        nav.append(&controls.arrows);
        let grid = MonthGrid::new(self, &st, GridMode::Select, false);
        let pins = PinsView::new(self, &st, false);
        let body = gtk::Box::new(gtk::Orientation::Vertical, 10);
        body.set_margin_start(16);
        body.set_margin_end(16);
        body.set_margin_top(8);
        body.set_margin_bottom(16);
        body.append(&nav);
        body.append(&grid.root);
        body.append(&pins.root);
        let scroll =
            gtk::ScrolledWindow::builder().hscrollbar_policy(gtk::PolicyType::Never).child(&body).vexpand(true).build();
        let main = adw::ToolbarView::new();
        main.add_top_bar(&hb);
        main.set_content(Some(&scroll));
        main.set_width_request(340);
        parts.controls.push(controls);
        parts.grids.push(grid);
        parts.pins.push(pins);
        let side = self.side_pane(&st, &mut parts, true);
        side.set_width_request(gahshomar_linux::prefs::SIDE.0);
        use gahshomar_linux::prefs::SIDE;
        let p =
            self.paned(&main, &side, true, |p| p.side.clamp(SIDE.0, SIDE.1), |p, w| p.side = w.clamp(SIDE.0, SIDE.1));
        (p.upcast(), parts)
    }

    fn build_three(&self) -> (gtk::Widget, Parts) {
        let st = self.st.borrow();
        let mut parts = Self::empty_parts();
        let controls = Controls::new(self, &st, false);
        // Pane 1: calendar switch and Today in the header bar, month, year and arrows above the month.
        let hb1 = self.header();
        hb1.set_show_end_title_buttons(false);
        hb1.set_title_widget(Some(&gtk::Box::new(gtk::Orientation::Horizontal, 0)));
        hb1.pack_start(&controls.cal_box);
        hb1.pack_end(&controls.today_btn);
        let nav = gtk::Box::new(gtk::Orientation::Horizontal, 6);
        nav.append(&controls.nav_box);
        let sp = gtk::Box::new(gtk::Orientation::Horizontal, 0);
        sp.set_hexpand(true);
        nav.append(&sp);
        nav.append(&controls.arrows);
        let grid = MonthGrid::new(self, &st, GridMode::Select, false);
        let b1 = gtk::Box::new(gtk::Orientation::Vertical, 10);
        b1.set_margin_start(12);
        b1.set_margin_end(12);
        b1.set_margin_top(10);
        b1.set_margin_bottom(12);
        b1.append(&nav);
        b1.append(&grid.root);
        let pane1 = adw::ToolbarView::new();
        pane1.add_top_bar(&hb1);
        pane1.set_content(Some(
            &gtk::ScrolledWindow::builder().hscrollbar_policy(gtk::PolicyType::Never).child(&b1).build(),
        ));
        pane1.set_width_request(gahshomar_linux::prefs::MONTH3.0);
        // Pane 2: the pinned dates at full height, their title in the header bar.
        let pins = PinsView::new(self, &st, true);
        let hb2 = self.header();
        hb2.set_show_end_title_buttons(false);
        hb2.set_show_start_title_buttons(false);
        hb2.set_title_widget(Some(&pins.title_box));
        hb2.pack_end(&pins.clear_btn);
        let b2 = gtk::Box::new(gtk::Orientation::Vertical, 0);
        b2.set_margin_start(12);
        b2.set_margin_end(12);
        b2.set_margin_top(12);
        b2.set_margin_bottom(12);
        b2.append(&pins.root);
        let pane2 = adw::ToolbarView::new();
        pane2.add_top_bar(&hb2);
        pane2.set_content(Some(
            &gtk::ScrolledWindow::builder().hscrollbar_policy(gtk::PolicyType::Never).child(&b2).vexpand(true).build(),
        ));
        pane2.set_width_request(560);
        parts.controls.push(controls);
        parts.grids.push(grid);
        parts.pins.push(pins);
        let side = self.side_pane(&st, &mut parts, true);
        side.set_width_request(gahshomar_linux::prefs::SIDE3.0);
        use gahshomar_linux::prefs::{MONTH3, SIDE3};
        let left = self.paned(
            &pane1,
            &pane2,
            false,
            |p| p.month3.clamp(MONTH3.0, MONTH3.1),
            |p, w| p.month3 = w.clamp(MONTH3.0, MONTH3.1),
        );
        let p = self.paned(
            &left,
            &side,
            true,
            |p| p.side3.clamp(SIDE3.0, SIDE3.1),
            |p, w| p.side3 = w.clamp(SIDE3.0, SIDE3.1),
        );
        (p.upcast(), parts)
    }

    fn build_narrow(&self) -> (gtk::Widget, Parts) {
        let st = self.st.borrow();
        let tt = t(&st);
        let mut parts = Self::empty_parts();
        let stack = adw::ViewStack::builder().hhomogeneous(false).vhomogeneous(false).build();
        // Calendar view.
        let c1 = Controls::new(self, &st, true);
        let hb = self.header();
        hb.pack_start(&c1.today_btn);
        hb.set_title_widget(Some(&gtk::Box::new(gtk::Orientation::Horizontal, 0)));
        let mb = self.menu_button(&st);
        hb.pack_end(&mb);
        hb.pack_end(&c1.arrows);
        parts.menu_buttons.push(mb);
        let row1 = controls_row(&c1);
        let g1 = MonthGrid::new(self, &st, GridMode::Select, true);
        let side = SideView::new(self, &st, true);
        let b = gtk::Box::new(gtk::Orientation::Vertical, 10);
        b.set_margin_start(12);
        b.set_margin_end(12);
        b.set_margin_top(6);
        b.set_margin_bottom(12);
        b.append(&g1.root);
        b.append(&side.root);
        let cal_page = fixed_top(&row1, &b);
        let p1 = stack.add_titled(&cal_page, Some("calendar"), tt.tab_cal);
        p1.set_icon_name(Some("x-office-calendar-symbolic"));
        // Pinned view: the same controls and month (tap a day to pin it), then the table.
        let c2 = Controls::new(self, &st, true);
        let row2 = controls_row(&c2);
        let g2 = MonthGrid::new(self, &st, GridMode::Pin, true);
        let pins = PinsView::new(self, &st, false);
        let b2 = gtk::Box::new(gtk::Orientation::Vertical, 10);
        b2.set_margin_start(12);
        b2.set_margin_end(12);
        b2.set_margin_top(6);
        b2.set_margin_bottom(12);
        b2.append(&g2.root);
        b2.append(&pins.root);
        let pin_page = fixed_top(&row2, &b2);
        let p2 = stack.add_titled(&pin_page, Some("pinned"), tt.tab_pin);
        p2.set_icon_name(Some("view-pin-symbolic"));
        let bar = adw::ViewSwitcherBar::builder().stack(&stack).reveal(true).build();
        let tv = adw::ToolbarView::new();
        tv.add_top_bar(&hb);
        tv.set_content(Some(&stack));
        tv.add_bottom_bar(&bar);
        parts.pins_tab = Some(bar.clone().upcast());
        parts.controls.push(c1);
        parts.controls.push(c2);
        parts.grids.push(g1);
        parts.grids.push(g2);
        parts.sides.push(side);
        parts.pins.push(pins);
        parts.stack = Some(stack);
        (tv.upcast(), parts)
    }
}

/// A phone page: the quick controls stay at the top (always one tap away), and what
/// is under them scrolls.
fn fixed_top(controls: &gtk::FlowBox, body: &gtk::Box) -> gtk::Box {
    body.set_margin_top(0);
    let top = adw::Clamp::builder().maximum_size(640).child(controls).build();
    top.set_margin_start(12);
    top.set_margin_end(12);
    top.set_margin_top(6);
    top.set_margin_bottom(4);
    let scroll = gtk::ScrolledWindow::builder()
        .hscrollbar_policy(gtk::PolicyType::Never)
        .vexpand(true)
        .child(&adw::Clamp::builder().maximum_size(640).child(body).build())
        .build();
    let page = gtk::Box::new(gtk::Orientation::Vertical, 0);
    page.append(&top);
    page.append(&scroll);
    page
}

/// Phone controls: the calendar switch, then month and year, on one line when they fit
/// and on two on the narrowest screens.
fn controls_row(c: &Controls) -> gtk::FlowBox {
    let f = gtk::FlowBox::builder()
        .selection_mode(gtk::SelectionMode::None)
        .min_children_per_line(1)
        .max_children_per_line(2)
        .column_spacing(6)
        .row_spacing(6)
        .homogeneous(false)
        .build();
    f.append(&c.cal_box);
    c.nav_box.set_halign(gtk::Align::End);
    f.append(&c.nav_box);
    // The children are not focus stops themselves; their buttons are.
    let mut ch = f.first_child();
    while let Some(w) = ch {
        if let Some(fc) = w.downcast_ref::<gtk::FlowBoxChild>() {
            fc.set_focusable(false);
            fc.set_hexpand(true);
        }
        ch = w.next_sibling();
    }
    f
}
