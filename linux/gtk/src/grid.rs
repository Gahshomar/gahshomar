//! The quick date controls (Persian/Gregorian, month as a 3x4 grid, year,
//! previous and next, Today) and the month grid.

use std::cell::Cell;
use std::rc::{Rc, Weak};

use adw::prelude::*;
use gahshomar_core::{CalendarKind, Day, Month};
use gahshomar_linux::view::month_view;

use crate::app::St;
use crate::ui::{t, Ui};

/// How wide the year list reaches around the year on screen.
const YEARS_AROUND: i32 = 120;

pub struct Controls {
    /// The linked Persian | Gregorian switch.
    pub cal_box: gtk::Box,
    pub persian: gtk::ToggleButton,
    pub gregorian: gtk::ToggleButton,
    /// Month and year, side by side.
    pub nav_box: gtk::Box,
    pub month_btn: gtk::MenuButton,
    month_grid: gtk::Grid,
    pub year_dd: gtk::DropDown,
    years: gtk::StringList,
    year0: std::cell::Cell<i32>,
    /// Linked previous and next.
    pub arrows: gtk::Box,
    pub today_btn: gtk::Button,
    ui: Weak<Ui>,
}

fn with_ui(w: &Weak<Ui>, f: impl FnOnce(&Ui)) {
    if let Some(ui) = w.upgrade() {
        if !ui.filling.get() {
            f(&ui);
        }
    }
}

impl Controls {
    pub fn new(ui: &Ui, st: &St, _narrow: bool) -> Controls {
        let tt = t(st);
        let w = ui.me.borrow().clone();
        let cal_box = gtk::Box::new(gtk::Orientation::Horizontal, 0);
        cal_box.add_css_class("linked");
        let ctx = st.ctx();
        let persian = gtk::ToggleButton::with_label(ctx.cal_name(CalendarKind::Persian));
        let gregorian = gtk::ToggleButton::with_label(ctx.cal_name(CalendarKind::Gregorian));
        gregorian.set_group(Some(&persian));
        cal_box.append(&persian);
        cal_box.append(&gregorian);
        cal_box.update_property(&[gtk::accessible::Property::Label(tt.calendar)]);
        for (b, c) in [(&persian, CalendarKind::Persian), (&gregorian, CalendarKind::Gregorian)] {
            let w = w.clone();
            b.connect_toggled(move |b| {
                if b.is_active() {
                    with_ui(&w, |ui| ui.set_cal(c));
                }
            });
        }
        // Month: a menu button whose popover is a 3x4 grid of month names (never a long list).
        let month_grid = gtk::Grid::builder()
            .row_spacing(4)
            .column_spacing(4)
            .column_homogeneous(true)
            .margin_start(6)
            .margin_end(6)
            .margin_top(6)
            .margin_bottom(6)
            .build();
        let pop = gtk::Popover::builder().child(&month_grid).build();
        let month_btn = gtk::MenuButton::builder().popover(&pop).always_show_arrow(true).tooltip_text(tt.month).build();
        month_btn.add_css_class("gs-month-btn");
        keep_inside(&pop, &month_btn);
        let years = gtk::StringList::new(&[]);
        let year_dd = gtk::DropDown::builder().model(&years).enable_search(false).tooltip_text(tt.year).build();
        year_dd.add_css_class("gs-year-btn");
        open_at_selected(&year_dd);
        let nav_box = gtk::Box::new(gtk::Orientation::Horizontal, 6);
        nav_box.append(&month_btn);
        nav_box.append(&year_dd);
        let arrows = gtk::Box::new(gtk::Orientation::Horizontal, 0);
        arrows.add_css_class("linked");
        let prev = gtk::Button::builder()
            .icon_name("go-previous-symbolic")
            .tooltip_text(tt.prev_month)
            .action_name("app.prev-month")
            .build();
        let next = gtk::Button::builder()
            .icon_name("go-next-symbolic")
            .tooltip_text(tt.next_month)
            .action_name("app.next-month")
            .build();
        prev.update_property(&[gtk::accessible::Property::Label(tt.prev_month)]);
        next.update_property(&[gtk::accessible::Property::Label(tt.next_month)]);
        arrows.append(&prev);
        arrows.append(&next);
        let today_btn = gtk::Button::builder().label(tt.today).action_name("app.today").build();
        let c = Controls {
            cal_box,
            persian,
            gregorian,
            nav_box,
            month_btn,
            month_grid,
            year_dd,
            years,
            year0: std::cell::Cell::new(0),
            arrows,
            today_btn,
            ui: w.clone(),
        };
        let dd_w = w.clone();
        c.year_dd.connect_selected_notify(move |dd| {
            let sel = dd.selected();
            with_ui(&dd_w, |ui| {
                let (view, first) = {
                    let st = ui.st.borrow();
                    let ys = st.view.year - YEARS_AROUND;
                    (st.view, ys)
                };
                if sel == gtk::INVALID_LIST_POSITION {
                    return;
                }
                if let Ok(m) = view.with_year(first + sel as i32) {
                    ui.show_month(m);
                }
            });
        });
        c
    }

    pub fn refresh(&self, st: &St) {
        let ctx = st.ctx();
        let v = st.view;
        self.persian.set_active(st.cal() == CalendarKind::Persian);
        self.gregorian.set_active(st.cal() == CalendarKind::Gregorian);
        self.month_btn.set_label(ctx.month_name(v.calendar, v.month));
        // 3x4 months.
        while let Some(c) = self.month_grid.first_child() {
            self.month_grid.remove(&c);
        }
        for m in 1..=12u8 {
            let b = gtk::Button::builder().label(ctx.month_name(v.calendar, m)).build();
            b.add_css_class(if m == v.month { "suggested-action" } else { "flat" });
            b.set_width_request(96);
            let w = self.ui.clone();
            let pop = self.month_btn.popover();
            b.connect_clicked(move |_| {
                if let Some(p) = &pop {
                    p.popdown();
                }
                with_ui(&w, |ui| {
                    let view = ui.st.borrow().view;
                    if let Ok(n) = Month::new(view.calendar, view.year, m) {
                        ui.show_month(n);
                    }
                });
            });
            let i = (m - 1) as i32;
            self.month_grid.attach(&b, i % 3, i / 3, 1, 1);
        }
        // Years around the one on screen, in the language's digits.
        let first = v.year - YEARS_AROUND;
        if self.year0.get() != first || self.years.n_items() == 0 {
            let labels: Vec<String> = (first..=v.year + YEARS_AROUND).map(|y| ctx.num(y as i64)).collect();
            let refs: Vec<&str> = labels.iter().map(String::as_str).collect();
            self.years.splice(0, self.years.n_items(), &refs);
            self.year0.set(first);
        }
        self.year_dd.set_selected((v.year - first) as u32);
    }
}

/// The list opens with the selected row in view; GTK itself opens a long one at its first row.
pub fn open_at_selected(dd: &gtk::DropDown) {
    let Some(pop) = dd.last_child().and_downcast::<gtk::Popover>() else { return };
    let dd = dd.downgrade();
    pop.connect_map(move |pop| {
        let (dd, pop) = (dd.clone(), pop.clone());
        gtk::glib::idle_add_local_once(move || {
            let (Some(dd), Some(list)) = (dd.upgrade(), list_view(pop.upcast_ref())) else { return };
            let (at, rows) = (dd.selected(), dd.model().map_or(0, |m| m.n_items()));
            if at >= rows {
                return;
            }
            list.scroll_to(at, gtk::ListScrollFlags::FOCUS, None);
            // Once the list has its size: that row in its middle. All rows are equally high.
            list.add_tick_callback(move |list, _| {
                let Some(adj) = list.vadjustment().filter(|a| a.page_size() > 0.0) else {
                    return gtk::glib::ControlFlow::Continue;
                };
                adj.set_value((at as f64 + 0.5) * adj.upper() / rows as f64 - adj.page_size() / 2.0);
                gtk::glib::ControlFlow::Break
            });
        });
    });
}

/// The list inside a drop-down's popover.
pub fn list_view(w: &gtk::Widget) -> Option<gtk::ListView> {
    if let Some(list) = w.downcast_ref::<gtk::ListView>() {
        return Some(list.clone());
    }
    let mut child = w.first_child();
    while let Some(c) = child {
        if let Some(list) = list_view(&c) {
            return Some(list);
        }
        child = c.next_sibling();
    }
    None
}

/// What a click on a day does.
#[derive(Clone, Copy, PartialEq, Eq)]
pub enum GridMode {
    Select,
    /// The phone's Pinned view: a click pins or unpins the day.
    Pin,
}

pub struct MonthGrid {
    pub root: gtk::Grid,
    mode: GridMode,
    narrow: bool,
    /// The weekday names are too wide for the columns: the short ones are shown.
    tight: Rc<Cell<bool>>,
    /// On a short window: one week or the whole month.
    fold: gtk::Button,
    ui: Weak<Ui>,
}

impl MonthGrid {
    pub fn new(ui: &Ui, _st: &St, mode: GridMode, narrow: bool) -> MonthGrid {
        let root =
            gtk::Grid::builder().column_homogeneous(true).row_spacing(if narrow { 2 } else { 0 }).hexpand(true).build();
        root.add_css_class("gs-grid");
        let w = ui.me.borrow().clone();
        // Arrow keys move the selection (mirrored right to left), Home goes to today.
        let keys = gtk::EventControllerKey::new();
        let kw = w.clone();
        keys.connect_key_pressed(move |_, key, _, _| {
            use gtk::gdk::Key;
            let Some(ui) = kw.upgrade() else { return gtk::glib::Propagation::Proceed };
            let rtl = ui.st.borrow().prefs.rtl();
            let step = match key {
                Key::Left => Some(if rtl { 1 } else { -1 }),
                Key::Right => Some(if rtl { -1 } else { 1 }),
                Key::Up => Some(-7),
                Key::Down => Some(7),
                _ => None,
            };
            let Some(n) = step else { return gtk::glib::Propagation::Proceed };
            if mode == GridMode::Pin {
                return gtk::glib::Propagation::Proceed;
            }
            // On the first or last day the core has, a key that would leave its range does nothing.
            let moved = ui.st.borrow().sel.add_days(n);
            let Ok(d) = moved else { return gtk::glib::Propagation::Stop };
            ui.select(d);
            if let Some(p) = ui.parts.borrow().as_ref() {
                for g in &p.grids {
                    g.focus_day(d);
                }
            }
            gtk::glib::Propagation::Stop
        });
        root.add_controller(keys);
        let fold = gtk::Button::builder().halign(gtk::Align::Center).build();
        fold.add_css_class("flat");
        fold.set_widget_name("whole-month");
        let fw = w.clone();
        fold.connect_clicked(move |b| {
            with_ui(&fw, |ui| {
                ui.whole_month.set(!ui.whole_month.get());
                ui.refresh();
            });
            // The month above it changed its height: scroll the button into view.
            let b = b.downgrade();
            gtk::glib::idle_add_local_once(move || {
                let page = b.upgrade().and_then(|b| b.ancestor(gtk::Viewport::static_type()));
                if let (Some(b), Some(page)) = (b.upgrade(), page.and_downcast::<gtk::Viewport>()) {
                    page.scroll_to(&b, None);
                }
            });
        });
        MonthGrid { root, mode, narrow, tight: Rc::new(Cell::new(false)), fold, ui: w }
    }

    /// Moves keyboard focus to a day's button.
    pub fn focus_day(&self, d: Day) {
        let name = d.to_iso();
        let mut c = self.root.first_child();
        while let Some(w) = c {
            if w.widget_name() == name {
                w.grab_focus();
            }
            c = w.next_sibling();
        }
    }

    pub fn refresh(&self, st: &St) {
        let ctx = st.ctx();
        let v = month_view(&ctx, &st.book, st.view, st.today);
        let focused = self.root.focus_child().map(|f| f.widget_name().to_string());
        let mut c = self.root.first_child();
        while let Some(w) = c {
            c = w.next_sibling();
            // The button stays: GTK can stumble over an icon that is dropped and loaded again at once.
            if w != *self.fold.upcast_ref::<gtk::Widget>() {
                self.root.remove(&w);
            }
        }
        for (i, w) in v.weekdays.iter().enumerate() {
            let short = self.narrow || self.tight.get();
            let l = gtk::Label::new(Some(if short { &v.weekdays_narrow[i] } else { w }));
            l.add_css_class("gs-wd");
            l.add_css_class("dim-label");
            self.root.attach(&l, i as i32, 0, 1, 1);
        }
        let other = st.cal().other();
        // On a short window the Pinned tab keeps only the week of the selected day (or
        // of today), so the pinned table under it is on screen; a button shows the rest.
        let short = self.mode == GridMode::Pin && self.ui.upgrade().is_some_and(|u| u.short.get());
        let one_week = short && !self.ui.upgrade().is_some_and(|u| u.whole_month.get());
        let week_of = |d: Day| v.days.iter().position(|c| c.iso == d.to_iso()).map(|i| i / 7);
        let week = week_of(st.sel).or_else(|| week_of(st.today)).unwrap_or(0);
        for (i, c) in v.days.iter().enumerate() {
            if one_week && i / 7 != week {
                continue;
            }
            let d = Day::parse_iso(&c.iso).unwrap();
            let num = gtk::Label::new(Some(&c.label));
            num.add_css_class("gs-num");
            num.set_halign(gtk::Align::Center);
            if c.today {
                num.add_css_class("today");
            }
            // Pinned days look like any other day, in the Pinned view too.
            let selected = d == st.sel;
            if selected && !c.today {
                num.add_css_class("selected");
                num.add_css_class("accent");
            }
            if selected && c.today {
                num.add_css_class("today-selected");
            }
            if !c.in_month {
                num.add_css_class("dim-label");
                num.add_css_class("out");
            }
            let dots = gtk::Box::new(gtk::Orientation::Horizontal, 3);
            dots.set_halign(gtk::Align::Center);
            dots.add_css_class("gs-dots");
            if c.events > 0 {
                let dot = gtk::Box::new(gtk::Orientation::Horizontal, 0);
                dot.add_css_class("gs-dot");
                dot.add_css_class("event");
                dots.append(&dot);
            }
            if c.occasions > 0 {
                let dot = gtk::Box::new(gtk::Orientation::Horizontal, 0);
                dot.add_css_class("gs-dot");
                dot.add_css_class("occasion");
                dots.append(&dot);
            }
            let inner = gtk::Box::new(gtk::Orientation::Vertical, 1);
            inner.append(&num);
            inner.append(&dots);
            let b = gtk::Button::builder().child(&inner).build();
            b.add_css_class("flat");
            b.add_css_class("gs-day");
            b.set_widget_name(&c.iso);
            // Screen readers hear the full date in both calendars.
            let label = format!(
                "{} {}{}{}",
                ctx.weekday(d),
                ctx.long(d, st.cal()),
                gahshomar_linux::i18n::strings(ctx.lang).sep(),
                ctx.long(d, other)
            );
            b.update_property(&[gtk::accessible::Property::Label(&label)]);
            b.set_tooltip_text(Some(&ctx.long(d, other)));
            if self.mode == GridMode::Pin {
                b.update_state(&[gtk::accessible::State::Pressed(if st.pins.contains(&d) {
                    gtk::AccessibleTristate::True
                } else {
                    gtk::AccessibleTristate::False
                })]);
            }
            let w = self.ui.clone();
            let mode = self.mode;
            b.connect_clicked(move |_| {
                with_ui(&w, |ui| match mode {
                    GridMode::Select => ui.select(d),
                    GridMode::Pin => ui.toggle_pin(d),
                });
            });
            let r = if one_week { 1 } else { i / 7 + 1 };
            self.root.attach(&b, (i % 7) as i32, r as i32, 1, 1);
        }
        if short {
            let tt = gahshomar_linux::i18n::strings(ctx.lang);
            let (icon, text) =
                if one_week { ("pan-down-symbolic", tt.whole_month) } else { ("pan-up-symbolic", tt.one_week) };
            if self.fold.icon_name().as_deref() != Some(icon) {
                self.fold.set_icon_name(icon);
            }
            self.fold.set_tooltip_text(Some(text));
            self.fold.update_property(&[gtk::accessible::Property::Label(text)]);
            if self.fold.parent().is_none() {
                self.root.attach(&self.fold, 0, 8, 7, 1);
            }
        } else if self.fold.parent().is_some() {
            self.root.remove(&self.fold);
        }
        if !self.narrow {
            self.watch_width(v.weekdays.clone(), v.weekdays_narrow.clone());
        }
        if let Some(f) = focused {
            if let Ok(d) = Day::parse_iso(&f) {
                let target = if self.mode == GridMode::Select { st.sel } else { d };
                self.focus_day(target);
            }
        }
    }

    /// Watches the grid's width (an empty strip under the days tells it) and swaps the
    /// weekday names for their short forms when the long ones would run together.
    fn watch_width(&self, long: Vec<String>, short: Vec<String>) {
        let strip = gtk::DrawingArea::builder().content_height(0).hexpand(true).build();
        strip.set_can_target(false);
        self.root.attach(&strip, 0, 20, 7, 1);
        let (grid, tight) = (self.root.clone(), self.tight.clone());
        strip.connect_resize(move |_, w, _| {
            let labels: Vec<gtk::Label> = {
                let mut v = vec![];
                let mut c = grid.first_child();
                while let Some(x) = c {
                    c = x.next_sibling();
                    if x.has_css_class("gs-wd") {
                        if let Ok(l) = x.downcast::<gtk::Label>() {
                            v.push(l);
                        }
                    }
                }
                v
            };
            let Some(first) = labels.first() else { return };
            let widest = long.iter().map(|n| first.create_pango_layout(Some(n)).pixel_size().0).max().unwrap_or(0);
            let want = (widest + 10) * 7 > w;
            if want == tight.get() {
                return;
            }
            tight.set(want);
            let (long, short) = (long.clone(), short.clone());
            gtk::glib::idle_add_local_once(move || {
                for (i, l) in labels.iter().enumerate() {
                    l.set_text(if want { &short[i] } else { &long[i] });
                }
            });
        });
    }
}

/// Shifts a menu button's popover sideways so it stays inside the window: a button at
/// the window's edge (the month in Persian) would otherwise centre it half outside.
pub fn keep_inside(pop: &gtk::Popover, btn: &impl IsA<gtk::Widget>) {
    let btn = btn.clone().upcast::<gtk::Widget>();
    pop.connect_show(move |pop| {
        let Some(root) = btn.root() else { return };
        let root: gtk::Widget = root.upcast();
        let Some(b) = btn.compute_bounds(&root) else { return };
        let pw = pop.measure(gtk::Orientation::Horizontal, -1).1 as f32;
        let (ww, m) = (root.width() as f32, 6.0);
        let centre = b.x() + b.width() / 2.0;
        let (left, right) = (centre - pw / 2.0, centre + pw / 2.0);
        let shift = if right > ww - m {
            ww - m - right
        } else if left < m {
            m - left
        } else {
            0.0
        };
        pop.set_offset(shift.round() as i32, 0);
    });
}
