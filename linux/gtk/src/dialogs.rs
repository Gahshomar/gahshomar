//! The yearly event editor, Add to My Calendar (.ics), Settings and About.

use adw::prelude::*;
use gahshomar_core::day::max_month_length;
use gahshomar_core::events::{EventProblem, ALARMS};
use gahshomar_core::format::{localize_digits, normalize_digits, years_text};
use gahshomar_core::ics::{export_ics, IcsOptions, DEFAULT_EXPORT_YEARS, EXPORT_YEARS};
use gahshomar_core::{CalendarKind, Lang, MonthNames, YearlyEvent};
use gahshomar_linux::panel::{panel_text, PanelStyle};
use gahshomar_linux::prefs::WEEK_STARTS;

use crate::ui::{t, Ui};

fn new_id() -> String {
    let ms = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_millis()).unwrap_or(0);
    let mut n = ms;
    let mut s = String::new();
    while n > 0 {
        let d = (n % 36) as u32;
        s.insert(0, char::from_digit(d, 36).unwrap());
        n /= 36;
    }
    format!("e{s}")
}

/// A 1-based day or month from a drop-down's position; `or` when nothing is selected.
fn pick(selected: u32, max: u8, or: u8) -> u8 {
    if selected == gtk::INVALID_LIST_POSITION {
        or
    } else {
        (selected.min(max as u32 - 1) + 1) as u8
    }
}

pub fn new_event(ui: &Ui) {
    let p = ui.st.borrow().sel.persian();
    let ev = YearlyEvent {
        id: new_id(),
        title: String::new(),
        title_en: None,
        calendar: CalendarKind::Persian,
        month: p.month,
        // A yearly event is on a day of today's calendar: 32 Khordad 1302 starts one on 31 Khordad.
        day: p.day.min(max_month_length(CalendarKind::Persian, p.month)),
        year: None,
        alarm: 1,
        note: String::new(),
        sample: false,
    };
    edit_event(ui, ev, true);
}

fn dialog_shell(title: &str, content: &impl IsA<gtk::Widget>, width: i32) -> (adw::Dialog, adw::HeaderBar) {
    let d = adw::Dialog::builder().title(title).content_width(width).build();
    let tv = adw::ToolbarView::new();
    let hb = adw::HeaderBar::new();
    tv.add_top_bar(&hb);
    let scroll = gtk::ScrolledWindow::builder()
        .hscrollbar_policy(gtk::PolicyType::Never)
        .propagate_natural_height(true)
        .child(content)
        .build();
    tv.set_content(Some(&scroll));
    d.set_child(Some(&tv));
    (d, hb)
}

fn body_box() -> gtk::Box {
    let b = gtk::Box::new(gtk::Orientation::Vertical, 12);
    b.set_margin_start(16);
    b.set_margin_end(16);
    b.set_margin_top(6);
    b.set_margin_bottom(20);
    b
}

fn note(text: &str) -> gtk::Label {
    let l = gtk::Label::builder().label(text).wrap(true).xalign(0.0).build();
    l.add_css_class("dim-label");
    l.add_css_class("caption");
    l
}

/// The yearly event editor. New events repeat on a Persian date; one restored from a
/// backup may be on a Gregorian date and keeps it.
pub fn edit_event(ui: &Ui, ev: YearlyEvent, is_new: bool) {
    let st = ui.st.borrow();
    let tt = t(&st);
    let ctx = st.ctx();
    let today = st.today;
    let cal = ev.calendar;
    let body = body_box();
    let g1 = adw::PreferencesGroup::new();
    let title = adw::EntryRow::builder()
        .title(tt.title)
        .text(if is_new { String::new() } else { ev.display_title(ctx.lang).to_string() })
        .build();
    g1.add(&title);
    body.append(&g1);
    let err = gtk::Label::builder().xalign(0.0).wrap(true).visible(false).build();
    err.add_css_class("error");
    body.append(&err);
    // Day, month and the optional start year.
    let g2 = adw::PreferencesGroup::builder().title(tt.date_l).build();
    let row = gtk::Box::new(gtk::Orientation::Horizontal, 8);
    row.set_margin_top(10);
    row.set_margin_bottom(10);
    row.set_margin_start(10);
    row.set_margin_end(10);
    let days = gtk::StringList::new(&[]);
    let day_dd = gtk::DropDown::builder().model(&days).build();
    crate::grid::open_at_selected(&day_dd);
    day_dd.update_property(&[gtk::accessible::Property::Label("Day")]);
    let months: Vec<String> = (1..=12).map(|m| ctx.month_name(cal, m).to_string()).collect();
    let mrefs: Vec<&str> = months.iter().map(String::as_str).collect();
    let month_dd = gtk::DropDown::from_strings(&mrefs);
    month_dd.set_selected(ev.month as u32 - 1);
    month_dd.set_hexpand(true);
    // The month is picked from a 3x4 grid, as everywhere else (never a long list); the
    // drop-down only keeps the choice and is not shown.
    let month_grid = gtk::Grid::builder()
        .row_spacing(4)
        .column_spacing(4)
        .column_homogeneous(true)
        .margin_start(6)
        .margin_end(6)
        .margin_top(6)
        .margin_bottom(6)
        .build();
    let month_pop = gtk::Popover::builder().child(&month_grid).build();
    let month_btn = gtk::MenuButton::builder()
        .popover(&month_pop)
        .always_show_arrow(true)
        .label(months[ev.month as usize - 1].as_str())
        .hexpand(true)
        .tooltip_text(tt.month)
        .build();
    month_btn.add_css_class("gs-edit-month");
    crate::grid::keep_inside(&month_pop, &month_btn);
    month_btn.update_property(&[gtk::accessible::Property::Label(tt.month)]);
    let month_buttons: Vec<gtk::Button> = (0..12u32)
        .map(|i| {
            let b = gtk::Button::builder().label(months[i as usize].as_str()).build();
            b.set_width_request(96);
            let (dd, pop) = (month_dd.clone(), month_pop.clone());
            b.connect_clicked(move |_| {
                pop.popdown();
                dd.set_selected(i);
            });
            month_grid.attach(&b, (i % 3) as i32, (i / 3) as i32, 1, 1);
            b
        })
        .collect();
    let show_month = {
        let (btn, months, bs) = (month_btn.clone(), months.clone(), month_buttons.clone());
        move |sel: u32| {
            btn.set_label(&months[sel as usize]);
            for (i, b) in bs.iter().enumerate() {
                let on = i as u32 == sel;
                b.remove_css_class(if on { "flat" } else { "suggested-action" });
                b.add_css_class(if on { "suggested-action" } else { "flat" });
            }
        }
    };
    show_month(month_dd.selected());
    month_dd.connect_selected_notify(move |dd| show_month(dd.selected()));
    let year = gtk::Entry::builder()
        .placeholder_text(tt.year_p)
        .max_length(4)
        .width_chars(6)
        .input_purpose(gtk::InputPurpose::Digits)
        .text(ev.year.map(|y| ctx.num(y as i64)).unwrap_or_default())
        .build();
    year.update_property(&[gtk::accessible::Property::Label(tt.year_p)]);
    row.append(&day_dd);
    row.append(&month_btn);
    row.append(&year);
    let card = gtk::ListBox::builder().selection_mode(gtk::SelectionMode::None).build();
    card.add_css_class("boxed-list");
    card.append(&row);
    if let Some(r) = card.row_at_index(0) {
        r.set_activatable(false);
    }
    g2.add(&card);
    body.append(&g2);
    body.append(&note(tt.year_h));
    let g3 = adw::PreferencesGroup::new();
    let alarm = adw::ComboRow::builder().title(tt.remind).model(&gtk::StringList::new(&tt.rem)).build();
    alarm.set_selected(ALARMS.iter().position(|a| *a == ev.alarm).unwrap_or(2) as u32);
    g3.add(&alarm);
    let note_row = adw::EntryRow::builder().title(tt.note_l).text(&ev.note).build();
    g3.add(&note_row);
    body.append(&g3);
    let preview = gtk::Box::new(gtk::Orientation::Vertical, 2);
    body.append(&preview);
    let del = gtk::Button::builder().label(tt.del).halign(gtk::Align::Start).build();
    del.add_css_class("destructive-action");
    del.add_css_class("pill");
    del.set_visible(!is_new);
    body.append(&del);
    let (d, hb) = dialog_shell(if is_new { tt.ed_new } else { tt.ed_edit }, &body, 440);
    hb.set_show_end_title_buttons(false);
    hb.set_show_start_title_buttons(false);
    let cancel = gtk::Button::with_label(tt.cancel);
    let save = gtk::Button::with_label(tt.save);
    save.add_css_class("suggested-action");
    hb.pack_start(&cancel);
    hb.pack_end(&save);
    d.set_default_widget(Some(&save));
    drop(st);

    // The draft as typed, and the core's verdict on it.
    let ev0 = ev.clone();
    let lang = ctx.lang;
    let names = ctx.names;
    let draft = {
        let (title, day_dd, month_dd, year, alarm, note_row, ev0) = (
            title.clone(),
            day_dd.clone(),
            month_dd.clone(),
            year.clone(),
            alarm.clone(),
            note_row.clone(),
            ev0.clone(),
        );
        move || -> (YearlyEvent, Option<EventProblem>, bool) {
            let m = pick(month_dd.selected(), 12, ev0.month);
            let d = pick(day_dd.selected(), max_month_length(cal, m), ev0.day);
            let yt: String = normalize_digits(&year.text()).chars().filter(|c| c.is_ascii_digit()).collect();
            let y = yt.parse::<i32>().ok();
            let bad_digits = !year.text().trim().is_empty() && y.is_none();
            let e = YearlyEvent {
                title: if title.text().trim().is_empty() { "-".into() } else { title.text().trim().to_string() },
                title_en: None,
                sample: false,
                month: m,
                day: d,
                year: y,
                alarm: ALARMS[alarm.selected() as usize],
                note: note_row.text().trim().to_string(),
                ..ev0.clone()
            };
            let p = e.validate(today).err();
            (e, p, bad_digits)
        }
    };
    let draft = std::rc::Rc::new(draft);
    let update = {
        let (draft, preview, days, day_dd, month_dd) =
            (draft.clone(), preview.clone(), days.clone(), day_dd.clone(), month_dd.clone());
        let ev_day = std::cell::Cell::new(ev.day);
        move || {
            // The day list offers 30 Esfand (and 29 February); the core moves it back in common years.
            let m = pick(month_dd.selected(), 12, 1);
            let n = max_month_length(cal, m);
            if days.n_items() != n as u32 {
                let keep = if day_dd.selected() == gtk::INVALID_LIST_POSITION {
                    ev_day.get()
                } else {
                    day_dd.selected() as u8 + 1
                };
                let labels: Vec<String> = (1..=n).map(|i| gahshomar_core::format::number(i as i64, lang)).collect();
                let refs: Vec<&str> = labels.iter().map(String::as_str).collect();
                days.splice(0, days.n_items(), &refs);
                day_dd.set_selected((keep.min(n) - 1) as u32);
                ev_day.set(keep);
            }
            while let Some(c) = preview.first_child() {
                preview.remove(&c);
            }
            let (e, p, bad) = draft();
            let tt = gahshomar_linux::i18n::strings(lang);
            if bad || p == Some(EventProblem::BadYear) {
                let l = gtk::Label::builder().label(tt.bad_year).xalign(0.0).wrap(true).build();
                l.add_css_class("error");
                preview.append(&l);
                return;
            }
            let occ = e.occurrences(today, today.add_days_clamped(365 * 5));
            let c = gahshomar_linux::view::Ctx {
                lang,
                names,
                week_start: gahshomar_core::Weekday::Saturday,
                filter_occasions: true,
                panel_style: PanelStyle::default(),
            };
            let g = |d: gahshomar_core::Day| format!("{} {}", c.weekday_short(d), c.long(d, CalendarKind::Gregorian));
            if let Some(first) = occ.first() {
                let age = first.ordinal.map(|o| years_text(o, lang)).unwrap_or_default();
                let n = today.days_until(first.date);
                let rel = c.countdown(n, true);
                let line = format!(
                    "{}: {}{} ({})",
                    tt.next,
                    g(first.date),
                    if age.is_empty() { String::new() } else { format!("{}{}", tt.sep(), age) },
                    rel
                );
                let l = gtk::Label::builder().label(&line).xalign(0.0).wrap(true).build();
                l.add_css_class("heading");
                preview.append(&l);
                let rest: Vec<String> = occ.iter().skip(1).take(3).map(|o| g(o.date)).collect();
                if !rest.is_empty() {
                    preview.append(&note(&format!("{}: {}", tt.then, rest.join(tt.sep()))));
                }
                if cal == CalendarKind::Persian && m == 12 && e.day == 30 {
                    preview.append(&note(tt.clamp));
                }
            }
        }
    };
    let update = std::rc::Rc::new(update);
    update();
    {
        let u = update.clone();
        month_dd.connect_selected_notify(move |_| u());
        let u = update.clone();
        day_dd.connect_selected_notify(move |_| u());
        let u = update.clone();
        year.connect_changed(move |_| u());
        let e2 = err.clone();
        title.connect_changed(move |_| e2.set_visible(false));
    }
    let dd = d.clone();
    cancel.connect_clicked(move |_| {
        dd.close();
    });
    let w = ui.me.borrow().clone();
    let dd = d.clone();
    let (title2, err2, year2) = (title.clone(), err.clone(), year.clone());
    save.connect_clicked(move |_| {
        let Some(ui) = w.upgrade() else { return };
        let tt = t(&ui.st.borrow());
        let typed = title2.text().trim().to_string();
        if typed.is_empty() {
            err2.set_label(tt.need_title);
            err2.set_visible(true);
            title2.grab_focus();
            return;
        }
        let (e, p, bad) = draft();
        if bad || p == Some(EventProblem::BadYear) {
            year2.grab_focus();
            return;
        }
        // A sample keeps its two-language title while the user leaves the title alone;
        // one the user makes their own gets a fresh id (backups skip ids already there).
        let keep = ev0.sample && !is_new && ev0.display_title(lang) == typed;
        let rec = YearlyEvent {
            id: if ev0.sample && !keep { new_id() } else { ev0.id.clone() },
            title: if keep { ev0.title.clone() } else { typed },
            title_en: if keep { ev0.title_en.clone() } else { None },
            sample: keep,
            ..e
        };
        let mut result = Ok(());
        ui.act(|st| {
            let today = st.today;
            result = st.book.upsert(rec, today);
            // The example becomes the user's own event only once that is saved.
            if result.is_ok() && ev0.sample && !keep {
                st.book.remove(&ev0.id);
            }
        });
        match result {
            Ok(()) => {
                dd.close();
                ui.toast(tt.saved);
            }
            Err(EventProblem::EmptyTitle) => {
                err2.set_label(tt.need_title);
                err2.set_visible(true);
            }
            Err(_) => {
                err2.set_label(tt.bad_event);
                err2.set_visible(true);
            }
        }
    });
    let w = ui.me.borrow().clone();
    let dd = d.clone();
    let id = ev.id.clone();
    del.connect_clicked(move |_| {
        if let Some(ui) = w.upgrade() {
            let tt = t(&ui.st.borrow());
            ui.act(|st| {
                st.book.remove(&id);
            });
            dd.close();
            ui.toast(tt.deleted);
        }
    });
    d.present(Some(&ui.win));
    if is_new {
        title.grab_focus();
    }
}

/// Add to My Calendar: every year's date of the chosen events as all-day events in an .ics file.
pub fn export(ui: &Ui) {
    let st = ui.st.borrow();
    let tt = t(&st);
    let ctx = st.ctx();
    let body = body_box();
    let intro = gtk::Label::builder().label(tt.x_intro).wrap(true).xalign(0.0).build();
    body.append(&intro);
    let g = adw::PreferencesGroup::builder().title(tt.x_ev).build();
    let mut checks = Vec::new();
    for e in st.book.events() {
        let c = gtk::CheckButton::builder().active(true).valign(gtk::Align::Center).build();
        let r = adw::ActionRow::builder()
            .title(e.display_title(ctx.lang))
            .subtitle(gahshomar_core::format::every_text(e, ctx.lang, ctx.names))
            .activatable_widget(&c)
            .build();
        r.add_prefix(&c);
        g.add(&r);
        checks.push((e.id.clone(), c));
    }
    body.append(&g);
    let g2 = adw::PreferencesGroup::new();
    let year_labels: Vec<String> = EXPORT_YEARS.iter().map(|y| tt.years_n(*y)).collect();
    let yrefs: Vec<&str> = year_labels.iter().map(String::as_str).collect();
    let years = adw::ComboRow::builder().title(tt.x_years).model(&gtk::StringList::new(&yrefs)).build();
    years.set_selected(EXPORT_YEARS.iter().position(|y| *y == DEFAULT_EXPORT_YEARS).unwrap_or(2) as u32);
    let alarms = adw::SwitchRow::builder().title(tt.x_al).active(true).build();
    g2.add(&years);
    g2.add(&alarms);
    body.append(&g2);
    let summary = gtk::Label::builder().xalign(0.0).wrap(true).build();
    summary.add_css_class("heading");
    body.append(&summary);
    let save = gtk::Button::builder().label(tt.x_save).halign(gtk::Align::Center).build();
    save.add_css_class("pill");
    save.add_css_class("suggested-action");
    body.append(&save);
    for s in tt.x_steps {
        let l = gtk::Label::builder().label(s).use_markup(true).wrap(true).xalign(0.0).build();
        l.add_css_class("dim-label");
        body.append(&l);
    }
    let (d, _hb) = dialog_shell(tt.x_h, &body, 480);
    let today = st.today;
    drop(st);
    let checks = std::rc::Rc::new(checks);
    let w = ui.me.borrow().clone();
    let build = {
        let (checks, years, alarms, w) = (checks.clone(), years.clone(), alarms.clone(), w.clone());
        move || -> Option<gahshomar_core::IcsExport> {
            let ui = w.upgrade()?;
            let st = ui.st.borrow();
            let chosen: Vec<YearlyEvent> = st
                .book
                .events()
                .iter()
                .filter(|e| checks.iter().any(|(id, c)| id == &e.id && c.is_active()))
                .cloned()
                .collect();
            let ctx = st.ctx();
            let stamp = format!("{}T000000Z", today.to_iso().replace('-', ""));
            Some(export_ics(
                &chosen,
                &IcsOptions {
                    from: today,
                    years: EXPORT_YEARS[years.selected() as usize],
                    include_reminders: alarms.is_active(),
                    lang: ctx.lang,
                    month_names: ctx.names,
                    stamp,
                },
            ))
        }
    };
    let build = std::rc::Rc::new(build);
    let upd = {
        let (build, summary, save, w) = (build.clone(), summary.clone(), save.clone(), w.clone());
        move || {
            let Some(ui) = w.upgrade() else { return };
            let st = ui.st.borrow();
            let tt = t(&st);
            let ctx = st.ctx();
            drop(st);
            match build() {
                Some(x) if x.events > 0 => {
                    summary.set_label(&tt.x_sum(x.events, x.dates, &ctx.long(x.until, CalendarKind::Gregorian)));
                    save.set_sensitive(true);
                }
                _ => {
                    summary.set_label(tt.x_none);
                    save.set_sensitive(false);
                }
            }
        }
    };
    let upd = std::rc::Rc::new(upd);
    upd();
    for (_, c) in checks.iter() {
        let u = upd.clone();
        c.connect_toggled(move |_| u());
    }
    let u = upd.clone();
    years.connect_selected_notify(move |_| u());
    let u = upd.clone();
    alarms.connect_active_notify(move |_| u());
    let dd = d.clone();
    save.connect_clicked(move |_| {
        let Some(ui) = w.upgrade() else { return };
        let Some(x) = build() else { return };
        let fd = gtk::FileDialog::builder().initial_name("gahshomar.ics").modal(true).build();
        let dd = dd.clone();
        let w = ui.me.borrow().clone();
        fd.save(Some(&ui.win), gtk::gio::Cancellable::NONE, move |res| {
            let Some(ui) = w.upgrade() else { return };
            let tt = t(&ui.st.borrow());
            if let Ok(file) = res {
                match file.path().map(|p| std::fs::write(p, x.text.as_bytes())) {
                    Some(Ok(())) => {
                        dd.close();
                        ui.toast(tt.x_saved);
                    }
                    _ => ui.toast(tt.x_fail),
                }
            }
        });
    });
    d.present(Some(&ui.win));
}

/// Settings.
pub fn preferences(ui: &Ui) {
    let st = ui.st.borrow();
    let tt = t(&st);
    let ctx = st.ctx();
    let dlg = adw::PreferencesDialog::builder().title(tt.settings).build();
    let page = adw::PreferencesPage::new();
    dlg.add(&page);
    let g = adw::PreferencesGroup::new();
    // Language: two linked toggles, each in its own language.
    let lang_row = adw::ActionRow::builder().title(tt.lang_label).build();
    let lb = gtk::Box::new(gtk::Orientation::Horizontal, 0);
    lb.add_css_class("linked");
    lb.set_valign(gtk::Align::Center);
    let fa = gtk::ToggleButton::with_label("فارسی");
    let en = gtk::ToggleButton::with_label("English");
    en.set_group(Some(&fa));
    fa.set_active(st.prefs.lang == Lang::Fa);
    en.set_active(st.prefs.lang == Lang::En);
    lb.append(&fa);
    lb.append(&en);
    lang_row.add_suffix(&lb);
    g.add(&lang_row);
    let week = adw::ComboRow::builder().title(tt.week).model(&gtk::StringList::new(&tt.wk)).build();
    week.set_selected(WEEK_STARTS.iter().position(|w| *w == st.prefs.week_start).unwrap_or(0) as u32);
    g.add(&week);
    let names = adw::ComboRow::builder().title(tt.names).model(&gtk::StringList::new(&[tt.n_ir, tt.n_af])).build();
    names.set_selected(if st.prefs.month_names == MonthNames::Afghan { 1 } else { 0 });
    g.add(&names);
    page.add(&g);
    let g2 = adw::PreferencesGroup::builder().title(tt.show).build();
    let occ = adw::SwitchRow::builder().title(tt.occasions).active(st.prefs.occasions).build();
    let dot = gtk::Box::new(gtk::Orientation::Horizontal, 0);
    dot.add_css_class("gs-dot");
    dot.add_css_class("big");
    dot.add_css_class("occasion");
    dot.set_valign(gtk::Align::Center);
    occ.add_prefix(&dot);
    g2.add(&occ);
    let samples: Vec<String> = PanelStyle::ALL.iter().map(|s| panel_text(&ctx, st.today, *s)).collect();
    let srefs: Vec<&str> = samples.iter().map(String::as_str).collect();
    let style = adw::ComboRow::builder()
        .title(tt.panel_style)
        .subtitle(tt.panel_style_sub)
        .model(&gtk::StringList::new(&srefs))
        .build();
    style.set_selected(PanelStyle::ALL.iter().position(|s| *s == st.prefs.panel_style).unwrap_or(0) as u32);
    g2.add(&style);
    page.add(&g2);
    let g3 = adw::PreferencesGroup::builder().title(tt.bk).description(tt.bk_note).build();
    let bb = gtk::Box::new(gtk::Orientation::Horizontal, 8);
    let save_bk = gtk::Button::with_label(tt.bk_save);
    save_bk.add_css_class("pill");
    let load_bk = gtk::Button::with_label(tt.bk_load);
    load_bk.add_css_class("pill");
    bb.append(&save_bk);
    bb.append(&load_bk);
    g3.add(&bb);
    page.add(&g3);
    let g4 = adw::PreferencesGroup::builder().title(tt.help).build();
    let tour = gtk::Button::builder().label(tt.tour_again).halign(gtk::Align::Start).build();
    tour.add_css_class("pill");
    g4.add(&tour);
    page.add(&g4);
    drop(st);
    let w = ui.me.borrow().clone();
    let d2 = dlg.clone();
    for (b, l) in [(fa.clone(), Lang::Fa), (en.clone(), Lang::En)] {
        let w = w.clone();
        let d2 = d2.clone();
        b.connect_toggled(move |b| {
            if b.is_active() {
                if let Some(ui) = w.upgrade() {
                    d2.close();
                    let u = ui.rc();
                    gtk::glib::idle_add_local_once(move || u.set_lang(l));
                }
            }
        });
    }
    let ww = w.clone();
    week.connect_selected_notify(move |c| {
        if let Some(ui) = ww.upgrade() {
            ui.act(|st| st.prefs.week_start = WEEK_STARTS[c.selected() as usize % 3]);
        }
    });
    let ww = w.clone();
    names.connect_selected_notify(move |c| {
        if let Some(ui) = ww.upgrade() {
            ui.act(|st| {
                st.prefs.month_names = if c.selected() == 1 { MonthNames::Afghan } else { MonthNames::Iranian }
            });
        }
    });
    let ww = w.clone();
    occ.connect_active_notify(move |s| {
        if let Some(ui) = ww.upgrade() {
            ui.act(|st| st.prefs.occasions = s.is_active());
        }
    });
    let ww = w.clone();
    style.connect_selected_notify(move |c| {
        if let Some(ui) = ww.upgrade() {
            ui.act(|st| st.prefs.panel_style = PanelStyle::ALL[c.selected() as usize % 4]);
        }
    });
    let ww = w.clone();
    save_bk.connect_clicked(move |_| {
        let Some(ui) = ww.upgrade() else { return };
        let json = ui.st.borrow().book.to_backup_json();
        let name = format!("gahshomar-backup-{}.json", ui.st.borrow().today.to_iso());
        let fd = gtk::FileDialog::builder().initial_name(name).modal(true).build();
        let w2 = ui.me.borrow().clone();
        fd.save(Some(&ui.win), gtk::gio::Cancellable::NONE, move |res| {
            let Some(ui) = w2.upgrade() else { return };
            let tt = t(&ui.st.borrow());
            if let Ok(f) = res {
                match f.path().map(|p| std::fs::write(p, json.as_bytes())) {
                    Some(Ok(())) => ui.toast(tt.saved),
                    _ => ui.toast(tt.x_fail),
                }
            }
        });
    });
    let ww = w.clone();
    load_bk.connect_clicked(move |_| {
        let Some(ui) = ww.upgrade() else { return };
        let fd = gtk::FileDialog::builder().modal(true).build();
        let w2 = ui.me.borrow().clone();
        fd.open(Some(&ui.win), gtk::gio::Cancellable::NONE, move |res| {
            let Some(ui) = w2.upgrade() else { return };
            let tt = t(&ui.st.borrow());
            let Ok(f) = res else { return };
            let text = f.path().and_then(|p| std::fs::read_to_string(p).ok()).unwrap_or_default();
            let mut out = Err(gahshomar_core::Error::NotABackup);
            ui.act(|st| out = st.book.merge_backup(&text));
            match out {
                Ok(n) => ui.toast(&tt.bk_done(n)),
                Err(_) => ui.toast(tt.bk_bad),
            }
        });
    });
    let ww = w.clone();
    let d3 = dlg.clone();
    tour.connect_clicked(move |_| {
        d3.close();
        if let Some(ui) = ww.upgrade() {
            crate::tour::start(&ui.rc());
        }
    });
    dlg.present(Some(&ui.win));
}

pub fn about(ui: &Ui) {
    let st = ui.st.borrow();
    let tt = t(&st);
    let a = adw::AboutDialog::builder()
        .application_name(tt.app_full)
        .application_icon(crate::APP_ID)
        .version(localize_digits(env!("CARGO_PKG_VERSION"), st.prefs.lang))
        .developer_name("Gahshomar contributors")
        .license_type(gtk::License::MitX11)
        .website("https://gahshomar.org")
        .issue_url("https://github.com/Gahshomar/gahshomar/issues")
        .build();
    // The icon isn't under the code's licence (data/icons/LICENSE).
    let terms = format!(
        "{} <a href=\"https://github.com/Gahshomar/gahshomar/blob/master/data/icons/LICENSE\">{}</a>",
        tt.icon_terms, tt.details
    );
    a.add_legal_section(tt.icon, Some(tt.icon_rights), gtk::License::Custom, Some(&terms));
    a.present(Some(&ui.win));
}
