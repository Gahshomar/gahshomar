//! The pinned-dates table: both calendars side by side, the events of each
//! date and the days from the row above. Rows are reordered by dragging the
//! grip or with Alt+Up and Alt+Down. On narrow widths the two date columns
//! stack into one, whose heading names both calendars: a pinned date always
//! shows both its Persian and Gregorian date.

use std::cell::Cell;
use std::rc::{Rc, Weak};

use adw::prelude::*;
use gahshomar_core::format::days_text;
use gahshomar_core::pins::{move_pin, pin_rows};
use gahshomar_core::{Day, ItemKind};

use crate::app::St;
use crate::ui::{t, Ui};

pub struct PinsView {
    pub root: gtk::Box,
    /// "Pinned Dates [n]": above the table, or in the header bar of the three-pane layout.
    pub title_box: gtk::Box,
    count: gtk::Label,
    pub clear_btn: gtk::Button,
    /// The table (weekday, both dates, events, days between in columns)...
    list: gtk::ListBox,
    /// ...and the same rows stacked, for narrow widths. Both are kept filled;
    /// one shows.
    narrow_list: gtk::ListBox,
    /// Holds both and lets the parent give it any width, so its own width says how
    /// much room there is.
    fit: gtk::ScrolledWindow,
    stacked: Rc<Cell<bool>>,
    ui: Weak<Ui>,
}

fn size_group() -> gtk::SizeGroup {
    gtk::SizeGroup::new(gtk::SizeGroupMode::Horizontal)
}

impl PinsView {
    pub fn new(ui: &Ui, st: &St, title_in_header: bool) -> PinsView {
        let tt = t(st);
        let w = ui.me.borrow().clone();
        let root = gtk::Box::new(gtk::Orientation::Vertical, 6);
        root.set_widget_name("pins");
        let title = gtk::Label::builder().label(tt.pins).wrap(true).xalign(0.0).build();
        title.add_css_class("heading");
        let count = gtk::Label::new(None);
        count.add_css_class("gs-count");
        count.set_valign(gtk::Align::Center);
        let title_box = gtk::Box::new(gtk::Orientation::Horizontal, 8);
        title_box.append(&title);
        title_box.append(&count);
        let clear_btn = gtk::Button::builder().label(tt.clear).build();
        clear_btn.add_css_class("flat");
        let cw = w.clone();
        clear_btn.connect_clicked(move |_| {
            if let Some(ui) = cw.upgrade() {
                ui.act(|st| st.pins.clear());
            }
        });
        if !title_in_header {
            let head = gtk::Box::new(gtk::Orientation::Horizontal, 8);
            head.append(&title_box);
            let sp = gtk::Box::new(gtk::Orientation::Horizontal, 0);
            sp.set_hexpand(true);
            head.append(&sp);
            head.append(&clear_btn);
            root.append(&head);
        }
        let list = Self::new_list(&w, tt);
        let narrow_list = Self::new_list(&w, tt);
        narrow_list.set_visible(false);
        let both = gtk::Box::new(gtk::Orientation::Vertical, 0);
        both.append(&list);
        both.append(&narrow_list);
        // `fit` lets the parent give it any width, so its own width says how much room there is.
        let fit = gtk::ScrolledWindow::builder()
            .hscrollbar_policy(gtk::PolicyType::External)
            .vscrollbar_policy(gtk::PolicyType::Never)
            .propagate_natural_height(true)
            .child(&both)
            .build();
        root.append(&fit);
        let stacked = Rc::new(Cell::new(false));
        // Show the table when it fits and the stacked rows when it does not.
        // (Checked when the room changes and after each refresh.)
        let v = PinsView { root, title_box, count, clear_btn, list, narrow_list, fit, stacked, ui: w };
        let chooser = v.chooser();
        v.fit.hadjustment().connect_page_size_notify(move |_| chooser());
        v
    }

    /// A function that, once the current layout pass is over, shows the table if it
    /// fits and the stacked rows if not.
    fn chooser(&self) -> impl Fn() + 'static {
        let (f, s, l, n) = (self.fit.downgrade(), self.stacked.clone(), self.list.clone(), self.narrow_list.clone());
        move || {
            let (f, s, l, n) = (f.clone(), s.clone(), l.clone(), n.clone());
            gtk::glib::idle_add_local_once(move || {
                let Some(f) = f.upgrade() else { return };
                let room = f.width();
                if room > 0 {
                    let want = room < table_width(&l);
                    if s.get() != want {
                        s.set(want);
                        l.set_visible(!want);
                        n.set_visible(want);
                    }
                }
            });
        }
    }

    fn new_list(w: &Weak<Ui>, tt: &gahshomar_linux::i18n::Strings) -> gtk::ListBox {
        let list = gtk::ListBox::builder().selection_mode(gtk::SelectionMode::None).build();
        list.add_css_class("boxed-list");
        list.update_property(&[
            gtk::accessible::Property::Label(tt.pins),
            gtk::accessible::Property::Description(tt.reorder),
        ]);
        let lw = w.clone();
        list.connect_row_activated(move |_, row| {
            if let Some(ui) = lw.upgrade() {
                if let Ok(d) = Day::parse_iso(&row.widget_name()) {
                    ui.select(d);
                }
            }
        });
        // Alt+Up and Alt+Down move the focused row.
        let keys = gtk::EventControllerKey::new();
        let kw = w.clone();
        let kl = list.clone();
        keys.connect_key_pressed(move |_, key, _, mods| {
            use gtk::gdk::{Key, ModifierType};
            if !mods.contains(ModifierType::ALT_MASK) || !(key == Key::Up || key == Key::Down) {
                return gtk::glib::Propagation::Proceed;
            }
            let Some(ui) = kw.upgrade() else { return gtk::glib::Propagation::Proceed };
            let Some(row) = kl.focus_child().and_downcast::<gtk::ListBoxRow>() else {
                return gtk::glib::Propagation::Proceed;
            };
            let Ok(d) = Day::parse_iso(&row.widget_name()) else { return gtk::glib::Propagation::Proceed };
            let from = ui.st.borrow().pins.iter().position(|p| *p == d);
            if let Some(from) = from {
                let n = ui.st.borrow().pins.len();
                let to = if key == Key::Up { from.saturating_sub(1) } else { (from + 1).min(n - 1) };
                ui.act(|st| move_pin(&mut st.pins, from, to));
                focus_row(&kl, d);
            }
            gtk::glib::Propagation::Stop
        });
        list.add_controller(keys);
        list
    }

    pub fn refresh(&self, st: &St) {
        let ctx = st.ctx();
        self.count.set_label(&ctx.num(st.pins.len() as i64));
        self.clear_btn.set_sensitive(!st.pins.is_empty());
        self.fill(&self.list, st, false);
        self.fill(&self.narrow_list, st, true);
        self.chooser()();
    }

    fn fill(&self, list: &gtk::ListBox, st: &St, stacked: bool) {
        let tt = t(st);
        let ctx = st.ctx();
        while let Some(c) = list.first_child() {
            list.remove(&c);
        }
        if st.pins.is_empty() {
            let l = gtk::Label::builder()
                .label(tt.none)
                .wrap(true)
                .xalign(0.0)
                .margin_top(14)
                .margin_bottom(14)
                .margin_start(14)
                .margin_end(14)
                .build();
            l.add_css_class("dim-label");
            list.append(&l);
            if let Some(r) = list.row_at_index(0) {
                r.set_activatable(false);
            }
            return;
        }
        let main = st.cal();
        let other = main.other();
        let (g_wd, g_main, g_other, g_gap) = (size_group(), size_group(), size_group(), size_group());
        // Column headings.
        let head = gtk::Box::new(gtk::Orientation::Horizontal, 10);
        head.add_css_class("gs-colhead");
        head.add_css_class("dim-label");
        head.set_margin_start(12);
        head.set_margin_end(8);
        head.set_margin_top(6);
        head.set_margin_bottom(6);
        let grip_space = gtk::Box::new(gtk::Orientation::Horizontal, 0);
        grip_space.set_width_request(16);
        head.append(&grip_space);
        let lab = |s: &str| {
            let l = gtk::Label::new(Some(s));
            l.set_xalign(0.0);
            l
        };
        if stacked {
            let both = lab(&format!("{} / {}", ctx.cal_name(main), ctx.cal_name(other)));
            both.set_hexpand(true);
            head.append(&both);
        } else {
            let a = lab(tt.wd_col);
            g_wd.add_widget(&a);
            head.append(&a);
            let b = lab(ctx.cal_name(main));
            g_main.add_widget(&b);
            head.append(&b);
            let c = lab(ctx.cal_name(other));
            g_other.add_widget(&c);
            head.append(&c);
            let e = lab(tt.ev_col);
            e.set_hexpand(true);
            head.append(&e);
        }
        if !stacked {
            let gap_h = lab(tt.gap);
            gap_h.set_xalign(1.0);
            g_gap.add_widget(&gap_h);
            head.append(&gap_h);
        }
        let x_space = gtk::Box::new(gtk::Orientation::Horizontal, 0);
        x_space.set_width_request(34);
        head.append(&x_space);
        list.append(&head);
        if let Some(r) = list.row_at_index(0) {
            r.set_activatable(false);
            r.set_focusable(false);
        }
        let filter = ctx.filter();
        for (i, row) in pin_rows(&st.pins).iter().enumerate() {
            let d = row.date;
            let items = st.book.items_on(d, &filter);
            let ev_text = items.iter().map(|it| ctx.item_title(it, &st.book)).collect::<Vec<_>>().join(tt.sep());
            let ev_kind = items.first().map(|it| it.kind);
            let gap = match row.from_previous {
                None => String::new(),
                Some(n) if n >= 0 => days_text(n as i64, ctx.lang),
                Some(n) => tt.earlier(&days_text(-n as i64, ctx.lang)),
            };
            let hb = gtk::Box::new(gtk::Orientation::Horizontal, 10);
            hb.set_margin_start(12);
            hb.set_margin_end(8);
            hb.set_margin_top(if stacked { 8 } else { 10 });
            hb.set_margin_bottom(if stacked { 8 } else { 10 });
            let grip = gtk::Image::from_icon_name("list-drag-handle-symbolic");
            grip.add_css_class("dim-label");
            grip.set_tooltip_text(Some(tt.reorder));
            hb.append(&grip);
            let dot = |k: Option<ItemKind>| {
                let b = gtk::Box::new(gtk::Orientation::Horizontal, 0);
                b.add_css_class("gs-dot");
                b.add_css_class(if k == Some(ItemKind::Occasion) { "occasion" } else { "event" });
                b.set_valign(gtk::Align::Center);
                b
            };
            if stacked {
                let v = gtk::Box::new(gtk::Orientation::Vertical, 2);
                v.set_hexpand(true);
                let m = lab(&ctx.long(d, main));
                m.add_css_class("heading");
                let o = lab(&format!("{}{}{}", ctx.weekday(d), tt.sep(), ctx.long(d, other)));
                o.add_css_class("dim-label");
                o.set_wrap(true);
                v.append(&m);
                v.append(&o);
                if !gap.is_empty() {
                    let g = lab(&format!("{}: {}", tt.gap, gap));
                    g.add_css_class("dim-label");
                    g.add_css_class("caption");
                    g.set_wrap(true);
                    v.append(&g);
                }
                if !ev_text.is_empty() {
                    let eb = gtk::Box::new(gtk::Orientation::Horizontal, 6);
                    eb.append(&dot(ev_kind));
                    let e = lab(&ev_text);
                    e.add_css_class("dim-label");
                    e.set_ellipsize(gtk::pango::EllipsizeMode::End);
                    // Short names (Nowruz, Yalda) are never cut; long lists of events may be.
                    e.set_width_chars(ev_text.chars().count().min(10) as i32);
                    e.add_css_class("gs-may-cut");
                    eb.append(&e);
                    v.append(&eb);
                }
                hb.append(&v);
            } else {
                let a = lab(ctx.weekday(d));
                g_wd.add_widget(&a);
                hb.append(&a);
                let b = lab(&ctx.long(d, main));
                b.add_css_class("heading");
                g_main.add_widget(&b);
                hb.append(&b);
                let c = lab(&ctx.long(d, other));
                c.add_css_class("dim-label");
                g_other.add_widget(&c);
                hb.append(&c);
                let eb = gtk::Box::new(gtk::Orientation::Horizontal, 6);
                eb.set_hexpand(true);
                if !ev_text.is_empty() {
                    eb.append(&dot(ev_kind));
                    let e = lab(&ev_text);
                    e.set_ellipsize(gtk::pango::EllipsizeMode::End);
                    e.add_css_class("gs-may-cut");
                    e.set_tooltip_text(Some(&ev_text));
                    eb.append(&e);
                }
                hb.append(&eb);
            }
            if !stacked {
                let g = lab(&gap);
                g.set_xalign(1.0);
                g.add_css_class("dim-label");
                g.add_css_class("numeric");
                g_gap.add_widget(&g);
                hb.append(&g);
            }
            let x = gtk::Button::builder()
                .icon_name("window-close-symbolic")
                .tooltip_text(tt.remove)
                .valign(gtk::Align::Center)
                .build();
            x.add_css_class("flat");
            x.add_css_class("circular");
            x.update_property(&[gtk::accessible::Property::Label(&format!("{} {}", tt.remove, ctx.long(d, main)))]);
            let w = self.ui.clone();
            x.connect_clicked(move |_| {
                if let Some(ui) = w.upgrade() {
                    ui.toggle_pin(d);
                }
            });
            hb.append(&x);
            let r = gtk::ListBoxRow::builder().child(&hb).activatable(true).build();
            r.set_widget_name(&d.to_iso());
            r.add_css_class("gs-pin-row");
            r.update_property(&[gtk::accessible::Property::Label(&format!(
                "{} {}{}{}",
                ctx.weekday(d),
                ctx.long(d, main),
                tt.sep(),
                ctx.long(d, other)
            ))]);
            Self::add_dnd(&self.ui, &r, i);
            list.append(&r);
        }
    }

    /// Dragging a row onto another moves it there.
    fn add_dnd(ui: &Weak<Ui>, row: &gtk::ListBoxRow, index: usize) {
        let src = gtk::DragSource::builder().actions(gtk::gdk::DragAction::MOVE).build();
        src.connect_prepare(move |_, _, _| Some(gtk::gdk::ContentProvider::for_value(&(index as u32).to_value())));
        let r = row.clone();
        src.connect_drag_begin(move |s, _| {
            let p = gtk::WidgetPaintable::new(Some(&r));
            s.set_icon(Some(&p), 0, 0);
        });
        row.add_controller(src);
        let drop = gtk::DropTarget::new(u32::static_type(), gtk::gdk::DragAction::MOVE);
        let w = ui.clone();
        let r2 = row.clone();
        drop.connect_enter(move |_, _, _| {
            r2.add_css_class("drop-target");
            gtk::gdk::DragAction::MOVE
        });
        let r3 = row.clone();
        drop.connect_leave(move |_| r3.remove_css_class("drop-target"));
        drop.connect_drop(move |_, v, _, _| {
            let Ok(from) = v.get::<u32>() else { return false };
            if let Some(ui) = w.upgrade() {
                ui.act(|st| move_pin(&mut st.pins, from as usize, index));
            }
            true
        });
        row.add_controller(drop);
    }
}

fn focus_row(list: &gtk::ListBox, d: Day) {
    let name = d.to_iso();
    let mut c = list.first_child();
    while let Some(w) = c {
        if w.widget_name() == name {
            w.grab_focus();
        }
        c = w.next_sibling();
    }
}

/// The width the table needs: its widest row, measured even while it is hidden.
fn table_width(list: &gtk::ListBox) -> i32 {
    let mut w = 0;
    let mut c = list.first_child();
    while let Some(r) = c {
        w = w.max(r.measure(gtk::Orientation::Horizontal, -1).0);
        c = r.next_sibling();
    }
    // The list's frame.
    w + 2
}
