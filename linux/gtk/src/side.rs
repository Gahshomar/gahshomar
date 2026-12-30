//! The selected day: its date in the calendar on screen, the same day in the
//! other calendar (click to switch), Pin, and one list of the day's items and
//! everything in the 60 days after it. Then New Yearly Event and Add to My Calendar.

use adw::prelude::*;
use gahshomar_core::events::COMING_UP_DAYS;
use gahshomar_core::ItemKind;
use gahshomar_linux::view::coming_up;

use crate::app::St;
use crate::room::Room;
use crate::ui::{t, Ui};

pub struct SideView {
    pub root: gtk::Box,
    weekday: gtk::Label,
    pub big: gtk::Label,
    pub other_btn: gtk::Button,
    other_date: gtk::Label,
    note: gtk::Label,
    pub pin_btn: gtk::Button,
    pin_label: gtk::Label,
    pub list: gtk::ListBox,
    pub new_btn: gtk::Button,
    pub export_btn: gtk::Button,
    sample: gtk::Box,
    narrow: bool,
}

impl SideView {
    pub fn new(ui: &Ui, st: &St, narrow: bool) -> SideView {
        let tt = t(st);
        let w = ui.me.borrow().clone();
        let root = gtk::Box::new(gtk::Orientation::Vertical, 10);
        if !narrow {
            root.set_margin_start(12);
            root.set_margin_end(12);
            root.set_margin_top(6);
            root.set_margin_bottom(16);
        }
        let weekday = gtk::Label::builder().xalign(0.0).build();
        weekday.add_css_class("dim-label");
        weekday.add_css_class("heading");
        let big = gtk::Label::builder().xalign(0.0).wrap(true).build();
        big.add_css_class(if narrow { "heading" } else { "title-2" });
        big.set_widget_name("big");
        let other_date = gtk::Label::new(None);
        let other_btn = gtk::Button::builder().child(&other_date).halign(gtk::Align::Start).build();
        other_btn.add_css_class("flat");
        other_btn.add_css_class("dim-label");
        other_btn.add_css_class("gs-alt");
        other_btn.set_widget_name("altDate");
        let ow = w.clone();
        other_btn.connect_clicked(move |_| {
            if let Some(ui) = ow.upgrade() {
                let c = ui.st.borrow().cal().other();
                ui.set_cal(c);
            }
        });
        // Before 1304 a document of the time may differ by a day: the core's sentence, under the date.
        let note = gtk::Label::builder().xalign(0.0).wrap(true).visible(false).build();
        note.add_css_class("dim-label");
        note.add_css_class("caption");
        note.set_widget_name("dateNote");
        let pin_label = gtk::Label::new(None);
        let pb = gtk::Box::new(gtk::Orientation::Horizontal, 6);
        pb.append(&gtk::Image::from_icon_name("view-pin-symbolic"));
        if !narrow {
            pb.append(&pin_label);
        }
        let pin_btn = gtk::Button::builder().child(&pb).action_name("app.pin").valign(gtk::Align::Center).build();
        if narrow {
            pin_btn.add_css_class("flat");
            pin_btn.add_css_class("circular");
        }
        let list = gtk::ListBox::builder().selection_mode(gtk::SelectionMode::None).build();
        list.add_css_class("boxed-list");
        // The card wraps its rows; it does not stretch down the column.
        list.set_valign(gtk::Align::Start);
        list.set_widget_name("evList");
        list.update_property(&[gtk::accessible::Property::Label(tt.coming)]);
        let lw = w.clone();
        list.connect_row_activated(move |_, row| {
            if let Some(ui) = lw.upgrade() {
                let id = row.widget_name().to_string();
                if let Some(id) = id.strip_prefix("event:") {
                    let ev = ui.st.borrow().book.get(id).cloned();
                    if let Some(ev) = ev {
                        crate::dialogs::edit_event(&ui, ev, false);
                    }
                }
            }
        });
        let new_btn = gtk::Button::builder().label(tt.new_ev).action_name("app.new-event").build();
        new_btn.add_css_class("pill");
        new_btn.add_css_class("suggested-action");
        let export_btn = gtk::Button::builder().label(tt.exp).action_name("app.export").build();
        export_btn.add_css_class("pill");
        let sample = gtk::Box::new(gtk::Orientation::Vertical, 4);
        let sl = gtk::Label::builder().label(tt.sample).wrap(true).xalign(0.0).build();
        sl.add_css_class("dim-label");
        sl.add_css_class("caption");
        let rm = gtk::Button::builder().label(tt.rm_sample).halign(gtk::Align::Start).build();
        rm.add_css_class("flat");
        let rw = w.clone();
        rm.connect_clicked(move |_| {
            if let Some(ui) = rw.upgrade() {
                ui.act(|st| st.book.remove_samples());
            }
        });
        sample.append(&sl);
        sample.append(&rm);
        if narrow {
            // One line under the month: weekday and date, the other calendar's date, and Pin.
            let line = gtk::Box::new(gtk::Orientation::Horizontal, 6);
            let v = gtk::Box::new(gtk::Orientation::Vertical, 0);
            v.set_hexpand(true);
            v.append(&big);
            v.append(&other_btn);
            other_btn.set_margin_start(0);
            line.append(&v);
            line.append(&pin_btn);
            root.append(&line);
            root.append(&note);
            root.append(&list);
            let acts = gtk::FlowBox::builder()
                .selection_mode(gtk::SelectionMode::None)
                .min_children_per_line(1)
                .max_children_per_line(2)
                .column_spacing(8)
                .row_spacing(8)
                .homogeneous(true)
                .build();
            acts.append(&new_btn);
            acts.append(&export_btn);
            root.append(&acts);
            root.append(&sample);
        } else {
            root.append(&weekday);
            let line = gtk::Box::new(gtk::Orientation::Horizontal, 8);
            big.set_hexpand(true);
            line.append(&big);
            line.append(&pin_btn);
            root.append(&line);
            root.append(&other_btn);
            root.append(&note);
            let coming = gtk::Label::builder().label(tt.coming).xalign(0.0).margin_top(6).build();
            coming.add_css_class("heading");
            coming.add_css_class("dim-label");
            root.append(&coming);
            let scroll = gtk::ScrolledWindow::builder()
                .hscrollbar_policy(gtk::PolicyType::Never)
                .child(&list)
                .vexpand(true)
                .propagate_natural_height(true)
                .build();
            root.append(&scroll);
            let sp = gtk::Box::new(gtk::Orientation::Vertical, 0);
            sp.set_vexpand(true);
            root.append(&sp);
            let acts = gtk::Box::new(gtk::Orientation::Vertical, 8);
            acts.append(&new_btn);
            acts.append(&export_btn);
            root.append(&acts);
            root.append(&sample);
        }
        SideView {
            root,
            weekday,
            big,
            other_btn,
            other_date,
            note,
            pin_btn,
            pin_label,
            list,
            new_btn,
            export_btn,
            sample,
            narrow,
        }
    }

    pub fn refresh(&self, st: &St) {
        let tt = t(st);
        let ctx = st.ctx();
        let (sel, cal) = (st.sel, st.cal());
        self.weekday.set_label(ctx.weekday(sel));
        if self.narrow {
            self.big.set_label(&format!("{} {}", ctx.weekday(sel), ctx.long(sel, cal)));
        } else {
            self.big.set_label(&ctx.long(sel, cal));
        }
        // The calendar's name is only for screen readers: the date itself shows which it is.
        let other = ctx.long(sel, cal.other());
        self.other_date.set_label(&other);
        self.other_btn
            .update_property(&[gtk::accessible::Property::Label(&format!("{} {other}", ctx.cal_name(cal.other())))]);
        let note = gahshomar_core::format::date_note(sel, ctx.lang);
        self.note.set_label(note.unwrap_or(""));
        self.note.set_visible(note.is_some());
        let pinned = st.pins.contains(&sel);
        let pin_text = if pinned { tt.unpin } else { tt.pin };
        self.pin_label.set_label(pin_text);
        self.pin_btn.set_tooltip_text(Some(pin_text));
        self.pin_btn.update_property(&[gtk::accessible::Property::Label(pin_text)]);
        if pinned {
            self.pin_btn.add_css_class("accent");
        } else {
            self.pin_btn.remove_css_class("accent");
        }
        while let Some(c) = self.list.first_child() {
            self.list.remove(&c);
        }
        let items = coming_up(&ctx, &st.book, sel, COMING_UP_DAYS, cal, st.today);
        if items.is_empty() {
            let l = gtk::Label::builder().label(tt.no_up).margin_top(14).margin_bottom(14).build();
            l.add_css_class("dim-label");
            self.list.append(&l);
        }
        for it in items {
            let hb = gtk::Box::new(gtk::Orientation::Horizontal, 10);
            hb.set_margin_start(12);
            hb.set_margin_end(12);
            hb.set_margin_top(8);
            hb.set_margin_bottom(8);
            let dot = gtk::Box::new(gtk::Orientation::Horizontal, 0);
            dot.add_css_class("gs-dot");
            dot.add_css_class("big");
            dot.add_css_class(if it.kind == ItemKind::Occasion { "occasion" } else { "event" });
            dot.set_valign(gtk::Align::Center);
            hb.append(&dot);
            let v = gtk::Box::new(gtk::Orientation::Vertical, 2);
            v.set_hexpand(true);
            let title = gtk::Label::builder().label(&it.title).xalign(0.0).wrap(true).build();
            v.append(&Room::text(&title));
            if !it.sub.is_empty() {
                let sub = gtk::Label::builder().label(&it.sub).xalign(0.0).wrap(true).build();
                sub.add_css_class("dim-label");
                sub.add_css_class("caption");
                v.append(&sub);
            }
            hb.append(&v);
            let cd = gtk::Label::new(Some(&it.in_text));
            cd.add_css_class("gs-countdown");
            cd.add_css_class("caption");
            if it.in_days <= 1 && (it.in_days == 0 || sel == st.today) {
                cd.add_css_class("now");
                cd.add_css_class("accent");
            } else {
                cd.add_css_class("dim-label");
            }
            cd.set_valign(gtk::Align::Center);
            hb.append(&cd);
            let row = gtk::ListBoxRow::builder().child(&hb).build();
            let own = it.kind == ItemKind::Event;
            row.set_activatable(own);
            row.set_widget_name(&if own { format!("event:{}", it.id) } else { format!("occasion:{}", it.id) });
            self.list.append(&row);
        }
        self.sample.set_visible(st.book.has_samples());
    }
}
