//! The guided tour: one idea per step (the same steps as the web app,
//! web/src/tourSpec.ts). Each step dims the window except exactly the control its
//! text is about, rings that control in the accent colour, and shows its card
//! beside it, never on top of it when there is room. Card and spotlight are drawn
//! inside the window (Ui::layer), so they can never fall off its edge. Steps whose
//! control is not on screen in this layout (the big date on a phone) are skipped.

use std::cell::RefCell;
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
        "pins" if narrow => tab_button(p.pins_tab.as_ref()?, t(&ui.st.borrow()).tab_pin)?,
        "pins" => p.pins.first()?.root.clone().upcast(),
        "settings" => p.menu_buttons.first()?.clone().upcast(),
        _ => return None,
    };
    w.is_mapped().then_some(w)
}

/// The step on screen: its id, its card and the control it is about.
pub struct Current {
    pub id: &'static str,
    pub card: gtk::Box,
    pub target: gtk::Widget,
    dim: gtk::DrawingArea,
    handlers: Vec<(glib::Object, glib::SignalHandlerId)>,
}

thread_local! {
    static CURRENT: RefCell<Option<Current>> = const { RefCell::new(None) };
}

/// The step on screen, for the tests: (id, card, target).
pub fn current() -> Option<(&'static str, gtk::Box, gtk::Widget)> {
    CURRENT.with(|c| c.borrow().as_ref().map(|c| (c.id, c.card.clone(), c.target.clone())))
}

/// The phone tab bar's own button for the tab called `name`, not the whole bar.
fn tab_button(bar: &gtk::Widget, name: &str) -> Option<gtk::Widget> {
    fn has_label(w: &gtk::Widget, name: &str) -> bool {
        w.downcast_ref::<gtk::Label>().is_some_and(|l| l.text() == name) || {
            let mut c = w.first_child();
            while let Some(x) = c {
                if has_label(&x, name) {
                    return true;
                }
                c = x.next_sibling();
            }
            false
        }
    }
    fn go(w: &gtk::Widget, name: &str) -> Option<gtk::Widget> {
        if w.is::<gtk::ToggleButton>() && has_label(w, name) {
            return Some(w.clone());
        }
        let mut c = w.first_child();
        while let Some(x) = c {
            if let Some(f) = go(&x, name) {
                return Some(f);
            }
            c = x.next_sibling();
        }
        None
    }
    go(bar, name)
}

pub fn start(ui: &Rc<Ui>) {
    if let Some(s) = ui.parts.borrow().as_ref().and_then(|p| p.stack.clone()) {
        s.set_visible_child_name("calendar");
    }
    show(ui, 0);
}

fn close(ui: &Ui) {
    if let Some(c) = CURRENT.with(|c| c.borrow_mut().take()) {
        for (o, h) in c.handlers {
            o.disconnect(h);
        }
        ui.layer.remove_overlay(&c.card);
        ui.layer.remove_overlay(&c.dim);
    }
}

fn finish(ui: &Ui) {
    close(ui);
    if !ui.st.borrow().prefs.tour_seen {
        ui.act(|st| st.prefs.tour_seen = true);
    }
}

/// The part of `w` on screen, in `to`'s coordinates: a list inside a scrolled pane
/// is cut to the pane, so the ring never takes in what lies past its edge.
fn visible_bounds(w: &gtk::Widget, to: &impl IsA<gtk::Widget>) -> Option<gtk::graphene::Rect> {
    let r = w.compute_bounds(to)?;
    match w.ancestor(gtk::ScrolledWindow::static_type()).and_then(|sw| sw.compute_bounds(to)) {
        Some(view) => r.intersection(&view),
        None => Some(r),
    }
}

const GAP: f32 = 14.0;
const EDGE: f32 = 10.0;

/// Where the card goes: beside the target (below, above, then the sides), inside
/// the window. Only when no side has room does it overlap, as little as it can.
pub fn place(win: (f32, f32), r: &gtk::graphene::Rect, card: (f32, f32)) -> (f32, f32) {
    let (w, h) = win;
    let (cw, ch) = card;
    let clamp = |v: f32, lo: f32, hi: f32| v.min(hi).max(lo);
    let cx = clamp(r.x() + r.width() / 2.0 - cw / 2.0, EDGE, w - cw - EDGE);
    let cy = clamp(r.y() + r.height() / 2.0 - ch / 2.0, EDGE, h - ch - EDGE);
    let below = r.y() + r.height() + GAP;
    let above = r.y() - GAP - ch;
    let right = r.x() + r.width() + GAP;
    let left = r.x() - GAP - cw;
    if below + ch <= h - EDGE {
        (cx, below)
    } else if above >= EDGE {
        (cx, above)
    } else if right + cw <= w - EDGE {
        (right, cy)
    } else if left >= EDGE {
        (left, cy)
    } else if h - (r.y() + r.height()) >= r.y() {
        (cx, clamp(below, EDGE, h - ch - EDGE))
    } else {
        (cx, clamp(above, EDGE, h - ch - EDGE))
    }
}

fn show(ui: &Rc<Ui>, from: usize) {
    close(ui);
    let tt = t(&ui.st.borrow());
    let steps: Vec<_> = tt.tour.iter().filter(|(id, _, _)| target(ui, id).is_some()).collect();
    let Some(i) = (from..steps.len()).next() else { return finish(ui) };
    let (id, title, text) = steps[i];
    let Some(anchor) = target(ui, id) else { return finish(ui) };
    let n = steps.len();
    let narrow = ui.mode.get() == Mode::Narrow;

    let card = gtk::Box::new(gtk::Orientation::Vertical, 8);
    card.add_css_class("gs-tour-card");
    card.set_widget_name(&format!("tour-{id}"));
    let count = gtk::Label::builder().label(tt.step_of(i + 1, n)).xalign(0.0).build();
    count.add_css_class("dim-label");
    count.add_css_class("caption");
    let h = gtk::Label::builder().label(*title).xalign(0.0).wrap(true).build();
    h.add_css_class("title-4");
    let l =
        gtk::Label::builder().label(*text).xalign(0.0).wrap(true).max_width_chars(if narrow { 30 } else { 38 }).build();
    l.add_css_class("gs-tour-text");
    card.append(&count);
    card.append(&h);
    card.append(&l);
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
    card.append(&row);
    card.set_halign(gtk::Align::Start);
    card.set_valign(gtk::Align::Start);

    // The dimmed window with a hole and an accent ring around the target. The
    // "accent" class makes this widget's colour the accent colour.
    let dim = gtk::DrawingArea::builder().can_target(false).hexpand(true).vexpand(true).build();
    dim.add_css_class("accent");
    {
        let a = anchor.clone();
        dim.set_draw_func(move |da, cr, w, h| {
            let Some(r) = visible_bounds(&a, da) else { return };
            let pad = 4.0;
            let (x, y, rw, rh) =
                (r.x() as f64 - pad, r.y() as f64 - pad, r.width() as f64 + 2.0 * pad, r.height() as f64 + 2.0 * pad);
            let rad = 10.0_f64.min(rh / 2.0).min(rw / 2.0);
            let path = |cr: &gtk::cairo::Context| {
                use std::f64::consts::PI;
                cr.new_sub_path();
                cr.arc(x + rw - rad, y + rad, rad, -PI / 2.0, 0.0);
                cr.arc(x + rw - rad, y + rh - rad, rad, 0.0, PI / 2.0);
                cr.arc(x + rad, y + rh - rad, rad, PI / 2.0, PI);
                cr.arc(x + rad, y + rad, rad, PI, 1.5 * PI);
                cr.close_path();
            };
            cr.set_fill_rule(gtk::cairo::FillRule::EvenOdd);
            cr.rectangle(0.0, 0.0, w as f64, h as f64);
            path(cr);
            cr.set_source_rgba(0.0, 0.0, 0.0, 0.38);
            let _ = cr.fill();
            let c = da.color();
            cr.set_source_rgba(c.red() as f64, c.green() as f64, c.blue() as f64, 1.0);
            cr.set_line_width(3.0);
            path(cr);
            let _ = cr.stroke();
        });
    }
    ui.layer.add_overlay(&dim);
    ui.layer.add_overlay(&card);

    let mut handlers: Vec<(glib::Object, glib::SignalHandlerId)> = vec![];
    {
        let (c, a, d) = (card.clone(), anchor.clone(), dim.clone());
        let h = ui.layer.connect_get_child_position(move |layer, w| {
            if w != c.upcast_ref::<gtk::Widget>() {
                return None;
            }
            let (lw, lh) = (layer.width() as f32, layer.height() as f32);
            let r = visible_bounds(&a, layer)?;
            let (min_w, nat_w, _, _) = c.measure(gtk::Orientation::Horizontal, -1);
            let cw = (nat_w as f32).min(lw - 2.0 * EDGE).max(min_w as f32);
            let (_, ch, _, _) = c.measure(gtk::Orientation::Vertical, cw as i32);
            let (x, y) = place((lw, lh), &r, (cw, ch as f32));
            d.queue_draw();
            Some(gtk::gdk::Rectangle::new(x as i32, y as i32, cw as i32, ch))
        });
        handlers.push((ui.layer.clone().upcast(), h));
    }
    // Follow the target when its pane scrolls.
    if let Some(sw) = anchor.ancestor(gtk::ScrolledWindow::static_type()).and_downcast::<gtk::ScrolledWindow>() {
        let adj = sw.vadjustment();
        let (c, d) = (card.clone(), dim.clone());
        let h = adj.connect_value_changed(move |_| {
            c.queue_resize();
            d.queue_draw();
        });
        handlers.push((adj.upcast(), h));
    }
    CURRENT.with(|c| *c.borrow_mut() = Some(Current { id, card: card.clone(), target: anchor.clone(), dim, handlers }));

    for (btn, to) in [(next.clone(), Some(i + 1)), (back.clone(), i.checked_sub(1)), (skip.clone(), None)] {
        let u = ui.clone();
        btn.connect_clicked(move |_| match to {
            Some(j) if j < n => show(&u, j),
            _ => finish(&u),
        });
    }
    // Once the new card is laid out (closing the last one can move the focus and scroll).
    glib::timeout_add_local_once(std::time::Duration::from_millis(80), move || scroll_into_view(&anchor));
    next.grab_focus();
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
