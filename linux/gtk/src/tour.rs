//! The guided tour: one idea per step, each shown in a popover pointing at
//! exactly the control its text is about (the same steps as the web app,
//! web/src/tourSpec.ts). Steps whose control is not on screen in this layout
//! (the Pin label on a phone, for example) point at its phone counterpart or are skipped.

use std::cell::Cell;
use std::rc::Rc;

use adw::prelude::*;
use gtk::glib;

use crate::ui::{t, Mode, Ui};

/// The widget a step points at, in the current layout.
pub fn target(ui: &Ui, id: &str) -> Option<gtk::Widget> {
    let parts = ui.parts.borrow();
    let p = parts.as_ref()?;
    let c = p.controls.first()?;
    let side = p.sides.first()?;
    let narrow = ui.mode.get() == Mode::Narrow;
    let w: gtk::Widget = match id {
        "calendar" => c.cal_box.clone().upcast(),
        "today" => c.today_btn.clone().upcast(),
        "month" => c.nav_box.clone().upcast(),
        "arrows" => c.arrows.clone().upcast(),
        "grid" => p.grids.first()?.root.clone().upcast(),
        "day" if narrow => return None,
        "day" => side.big.clone().upcast(),
        "other" => side.other_btn.clone().upcast(),
        "events" => side.list.clone().upcast(),
        "new" => side.new_btn.clone().upcast(),
        "export" => side.export_btn.clone().upcast(),
        "pin" => side.pin_btn.clone().upcast(),
        "pins" if narrow => p.pins_tab.clone()?,
        "pins" => p.pins.first()?.root.clone().upcast(),
        "settings" => p.menu_buttons.first()?.clone().upcast(),
        _ => return None,
    };
    w.is_mapped().then_some(w)
}

pub fn start(ui: &Rc<Ui>) {
    if let Some(s) = ui.parts.borrow().as_ref().and_then(|p| p.stack.clone()) {
        s.set_visible_child_name("calendar");
    }
    show(ui, 0, Rc::new(Cell::new(None)));
}

fn finish(ui: &Ui) {
    if !ui.st.borrow().prefs.tour_seen {
        ui.act(|st| st.prefs.tour_seen = true);
    }
}

fn show(ui: &Rc<Ui>, from: usize, current: Rc<Cell<Option<gtk::Popover>>>) {
    if let Some(p) = current.take() {
        p.popdown();
        p.unparent();
    }
    let tt = t(&ui.st.borrow());
    let steps: Vec<_> = tt.tour.iter().filter(|(id, _, _)| target(ui, id).is_some()).collect();
    let Some(i) = (from..steps.len()).next() else { return finish(ui) };
    let (id, title, text) = steps[i];
    let Some(anchor) = target(ui, id) else { return finish(ui) };
    let n = steps.len();
    let b = gtk::Box::new(gtk::Orientation::Vertical, 8);
    b.set_margin_start(6);
    b.set_margin_end(6);
    b.set_margin_top(6);
    b.set_margin_bottom(6);
    let count = gtk::Label::builder().label(tt.step_of(i + 1, n)).xalign(0.0).build();
    count.add_css_class("dim-label");
    count.add_css_class("caption");
    let h = gtk::Label::builder().label(*title).xalign(0.0).wrap(true).build();
    h.add_css_class("title-4");
    let narrow = ui.mode.get() == Mode::Narrow;
    let l =
        gtk::Label::builder().label(*text).xalign(0.0).wrap(true).max_width_chars(if narrow { 28 } else { 36 }).build();
    l.add_css_class("gs-tour-text");
    b.append(&count);
    b.append(&h);
    b.append(&l);
    let row = gtk::Box::new(gtk::Orientation::Horizontal, 6);
    let skip = gtk::Button::with_label(tt.tour_skip);
    skip.add_css_class("flat");
    let sp = gtk::Box::new(gtk::Orientation::Horizontal, 0);
    sp.set_hexpand(true);
    row.append(&skip);
    row.append(&sp);
    let back = gtk::Button::with_label(tt.tour_prev);
    back.set_sensitive(i > 0);
    let next = gtk::Button::with_label(if i + 1 == n { tt.tour_done } else { tt.tour_next });
    next.add_css_class("suggested-action");
    row.append(&back);
    row.append(&next);
    b.append(&row);
    let pop = gtk::Popover::builder().child(&b).autohide(false).build();
    pop.set_widget_name(&format!("tour-{id}"));
    pop.set_parent(&anchor);
    current.set(Some(pop.clone()));
    for (btn, to) in [(next.clone(), Some(i + 1)), (back.clone(), i.checked_sub(1)), (skip.clone(), None)] {
        let (u, cur) = (ui.clone(), current.clone());
        btn.connect_clicked(move |_| match to {
            Some(j) if j < n => show(&u, j, cur.clone()),
            _ => {
                if let Some(p) = cur.take() {
                    p.popdown();
                    p.unparent();
                }
                finish(&u);
            }
        });
    }
    // Open once the scroll has been laid out, towards the larger free side of the
    // window, so the card stays on screen.
    // (Closing the last card moves the focus back, which can scroll the page,
    // so scroll after that has happened.)
    let (u, a) = (ui.clone(), anchor.clone());
    let later = |f: Box<dyn FnOnce()>| glib::timeout_add_local_once(std::time::Duration::from_millis(80), f);
    later(Box::new(move || {
        scroll_into_view(&a);
        later(Box::new(move || {
            if pop.parent().is_none() {
                return;
            }
            if let Some(r) = a.compute_bounds(&u.win) {
                let mid = r.y() + r.height() / 2.0;
                pop.set_position(if mid > u.win.height() as f32 / 2.0 {
                    gtk::PositionType::Top
                } else {
                    gtk::PositionType::Bottom
                });
            }
            pop.popup();
            next.grab_focus();
        }));
    }));
}

/// Scrolls the target's scrolled area so the target, and room for the popover
/// under it, is on screen (a popover pointing off screen cannot be placed).
fn scroll_into_view(w: &gtk::Widget) {
    let Some(sw) = w.ancestor(gtk::ScrolledWindow::static_type()).and_downcast::<gtk::ScrolledWindow>() else { return };
    let Some(child) = sw.child() else { return };
    let Some(r) = w.compute_bounds(&child) else { return };
    let a = sw.vadjustment();
    // The bounds are in the visible area's coordinates; make them the content's.
    let (top, bottom) = (r.y() as f64 + a.value(), (r.y() + r.height()) as f64 + a.value());
    let page = a.page_size();
    if top < a.value() || bottom > a.value() + page {
        // Put the target in the upper third, leaving the rest for the popover.
        a.set_value((top - page / 3.0).clamp(a.lower(), (a.upper() - page).max(a.lower())));
    }
}
