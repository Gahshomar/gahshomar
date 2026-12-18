//! Personal yearly events, the user's event book, and what falls on which day.
//!
//! An event repeats every year on a date of its own calendar (usually Persian).
//! In years where that date does not exist (30 Esfand in a common year, or
//! 29 February), it falls on the last day of that month.
//!
//! The JSON shape of events is the one the web prototype stored and backed up
//! (`{id, title, titleEn?, kind, cal?, m, d, y?, list, alarm, note, sample?}`),
//! so its localStorage data and backup files load unchanged.

use serde::{Deserialize, Serialize};
use serde_json::Value;

use crate::day::{max_month_length, month_length, CalendarKind, Day};
use crate::format::Lang;
use crate::occasions::occasions_between;
use crate::Error;

/// Longest title and note kept, in characters.
pub const MAX_TITLE: usize = 80;
/// See [`MAX_TITLE`].
pub const MAX_NOTE: usize = 400;
/// The reminder choices: none, on the day at 9:00, or 1, 3 or 7 days before at 9:00.
pub const ALARMS: [i8; 5] = [-1, 0, 1, 3, 7];
/// The earliest year an event may start in, per calendar.
pub const MIN_EVENT_YEAR_PERSIAN: i32 = 1200;
/// See [`MIN_EVENT_YEAR_PERSIAN`].
pub const MIN_EVENT_YEAR_GREGORIAN: i32 = 1821;

/// Legacy event type, kept only so older records round-trip (see `YearlyEvent::kind`).
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub enum EventKind {
    #[default]
    Birthday,
    Anniversary,
    Memorial,
    Other,
}

/// The lists ("calendars") things belong to, each with its own colour in the UI.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub enum ListId {
    /// Personal events.
    #[serde(rename = "ME")]
    Personal,
    /// Family events.
    #[serde(rename = "FAM")]
    Family,
    /// The built-in cultural occasions. Events cannot be in this list.
    #[serde(rename = "OCC")]
    Occasions,
}

impl ListId {
    /// Every list, in display order.
    pub const ALL: [ListId; 3] = [ListId::Personal, ListId::Family, ListId::Occasions];

    /// The list's name.
    pub fn name(self, lang: Lang) -> &'static str {
        match (self, lang) {
            (ListId::Personal, Lang::En) => "Personal",
            (ListId::Family, Lang::En) => "Family",
            (ListId::Occasions, Lang::En) => "Cultural occasions",
            (ListId::Personal, Lang::Fa) => "شخصی",
            (ListId::Family, Lang::Fa) => "خانواده",
            (ListId::Occasions, Lang::Fa) => "مناسبت‌های فرهنگی",
        }
    }
}

/// An event that repeats every year on the same date of its calendar.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub struct YearlyEvent {
    /// Unique within a book. The app makes it up (the prototype used `"e" + Date.now().toString(36)`).
    pub id: String,
    pub title: String,
    /// English title, used for the built-in samples when the language is not Persian.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[cfg_attr(feature = "wasm", tsify(optional))]
    pub title_en: Option<String>,
    /// Legacy: events once had a type (birthday, anniversary...). Amir dropped it
    /// (2026-12-18); it is still read and written back so older records round-trip,
    /// but nothing shows it or depends on it. New events leave it out (Other).
    #[serde(default)]
    #[cfg_attr(feature = "wasm", tsify(optional))]
    pub kind: EventKind,
    /// The calendar the date repeats in. Persian unless said otherwise.
    #[serde(rename = "cal", default, deserialize_with = "null_as_default")]
    pub calendar: CalendarKind,
    /// Month, 1 to 12.
    #[serde(rename = "m")]
    pub month: u8,
    /// Day of month, 1 to 31.
    #[serde(rename = "d")]
    pub day: u8,
    /// The year it started (birth year, wedding year…), in the same calendar.
    /// Optional: with it the app can show ages and counts.
    #[serde(rename = "y", default, skip_serializing_if = "Option::is_none")]
    #[cfg_attr(feature = "wasm", tsify(optional))]
    pub year: Option<i32>,
    pub list: ListId,
    /// Reminder in the exported calendar: -1 none, 0 on the day at 9:00, or
    /// 1, 3 or 7 days before at 9:00.
    pub alarm: i8,
    #[serde(default, deserialize_with = "null_as_default")]
    pub note: String,
    /// One of the built-in sample events.
    #[serde(default, skip_serializing_if = "core::ops::Not::not", deserialize_with = "null_as_default")]
    #[cfg_attr(feature = "wasm", tsify(optional))]
    pub sample: bool,
}

/// Why an event cannot be saved.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub enum EventProblem {
    EmptyId,
    /// Longer than 64 characters, or holds control characters.
    BadId,
    EmptyTitle,
    BadMonth,
    BadDay,
    /// Before the earliest allowed year or after this year.
    BadYear,
    BadList,
    BadAlarm,
}

/// One yearly return of an event.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub struct Occurrence {
    pub date: Day,
    /// The year of the event's calendar it falls in.
    pub year: i32,
    /// Years since the start year (age, anniversary number), when the event has one.
    #[cfg_attr(feature = "wasm", tsify(optional))]
    pub ordinal: Option<u32>,
    /// True when the date was moved to the end of a shorter month (30 Esfand in a common year).
    pub clamped: bool,
}

impl YearlyEvent {
    /// The title to show: the English title of a sample when the language is not Persian.
    pub fn display_title(&self, lang: Lang) -> &str {
        match (&self.title_en, self.sample, lang) {
            (Some(t), true, Lang::En) if !t.is_empty() => t,
            _ => &self.title,
        }
    }

    /// Checks an event before saving. `today` sets the latest allowed start year.
    pub fn validate(&self, today: Day) -> Result<(), EventProblem> {
        if self.id.is_empty() {
            return Err(EventProblem::EmptyId);
        }
        if !id_ok(&self.id) {
            return Err(EventProblem::BadId);
        }
        if self.title.trim().is_empty() {
            return Err(EventProblem::EmptyTitle);
        }
        if !(1..=12).contains(&self.month) {
            return Err(EventProblem::BadMonth);
        }
        if self.day < 1 || self.day > max_month_length(self.calendar, self.month) {
            return Err(EventProblem::BadDay);
        }
        if let Some(y) = self.year {
            let min = match self.calendar {
                CalendarKind::Persian => MIN_EVENT_YEAR_PERSIAN,
                CalendarKind::Gregorian => MIN_EVENT_YEAR_GREGORIAN,
            };
            if y < min || y > today.ymd(self.calendar).year {
                return Err(EventProblem::BadYear);
            }
        }
        if self.list == ListId::Occasions {
            return Err(EventProblem::BadList);
        }
        if !ALARMS.contains(&self.alarm) {
            return Err(EventProblem::BadAlarm);
        }
        Ok(())
    }

    /// Reads an event the way the prototype's backup restore did: lenient about
    /// types (numbers as strings, `y: ""`, `sample: 1`), strict about the date,
    /// and trimming over-long text. Returns `None` for something that is not an event.
    pub fn from_json_lenient(v: &Value) -> Option<Self> {
        let o = v.as_object()?;
        let id = o.get("id")?.as_str()?.to_string();
        let title = o.get("title")?.as_str()?;
        let calendar = match o.get("cal").and_then(Value::as_str) {
            None | Some("persian") => CalendarKind::Persian,
            Some("gregorian") => CalendarKind::Gregorian,
            Some(_) => return None,
        };
        let int = |k: &str| -> Option<i64> {
            match o.get(k)? {
                Value::Number(n) => n.as_i64().or_else(|| n.as_f64().filter(|f| f.fract() == 0.0).map(|f| f as i64)),
                Value::String(s) => s.trim().parse().ok(),
                _ => None,
            }
        };
        let month = int("m").filter(|m| (1..=12).contains(m))? as u8;
        let day = int("d").filter(|d| (1..=31).contains(d))? as u8;
        if id.is_empty() || !id_ok(&id) || day > max_month_length(calendar, month) {
            return None;
        }
        let kind = o.get("kind").and_then(|k| serde_json::from_value(k.clone()).ok()).unwrap_or(EventKind::Other);
        let list = match o.get("list").and_then(Value::as_str) {
            Some("FAM") => ListId::Family,
            _ => ListId::Personal,
        };
        let alarm = int("alarm").map(|a| a as i8).filter(|a| ALARMS.contains(a)).unwrap_or(-1);
        let truthy = |k: &str| match o.get(k) {
            Some(Value::Bool(b)) => *b,
            Some(Value::Number(n)) => n.as_f64() != Some(0.0),
            Some(Value::String(s)) => !s.is_empty(),
            _ => false,
        };
        Some(YearlyEvent {
            id,
            title: truncate(title, MAX_TITLE),
            title_en: o.get("titleEn").and_then(Value::as_str).map(|t| truncate(t, MAX_TITLE)),
            kind,
            calendar,
            month,
            day,
            year: int("y").filter(|y| *y > 0).map(|y| y as i32),
            list,
            alarm,
            note: truncate(o.get("note").and_then(Value::as_str).unwrap_or(""), MAX_NOTE),
            sample: truthy("sample"),
        })
    }

    /// The event's day in `year` of its calendar, or `None` before its start
    /// year or when the year is out of range.
    pub fn occurrence_in(&self, year: i32) -> Option<Occurrence> {
        if self.year.is_some_and(|y| year < y) {
            return None;
        }
        let len = month_length(self.calendar, year, self.month)?;
        let day = self.day.min(len);
        let date = Day::from_ymd(self.calendar, year, self.month, day).ok()?;
        Some(Occurrence { date, year, ordinal: self.year.map(|y| (year - y) as u32), clamped: day != self.day })
    }

    /// Every return of the event from `from` to `to`, both included, in date order.
    pub fn occurrences(&self, from: Day, to: Day) -> Vec<Occurrence> {
        if to < from {
            return Vec::new();
        }
        (from.ymd(self.calendar).year..=to.ymd(self.calendar).year)
            .filter_map(|y| self.occurrence_in(y))
            .filter(|o| o.date >= from && o.date <= to)
            .collect()
    }

    /// The first return on or after `from`.
    pub fn next_occurrence(&self, from: Day) -> Option<Occurrence> {
        let y = from.ymd(self.calendar).year;
        (y..=y + 1).filter_map(|y| self.occurrence_in(y)).find(|o| o.date >= from)
    }
}

/// Ids end up in .ics UIDs: no control characters, at most 64 characters.
pub(crate) fn id_ok(id: &str) -> bool {
    id.chars().count() <= 64 && !id.chars().any(char::is_control)
}

/// Reads a field that may be present but `null` or `undefined` (common in
/// TypeScript object spreads) as its default.
fn null_as_default<'de, D, T>(d: D) -> Result<T, D::Error>
where
    D: serde::Deserializer<'de>,
    T: Deserialize<'de> + Default,
{
    Ok(Option::<T>::deserialize(d)?.unwrap_or_default())
}

fn truncate(s: &str, n: usize) -> String {
    s.chars().take(n).collect()
}

/// Which lists to show. Lists not named are hidden.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub struct Filter {
    pub lists: Vec<ListId>,
}

impl Default for Filter {
    fn default() -> Self {
        Filter { lists: ListId::ALL.to_vec() }
    }
}

impl Filter {
    /// Whether things in `list` are shown.
    pub fn shows(&self, list: ListId) -> bool {
        self.lists.contains(&list)
    }
}

/// What an [`Item`] is.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub enum ItemKind {
    /// One of the user's yearly events.
    Event,
    /// A built-in cultural occasion.
    Occasion,
}

/// Something on a day: a return of a yearly event, or an occasion.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub struct Item {
    pub date: Day,
    pub kind: ItemKind,
    pub list: ListId,
    /// The event id, or the occasion key (see `occasionName`).
    pub id: String,
    /// The year of the event's calendar (Persian year for occasions).
    pub year: i32,
    /// Years since the event's start year, when it has one.
    #[cfg_attr(feature = "wasm", tsify(optional))]
    pub ordinal: Option<u32>,
}

/// The user's yearly events.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct EventBook {
    events: Vec<YearlyEvent>,
}

/// The backup file: `{"app": "gahshomar", "v": 2, "events": [...]}`.
#[derive(Serialize)]
struct Backup<'a> {
    app: &'static str,
    v: u32,
    events: &'a [YearlyEvent],
}

/// The backup format version written. Version 2 files from the prototype read unchanged.
pub const BACKUP_VERSION: u32 = 2;

impl EventBook {
    /// An empty book.
    pub fn new() -> Self {
        Self::default()
    }

    /// A book holding the built-in sample events, shown until the user removes them.
    pub fn with_samples() -> Self {
        EventBook { events: sample_events() }
    }

    /// A book for a first visit: the single example event on today's Persian date.
    pub fn with_welcome(today: Day) -> Self {
        EventBook { events: vec![welcome_event(today)] }
    }

    /// A book from a list of events. Events with a repeated id after the first are dropped.
    pub fn from_events(events: Vec<YearlyEvent>) -> Self {
        let mut b = Self::new();
        for e in events {
            if b.get(&e.id).is_none() {
                b.events.push(e);
            }
        }
        b
    }

    /// Reads events from JSON: a bare array of events, a backup file, or the
    /// prototype's localStorage record (`{v, events, prefs}`). Events that do
    /// not pass the lenient check are skipped.
    pub fn from_json(json: &str) -> Result<Self, Error> {
        let v: Value = serde_json::from_str(json).map_err(|_| Error::BadJson)?;
        let arr = match &v {
            Value::Array(a) => a,
            Value::Object(o) => o.get("events").and_then(Value::as_array).ok_or(Error::NotABackup)?,
            _ => return Err(Error::NotABackup),
        };
        Ok(Self::from_events(arr.iter().filter_map(YearlyEvent::from_json_lenient).collect()))
    }

    /// The events as a JSON array, for the app's own storage.
    pub fn to_json(&self) -> String {
        serde_json::to_string(&self.events).unwrap_or_else(|_| "[]".into())
    }

    /// A backup file the user can download and restore elsewhere.
    pub fn to_backup_json(&self) -> String {
        serde_json::to_string_pretty(&Backup { app: "gahshomar", v: BACKUP_VERSION, events: &self.events })
            .unwrap_or_default()
    }

    /// Adds the events of a backup file whose ids are not in the book yet.
    /// Returns how many were added. Fails when the file is not a Gahshomar backup.
    pub fn merge_backup(&mut self, json: &str) -> Result<usize, Error> {
        let v: Value = serde_json::from_str(json).map_err(|_| Error::BadJson)?;
        if v.get("app").and_then(Value::as_str) != Some("gahshomar") {
            return Err(Error::NotABackup);
        }
        let arr = v.get("events").and_then(Value::as_array).ok_or(Error::NotABackup)?;
        let before = self.events.len();
        for e in arr.iter().filter_map(YearlyEvent::from_json_lenient) {
            if self.get(&e.id).is_none() {
                self.events.push(e);
            }
        }
        Ok(self.events.len() - before)
    }

    /// All events, in the order they were added.
    pub fn events(&self) -> &[YearlyEvent] {
        &self.events
    }

    /// The event with this id.
    pub fn get(&self, id: &str) -> Option<&YearlyEvent> {
        self.events.iter().find(|e| e.id == id)
    }

    /// Adds an event, or replaces the one with the same id (keeping its place).
    /// The event is validated first.
    pub fn upsert(&mut self, event: YearlyEvent, today: Day) -> Result<(), EventProblem> {
        event.validate(today)?;
        let event = YearlyEvent {
            title: truncate(event.title.trim(), MAX_TITLE),
            note: truncate(event.note.trim(), MAX_NOTE),
            ..event
        };
        match self.events.iter_mut().find(|e| e.id == event.id) {
            Some(slot) => *slot = event,
            None => self.events.push(event),
        }
        Ok(())
    }

    /// Removes the event with this id. Returns whether there was one.
    pub fn remove(&mut self, id: &str) -> bool {
        let before = self.events.len();
        self.events.retain(|e| e.id != id);
        self.events.len() != before
    }

    /// Whether any sample event is left.
    pub fn has_samples(&self) -> bool {
        self.events.iter().any(|e| e.sample)
    }

    /// Removes the sample events.
    pub fn remove_samples(&mut self) {
        self.events.retain(|e| !e.sample);
    }

    /// Everything from `from` to `to`, both included, sorted by date. On one day,
    /// events come first in book order, then occasions.
    pub fn items_between(&self, from: Day, to: Day, filter: &Filter) -> Vec<Item> {
        let mut out = Vec::new();
        for e in self.events.iter().filter(|e| filter.shows(e.list)) {
            for o in e.occurrences(from, to) {
                out.push(Item {
                    date: o.date,
                    kind: ItemKind::Event,
                    list: e.list,
                    id: e.id.clone(),
                    year: o.year,
                    ordinal: o.ordinal,
                });
            }
        }
        if filter.shows(ListId::Occasions) {
            for o in occasions_between(from, to) {
                out.push(Item {
                    date: o.date,
                    kind: ItemKind::Occasion,
                    list: ListId::Occasions,
                    id: o.key,
                    year: o.persian_year,
                    ordinal: None,
                });
            }
        }
        // Stable sort keeps events before occasions on the same day.
        out.sort_by_key(|i| (i.date, i.kind == ItemKind::Occasion));
        out
    }

    /// Everything on one day.
    pub fn items_on(&self, day: Day, filter: &Filter) -> Vec<Item> {
        self.items_between(day, day, filter)
    }

    /// What is coming: everything from `from` up to `days` days later, both included.
    pub fn upcoming(&self, from: Day, days: u32, filter: &Filter) -> Vec<Item> {
        self.items_between(from, from.add_days(days as i32), filter)
    }
}

/// The built-in sample events (titles in Persian, with English titles).
pub fn sample_events() -> Vec<YearlyEvent> {
    let s = |id: &str, title: &str, en: &str, kind, m, d, y, list, alarm| YearlyEvent {
        id: id.into(),
        title: title.into(),
        title_en: Some(en.into()),
        kind,
        calendar: CalendarKind::Persian,
        month: m,
        day: d,
        year: Some(y),
        list,
        alarm,
        note: String::new(),
        sample: true,
    };
    use EventKind::*;
    use ListId::*;
    vec![
        s("s1", "تولد سارا", "Sara's birthday", Birthday, 9, 28, 1371, Family, 1),
        s("s2", "سالگرد ازدواج", "Wedding anniversary", Anniversary, 5, 12, 1395, Personal, 7),
        s("s3", "سالگرد پدربزرگ", "Baba Bozorg's memorial", Memorial, 11, 3, 1380, Family, 3),
        s("s4", "تولد مامان", "Maman's birthday", Birthday, 12, 5, 1338, Family, 3),
        s("s5", "تولد رادوین", "Radvin's birthday", Birthday, 4, 2, 1400, Personal, 1),
    ]
}

/// The one example event a first visit starts with: a yearly event on today's Persian date,
/// so the user sees how events look and can open, edit or remove it. Marked as a sample.
pub fn welcome_event(today: Day) -> YearlyEvent {
    let p = today.persian();
    YearlyEvent {
        id: "welcome".into(),
        title: "نمونه: رویداد سالانهٔ من".into(),
        title_en: Some("Example: my yearly event".into()),
        kind: EventKind::Other,
        calendar: CalendarKind::Persian,
        month: p.month,
        day: p.day,
        year: None,
        list: ListId::Personal,
        alarm: 1,
        note: String::new(),
        sample: true,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn d(s: &str) -> Day {
        Day::parse_iso(s).unwrap()
    }

    fn ev(id: &str, m: u8, dd: u8, y: Option<i32>) -> YearlyEvent {
        YearlyEvent {
            id: id.into(),
            title: "t".into(),
            title_en: None,
            kind: EventKind::Birthday,
            calendar: CalendarKind::Persian,
            month: m,
            day: dd,
            year: y,
            list: ListId::Personal,
            alarm: 1,
            note: String::new(),
            sample: false,
        }
    }

    #[test]
    fn welcome_event_is_on_today_every_year() {
        let today = d("2026-12-18");
        let b = EventBook::with_welcome(today);
        assert_eq!(b.events().len(), 1);
        let e = &b.events()[0];
        assert!(e.sample);
        assert_eq!((e.month, e.day), (9, 27));
        assert!(e.validate(today).is_ok());
        let all = Filter { lists: vec![ListId::Personal] };
        assert_eq!(b.items_on(today, &all).len(), 1);
    }

    #[test]
    fn esfand_30_clamps() {
        let e = ev("x", 12, 30, None);
        let o = e.occurrence_in(1404).unwrap();
        assert_eq!(o.date, Day::from_persian(1404, 12, 29).unwrap());
        assert!(o.clamped);
        let o = e.occurrence_in(1403).unwrap();
        assert_eq!(o.date.to_iso(), "2025-03-20");
        assert!(!o.clamped);
    }

    #[test]
    fn feb_29_clamps() {
        let e = YearlyEvent { calendar: CalendarKind::Gregorian, ..ev("x", 2, 29, Some(2000)) };
        assert_eq!(e.occurrence_in(2025).unwrap().date.to_iso(), "2025-02-28");
        assert_eq!(e.occurrence_in(2024).unwrap().date.to_iso(), "2024-02-29");
        assert_eq!(e.occurrence_in(2025).unwrap().ordinal, Some(25));
        assert!(e.occurrence_in(1999).is_none());
    }

    #[test]
    fn ages_and_next() {
        let e = ev("x", 9, 28, Some(1371));
        let n = e.next_occurrence(d("2026-12-18")).unwrap();
        assert_eq!(n.date.to_iso(), "2026-12-19");
        assert_eq!(n.ordinal, Some(34));
        let n = e.next_occurrence(d("2026-12-20")).unwrap();
        assert_eq!(n.year, 1406);
        // No returns before the start year; the start year itself is the 0th.
        assert_eq!(e.occurrences(d("1990-01-01"), d("1994-01-01")).len(), 2);
        assert_eq!(e.occurrences(d("1990-01-01"), d("1994-01-01"))[0].ordinal, Some(0));
    }

    #[test]
    fn validation() {
        let today = d("2026-12-18");
        assert_eq!(ev("x", 7, 31, None).validate(today), Err(EventProblem::BadDay));
        assert_eq!(ev("x", 12, 30, None).validate(today), Ok(()));
        assert_eq!(ev("x", 1, 1, Some(1406)).validate(today), Err(EventProblem::BadYear));
        assert_eq!(ev("x", 1, 1, Some(1199)).validate(today), Err(EventProblem::BadYear));
        assert_eq!(
            YearlyEvent { title: "  ".into(), ..ev("x", 1, 1, None) }.validate(today),
            Err(EventProblem::EmptyTitle)
        );
        assert_eq!(YearlyEvent { id: "a\nb".into(), ..ev("x", 1, 1, None) }.validate(today), Err(EventProblem::BadId));
        assert_eq!(YearlyEvent { alarm: 2, ..ev("x", 1, 1, None) }.validate(today), Err(EventProblem::BadAlarm));
    }

    #[test]
    fn prototype_backup_reads() {
        let json = r#"{"app":"gahshomar","v":2,"events":[
            {"id":"s1","title":"تولد سارا","titleEn":"Sara's birthday","kind":"birthday","m":9,"d":28,"y":1371,"list":"FAM","alarm":1,"note":"","sample":1},
            {"id":"e1","title":"x","kind":"weird","m":"3","d":"5","y":"","list":"ZZ","alarm":5},
            {"id":"bad","title":"x","m":7,"d":31},
            {"id":"g","title":"x","cal":"lunar","m":1,"d":1},
            {"title":"no id","m":1,"d":1},
            {"id":"x\r\nATTACH:https://evil/","title":"x","m":1,"d":1}
        ]}"#;
        let mut b = EventBook::new();
        assert_eq!(b.merge_backup(json).unwrap(), 2);
        let s1 = b.get("s1").unwrap();
        assert!(s1.sample);
        assert_eq!(s1.list, ListId::Family);
        assert_eq!(s1.display_title(Lang::En), "Sara's birthday");
        assert_eq!(s1.display_title(Lang::Fa), "تولد سارا");
        let e1 = b.get("e1").unwrap();
        assert_eq!(
            (e1.kind, e1.month, e1.day, e1.year, e1.list, e1.alarm),
            (EventKind::Other, 3, 5, None, ListId::Personal, -1)
        );
        // Merging again adds nothing.
        assert_eq!(b.merge_backup(json).unwrap(), 0);
        assert_eq!(b.merge_backup(r#"{"events":[]}"#), Err(Error::NotABackup));
        assert_eq!(b.merge_backup("nope"), Err(Error::BadJson));
    }

    #[test]
    fn nulls_read_as_missing() {
        let e: YearlyEvent = serde_json::from_str(
            r#"{"id":"a","title":"t","titleEn":null,"kind":"other","cal":null,"m":1,"d":1,"y":null,"list":"ME","alarm":-1,"note":null,"sample":null}"#,
        )
        .unwrap();
        assert_eq!(
            (e.title_en, e.year, e.sample, e.calendar, e.note.as_str()),
            (None, None, false, CalendarKind::Persian, "")
        );
    }

    #[test]
    fn round_trip() {
        let b = EventBook::with_samples();
        let again = EventBook::from_json(&b.to_json()).unwrap();
        assert_eq!(b, again);
        let again = EventBook::from_json(&b.to_backup_json()).unwrap();
        assert_eq!(b, again);
        // The prototype's localStorage record.
        let ls = format!(r#"{{"v":2,"events":{},"prefs":{{"lang":"fa"}}}}"#, b.to_json());
        assert_eq!(EventBook::from_json(&ls).unwrap(), b);
    }

    #[test]
    fn items_order_and_filter() {
        let mut b = EventBook::new();
        let today = d("2026-12-18");
        b.upsert(YearlyEvent { title: " Yalda party ".into(), ..ev("y", 9, 30, None) }, today).unwrap();
        assert_eq!(b.get("y").unwrap().title, "Yalda party");
        let all = b.items_on(d("2026-12-21"), &Filter::default());
        assert_eq!(all.len(), 2);
        assert_eq!(all[0].kind, ItemKind::Event);
        assert_eq!(all[1].id, "yalda");
        let only_occ = b.items_on(d("2026-12-21"), &Filter { lists: vec![ListId::Occasions] });
        assert_eq!(only_occ.len(), 1);
        let up = b.upcoming(today, 365, &Filter::default());
        assert!(up.windows(2).all(|w| w[0].date <= w[1].date));
        assert_eq!(up.iter().filter(|i| i.id == "y").count(), 1);
        assert!(b.remove("y"));
        assert!(!b.remove("y"));
    }
}
