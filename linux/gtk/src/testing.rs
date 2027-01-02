//! Test runs, driven from inside the app when `GAHSHOMAR_TEST` is set
//! (linux/tests/gtk.sh runs them under Xvfb in CI):
//!
//! - `sweep`: every window size from phone to desktop, portrait and landscape,
//!   Persian and English, normal and large text, light and dark. Each layout is
//!   checked for parts that overlap, stick out of the window, scroll sideways or
//!   cut text short, and for pinned dates missing either calendar. One picture each.
//! - `flows`: the main things people do, one after the other at a watchable pace
//!   (CI films it), each checked against the app's state. Pictures of each step,
//!   and of each tour step.
//!
//! - `panes`: where the divider between the month and the side column is, for
//!   `linux/tests/gtk.sh drag`, which drags it with the mouse in the app as people run it.
//! - `new-day`: the day on screen, each time it is another, for `linux/tests/new-day.py`, which
//!   moves the clock over midnight. It only reads the window and ends with the app.
//!
//! Pictures go to `GAHSHOMAR_TEST_OUT` (default `test-out`), drawn at
//! `GAHSHOMAR_TEST_SCALE` (default 1). Problems are printed as `FAIL ...` lines
//! and make the app exit with status 1.

use std::cell::RefCell;
use std::path::PathBuf;
use std::rc::Rc;
use std::time::Duration;

use adw::prelude::*;
use gahshomar_core::{CalendarKind, Day, Lang};
use gtk::{glib, graphene};

use crate::ui::{t, Mode, Ui};

/// Window sizes for the sweep: (name, width, height).
pub const SIZES: &[(&str, i32, i32)] = &[
    ("phone", 360, 740),
    ("phone-wide", 412, 915),
    ("phone-landscape", 740, 360),
    ("fold-inner", 884, 1104),
    ("tablet-portrait", 800, 1280),
    ("small-tablet", 600, 960),
    ("tablet-landscape", 1280, 800),
    ("netbook", 1024, 600),
    ("laptop", 1366, 768),
    ("narrow-max", 719, 900),
    ("two-min", 720, 900),
    ("desktop-3pane", 1360, 800),
    ("desktop", 1920, 1080),
];

struct Run {
    out: PathBuf,
    scale: f64,
    fails: RefCell<Vec<String>>,
}

impl Run {
    fn fail(&self, what: String) {
        println!("FAIL {what}");
        self.fails.borrow_mut().push(what);
    }
    fn check(&self, ok: bool, what: impl FnOnce() -> String) {
        if !ok {
            self.fail(what());
        }
    }
}

/// Runs the test named in `GAHSHOMAR_TEST`, if any. Returns whether one runs.
pub fn run_if_asked(ui: &Rc<Ui>) -> bool {
    let Ok(what) = std::env::var("GAHSHOMAR_TEST") else { return false };
    let out = PathBuf::from(std::env::var("GAHSHOMAR_TEST_OUT").unwrap_or_else(|_| "test-out".into()));
    let _ = std::fs::create_dir_all(&out);
    let scale = std::env::var("GAHSHOMAR_TEST_SCALE").ok().and_then(|s| s.parse().ok()).unwrap_or(1.0);
    let run = Rc::new(Run { out, scale, fails: RefCell::new(vec![]) });
    let ui = ui.clone();
    glib::MainContext::default().spawn_local(async move {
        wait(800).await;
        match what.as_str() {
            "sweep" => sweep(&ui, &run).await,
            "flows" => {
                flows(&ui, &run).await;
                tour(&ui, &run).await;
            }
            "tour" => tour(&ui, &run).await,
            "restart-change" => restart_change(&ui, &run).await,
            "restart-check" => restart_check(&ui, &run).await,
            "restart-empty" => restart_empty(&ui, &run).await,
            "panes" => panes(&ui, &run).await,
            "new-day" => new_day(&ui).await,
            other => run.fail(format!("unknown test {other}")),
        }
        let n = run.fails.borrow().len();
        println!("{} problem(s)", n);
        // The app is about to be killed (`kill -9`), so nothing can be saved on the way out.
        if what == "restart-change" && n == 0 {
            println!("READY");
            return;
        }
        std::process::exit(if n == 0 { 0 } else { 1 });
    });
    true
}

async fn wait(ms: u64) {
    glib::timeout_future(Duration::from_millis(ms)).await;
}

/// Resizes the window and waits for the layout to settle.
/// The size is the window's content; the default size also counts the shadow around it.
async fn resize(ui: &Ui, w: i32, h: i32) {
    let m = margin(ui);
    ui.win.set_default_size(w + 2 * m, h + 2 * m);
    for _ in 0..60 {
        wait(50).await;
        if ui.win.width() == w && ui.win.height() == h {
            break;
        }
    }
    // Breakpoints rebuild on idle; give the new layout a few frames.
    wait(500).await;
}

/// The shadow and resize border around the window's content.
fn margin(ui: &Ui) -> i32 {
    let win: gtk::Widget = ui.win.clone().upcast();
    rect(&win, &win).map(|r| (-r.x()).round() as i32).unwrap_or(0).max(0)
}

fn set_text_scale(s: f64) {
    if let Some(set) = gtk::Settings::default() {
        set.set_gtk_xft_dpi((96.0 * 1024.0 * s) as i32);
    }
}

fn set_dark(dark: bool) {
    adw::StyleManager::default().set_color_scheme(if dark {
        adw::ColorScheme::ForceDark
    } else {
        adw::ColorScheme::ForceLight
    });
}

/// Saves a picture of the window, as drawn, to `<out>/<name>.png`.
fn shot(ui: &Ui, run: &Run, name: &str) {
    let w = &ui.win;
    let (cw, ch) = (w.width() as f32, w.height() as f32);
    let p = gtk::WidgetPaintable::new(Some(w));
    let snap = gtk::Snapshot::new();
    snap.scale(run.scale as f32, run.scale as f32);
    p.snapshot(&snap, w.width() as f64, w.height() as f64);
    let Some(node) = snap.to_node() else { return run.fail(format!("{name}: nothing drawn")) };
    let Some(r) = w.renderer() else { return };
    let tex =
        r.render_texture(&node, Some(&graphene::Rect::new(0.0, 0.0, cw * run.scale as f32, ch * run.scale as f32)));
    let path = run.out.join(format!("{name}.png"));
    if let Err(e) = tex.save_to_png(&path) {
        run.fail(format!("{name}: could not save {}: {e}", path.display()));
    }
}

/// A popover must open inside the window, not past its edge.
fn popover_inside(ui: &Ui, run: &Run, pop: &gtk::Popover, what: &str) {
    if !pop.is_mapped() {
        return run.fail(format!("{what}: popover not shown"));
    }
    let Some(popup) = pop.surface().and_downcast::<gtk::gdk::Popup>() else {
        return run.fail(format!("{what}: popover has no surface"));
    };
    // From the surfaces' places: GTK 4.14 cannot compute a popover's bounds in its window.
    let x = popup.position_x() as f64 + pop.surface_transform().0 - ui.win.surface_transform().0;
    let (end, width) = (x + pop.width() as f64, ui.win.width());
    run.check(x >= -1.0 && end <= width as f64 + 1.0, || {
        format!("{what}: popover from x {x} to {end} leaves the window (width {width})")
    });
}

/// Where the window is on the screen, as the X server says (GTK places it itself here,
/// with no window manager, not always in the corner).
fn window_origin() -> Option<(i32, i32)> {
    let out = std::process::Command::new("xdotool")
        .args(["search", "--onlyvisible", "--class", "gahshomar", "getwindowgeometry", "--shell", "%@"])
        .output()
        .ok()?;
    let text = String::from_utf8_lossy(&out.stdout);
    let (mut best, mut cur) = (None, (0, 0, 0));
    for line in text.lines() {
        let (k, v) = line.split_once('=')?;
        let v: i32 = v.trim().parse().unwrap_or(0);
        match k {
            "X" => cur.0 = v,
            "Y" => cur.1 = v,
            "WIDTH" => cur.2 = v,
            "SCREEN" if cur.2 > 200 && best.is_none_or(|(_, _, w)| cur.2 > w) => best = Some(cur),
            _ => {}
        }
    }
    best.map(|(x, y, _)| (x, y))
}

/// A picture of the whole X screen, popovers included (the tour), when `import` is there.
fn screen_shot(ui: &Ui, run: &Run, name: &str) {
    screen_shot_pad(ui, run, name, 0);
}

/// The same, taking in `pad` more pixels to the right and below the window, where a
/// popover can stick out of it.
fn screen_shot_pad(ui: &Ui, run: &Run, name: &str, pad: i32) {
    let path = run.out.join(format!("{name}.png"));
    let m = margin(ui);
    let (x, y) = window_origin().unwrap_or((0, 0));
    let geom = format!("{}x{}+{}+{}", ui.win.width() + pad, ui.win.height() + pad, (x + m).max(0), (y + m).max(0));
    let ok = std::process::Command::new("import")
        .args(["-window", "root", "-crop", &geom])
        .arg(&path)
        .status()
        .map(|s| s.success())
        .unwrap_or(false);
    if !ok {
        shot(ui, run, name);
    }
}

// ---- looking at the widget tree ----

fn children(w: &gtk::Widget) -> Vec<gtk::Widget> {
    let mut v = vec![];
    let mut c = w.first_child();
    while let Some(x) = c {
        c = x.next_sibling();
        v.push(x);
    }
    v
}

fn showing(w: &gtk::Widget) -> bool {
    w.is_mapped() && w.width() > 0 && w.height() > 0
}

/// Every showing widget under `root` (popovers and dialogs that live in their own
/// surface are left out unless `root` is one).
fn all(root: &gtk::Widget) -> Vec<gtk::Widget> {
    let mut v = vec![];
    fn go(w: &gtk::Widget, v: &mut Vec<gtk::Widget>, root: &gtk::Widget) {
        if !showing(w) {
            return;
        }
        if w != root && w.is::<gtk::Popover>() {
            return;
        }
        v.push(w.clone());
        for c in children(w) {
            go(&c, v, root);
        }
    }
    go(root, &mut v, root);
    v
}

/// Every popover under `w`, open or not.
fn popovers(w: &gtk::Widget) -> Vec<gtk::Popover> {
    let mut v: Vec<gtk::Popover> = children(w).iter().flat_map(popovers).collect();
    if let Some(p) = w.downcast_ref::<gtk::Popover>() {
        v.push(p.clone());
    }
    v
}

fn find(root: &gtk::Widget, f: impl Fn(&gtk::Widget) -> bool) -> Option<gtk::Widget> {
    all(root).into_iter().find(|w| f(w))
}

fn button_labelled(root: &gtk::Widget, text: &str) -> Option<gtk::Button> {
    find(root, |w| w.downcast_ref::<gtk::Button>().and_then(|b| b.label()).is_some_and(|l| l == text)).and_downcast()
}

fn texts(root: &gtk::Widget) -> String {
    all(root)
        .iter()
        .filter_map(|w| w.downcast_ref::<gtk::Label>().map(|l| l.text().to_string()))
        .collect::<Vec<_>>()
        .join(" | ")
}

fn rect(w: &gtk::Widget, to: &gtk::Widget) -> Option<graphene::Rect> {
    w.compute_bounds(to)
}

fn what(w: &gtk::Widget) -> String {
    let mut s = w.type_().name().to_string();
    if let Some(l) = w.downcast_ref::<gtk::Label>() {
        s.push_str(&format!(" '{}'", l.text()));
    } else if let Some(b) = w.downcast_ref::<gtk::Button>().and_then(|b| b.label()) {
        s.push_str(&format!(" '{b}'"));
    } else if !w.widget_name().starts_with("Gtk") && !w.widget_name().starts_with("Adw") {
        s.push_str(&format!(" #{}", w.widget_name()));
    }
    s
}

/// The chain of widgets that sets the content's minimum width.
fn widest(w: &gtk::Widget) -> String {
    let mut out = vec![];
    let mut cur = Some(w.clone());
    while let Some(c) = cur {
        let (min, _, _, _) = c.measure(gtk::Orientation::Horizontal, -1);
        out.push(format!("{}={min}", what(&c)));
        cur = children(&c).into_iter().filter(showing).max_by_key(|k| k.measure(gtk::Orientation::Horizontal, -1).0);
    }
    out.join(" > ")
}

/// Checks the layout on screen. `at` names it in the messages.
fn check_layout(ui: &Ui, run: &Run, at: &str) {
    let win: gtk::Widget = ui.win.clone().upcast();
    let (ww, wh) = (win.width() as f32, win.height() as f32);
    // When the content is wider than the window, say which part asks for the width.
    if ui.toasts.width() > win.width() {
        run.fail(format!(
            "{at}: content needs {} px, window is {}: {}",
            ui.toasts.width(),
            win.width(),
            widest(&ui.toasts.clone().upcast())
        ));
        return;
    }
    let tol = 1.0;
    for w in all(&win) {
        // The window itself, and overlay scrollbars (drawn over the edge on purpose).
        if w == win || w.is::<gtk::Scrollbar>() || w.ancestor(gtk::Scrollbar::static_type()).is_some() {
            continue;
        }
        // Nothing sticks out of the window, or sideways out of a scrolled area.
        if let Some(r) = rect(&w, &win) {
            let scroller = w.ancestor(gtk::ScrolledWindow::static_type());
            let (x0, x1, y0, y1) = match scroller.as_ref().and_then(|s| rect(s, &win)) {
                Some(s) => (s.x(), s.x() + s.width(), f32::MIN, f32::MAX),
                None => (0.0, ww, 0.0, wh),
            };
            if r.x() < x0 - tol || r.x() + r.width() > x1 + tol || r.y() < y0 - tol || r.y() + r.height() > y1 + tol {
                run.fail(format!(
                    "{at}: {} sticks out ({:.0},{:.0} {:.0}x{:.0})",
                    what(&w),
                    r.x(),
                    r.y(),
                    r.width(),
                    r.height()
                ));
            }
        }
        // No sideways scrolling.
        if let Some(s) = w.downcast_ref::<gtk::ScrolledWindow>() {
            let a = s.hadjustment();
            if a.upper() > a.page_size() + 1.0 {
                run.fail(format!("{at}: scrolls sideways ({:.0} > {:.0})", a.upper(), a.page_size()));
            }
        }
        // The pinned list has room for all its rows.
        if w.widget_name() == "pins-room" {
            let need = w.first_child().map_or(0, |c| c.measure(gtk::Orientation::Vertical, w.width()).0);
            if need > w.height() {
                run.fail(format!("{at}: the pinned rows need {need} px and get {}", w.height()));
            }
        }
        // No text cut short.
        if let Some(l) = w.downcast_ref::<gtk::Label>() {
            if l.layout().is_ellipsized() {
                run.fail(format!("{at}: text cut short: '{}'", l.text()));
            }
        }
        // Siblings in boxes and grids never overlap.
        let packs = w.is::<gtk::Box>()
            || w.is::<gtk::Grid>()
            || w.is::<gtk::FlowBox>()
            || w.is::<gtk::CenterBox>()
            || w.is::<gtk::ListBox>();
        if packs {
            let kids: Vec<_> = children(&w).into_iter().filter(showing).filter(|c| !c.is::<gtk::Popover>()).collect();
            let rs: Vec<_> = kids.iter().filter_map(|c| rect(c, &win).map(|r| (c, r))).collect();
            for i in 0..rs.len() {
                for j in i + 1..rs.len() {
                    if let Some(x) = rs[i].1.intersection(&rs[j].1) {
                        if x.width() > tol && x.height() > tol {
                            run.fail(format!("{at}: {} overlaps {}", what(rs[i].0), what(rs[j].0)));
                        }
                    }
                }
            }
        }
    }
    // Every pinned date shows its Persian and its Gregorian year.
    let st = ui.st.borrow();
    let ctx = st.ctx();
    for d in &st.pins {
        let Some(row) = find(&win, |w| w.is::<gtk::ListBoxRow>() && w.widget_name() == d.to_iso()) else { continue };
        let tx = texts(&row);
        let py = ctx.num(d.persian().year as i64);
        let gy = ctx.num(d.ymd(CalendarKind::Gregorian).year as i64);
        run.check(tx.contains(&py) && tx.contains(&gy), || {
            format!("{at}: pinned {} lacks a calendar: {tx}", d.to_iso())
        });
    }
}

// ---- the sweep ----

async fn sweep(ui: &Rc<Ui>, run: &Run) {
    // A few more pins than the first run's one, so the table shows real rows.
    ui.act(|st| {
        let t = st.today;
        // Days near today, far inside the core's range: `add_days_clamped` is plain addition here.
        for n in [92, -400, 40, 95] {
            st.pins.push(t.add_days_clamped(n));
        }
    });
    if std::env::var("GAHSHOMAR_TEST_QUICK").is_ok() {
        for (name, w, h) in SIZES.iter().take(3) {
            resize(ui, *w, *h).await;
            println!("SWEEP {name} {w}x{h} window={}x{} margin={}", ui.win.width(), ui.win.height(), margin(ui));
            check_layout(ui, run, name);
            shot(ui, run, name);
        }
        return;
    }
    let only_dark = std::env::var("GAHSHOMAR_TEST_DARK").is_ok();
    for (lang, ln) in [(Lang::Fa, "fa"), (Lang::En, "en")] {
        ui.set_lang(lang);
        // GNOME's Large Text is 1.25.
        for (scale, sn) in [(1.0, "1x"), (1.25, "large")] {
            set_text_scale(scale);
            for (name, w, h) in SIZES {
                set_dark(only_dark);
                resize(ui, *w, *h).await;
                let at = format!("{name}-{ln}-{sn}");
                println!(
                    "SWEEP {at} {w}x{h} mode={:?} window={}x{} margin={}",
                    ui.mode.get(),
                    ui.win.width(),
                    ui.win.height(),
                    margin(ui)
                );
                // Breakpoints are in sp, which grow with the text.
                let (wf, narrow, three) = (*w as f64, 720.0 * scale, 1360.0 * scale);
                let want = if wf < narrow {
                    Mode::Narrow
                } else if wf >= three {
                    Mode::Three
                } else {
                    Mode::Two
                };
                run.check(ui.mode.get() == want, || format!("{at}: layout {:?}, expected {want:?}", ui.mode.get()));
                check_layout(ui, run, &at);
                shot(ui, run, &format!("sweep-{at}"));
                // The phone's Pinned view too.
                if ui.mode.get() == Mode::Narrow {
                    let stack = ui.parts.borrow().as_ref().and_then(|p| p.stack.clone());
                    if let Some(s) = stack {
                        // Scrolled to the end, the day's buttons are whole, above the tab bar.
                        let page = s
                            .visible_child()
                            .and_then(|c| find(&c, |w| w.is::<gtk::ScrolledWindow>()))
                            .and_downcast::<gtk::ScrolledWindow>();
                        if let Some(page) = page {
                            let adj = page.vadjustment();
                            adj.set_value(adj.upper() - adj.page_size());
                            wait(300).await;
                            let pw: gtk::Widget = page.clone().upcast();
                            let label = t(&ui.st.borrow()).new_ev;
                            match find(&pw, |w| {
                                w.downcast_ref::<gtk::Button>().and_then(|b| b.label()).is_some_and(|l| l == label)
                            }) {
                                Some(b) => {
                                    let r = rect(&b, &pw);
                                    let inside = r.is_some_and(|r| {
                                        r.y() >= -1.0 && r.y() + r.height() <= pw.height() as f32 + 1.0
                                    });
                                    run.check(inside, || {
                                        format!("{at}: \"{label}\" is cut off at the end of the Calendar tab")
                                    });
                                }
                                None => run.fail(format!("{at}: no \"{label}\" button on the Calendar tab")),
                            }
                            check_layout(ui, run, &format!("{at}-end"));
                            shot(ui, run, &format!("sweep-{at}-end"));
                            adj.set_value(0.0);
                        }
                        s.set_visible_child_name("pinned");
                        wait(300).await;
                        check_layout(ui, run, &format!("{at}-pinned"));
                        shot(ui, run, &format!("sweep-{at}-pinned"));
                        // A short window folds the month to one week: its button shows the rest.
                        let fold = || {
                            find(&win(ui), |w| w.widget_name() == "whole-month" && showing(w))
                                .and_downcast::<gtk::Button>()
                        };
                        run.check(fold().is_some() == ui.short.get(), || format!("{at}: wrong whole-month button"));
                        if let Some(b) = fold() {
                            // As a click does.
                            b.grab_focus();
                            b.emit_clicked();
                            wait(300).await;
                            let days = all(&win(ui)).iter().filter(|w| w.has_css_class("gs-day") && showing(w)).count();
                            run.check(days >= 28, || format!("{at}: only {days} days after Show the whole month"));
                            let whole = fold().and_then(|b| {
                                let (r, page) =
                                    (rect(b.upcast_ref(), &win(ui))?, b.ancestor(gtk::ScrolledWindow::static_type())?);
                                let p = rect(&page, &win(ui))?;
                                Some(r.y() >= p.y() - 1.0 && r.y() + r.height() <= p.y() + p.height() + 1.0)
                            });
                            run.check(whole == Some(true), || {
                                format!("{at}: the button that folds the month is hidden")
                            });
                            check_layout(ui, run, &format!("{at}-pinned-month"));
                            shot(ui, run, &format!("sweep-{at}-pinned-month"));
                            if let Some(b) = fold() {
                                b.emit_clicked();
                            }
                            wait(200).await;
                            let days = all(&win(ui)).iter().filter(|w| w.has_css_class("gs-day") && showing(w)).count();
                            run.check(days == 7, || format!("{at}: {days} days after Show one week"));
                        }
                        s.set_visible_child_name("calendar");
                    }
                }
            }
        }
    }
    set_text_scale(1.0);
    // Dark pictures of the main layouts.
    set_dark(true);
    for (lang, ln) in [(Lang::Fa, "fa"), (Lang::En, "en")] {
        ui.set_lang(lang);
        for (name, w, h) in [("phone", 360, 740), ("tablet-landscape", 1280, 800), ("desktop-3pane", 1600, 900)] {
            resize(ui, w, h).await;
            let at = format!("{name}-{ln}-dark");
            check_layout(ui, run, &at);
            shot(ui, run, &format!("sweep-{at}"));
        }
    }
    set_dark(false);
    longest_date(ui, run).await;
    long_names(ui, run).await;
    old_date(ui, run).await;
    one_pin(ui, run).await;
}

/// A day before 1304 has the core's sentence under its date, that a document of the time may
/// differ by a day; a day from 1304 on has none. On a phone and on a desktop, in both languages.
async fn old_date(ui: &Rc<Ui>, run: &Run) {
    let today = ui.st.borrow().today;
    let note = |ui: &Ui| {
        find(&win(ui), |w| w.widget_name() == "dateNote" && showing(w))
            .and_then(|w| w.downcast::<gtk::Label>().ok())
            .map(|l| l.text().to_string())
    };
    for (lang, ln) in [(Lang::Fa, "fa"), (Lang::En, "en")] {
        ui.set_lang(lang);
        for (name, w, h) in [("phone", 360, 740), ("tablet-landscape", 1280, 800)] {
            resize(ui, w, h).await;
            for iso in ["1921-02-21", "1906-08-05"] {
                let at = format!("{name}-{ln}-old-date-{iso}");
                let d = Day::parse_iso(iso).unwrap();
                ui.select(d);
                wait(200).await;
                let want = gahshomar_core::format::date_note(d, lang).map(str::to_string);
                let got = note(ui);
                run.check(want.is_some() && got == want, || format!("{at}: the note under the date reads {got:?}"));
                check_layout(ui, run, &at);
                shot(ui, run, &format!("sweep-{at}"));
            }
            ui.go_today();
            wait(200).await;
            let got = note(ui);
            run.check(got.is_none(), || format!("{name}-{ln}: today has a note under its date: {got:?}"));
        }
    }
    ui.select(today);
}

/// The size guide's dates, with the longest there is, 31 Ordibehesht 1405: each on one line in
/// the pinned rows at every width, in columns of their own from an ordinary window on.
async fn longest_date(ui: &Rc<Ui>, run: &Run) {
    let (before, sel) = (ui.st.borrow().pins.clone(), ui.st.borrow().sel);
    let day = Day::parse_iso("2026-05-21").unwrap();
    let pins = ["2026-05-21", "2026-12-28", "2027-01-03", "2027-01-11"].map(|d| Day::parse_iso(d).unwrap());
    ui.act(|st| {
        st.pins = pins.to_vec();
        st.select(day);
    });
    for (lang, ln) in [(Lang::Fa, "fa"), (Lang::En, "en")] {
        ui.set_lang(lang);
        for cal in [CalendarKind::Persian, CalendarKind::Gregorian] {
            ui.set_cal(cal);
            let cn = if cal == CalendarKind::Persian { "persian" } else { "gregorian" };
            for (name, w, h, dark) in [
                ("phone", 360, 740, false),
                ("narrow-max", 719, 900, true),
                ("two-min", 720, 900, false),
                ("window", 1180, 760, true),
                ("three-min", 1360, 800, false),
            ] {
                set_dark(dark);
                resize(ui, w, h).await;
                let stack = ui.parts.borrow().as_ref().and_then(|p| p.stack.clone());
                if let Some(s) = &stack {
                    s.set_visible_child_name("pinned");
                    wait(300).await;
                }
                let at = format!("longest-date-{name}-{ln}-{cn}");
                check_layout(ui, run, &at);
                shot(ui, run, &format!("sweep-{at}"));
                let row =
                    find(&win(ui), |x| x.is::<gtk::ListBoxRow>() && x.widget_name() == day.to_iso() && showing(x));
                let labels: Vec<gtk::Label> =
                    row.iter().flat_map(all).filter(showing).filter_map(|x| x.downcast().ok()).collect();
                for date in [CalendarKind::Persian, CalendarKind::Gregorian].map(|c| ui.st.borrow().ctx().long(day, c))
                {
                    let lines = labels.iter().find(|l| l.text().contains(&date)).map(|l| l.layout().line_count());
                    run.check(lines == Some(1), || format!("{at}: '{date}' takes {lines:?} lines, not one"));
                    let own = labels.iter().any(|l| l.text() == date);
                    run.check(own || w < 1180, || format!("{at}: '{date}' has no column of its own"));
                }
                if let Some(s) = &stack {
                    s.set_visible_child_name("calendar");
                }
            }
        }
    }
    set_dark(false);
    ui.set_cal(CalendarKind::Persian);
    ui.act(|st| {
        st.pins = before;
        st.select(sel);
    });
}

/// The first run's table: only today, and a line about pinning another date.
async fn one_pin(ui: &Rc<Ui>, run: &Run) {
    let today = ui.st.borrow().today;
    ui.act(|st| st.pins = vec![today]);
    for (lang, ln) in [(Lang::Fa, "fa"), (Lang::En, "en")] {
        ui.set_lang(lang);
        for (name, w, h, dark) in [
            ("phone", 360, 740, false),
            ("phone", 360, 740, true),
            ("tablet-portrait", 800, 1280, false),
            ("tablet-landscape", 1280, 800, true),
            ("desktop-3pane", 1600, 900, false),
        ] {
            set_dark(dark);
            resize(ui, w, h).await;
            let stack = ui.parts.borrow().as_ref().and_then(|p| p.stack.clone());
            if let Some(s) = &stack {
                s.set_visible_child_name("pinned");
                wait(300).await;
            }
            let at = format!("one-pin-{name}-{ln}{}", if dark { "-dark" } else { "" });
            let line = || {
                let text = t(&ui.st.borrow()).one_pin;
                find(&win(ui), |w| w.downcast_ref::<gtk::Label>().is_some_and(|l| l.label() == text) && showing(w))
            };
            run.check(line().is_some(), || format!("{at}: no line under the only pinned date"));
            check_layout(ui, run, &at);
            shot(ui, run, &format!("sweep-{at}"));
            ui.act(|st| st.pins.push(today.add_days_clamped(10)));
            wait(300).await;
            run.check(line().is_none(), || format!("{at}: the line stays under two dates"));
            ui.act(|st| st.pins.truncate(1));
            if let Some(s) = &stack {
                s.set_visible_child_name("calendar");
            }
        }
    }
    set_dark(false);
}

/// Two long event names on one pinned day, one of them in two languages: they wrap at
/// every size.
async fn long_names(ui: &Rc<Ui>, run: &Run) {
    const NAMES: [&str; 2] = [
        "Grandmother and Grandfather's wedding anniversary",
        "سالگرد ازدواج پدربزرگ و مادربزرگ (their golden wedding)",
    ];
    let day = {
        let st = ui.st.borrow();
        let Some(mut e) = st.book.events().iter().find(|e| e.id == "sara").cloned() else {
            return run.fail("the test data has no event 'sara'".into());
        };
        let (today, day) = (st.today, st.today.add_days_clamped(4));
        drop(st);
        ui.act(|st| {
            for name in NAMES {
                e.title = name.into();
                run.check(st.book.upsert(e.clone(), today).is_ok(), || format!("'{name}' was not saved"));
                e.id = "long".into();
            }
            st.pins.insert(0, day);
        });
        day
    };
    for (lang, ln) in [(Lang::Fa, "fa"), (Lang::En, "en")] {
        ui.set_lang(lang);
        for (scale, sn) in [(1.0, "1x"), (1.25, "large")] {
            set_text_scale(scale);
            for (name, w, h) in SIZES {
                resize(ui, *w, *h).await;
                let at = format!("{name}-{ln}-{sn}-long");
                let stack = if ui.mode.get() == Mode::Narrow {
                    ui.parts.borrow().as_ref().and_then(|p| p.stack.clone())
                } else {
                    None
                };
                if let Some(s) = &stack {
                    s.set_visible_child_name("pinned");
                    wait(300).await;
                }
                check_layout(ui, run, &at);
                let row =
                    find(&win(ui), |w| w.is::<gtk::ListBoxRow>() && w.widget_name() == day.to_iso() && showing(w));
                let tx = row.map(|r| texts(&r)).unwrap_or_default();
                run.check(NAMES.iter().all(|n| tx.contains(n)), || format!("{at}: the pinned day lacks a name: {tx}"));
                shot(ui, run, &format!("sweep-{at}"));
                if let Some(s) = &stack {
                    s.set_visible_child_name("calendar");
                }
            }
        }
    }
    set_text_scale(1.0);
}

// ---- the flows ----

/// One step of a flow: says what it does, waits so a viewer can follow, then checks.
async fn step(ui: &Ui, run: &Run, n: &mut u32, name: &str, pause: u64) {
    *n += 1;
    println!("STEP {n:02} {name}");
    // Dialogs slide in: wait for that even in fast runs.
    wait(pause.max(600)).await;
    check_layout(ui, run, &format!("flow {name}"));
    // The whole screen: popovers and dialogs are windows of their own.
    screen_shot_pad(ui, run, &format!("flow-{n:02}-{name}"), 240);
}

fn win(ui: &Ui) -> gtk::Widget {
    ui.win.clone().upcast()
}

fn click_day(ui: &Ui, run: &Run, d: Day) {
    match find(&win(ui), |w| w.is::<gtk::Button>() && w.widget_name() == d.to_iso()) {
        Some(b) => b.downcast::<gtk::Button>().unwrap().emit_clicked(),
        None => run.fail(format!("no day button for {}", d.to_iso())),
    }
}

fn act(ui: &Ui, name: &str) {
    if let Some(app) = ui.win.application() {
        app.activate_action(name, None);
    }
}

/// The dialog on screen, if any.
fn dialog(ui: &Ui) -> Option<adw::Dialog> {
    ui.win.visible_dialog()
}

fn dialog_button(ui: &Ui, run: &Run, label: &str) -> Option<gtk::Button> {
    let d = dialog(ui)?;
    let b = button_labelled(&d.upcast(), label);
    if b.is_none() {
        run.fail(format!("no '{label}' button in the dialog"));
    }
    b
}

/// Opens a drop-down twice, then in dark with room for few rows: the chosen row is in view each time.
async fn opens_at_selected(ui: &Rc<Ui>, run: &Run, n: &mut u32, dd: &gtk::DropDown, name: &str, p: u64) {
    let pop = dd.last_child().and_downcast::<gtk::Popover>().unwrap();
    let filming = std::env::var("GAHSHOMAR_TEST_FILM").is_ok();
    for time in ["first", "second", "low-dark"] {
        let low = time == "low-dark";
        // Not while filming: the film would flash dark.
        if low && filming {
            break;
        }
        let scroller = crate::grid::list_view(pop.upcast_ref())
            .and_then(|list| list.ancestor(gtk::ScrolledWindow::static_type()))
            .and_downcast::<gtk::ScrolledWindow>();
        let height = scroller.as_ref().map_or(-1, |s| s.max_content_height());
        if low {
            set_dark(true);
            scroller.iter().for_each(|s| s.set_max_content_height(110));
        }
        wait(200).await;
        dd.emit_by_name::<()>("activate", &[]);
        wait(400).await;
        let text = dd.selected_item().and_downcast::<gtk::StringObject>().map(|s| s.string()).unwrap_or_default();
        let seen = crate::grid::list_view(pop.upcast_ref()).is_some_and(|list| {
            let port = list.parent().unwrap();
            find(list.upcast_ref(), |w| w.downcast_ref::<gtk::Label>().is_some_and(|l| l.text() == text))
                .and_then(|l| rect(&l, &port))
                .is_some_and(|r| r.y() >= 0.0 && r.y() + r.height() <= port.height() as f32)
        });
        run.check(seen, || format!("{name}: the list does not show {text} when it opens ({time})"));
        step(ui, run, n, &format!("{name}-{time}"), p).await;
        pop.popdown();
        wait(200).await;
        if low {
            scroller.iter().for_each(|s| s.set_max_content_height(height));
            set_dark(false);
        }
    }
}

async fn flows(ui: &Rc<Ui>, run: &Run) {
    let mut n = 0;
    let today = ui.st.borrow().today;
    let slow = std::env::var("GAHSHOMAR_TEST_FAST").is_err();
    let p = if slow { 1100 } else { 250 };
    for (lang, ln) in [(Lang::En, "en"), (Lang::Fa, "fa")] {
        ui.set_lang(lang);
        set_dark(false);
        resize(ui, 1280, 800).await;
        let tt = t(&ui.st.borrow());
        step(ui, run, &mut n, &format!("{ln}-start"), p).await;

        // Pick a day: the side column follows.
        let d = today.add_days_clamped(5);
        click_day(ui, run, d);
        run.check(ui.st.borrow().sel == d, || "clicking a day did not select it".into());
        step(ui, run, &mut n, &format!("{ln}-pick-day"), p).await;

        // Next month, previous month, Today.
        let m0 = ui.st.borrow().view;
        act(ui, "next-month");
        run.check(ui.st.borrow().view == m0.next().unwrap(), || "next month did not move".into());
        step(ui, run, &mut n, &format!("{ln}-next-month"), p).await;
        act(ui, "prev-month");
        act(ui, "prev-month");
        step(ui, run, &mut n, &format!("{ln}-prev-month"), p).await;
        act(ui, "today");
        run.check(ui.st.borrow().sel == today, || "Today did not go back".into());

        // Month from the 3x4 grid.
        let c =
            ui.parts.borrow().as_ref().map(|p| {
                (p.controls[0].month_btn.clone(), p.controls[0].gregorian.clone(), p.controls[0].persian.clone())
            });
        let Some((month_btn, greg, pers)) = c else { return run.fail("no controls".into()) };
        month_btn.popup();
        step(ui, run, &mut n, &format!("{ln}-month-grid"), p).await;
        let pop = month_btn.popover().unwrap();
        popover_inside(ui, run, &pop, &format!("{ln} month grid"));
        let target = {
            let st = ui.st.borrow();
            st.ctx().month_name(st.view.calendar, 1).to_string()
        };
        match button_labelled(&pop.clone().upcast(), &target) {
            Some(b) => b.emit_clicked(),
            None => run.fail(format!("month grid lacks {target}")),
        }
        run.check(ui.st.borrow().view.month == 1, || "month grid did not pick the month".into());
        wait(p.max(600)).await;
        screen_shot(ui, run, &format!("flow-{n:02}-{ln}-month-picked"));

        // The selected day in the other calendar is the date alone, without the calendar's name.
        let alt = find(&win(ui), |w| w.widget_name() == "altDate").map(|w| texts(&w));
        let want = {
            let st = ui.st.borrow();
            st.ctx().long(st.sel, st.cal().other())
        };
        run.check(alt.as_ref() == Some(&want), || format!("{ln}: the other date reads {alt:?}, not {want}"));

        // The list of years opens at the year on screen, also a second time.
        let year_dd = ui.parts.borrow().as_ref().map(|p| p.controls[0].year_dd.clone()).unwrap();
        opens_at_selected(ui, run, &mut n, &year_dd, &format!("{ln}-years"), p).await;

        // The other calendar and back.
        let own = ui.st.borrow().cal();
        let (there, back) = if own == CalendarKind::Gregorian { (&pers, &greg) } else { (&greg, &pers) };
        there.set_active(true);
        run.check(ui.st.borrow().cal() != own, || "the calendar switch did nothing".into());
        step(ui, run, &mut n, &format!("{ln}-other-calendar"), p).await;
        back.set_active(true);
        run.check(ui.st.borrow().cal() == own, || "the calendar did not switch back".into());
        act(ui, "today");

        // Pin the selected day and one more.
        let d = today.add_days_clamped(if lang == Lang::Fa { 13 } else { 12 });
        ui.select(d);
        act(ui, "pin");
        run.check(ui.st.borrow().pins.contains(&d), || "Pin did not pin the day".into());
        step(ui, run, &mut n, &format!("{ln}-pinned"), p).await;

        // A new yearly event.
        act(ui, "new-event");
        wait(p / 2).await;
        let title = if lang == Lang::Fa { "تولد مادر" } else { "Mum's birthday" };
        match dialog(ui).and_then(|d| find(&d.upcast(), |w| w.is::<adw::EntryRow>())) {
            Some(e) => e.downcast::<adw::EntryRow>().unwrap().set_text(title),
            None => run.fail("no title field in the editor".into()),
        }
        step(ui, run, &mut n, &format!("{ln}-new-event"), p).await;
        // The list of its days opens at the day chosen, here a late one.
        let day_dd = dialog(ui).and_then(|d| find(&d.upcast(), |w| w.is::<gtk::DropDown>() && w.is_mapped()));
        match day_dd.and_downcast::<gtk::DropDown>() {
            Some(dd) => {
                let was = dd.selected();
                dd.set_selected(24);
                opens_at_selected(ui, run, &mut n, &dd, &format!("{ln}-event-days"), p).await;
                dd.set_selected(was);
            }
            None => run.fail("no day list in the editor".into()),
        }
        // Its month comes from a 3x4 grid too.
        let mb = dialog(ui).and_then(|d| find(&d.upcast(), |w| w.has_css_class("gs-edit-month")));
        let want = {
            let st = ui.st.borrow();
            st.ctx().month_name(CalendarKind::Persian, 11).to_string()
        };
        match mb.and_downcast::<gtk::MenuButton>() {
            Some(mb) => {
                mb.popup();
                step(ui, run, &mut n, &format!("{ln}-event-month-grid"), p).await;
                if let Some(pop) = mb.popover() {
                    popover_inside(ui, run, &pop, &format!("{ln} editor's month grid"));
                }
                match mb.popover().and_then(|pop| button_labelled(&pop.upcast(), &want)) {
                    Some(b) => b.emit_clicked(),
                    None => run.fail(format!("the editor's month grid lacks {want}")),
                }
                run.check(mb.label().is_some_and(|l| l == want), || "the editor's month did not change".into());
            }
            None => run.fail("no month button in the editor".into()),
        }
        if let Some(b) = dialog_button(ui, run, tt.save) {
            b.emit_clicked();
        }
        wait(300).await;
        let id = ui.st.borrow().book.events().iter().find(|e| e.title == title).map(|e| e.id.clone());
        run.check(id.is_some(), || "saved event is not in the book".into());
        run.check(ui.st.borrow().book.events().iter().any(|e| e.title == title && e.month == 11), || {
            "the event was not saved in the month picked from the grid".into()
        });
        run.check(dialog(ui).is_none(), || "editor stayed open".into());
        step(ui, run, &mut n, &format!("{ln}-event-saved"), p).await;

        // Open it again from the day's list, then delete it.
        if let Some(id) = id {
            match find(&win(ui), |w| w.is::<gtk::ListBoxRow>() && w.widget_name() == format!("event:{id}")) {
                Some(r) => {
                    r.downcast::<gtk::ListBoxRow>().unwrap().emit_activate();
                    wait(p).await;
                    run.check(dialog(ui).is_some(), || "event row did not open the editor".into());
                    // With the year it began, the editor says how many years it is.
                    let root = dialog(ui).map(|d| d.upcast::<gtk::Widget>());
                    let year = root.as_ref().and_then(|d| {
                        find(d, |w| {
                            w.downcast_ref::<gtk::Entry>()
                                .is_some_and(|e| e.placeholder_text().as_deref() == Some(tt.year_p))
                        })
                    });
                    if let Some(e) = year.and_downcast::<gtk::Entry>() {
                        e.set_text("1371");
                    }
                    wait(200).await;
                    let years = if lang == Lang::Fa { "۳۴ سال" } else { "34 years" };
                    let says = root.is_some_and(|d| {
                        find(&d, |w| w.downcast_ref::<gtk::Label>().is_some_and(|l| l.text().contains(years))).is_some()
                    });
                    run.check(says, || format!("the editor does not say '{years}'"));
                    step(ui, run, &mut n, &format!("{ln}-edit-event"), p / 2).await;
                    if let Some(b) = dialog_button(ui, run, tt.del) {
                        b.emit_clicked();
                    }
                    wait(300).await;
                    run.check(!ui.st.borrow().book.events().iter().any(|e| e.id == id), || {
                        "delete did not remove the event".into()
                    });
                }
                None => run.fail("the new event is not in the day's list".into()),
            }
        }

        // Add to My Calendar (the export), then close it.
        act(ui, "export");
        step(ui, run, &mut n, &format!("{ln}-export"), p).await;
        if std::env::var("GAHSHOMAR_TEST_FILM").is_err() {
            set_dark(true);
            wait(400).await;
            step(ui, run, &mut n, &format!("{ln}-export-dark"), p).await;
            set_dark(false);
            wait(200).await;
        }
        run.check(dialog(ui).is_some(), || "export did not open".into());
        if let Some(d) = dialog(ui) {
            d.close();
        }
        wait(300).await;

        // Settings: occasions off and on again, then the panel style.
        act(ui, "preferences");
        step(ui, run, &mut n, &format!("{ln}-settings"), p).await;
        let occ = dialog(ui).and_then(|d| find(&d.upcast(), |w| w.downcast_ref::<adw::SwitchRow>().is_some()));
        match occ.and_downcast::<adw::SwitchRow>() {
            Some(s) => {
                s.set_active(false);
                wait(300).await;
                run.check(!ui.st.borrow().prefs.occasions, || "occasions switch did nothing".into());
                s.set_active(true);
            }
            None => run.fail("no occasions switch".into()),
        }
        // Week starts on: the choices open in week order (Saturday, Sunday, Monday).
        let week = dialog(ui).and_then(|d| {
            find(&d.upcast(), |w| w.downcast_ref::<adw::ComboRow>().is_some_and(|c| c.title() == tt.week))
        });
        match week.and_downcast::<adw::ComboRow>() {
            Some(c) => {
                let items: Vec<String> = c
                    .model()
                    .and_downcast::<gtk::StringList>()
                    .map(|m| (0..m.n_items()).filter_map(|i| m.string(i)).map(|s| s.to_string()).collect())
                    .unwrap_or_default();
                run.check(items.iter().eq(tt.wk.iter()), || {
                    format!("week-start choices are {items:?}, not {:?}", tt.wk)
                });
                adw::prelude::ActionRowExt::activate(&c);
                wait(600).await;
                screen_shot(ui, run, &format!("settings-week-open-{ln}-light"));
                // Not while filming: the film would flash dark.
                if std::env::var("GAHSHOMAR_TEST_FILM").is_err() {
                    set_dark(true);
                    wait(400).await;
                    screen_shot(ui, run, &format!("settings-week-open-{ln}-dark"));
                    set_dark(false);
                }
                for p in popovers(&c.clone().upcast()) {
                    p.popdown();
                }
                wait(300).await;
            }
            None => run.fail("no week-start row".into()),
        }
        if let Some(d) = dialog(ui) {
            d.close();
        }
        wait(300).await;
    }

    // Wide window: three panes. Narrow: Calendar and Pinned views.
    resize(ui, 1600, 900).await;
    run.check(ui.mode.get() == Mode::Three, || "1600 px is not three panes".into());
    step(ui, run, &mut n, "fa-three-panes", p).await;
    resize(ui, 360, 740).await;
    run.check(ui.mode.get() == Mode::Narrow, || "360 px is not the phone layout".into());
    step(ui, run, &mut n, "fa-phone", p).await;
    let stack = ui.parts.borrow().as_ref().and_then(|p| p.stack.clone());
    if let Some(s) = stack {
        s.set_visible_child_name("pinned");
        step(ui, run, &mut n, "fa-phone-pinned", p).await;
        let pins0 = ui.st.borrow().pins.len();
        let d = today.add_days_clamped(3);
        click_day(ui, run, d);
        run.check(ui.st.borrow().pins.len() != pins0, || "tapping a day in Pinned did not pin it".into());
        step(ui, run, &mut n, "fa-phone-tap-to-pin", p).await;
        // Pinned days are not marked: only today and the selected day are, as in Calendar.
        let sel = ui.st.borrow().sel;
        let marked: Vec<String> = all(s.visible_child().as_ref().unwrap())
            .into_iter()
            .filter(|w| w.has_css_class("gs-day"))
            .filter(|w| find(w, |n| ["selected", "today-selected"].iter().any(|c| n.has_css_class(c))).is_some())
            .map(|w| w.widget_name().to_string())
            .collect();
        run.check(d != sel && marked == [sel.to_iso()], || {
            format!("days marked in Pinned: {marked:?}, not only the selected {}", sel.to_iso())
        });
        // Its pictures, drawn by the app itself. Not while filming: the film would flash dark.
        if std::env::var("GAHSHOMAR_TEST_FILM").is_err() {
            for (lang, ln) in [(Lang::Fa, "fa"), (Lang::En, "en")] {
                ui.set_lang(lang);
                if let Some(s) = ui.parts.borrow().as_ref().and_then(|p| p.stack.clone()) {
                    s.set_visible_child_name("pinned");
                }
                for (dark, look) in [(false, "light"), (true, "dark")] {
                    set_dark(dark);
                    wait(400).await;
                    shot(ui, run, &format!("phone-pinned-unmarked-{ln}-{look}"));
                }
                set_dark(false);
            }
        }
        if let Some(s) = ui.parts.borrow().as_ref().and_then(|p| p.stack.clone()) {
            s.set_visible_child_name("calendar");
        }
    }
}

/// The tour, step by step, in English on a laptop window and Persian on a phone.
async fn tour(ui: &Rc<Ui>, run: &Run) {
    let p = if std::env::var("GAHSHOMAR_TEST_FAST").is_err() { 1100 } else { 250 };
    for (lang, ln, w, h) in [(Lang::En, "en", 1280, 800), (Lang::Fa, "fa", 360, 740)] {
        ui.set_lang(lang);
        resize(ui, w, h).await;
        println!("TOUR {ln} start");
        crate::tour::start(ui);
        let tt = t(&ui.st.borrow());
        let mut shown = 0;
        for i in 0..20 {
            wait(p).await;
            let Some((id, card, anchor)) = crate::tour::current() else { break };
            shown += 1;
            run.check(anchor.is_mapped(), || format!("tour step {id} points at nothing on screen"));
            run.check(Some(&anchor) == crate::tour::target(ui, id).as_ref(), || {
                format!("tour step {id} points at the wrong control")
            });
            let (wh, ww) = (ui.win.height() as f32, ui.win.width() as f32);
            let t = rect(&anchor, &win(ui));
            let on_screen = t.as_ref().is_some_and(|r| r.y() >= -1.0 && r.y() + r.height().min(40.0) <= wh + 1.0);
            run.check(on_screen, || format!("{ln}: tour step {id} points at a control scrolled out of sight"));
            // The ring around a control: 4 px off it, 3 px wide. A whole pane may reach the edge.
            let ring_whole = |r: &graphene::Rect| r.width() > ww * 0.5 || r.x() >= 5.5 && r.x() + r.width() <= ww - 5.5;
            run.check(t.as_ref().is_some_and(ring_whole), || {
                format!("{ln}: the window's edge cuts the ring of tour step {id}: {t:?}")
            });
            let c = rect(&card.clone().upcast(), &win(ui));
            let inside = c
                .as_ref()
                .is_some_and(|c| c.x() >= 0.0 && c.y() >= 0.0 && c.x() + c.width() <= ww && c.y() + c.height() <= wh);
            run.check(inside, || format!("{ln}: tour card for {id} is not inside the window: {c:?}"));
            // The card must not hide its control, unless the control fills most of the window.
            if let (Some(c), Some(t)) = (c, t) {
                let small = t.height() < wh * 0.45 && t.width() < ww * 0.6 || t.width() < ww * 0.45;
                run.check(!small || c.intersection(&t).is_none(), || {
                    format!("{ln}: tour card covers the control it is about ({id})")
                });
            }
            screen_shot(ui, run, &format!("tour-{ln}-{:02}-{id}", i + 1));
            let next = button_labelled(&card.clone().upcast(), tt.tour_next)
                .or_else(|| button_labelled(&card.clone().upcast(), tt.tour_done));
            match next {
                Some(b) => b.emit_clicked(),
                None => {
                    run.fail(format!("tour step {id} has no Next"));
                    break;
                }
            }
        }
        let want = tt.tour.iter().filter(|(id, _, _)| !(ui.mode.get() == Mode::Narrow && *id == "day")).count();
        run.check(shown == want, || format!("{ln}: tour showed {shown} of {want} steps"));
        run.check(ui.st.borrow().prefs.tour_seen, || "finishing the tour did not mark it seen".into());
    }
}

// ---- where the divider is, for the drag test ----

/// Prints where the divider of the two panes is and how wide the side column is, on screen
/// and in the settings: `PANES handle=<x> y=<y> side=<width> saved=<width>`, the place from
/// the X window's corner. The window keeps the size it opens with, as for a user.
async fn panes(ui: &Rc<Ui>, run: &Run) {
    wait(700).await;
    let Some(p) = find(&win(ui), |w| w.is::<gtk::Paned>()).and_downcast::<gtk::Paned>() else {
        return run.fail(format!("no divider: the window is {} wide, not two panes", ui.win.width()));
    };
    let at = p.compute_point(&ui.win, &graphene::Point::new(p.position() as f32, p.height() as f32 / 2.0));
    let Some(at) = at else { return run.fail("the divider has no place in the window".into()) };
    let (m, side, saved) = (margin(ui), p.width() - p.position(), ui.st.borrow().prefs.side);
    println!("PANES handle={} y={} side={side} saved={saved}", at.x().round() as i32 + m, at.y().round() as i32 + m);
    run.check(side == saved, || format!("the side column is {side} wide, the settings say {saved}"));
    screen_shot(ui, run, &format!("panes-{side}"));
}

// ---- the new day, for the test that moves the clock ----

/// Prints `DAY {"date", "mark", "left"}` whenever one of them is another on screen: the selected day's date,
/// the day marked as today in the month, and the days left to the event `n1`. Read from the widgets: what
/// the app knows but does not draw does not count.
async fn new_day(ui: &Ui) {
    let mut seen = String::new();
    loop {
        let w = win(ui);
        let label = |root: &gtk::Widget, f: &dyn Fn(&gtk::Widget) -> bool| {
            find(root, f).and_downcast::<gtk::Label>().map(|l| l.text().to_string())
        };
        let day = |b: &gtk::Widget| b.is::<gtk::Button>() && Day::parse_iso(&b.widget_name()).is_ok();
        let mark = find(&w, |b| day(b) && find(b, |n| n.has_css_class("today")).is_some());
        let left =
            find(&w, |r| r.widget_name() == "event:n1").and_then(|r| label(&r, &|l| l.has_css_class("gs-countdown")));
        let now = serde_json::json!({
            "date": label(&w, &|l| l.widget_name() == "big"),
            "mark": mark.map(|b| b.widget_name().to_string()),
            "left": left,
        })
        .to_string();
        if now != seen {
            println!("DAY {now}");
            seen = now;
        }
        wait(300).await;
    }
}

// ---- the restart test: what the user entered is there when the app opens again ----

/// The title of the event `restart_change` adds, and the new title of the one it edits.
const ADDED: &str = "Mum's birthday";
const EDITED: &str = "تولد سارا جان";

/// The pinned dates after `restart_change`, in order: neither the starting ones nor sorted.
fn restart_pins(today: Day) -> Vec<Day> {
    vec![today.add_days_clamped(12), today.add_days_clamped(-400), today.add_days_clamped(5)]
}

/// The settings after `restart_change`: every one differs from what the app starts with.
fn restart_prefs() -> gahshomar_linux::Prefs {
    gahshomar_linux::Prefs {
        lang: Lang::Fa,
        cal: CalendarKind::Gregorian,
        week_start: gahshomar_core::Weekday::Sunday,
        month_names: gahshomar_core::MonthNames::Afghan,
        occasions: false,
        tour_seen: true,
        side: 400,
        month3: 520,
        side3: 380,
        panel_style: gahshomar_linux::panel::PanelStyle::Numeric,
    }
}

fn dialog_row<T: IsA<gtk::Widget> + IsA<adw::PreferencesRow>>(ui: &Ui, run: &Run, title: &str) -> Option<T> {
    let row = dialog(ui).and_then(|d| {
        find(&d.upcast(), |w| {
            w.downcast_ref::<T>().is_some_and(|r| r.upcast_ref::<adw::PreferencesRow>().title() == title)
        })
    });
    if row.is_none() {
        run.fail(format!("no '{title}' row in the dialog"));
    }
    row.and_downcast()
}

/// Opens an event from the day's list, renames it when asked, and presses Save or Delete.
async fn change_event(ui: &Rc<Ui>, run: &Run, id: &str, title: Option<&str>) {
    let row = find(&win(ui), |w| w.is::<gtk::ListBoxRow>() && w.widget_name() == format!("event:{id}"));
    let Some(row) = row.and_downcast::<gtk::ListBoxRow>() else {
        return run.fail(format!("event {id} is not in the list"));
    };
    row.emit_activate();
    wait(400).await;
    let tt = t(&ui.st.borrow());
    if let Some(title) = title {
        match dialog(ui).and_then(|d| find(&d.upcast(), |w| w.is::<adw::EntryRow>())) {
            Some(e) => e.downcast::<adw::EntryRow>().unwrap().set_text(title),
            None => run.fail("no title field in the editor".into()),
        }
    }
    if let Some(b) = dialog_button(ui, run, if title.is_some() { tt.save } else { tt.del }) {
        b.emit_clicked();
    }
    wait(400).await;
}

/// Changes the pinned dates, the events and every setting through the app's own controls.
async fn restart_change(ui: &Rc<Ui>, run: &Run) {
    let today = ui.st.borrow().today;
    resize(ui, 1280, 800).await;

    // Events: add one, rename one, delete one.
    act(ui, "new-event");
    wait(400).await;
    match dialog(ui).and_then(|d| find(&d.upcast(), |w| w.is::<adw::EntryRow>())) {
        Some(e) => e.downcast::<adw::EntryRow>().unwrap().set_text(ADDED),
        None => run.fail("no title field in the editor".into()),
    }
    let save = t(&ui.st.borrow()).save;
    if let Some(b) = dialog_button(ui, run, save) {
        b.emit_clicked();
    }
    wait(400).await;
    change_event(ui, run, "sara", Some(EDITED)).await;
    change_event(ui, run, "wed", None).await;

    // Pins: add three, unpin the one the app starts with, then move the last one up.
    for d in [today.add_days_clamped(-400), today.add_days_clamped(5), today.add_days_clamped(12)] {
        ui.select(d);
        act(ui, "pin");
    }
    run.check(ui.st.borrow().pins.first() == Some(&today) && ui.st.borrow().pins.len() == 4, || {
        "the app does not start with only today pinned".into()
    });
    ui.select(today);
    act(ui, "pin");
    ui.act(|st| gahshomar_core::pins::move_pin(&mut st.pins, 2, 0));

    // Settings: the language first (it brings its own calendar and week), then the rest.
    ui.set_lang(Lang::Fa);
    wait(400).await;
    let want = restart_prefs();
    act(ui, "preferences");
    wait(400).await;
    let tt = t(&ui.st.borrow());
    if let Some(r) = dialog_row::<adw::ComboRow>(ui, run, tt.week) {
        r.set_selected(1);
    }
    if let Some(r) = dialog_row::<adw::ComboRow>(ui, run, tt.names) {
        r.set_selected(1);
    }
    if let Some(r) = dialog_row::<adw::SwitchRow>(ui, run, tt.occasions) {
        r.set_active(false);
    }
    if let Some(r) = dialog_row::<adw::ComboRow>(ui, run, tt.panel_style) {
        let i = gahshomar_linux::panel::PanelStyle::ALL.iter().position(|s| *s == want.panel_style);
        r.set_selected(i.unwrap_or(0) as u32);
    }
    if let Some(d) = dialog(ui) {
        d.close();
    }
    wait(400).await;
    let greg = ui.parts.borrow().as_ref().map(|p| p.controls[0].gregorian.clone());
    if let Some(g) = greg {
        g.set_active(true);
    }
    // What dragging the dividers saves.
    ui.act(|st| (st.prefs.side, st.prefs.month3, st.prefs.side3) = (want.side, want.month3, want.side3));
    check_restart_state(ui, run, "before the app is killed");
}

fn check_restart_state(ui: &Ui, run: &Run, when: &str) {
    let st = ui.st.borrow();
    let isos = |v: &[Day]| v.iter().map(|d| d.to_iso()).collect::<Vec<_>>().join(", ");
    let want = restart_pins(st.today);
    run.check(st.pins == want, || format!("{when}: pinned dates are [{}], not [{}]", isos(&st.pins), isos(&want)));
    let mut titles: Vec<&str> = st.book.events().iter().map(|e| e.title.as_str()).collect();
    titles.sort_unstable();
    let mut events = [ADDED, EDITED, "Dad's birthday"];
    events.sort_unstable();
    run.check(titles == events, || format!("{when}: events are {titles:?}, not {events:?}"));
    run.check(st.prefs == restart_prefs(), || {
        format!("{when}: settings are {:?}, not {:?}", st.prefs, restart_prefs())
    });
    run.check(st.view.calendar == CalendarKind::Gregorian, || format!("{when}: the month is not Gregorian"));
}

/// After the kill: everything is there, on screen too. Then empties the table and closes normally.
async fn restart_check(ui: &Rc<Ui>, run: &Run) {
    resize(ui, 1280, 800).await;
    check_restart_state(ui, run, "after the app was killed and opened again");
    let rows: Vec<String> = ui.st.borrow().pins.iter().map(|d| d.to_iso()).collect();
    let shown: Vec<String> = all(&win(ui))
        .into_iter()
        .filter(|w| w.is::<gtk::ListBoxRow>() && w.is_mapped() && rows.contains(&w.widget_name().to_string()))
        .map(|w| w.widget_name().to_string())
        .collect();
    run.check(shown == rows, || format!("the table shows {shown:?}, not {rows:?}"));
    shot(ui, run, "restart-kept");
    let clear = t(&ui.st.borrow()).clear;
    match button_labelled(&win(ui), clear) {
        Some(b) => b.emit_clicked(),
        None => run.fail("no Clear All button".into()),
    }
    ui.win.close();
}

/// After the table was emptied: it is still empty (the starting dates do not come back).
async fn restart_empty(ui: &Rc<Ui>, run: &Run) {
    let n = ui.st.borrow().pins.len();
    run.check(n == 0, || format!("{n} pinned dates came back after Clear All"));
    let n = ui.st.borrow().book.events().len();
    run.check(n == 3, || format!("{n} events, not 3"));
    shot(ui, run, "restart-empty");
}
