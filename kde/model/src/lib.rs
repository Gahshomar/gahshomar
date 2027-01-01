//! What the KDE app shows and does, without Qt.
//!
//! The QML front end asks [`App::view`] for everything on screen as one JSON object and sends
//! user actions to [`App::act`]; all wording, dates and counts are made here from the core,
//! so this crate's tests cover the app's behaviour and the QML stays a thin layer of stock
//! Kirigami controls. The KRunner runner shares [`Fmt`] and the store.

pub mod search;
pub mod store;
pub mod strings;

use gahshomar_core::events::COMING_UP_DAYS;
use gahshomar_core::format::{self, days_text, years_text};
use gahshomar_core::ics::{export_until, DEFAULT_EXPORT_YEARS, EXPORT_YEARS};
use gahshomar_core::{
    export_ics, CalendarKind, DateStyle, Day, EventBook, EventProblem, Filter, IcsOptions, Item, ItemKind, Lang, Month,
    MonthGrid, MonthNames, Weekday, YearlyEvent,
};
use serde_json::{json, Value};

use store::{Prefs, Store, WindowState};
use strings::{fill, t};

/// Dot colours: the user's own events and the built-in occasions (as in the web app).
pub const EVENT_COLOR: &str = "#e66100";
pub const OCCASION_COLOR: &str = "#9141ac";

pub fn item_color(k: ItemKind) -> &'static str {
    match k {
        ItemKind::Event => EVENT_COLOR,
        ItemKind::Occasion => OCCASION_COLOR,
    }
}

pub fn cal_key(c: CalendarKind) -> &'static str {
    match c {
        CalendarKind::Persian => "persian",
        CalendarKind::Gregorian => "gregorian",
    }
}

pub fn cal_from(s: &str) -> Option<CalendarKind> {
    match s {
        "persian" => Some(CalendarKind::Persian),
        "gregorian" => Some(CalendarKind::Gregorian),
        _ => None,
    }
}

/// Text in one language and month-name set; every date and count goes through the core.
#[derive(Clone, Copy, Debug)]
pub struct Fmt {
    pub lang: Lang,
    pub names: MonthNames,
}

impl Fmt {
    /// Between parts of one line. Persian uses "، ": a middle dot reads like the Persian zero.
    pub fn sep(&self) -> &'static str {
        if self.lang == Lang::Fa {
            "، "
        } else {
            " · "
        }
    }
    pub fn t(&self, key: &str) -> String {
        t(self.lang, key)
    }
    pub fn num(&self, n: i64) -> String {
        format::number(n, self.lang)
    }
    pub fn long(&self, d: Day, c: CalendarKind) -> String {
        format::format_date(d, c, DateStyle::Long, self.lang, self.names)
    }
    pub fn dm(&self, d: Day, c: CalendarKind) -> String {
        format::format_date(d, c, DateStyle::DayMonth, self.lang, self.names)
    }
    pub fn wday(&self, d: Day) -> String {
        format::weekday_name(d.weekday(), self.lang, false).to_string()
    }
    pub fn wshort(&self, d: Day) -> String {
        format::weekday_name(d.weekday(), self.lang, true).to_string()
    }
    pub fn cal_name(&self, c: CalendarKind) -> String {
        format::calendar_name(c, self.lang).to_string()
    }
    pub fn days(&self, n: i64) -> String {
        days_text(n, self.lang)
    }
    pub fn years(&self, ordinal: Option<u32>) -> String {
        match ordinal {
            Some(n) if n > 0 => years_text(n, self.lang),
            _ => String::new(),
        }
    }
    /// The title of a day item: one of the user's events, or an occasion.
    pub fn item_title(&self, it: &Item, book: &EventBook) -> String {
        match it.kind {
            ItemKind::Event => book.get(&it.id).map(|e| e.display_title(self.lang).to_string()).unwrap_or_default(),
            ItemKind::Occasion => {
                gahshomar_core::occasions::occasion_name(&it.id, self.lang).unwrap_or(&it.id).to_string()
            }
        }
    }
    /// "in 3 days", "Tomorrow", "Today" or "This day" for something `n` days after `from`.
    /// Today and Tomorrow are only said when `from` is today.
    pub fn countdown(&self, n: i32, relative: bool) -> String {
        match (n, relative) {
            (0, true) => self.t("todayW"),
            (0, false) => self.t("thisDay"),
            (1, true) => self.t("tomorrow"),
            _ => fill(&self.t("inN"), &[&self.days(n as i64)]),
        }
    }
    /// "Persian / Gregorian" header name or a date in the order the month is shown.
    pub fn other(c: CalendarKind) -> CalendarKind {
        c.other()
    }
}

/// The next [`COMING_UP_DAYS`] days from `from`, each event or occasion once, in date order.
pub fn coming_up(book: &EventBook, from: Day, filter: &Filter) -> Vec<Item> {
    coming_within(book, from, COMING_UP_DAYS, filter)
}

/// The next `days` days from `from`, each event or occasion once (a window longer than a
/// year can hold the same date twice), in date order.
pub fn coming_within(book: &EventBook, from: Day, days: u32, filter: &Filter) -> Vec<Item> {
    let mut seen = std::collections::HashSet::new();
    book.upcoming(from, days, filter)
        .into_iter()
        .filter(|it| seen.insert((it.kind == ItemKind::Event, it.id.clone())))
        .collect()
}

fn problem_key(p: EventProblem) -> &'static str {
    match p {
        EventProblem::EmptyTitle => "needTitle",
        EventProblem::BadYear => "badYear",
        _ => "badEvent",
    }
}

/// Years offered in the year menu: this far either side of the shown year.
const YEAR_SPAN: i32 = 60;

/// The app's state.
pub struct App {
    store: Store,
    locale: String,
    pub prefs: Prefs,
    pub book: EventBook,
    pub state: WindowState,
    pub view: Month,
    pub sel: Day,
    pub today: Day,
    stamp: (Option<std::time::SystemTime>, Option<std::time::SystemTime>),
}

impl App {
    /// Opens the store. A first run (no events file yet) starts with one example event today
    /// and the tour.
    pub fn open(store: Store, today: Day, locale: &str) -> App {
        let (prefs, _) = store.load_prefs(locale);
        // With nothing saved, only today is pinned. Saved at once: tomorrow "today" is another day.
        let mut state = store.load_state().unwrap_or_else(|| {
            let s = WindowState { pins: vec![today.to_iso()], ..Default::default() };
            let _ = store.save_state(&s);
            s
        });
        // Never lose a pin the app leaves out (one pinned before it stopped at the days it has in
        // both calendars, say): keep a copy of the file, then save the rest.
        if state.pins.iter().any(|p| Day::parse_iso(p).is_err()) {
            store.copy_state();
            state.pins.retain(|p| Day::parse_iso(p).is_ok());
            let _ = store.save_state(&state);
        }
        let book = match store.load_events() {
            Some(b) => b,
            None => {
                let b = EventBook::with_welcome(today);
                let _ = store.save_events(&b);
                b
            }
        };
        let view = Month::containing(prefs.calendar, today).expect("today is in range");
        let stamp = store.stamp();
        App { store, locale: locale.to_string(), prefs, book, state, view, sel: today, today, stamp }
    }

    pub fn fmt(&self) -> Fmt {
        Fmt { lang: self.prefs.lang, names: self.prefs.month_names }
    }

    fn filter(&self) -> Filter {
        Filter { occasions: self.prefs.occasions }
    }

    fn pins(&self) -> Vec<Day> {
        self.state.pins.iter().filter_map(|p| Day::parse_iso(p).ok()).collect()
    }

    fn save_events(&mut self) {
        let _ = self.store.save_events(&self.book);
        self.stamp = self.store.stamp();
    }

    fn save_prefs(&mut self) {
        let _ = self.store.save_prefs(&self.prefs);
        self.stamp = self.store.stamp();
    }

    fn save_state(&self) {
        let _ = self.store.save_state(&self.state);
    }

    /// A new day (midnight, resume, time zone change). Returns whether anything changed.
    /// The selection follows today when it was on today.
    pub fn set_today(&mut self, today: Day) -> bool {
        if today == self.today {
            return false;
        }
        if self.sel == self.today {
            self.sel = today;
            if let Ok(m) = Month::containing(self.prefs.calendar, today) {
                self.view = m;
            }
        }
        self.today = today;
        true
    }

    /// Reloads events and settings when the other Linux app changed them. Returns whether it did.
    pub fn reload_if_changed(&mut self) -> bool {
        let now = self.store.stamp();
        if now == self.stamp {
            return false;
        }
        self.stamp = now;
        // A file that does not read (being written, or from a newer version) is left alone here;
        // the store keeps it aside only before saving over it.
        if let Ok(Some(b)) = self.store.read_events() {
            self.book = b;
        }
        let (p, _) = self.store.load_prefs(&self.locale);
        if p.calendar != self.prefs.calendar {
            if let Ok(m) = Month::containing(p.calendar, self.sel) {
                self.view = m;
            }
        }
        self.prefs = p;
        true
    }

    // ---------- the screen ----------

    /// Everything on screen.
    pub fn view(&self) -> Value {
        let f = self.fmt();
        let cal = self.prefs.calendar;
        let oc = cal.other();
        let filter = self.filter();
        let pins = self.pins();
        // Every month the core makes has a grid of days inside its range, and `self.view` is
        // always one of those. Should it ever not be, the month is shown without days.
        let grid = MonthGrid::new(self.view, self.prefs.week_start, self.today, Some((&self.book, &filter))).ok();
        let days: Vec<Value> = grid
            .iter()
            .flat_map(|g| g.days.iter())
            .map(|g| {
                let items = self.book.items_on(g.date, &filter);
                let dot = if g.has_events {
                    EVENT_COLOR
                } else if g.has_occasions {
                    OCCASION_COLOR
                } else {
                    ""
                };
                json!({
                    "iso": g.date.to_iso(),
                    "n": f.num(g.day_of_month as i64),
                    "inMonth": g.in_month,
                    "today": g.is_today,
                    "sel": g.date == self.sel,
                    "pinned": pins.contains(&g.date),
                    "dot": dot,
                    "ev": items.first().map(|it| f.item_title(it, &self.book)).unwrap_or_default(),
                    "more": if items.len() > 1 { format!("+{}", f.num(items.len() as i64 - 1)) } else { String::new() },
                    "label": format!("{}{}{}", f.wday(g.date), f.sep(), f.long(g.date, cal)),
                })
            })
            .collect();
        let weekdays: Vec<Value> = grid
            .iter()
            .flat_map(|g| g.weekdays.iter())
            .map(|w| {
                json!({
                    "narrow": narrow_weekday(*w, f.lang),
                    "short": format::weekday_name(*w, f.lang, true),
                    "long": format::weekday_name(*w, f.lang, false),
                })
            })
            .collect();
        let month_names: Vec<String> =
            (1..=12).map(|m| format::month_name(cal, m, f.lang, f.names).to_string()).collect();
        let years: Vec<Value> = (self.view.year - YEAR_SPAN..=self.view.year + YEAR_SPAN)
            .map(|y| json!({"y": y, "text": f.num(y as i64)}))
            .collect();

        let relative = self.sel == self.today;
        let list: Vec<Value> = coming_up(&self.book, self.sel, &filter)
            .iter()
            .map(|it| {
                let n = self.sel.days_until(it.date);
                let ev = (it.kind == ItemKind::Event).then(|| self.book.get(&it.id)).flatten();
                let mut sub = Vec::new();
                if n != 0 {
                    sub.push(format!("{}{}{} {}", f.dm(it.date, cal), f.sep(), f.wshort(it.date), f.dm(it.date, oc)));
                }
                let kind = if ev.is_some() { f.years(it.ordinal) } else { f.t("occn") };
                if !kind.is_empty() {
                    sub.push(kind);
                }
                json!({
                    "iso": it.date.to_iso(),
                    "id": it.id,
                    "event": ev.is_some(),
                    "title": f.item_title(it, &self.book),
                    "sub": sub.join(f.sep()),
                    "when": f.countdown(n, relative),
                    "soon": n == 0 || (n == 1 && relative),
                    "color": item_color(it.kind),
                })
            })
            .collect();

        let rows = gahshomar_core::pins::pin_rows(&pins);
        let pin_rows: Vec<Value> = rows
            .iter()
            .map(|r| {
                let items = self.book.items_on(r.date, &filter);
                let (ev, color) = match items.first() {
                    Some(first) => {
                        let mut s = f.item_title(first, &self.book);
                        if items.len() > 1 {
                            s.push_str(&format!(" +{}", f.num(items.len() as i64 - 1)));
                        }
                        (s, item_color(first.kind))
                    }
                    None => (String::new(), ""),
                };
                let gap = match r.from_previous {
                    None => String::new(),
                    Some(g) if g < 0 => fill(&f.t("earlier"), &[&f.days(-g as i64)]),
                    Some(g) => f.days(g as i64),
                };
                json!({
                    "iso": r.date.to_iso(),
                    "wd": f.wday(r.date),
                    "main": f.long(r.date, cal),
                    "other": f.long(r.date, oc),
                    "ev": ev,
                    "evColor": color,
                    "gap": gap,
                    "earlier": r.from_previous.is_some_and(|g| g < 0),
                    "sel": r.date == self.sel,
                })
            })
            .collect();

        let mut tr = strings::all(f.lang);
        for id in strings::TOUR {
            tr.remove(&format!("{id}B"));
        }
        json!({
            "lang": if f.lang == Lang::Fa { "fa" } else { "en" },
            "rtl": f.lang == Lang::Fa,
            "t": tr,
            "version": fill(&f.t("version"), &[&format::localize_digits(env!("CARGO_PKG_VERSION"), f.lang)]),
            "cal": cal_key(cal),
            "calNames": {"persian": f.cal_name(CalendarKind::Persian), "gregorian": f.cal_name(CalendarKind::Gregorian)},
            "month": {
                "num": self.view.month,
                "name": format::month_name(cal, self.view.month, f.lang, f.names),
                "year": self.view.year,
                "yearText": f.num(self.view.year as i64),
                "title": format::format_date(self.view.first_day, cal, DateStyle::MonthYear, f.lang, f.names),
                "isToday": self.view.contains(self.today),
            },
            "monthNames": month_names,
            "years": years,
            "weekdays": weekdays,
            "days": days,
            "sel": {
                "iso": self.sel.to_iso(),
                "wday": f.wday(self.sel),
                "long": f.long(self.sel, cal),
                "otherCal": cal_key(oc),
                "otherName": f.cal_name(oc),
                "otherLong": f.long(self.sel, oc),
                "pinned": pins.contains(&self.sel),
                "isToday": relative,
                // Before 1304 a document of the time may differ by a day: the core's words, else empty.
                "note": format::date_note(self.sel, f.lang).unwrap_or(""),
            },
            "list": list,
            "pins": pin_rows,
            "pinHead": {"main": f.cal_name(cal), "other": f.cal_name(oc), "both": format!("{}{}{}", f.cal_name(cal), f.sep(), f.cal_name(oc))},
            "hasSamples": self.book.has_samples(),
            "prefs": {
                "lang": if f.lang == Lang::Fa { "fa" } else { "en" },
                "weekStart": store::weekday_key(self.prefs.week_start),
                "monthNames": if f.names == MonthNames::Afghan { "afghan" } else { "iranian" },
                "occasions": self.prefs.occasions,
            },
            "weekChoices": ([Weekday::Saturday, Weekday::Sunday, Weekday::Monday]).iter().map(|w| json!({"key": store::weekday_key(*w), "text": format::weekday_name(*w, f.lang, false)})).collect::<Vec<_>>(),
            "state": {"side": self.state.side, "month3": self.state.month3, "side3": self.state.side3, "toured": self.state.toured},
        })
    }

    /// The steps of the tour and their text.
    pub fn tour(&self) -> Value {
        let f = self.fmt();
        let n = strings::TOUR.len();
        Value::Array(
            strings::TOUR
                .iter()
                .enumerate()
                .map(|(i, id)| {
                    json!({
                        "id": id,
                        "title": f.t(&format!("{id}T")),
                        "body": f.t(&format!("{id}B")),
                        "count": fill(&f.t("tourCount"), &[&f.num(i as i64 + 1), &f.num(n as i64)]),
                    })
                })
                .collect(),
        )
    }

    // ---------- actions ----------

    /// Shows another month and keeps the selection on the same day of month there (the last day
    /// of a shorter month), as the GTK app does.
    fn show_month(&mut self, m: Month) {
        let dom = self.sel.ymd(m.calendar).day;
        self.view = m;
        self.sel = m.clamp_day(dom);
    }

    /// Does one user action. `arg` is the action's argument (a string, number or object).
    /// Returns `{"ok": true}` or `{"ok": false, "msg": "..."}`, plus any result.
    pub fn act(&mut self, name: &str, arg: &Value) -> Value {
        // The GTK app may have changed the files since the last tick: act on what is on disk.
        self.reload_if_changed();
        let s = arg.as_str().unwrap_or("");
        let n = arg.as_i64().unwrap_or(0);
        let ok = json!({"ok": true});
        match name {
            "select" => {
                if let Ok(d) = Day::parse_iso(s) {
                    self.sel = d;
                    if !self.view.contains(d) {
                        if let Ok(m) = Month::containing(self.prefs.calendar, d) {
                            self.view = m;
                        }
                    }
                }
            }
            "setCal" => {
                if let Some(c) = cal_from(s) {
                    self.prefs.calendar = c;
                    if let Ok(m) = Month::containing(c, self.sel) {
                        self.view = m;
                    }
                    self.save_prefs();
                }
            }
            "prev" | "next" => {
                let m = if name == "prev" { self.view.prev() } else { self.view.next() };
                if let Ok(m) = m {
                    self.show_month(m);
                }
            }
            "today" => {
                self.sel = self.today;
                if let Ok(m) = Month::containing(self.prefs.calendar, self.today) {
                    self.view = m;
                }
            }
            "setMonth" => {
                if let Ok(m) = Month::new(self.prefs.calendar, self.view.year, n as u8) {
                    self.show_month(m);
                }
            }
            "setYear" => {
                if let Ok(m) = self.view.with_year(n as i32) {
                    self.show_month(m);
                }
            }
            "togglePin" => {
                let d = Day::parse_iso(s).unwrap_or(self.sel);
                let mut pins = self.pins();
                gahshomar_core::pins::toggle_pin(&mut pins, d);
                self.state.pins = pins.iter().map(|d| d.to_iso()).collect();
                self.save_state();
            }
            "unpin" => {
                self.state.pins.retain(|p| p != s);
                self.save_state();
            }
            "movePin" => {
                let from = arg.get("from").and_then(Value::as_u64).unwrap_or(0) as usize;
                let to = arg.get("to").and_then(Value::as_u64).unwrap_or(0) as usize;
                let mut pins = self.pins();
                if from < pins.len() && to < pins.len() {
                    gahshomar_core::pins::move_pin(&mut pins, from, to);
                    self.state.pins = pins.iter().map(|d| d.to_iso()).collect();
                    self.save_state();
                }
            }
            "clearPins" => {
                self.state.pins.clear();
                self.save_state();
            }
            "setPref" => {
                let key = arg.get("key").and_then(Value::as_str).unwrap_or("");
                let v = arg.get("value").cloned().unwrap_or(Value::Null);
                match (key, v.as_str(), v.as_bool()) {
                    ("lang", Some(l), _) => {
                        self.prefs.lang = if l == "fa" { Lang::Fa } else { Lang::En };
                    }
                    ("weekStart", Some(w), _) => {
                        if let Some(w) = store::weekday_from(w) {
                            self.prefs.week_start = w;
                        }
                    }
                    ("monthNames", Some(m), _) => {
                        self.prefs.month_names = if m == "afghan" { MonthNames::Afghan } else { MonthNames::Iranian };
                    }
                    ("occasions", _, Some(b)) => self.prefs.occasions = b,
                    _ => return json!({"ok": false}),
                }
                self.save_prefs();
            }
            "setWidths" => {
                for (k, slot) in [
                    ("side", &mut self.state.side),
                    ("month3", &mut self.state.month3),
                    ("side3", &mut self.state.side3),
                ] {
                    if let Some(w) = arg.get(k).and_then(Value::as_f64) {
                        *slot = w.round();
                    }
                }
                self.save_state();
            }
            "toured" => {
                self.state.toured = true;
                self.save_state();
            }
            "removeSamples" => {
                self.book.remove_samples();
                self.save_events();
            }
            "deleteEvent" => {
                if self.book.remove(s) {
                    self.save_events();
                    return json!({"ok": true, "msg": self.fmt().t("deleted")});
                }
            }
            "saveEvent" => return self.save_event(arg),
            _ => return json!({"ok": false}),
        }
        ok
    }

    // ---------- the event editor ----------

    /// What the editor starts with: the event (or a new one on the selected day's Persian date)
    /// and the choices for its fields.
    pub fn editor(&self, id: &str) -> Value {
        let f = self.fmt();
        let (ev, is_new) = match self.book.get(id) {
            Some(e) => (e.clone(), false),
            None => {
                let p = self.sel.persian();
                (
                    YearlyEvent {
                        id: String::new(),
                        title: String::new(),
                        title_en: None,
                        calendar: CalendarKind::Persian,
                        month: p.month,
                        // A yearly event is on a day of today's calendar: 32 Khordad 1302
                        // starts one on 31 Khordad.
                        day: p.day.min(gahshomar_core::day::max_month_length(CalendarKind::Persian, p.month)),
                        year: None,
                        alarm: 1,
                        note: String::new(),
                        sample: false,
                    },
                    true,
                )
            }
        };
        let c = ev.calendar;
        json!({
            "isNew": is_new,
            "id": ev.id,
            "title": if is_new { String::new() } else { ev.display_title(f.lang).to_string() },
            "cal": cal_key(c),
            "m": ev.month,
            "d": ev.day,
            "y": ev.year.map(|y| f.num(y as i64)).unwrap_or_default(),
            "alarm": ev.alarm,
            "note": ev.note,
            "months": (1..=12).map(|m| json!({"m": m, "name": format::month_name(c, m, f.lang, f.names), "days": gahshomar_core::day::max_month_length(c, m)})).collect::<Vec<_>>(),
            "dayNums": (1..=31).map(|d| f.num(d)).collect::<Vec<_>>(),
            "alarms": ([-1, 0, 1, 3, 7]).iter().map(|a| json!({"a": a, "text": f.t(&format!("rem{a}"))})).collect::<Vec<_>>(),
        })
    }

    /// Reads the editor's fields into an event. Returns the event, or the message for a bad year.
    fn draft(&self, arg: &Value) -> Result<(YearlyEvent, Option<&YearlyEvent>), String> {
        let f = self.fmt();
        let id = arg.get("id").and_then(Value::as_str).unwrap_or("");
        let old = self.book.get(id);
        let cal = arg.get("cal").and_then(Value::as_str).and_then(cal_from).unwrap_or(CalendarKind::Persian);
        let m = arg.get("m").and_then(Value::as_u64).unwrap_or(1).clamp(1, 12) as u8;
        let d = (arg.get("d").and_then(Value::as_u64).unwrap_or(1) as u8)
            .clamp(1, gahshomar_core::day::max_month_length(cal, m));
        let y_text = format::normalize_digits(arg.get("y").and_then(Value::as_str).unwrap_or("")).trim().to_string();
        let year = if y_text.is_empty() {
            None
        } else {
            match y_text.parse::<i32>() {
                Ok(y) if y_text.len() <= 4 => Some(y),
                _ => return Err(f.t("badYear")),
            }
        };
        let title = arg.get("title").and_then(Value::as_str).unwrap_or("").trim().to_string();
        let alarm = arg.get("alarm").and_then(Value::as_i64).unwrap_or(1) as i8;
        let note = arg.get("note").and_then(Value::as_str).unwrap_or("").trim().to_string();
        Ok((
            YearlyEvent {
                id: id.to_string(),
                title,
                title_en: None,
                calendar: cal,
                month: m,
                day: d,
                year,
                alarm,
                note,
                sample: false,
            },
            old,
        ))
    }

    /// The editor's live preview: the next dates, or what is wrong.
    pub fn editor_check(&self, arg: &Value) -> Value {
        let f = self.fmt();
        let (mut ev, _) = match self.draft(arg) {
            Ok(x) => x,
            Err(msg) => return json!({"problem": msg, "badYear": true}),
        };
        if ev.title.is_empty() {
            ev.title = "-".into();
        }
        if ev.id.is_empty() {
            ev.id = "draft".into();
        }
        if let Err(p) = ev.validate(self.today) {
            return json!({"problem": f.t(problem_key(p)), "badYear": p == EventProblem::BadYear});
        }
        let occ = ev.occurrences(self.today, self.today.add_days_clamped(365 * 5));
        let g = |d: Day| format!("{} {}", f.wshort(d), f.long(d, CalendarKind::Gregorian));
        let Some(first) = occ.first() else { return json!({"problem": ""}) };
        let age = f.years(first.ordinal);
        let n = self.today.days_until(first.date);
        let rel = match n {
            0 => f.t("todayW"),
            1 => f.t("tomorrow"),
            _ => fill(&f.t("inN"), &[&f.days(n as i64)]),
        };
        let next = format!(
            "{}: {}{} ({})",
            f.t("next"),
            g(first.date),
            if age.is_empty() { String::new() } else { f.sep().to_string() + &age },
            rel
        );
        let rest: Vec<String> = occ.iter().skip(1).take(3).map(|o| g(o.date)).collect();
        let then = if rest.is_empty() { String::new() } else { format!("{}: {}", f.t("then"), rest.join(f.sep())) };
        let clamp = ev.calendar == CalendarKind::Persian && ev.month == 12 && ev.day == 30;
        json!({"problem": "", "next": next, "then": then, "clamp": if clamp { f.t("clamp") } else { String::new() }})
    }

    fn save_event(&mut self, arg: &Value) -> Value {
        let f = self.fmt();
        let (mut ev, old) = match self.draft(arg) {
            Ok(x) => x,
            Err(msg) => return json!({"ok": false, "field": "year", "msg": msg}),
        };
        if ev.title.is_empty() {
            return json!({"ok": false, "field": "title", "msg": f.t("needTitle")});
        }
        // A sample keeps its two-language title while the user leaves the title alone; one the
        // user makes their own gets a fresh id, so it cannot clash with another first run's example.
        let mut replaces = None;
        if let Some(o) = old.cloned() {
            let keep = o.sample && o.display_title(f.lang) == ev.title;
            if keep {
                ev.title = o.title.clone();
                ev.title_en = o.title_en.clone();
                ev.sample = true;
            } else if o.sample {
                replaces = Some(o.id.clone());
                ev.id = new_id();
            }
        }
        if ev.id.is_empty() {
            ev.id = new_id();
        }
        match self.book.upsert(ev, self.today) {
            Ok(()) => {
                // The sample goes only once its replacement is in.
                if let Some(id) = replaces {
                    self.book.remove(&id);
                }
                self.save_events();
                json!({"ok": true, "msg": f.t("saved")})
            }
            Err(p) => {
                json!({"ok": false, "field": if p == EventProblem::BadYear { "year" } else { "" }, "msg": f.t(problem_key(p))})
            }
        }
    }

    // ---------- export and backups ----------

    /// The export dialog: the events to pick from, the year choices and the default.
    pub fn export_info(&self) -> Value {
        let f = self.fmt();
        let events: Vec<Value> = self
            .book
            .events()
            .iter()
            .map(|e| json!({"id": e.id, "title": e.display_title(f.lang), "every": format::every_text(e, f.lang, f.names), "color": EVENT_COLOR}))
            .collect();
        json!({
            "events": events,
            "years": EXPORT_YEARS.iter().map(|y| json!({"y": y, "text": fill(if f.lang == Lang::Fa { "{} سال" } else { "{} years" }, &[&f.num(*y as i64)])})).collect::<Vec<_>>(),
            "defaultYears": DEFAULT_EXPORT_YEARS,
        })
    }

    fn ics(&self, arg: &Value, stamp: &str) -> Option<gahshomar_core::IcsExport> {
        let f = self.fmt();
        let ids: Vec<String> =
            arg.get("ids")?.as_array()?.iter().filter_map(|v| v.as_str().map(String::from)).collect();
        if ids.is_empty() {
            return None;
        }
        let picked: Vec<YearlyEvent> = self.book.events().iter().filter(|e| ids.contains(&e.id)).cloned().collect();
        let opts = IcsOptions {
            from: self.today,
            years: arg.get("years").and_then(Value::as_u64).unwrap_or(DEFAULT_EXPORT_YEARS as u64) as u32,
            include_reminders: arg.get("reminders").and_then(Value::as_bool).unwrap_or(true),
            lang: f.lang,
            month_names: f.names,
            stamp: stamp.to_string(),
        };
        Some(export_ics(&picked, &opts))
    }

    /// "3 events, 60 dates, until 5 Esfand 1424 (24 February 2046)." for the picked events.
    pub fn export_summary(&self, arg: &Value) -> String {
        let f = self.fmt();
        match self.ics(arg, "20000101T000000Z") {
            None => f.t("xNone"),
            Some(x) => {
                let until = format!(
                    "{} ({})",
                    f.long(x.until, CalendarKind::Persian),
                    f.long(x.until, CalendarKind::Gregorian)
                );
                let pat = if f.lang == Lang::Fa {
                    "{} رویداد، {} تاریخ، تا {}."
                } else {
                    "{} events, {} dates, until {}."
                };
                fill(pat, &[&f.num(x.events as i64), &f.num(x.dates as i64), &until])
            }
        }
    }

    /// The .ics text for the picked events; `stamp` is the time of export (UTC, `YYYYMMDDTHHMMSSZ`).
    pub fn export_text(&self, arg: &Value, stamp: &str) -> Option<String> {
        self.ics(arg, stamp).map(|x| x.text)
    }

    pub fn backup_text(&self) -> String {
        self.book.to_backup_json()
    }

    /// Adds the events of a backup; returns the message to show.
    pub fn restore(&mut self, text: &str) -> Value {
        self.reload_if_changed();
        let f = self.fmt();
        match self.book.merge_backup(text) {
            Ok(n) => {
                self.save_events();
                let pat = if f.lang == Lang::Fa { "{} رویداد افزوده شد" } else { "{} events added" };
                json!({"ok": true, "msg": fill(pat, &[&f.num(n as i64)])})
            }
            Err(_) => json!({"ok": false, "msg": f.t("bkBad")}),
        }
    }

    /// The last day an export of `years` covers, for tests and the summary.
    pub fn export_until(&self, years: u32) -> Day {
        export_until(self.today, years)
    }
}

/// One-letter weekday names for the narrowest month grids (ش ی د س چ پ ج in Persian).
pub fn narrow_weekday(w: Weekday, lang: Lang) -> String {
    match lang {
        Lang::Fa => ["ی", "د", "س", "چ", "پ", "ج", "ش"][w.index() as usize].to_string(),
        _ => format::weekday_name(w, lang, true).chars().take(2).collect(),
    }
}

fn new_id() -> String {
    let n = std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_nanos()).unwrap_or(0);
    format!("e{:x}", n)
}

#[cfg(test)]
mod tests;
