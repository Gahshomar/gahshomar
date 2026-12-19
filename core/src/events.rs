//! Personal yearly events, the user's event book, and what falls on which day.
//!
//! An event repeats every year on a date of its own calendar (usually Persian).
//! In years where that date does not exist (30 Esfand in a common year, or
//! 29 February), it falls on the last day of that month.
//!
//! An event in JSON: `{id, title, titleEn?, cal?, m, d, y?, alarm, note, sample?}`.
//! Unknown fields are ignored when reading.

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

/// An event that repeats every year on the same date of its calendar.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub struct YearlyEvent {
    /// Unique within a book. The app makes it up.
    pub id: String,
    pub title: String,
    /// English title, used for the built-in samples when the language is not Persian.
    #[serde(default, skip_serializing_if = "Option::is_none")]
    #[cfg_attr(feature = "wasm", tsify(optional))]
    pub title_en: Option<String>,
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
    BadAlarm,
    /// A title over 80 or a note over 400 characters (only from stored data:
    /// `upsert` shortens text itself).
    TooLong,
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
        self.check_stored()?;
        if self.year.is_some_and(|y| y > today.ymd(self.calendar).year) {
            return Err(EventProblem::BadYear);
        }
        Ok(())
    }

    /// The checks that need no "today": what every stored event must pass.
    fn check_stored(&self) -> Result<(), EventProblem> {
        if self.id.is_empty() {
            return Err(EventProblem::EmptyId);
        }
        if !id_ok(&self.id) {
            return Err(EventProblem::BadId);
        }
        if self.title.trim().is_empty() {
            return Err(EventProblem::EmptyTitle);
        }
        if self.title.chars().count() > MAX_TITLE
            || self.title_en.as_ref().is_some_and(|t| t.chars().count() > MAX_TITLE)
            || self.note.chars().count() > MAX_NOTE
        {
            return Err(EventProblem::TooLong);
        }
        if !(1..=12).contains(&self.month) {
            return Err(EventProblem::BadMonth);
        }
        if self.day < 1 || self.day > max_month_length(self.calendar, self.month) {
            return Err(EventProblem::BadDay);
        }
        if let Some(y) = self.year {
            if y < min_event_year(self.calendar) {
                return Err(EventProblem::BadYear);
            }
        }
        if !ALARMS.contains(&self.alarm) {
            return Err(EventProblem::BadAlarm);
        }
        Ok(())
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

fn min_event_year(cal: CalendarKind) -> i32 {
    match cal {
        CalendarKind::Persian => MIN_EVENT_YEAR_PERSIAN,
        CalendarKind::Gregorian => MIN_EVENT_YEAR_GREGORIAN,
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

/// Reads one stored event. Strict: anything that is not a well-formed event
/// (wrong types, missing fields, a date that cannot exist, an id, year,
/// reminder or text the app would not save) is an error, never repaired or
/// dropped silently. Unknown fields are ignored.
fn read_event(v: &Value) -> Result<YearlyEvent, Error> {
    let e: YearlyEvent = serde_json::from_value(v.clone()).map_err(|_| Error::BadEvent)?;
    e.check_stored().map_err(|_| Error::BadEvent)?;
    Ok(e)
}

/// Reads a list of stored events, all or nothing.
fn read_events(arr: &[Value]) -> Result<Vec<YearlyEvent>, Error> {
    arr.iter().map(read_event).collect()
}

/// What to show besides the user's own events.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub struct Filter {
    /// Show the built-in cultural occasions.
    pub occasions: bool,
}

impl Default for Filter {
    fn default() -> Self {
        Filter { occasions: true }
    }
}

/// What an [`Item`] is.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, Serialize, Deserialize)]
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
    /// The event id, or the occasion key (see `occasionName`).
    pub id: String,
    /// The year of the event's calendar (Persian year for occasions).
    pub year: i32,
    /// Years since the event's start year, when it has one.
    #[cfg_attr(feature = "wasm", tsify(optional))]
    pub ordinal: Option<u32>,
}

/// How far ahead every app's Coming up list looks, in days (Amir 2026-12-19: a year was too much).
pub const COMING_UP_DAYS: u32 = 60;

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

/// The backup format version written.
pub const BACKUP_VERSION: u32 = 2;

impl EventBook {
    /// An empty book.
    pub fn new() -> Self {
        Self::default()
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

    /// Reads events from JSON: a bare array of events, or an object with an
    /// `events` array (a backup file, or the app's stored record). Strict and
    /// all or nothing: one malformed event fails the whole read with `BadEvent`,
    /// so the app can keep the text aside instead of saving over it.
    pub fn from_json(json: &str) -> Result<Self, Error> {
        let v: Value = serde_json::from_str(json).map_err(|_| Error::BadJson)?;
        let arr = match &v {
            Value::Array(a) => a,
            Value::Object(o) => o.get("events").and_then(Value::as_array).ok_or(Error::NotABackup)?,
            _ => return Err(Error::NotABackup),
        };
        Ok(Self::from_events(read_events(arr)?))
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
    /// Returns how many were added. Fails, adding nothing, when the file is not
    /// a Gahshomar backup or any event in it is malformed (`BadEvent`).
    pub fn merge_backup(&mut self, json: &str) -> Result<usize, Error> {
        let v: Value = serde_json::from_str(json).map_err(|_| Error::BadJson)?;
        if v.get("app").and_then(Value::as_str) != Some("gahshomar") {
            return Err(Error::NotABackup);
        }
        let arr = v.get("events").and_then(Value::as_array).ok_or(Error::NotABackup)?;
        let before = self.events.len();
        for e in read_events(arr)? {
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
        let event = YearlyEvent {
            title: truncate(event.title.trim(), MAX_TITLE),
            title_en: event.title_en.as_deref().map(|t| truncate(t.trim(), MAX_TITLE)),
            note: truncate(event.note.trim(), MAX_NOTE),
            ..event
        };
        event.validate(today)?;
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
        for e in &self.events {
            for o in e.occurrences(from, to) {
                out.push(Item {
                    date: o.date,
                    kind: ItemKind::Event,
                    id: e.id.clone(),
                    year: o.year,
                    ordinal: o.ordinal,
                });
            }
        }
        if filter.occasions {
            for o in occasions_between(from, to) {
                out.push(Item {
                    date: o.date,
                    kind: ItemKind::Occasion,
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
    /// The apps' Coming up lists look [`COMING_UP_DAYS`] ahead.
    pub fn upcoming(&self, from: Day, days: u32, filter: &Filter) -> Vec<Item> {
        self.items_between(from, from.add_days(days as i32), filter)
    }
}

/// The one example event a first visit starts with: a yearly event on today's Persian date,
/// so the user sees how events look and can open, edit or remove it. Marked as a sample.
pub fn welcome_event(today: Day) -> YearlyEvent {
    let p = today.persian();
    YearlyEvent {
        id: "welcome".into(),
        title: "نمونه: رویداد سالانهٔ من".into(),
        title_en: Some("Example: my yearly event".into()),
        calendar: CalendarKind::Persian,
        month: p.month,
        day: p.day,
        year: None,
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
            calendar: CalendarKind::Persian,
            month: m,
            day: dd,
            year: y,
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
        assert_eq!(b.items_on(today, &Filter { occasions: false }).len(), 1);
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
    fn backup_reads() {
        let good = r#"{"id":"s1","title":"تولد سارا","titleEn":"Sara's birthday","m":9,"d":28,"y":1371,"alarm":1,"note":"","sample":true},
            {"id":"e1","title":"x","unknown":"ignored","m":3,"d":5,"alarm":-1,"note":""}"#;
        let file = |extra: &str| format!(r#"{{"app":"gahshomar","v":2,"events":[{good}{extra}]}}"#);
        let mut b = EventBook::new();
        assert_eq!(b.merge_backup(&file("")).unwrap(), 2);
        let s1 = b.get("s1").unwrap();
        assert!(s1.sample);
        assert_eq!(s1.display_title(Lang::En), "Sara's birthday");
        assert_eq!(s1.display_title(Lang::Fa), "تولد سارا");
        assert_eq!(b.get("e1").unwrap().alarm, -1);
        // Merging again adds nothing.
        assert_eq!(b.merge_backup(&file("")).unwrap(), 0);
        // One malformed event fails the whole file, and nothing is added.
        let bad = [
            r#"{"id":"str","title":"x","m":"3","d":"5","alarm":1,"note":""}"#,
            r#"{"id":"noalarm","title":"x","m":3,"d":5,"note":""}"#,
            r#"{"id":"nullalarm","title":"x","m":3,"d":5,"alarm":null,"note":""}"#,
            r#"{"id":"alarm5","title":"x","m":3,"d":5,"alarm":5,"note":""}"#,
            r#"{"id":"alarm300","title":"x","m":3,"d":5,"alarm":300,"note":""}"#,
            r#"{"id":"y0","title":"x","m":3,"d":5,"y":0,"alarm":1,"note":""}"#,
            r#"{"id":"y1150","title":"x","m":3,"d":5,"y":1150,"alarm":1,"note":""}"#,
            r#"{"id":"bad","title":"x","m":7,"d":31,"alarm":1,"note":""}"#,
            r#"{"id":"g","title":"x","cal":"lunar","m":1,"d":1,"alarm":1,"note":""}"#,
            r#"{"title":"no id","m":1,"d":1,"alarm":1,"note":""}"#,
            r#"{"id":"notitle","title":" ","m":1,"d":1,"alarm":1,"note":""}"#,
            r#"{"id":"x\r\nATTACH:https://evil/","title":"x","m":1,"d":1,"alarm":1,"note":""}"#,
        ];
        let long = format!(r#"{{"id":"long","title":"{}","m":1,"d":1,"alarm":1,"note":""}}"#, "x".repeat(81));
        for e in bad.iter().copied().chain([long.as_str()]) {
            let mut fresh = EventBook::new();
            assert_eq!(fresh.merge_backup(&file(&format!(",{e}"))), Err(Error::BadEvent), "{e}");
            assert!(fresh.events().is_empty());
            assert_eq!(EventBook::from_json(&format!("[{e}]")), Err(Error::BadEvent), "{e}");
        }
        assert_eq!(b.merge_backup(r#"{"events":[]}"#), Err(Error::NotABackup));
        assert_eq!(b.merge_backup("nope"), Err(Error::BadJson));
    }

    #[test]
    fn upsert_shortens_text() {
        let mut b = EventBook::new();
        let e = YearlyEvent { title: "x".repeat(100), note: "n".repeat(500), ..ev("x", 1, 1, None) };
        b.upsert(e, d("2026-12-18")).unwrap();
        let e = b.get("x").unwrap();
        assert_eq!((e.title.chars().count(), e.note.chars().count()), (MAX_TITLE, MAX_NOTE));
        assert_eq!(EventBook::from_json(&b.to_json()).unwrap(), b);
    }

    #[test]
    fn nulls_read_as_missing() {
        let e: YearlyEvent = serde_json::from_str(
            r#"{"id":"a","title":"t","titleEn":null,"cal":null,"m":1,"d":1,"y":null,"alarm":-1,"note":null,"sample":null}"#,
        )
        .unwrap();
        assert_eq!(
            (e.title_en, e.year, e.sample, e.calendar, e.note.as_str()),
            (None, None, false, CalendarKind::Persian, "")
        );
    }

    #[test]
    fn round_trip() {
        let mut b = EventBook::with_welcome(d("2026-12-18"));
        b.upsert(ev("x", 9, 28, Some(1371)), d("2026-12-18")).unwrap();
        let again = EventBook::from_json(&b.to_json()).unwrap();
        assert_eq!(b, again);
        let again = EventBook::from_json(&b.to_backup_json()).unwrap();
        assert_eq!(b, again);
        // The app's stored record.
        let ls = format!(r#"{{"v":3,"events":{},"prefs":{{"lang":"fa"}}}}"#, b.to_json());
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
        let no_occ = b.items_on(d("2026-12-21"), &Filter { occasions: false });
        assert_eq!(no_occ.len(), 1);
        assert_eq!(no_occ[0].kind, ItemKind::Event);
        let up = b.upcoming(today, 365, &Filter::default());
        assert!(up.windows(2).all(|w| w[0].date <= w[1].date));
        assert_eq!(up.iter().filter(|i| i.id == "y").count(), 1);
        assert!(b.remove("y"));
        assert!(!b.remove("y"));
    }

    #[test]
    fn coming_up_is_sixty_days() {
        assert_eq!(COMING_UP_DAYS, 60);
        let mut b = EventBook::new();
        let today = d("2026-12-18");
        // 28 Bahman 1405 = 2027-02-17, 61 days after today; 27 Bahman is the 60th day.
        b.upsert(ev("in", 11, 27, None), today).unwrap();
        b.upsert(ev("out", 11, 28, None), today).unwrap();
        let up = b.upcoming(today, COMING_UP_DAYS, &Filter { occasions: false });
        let ids: Vec<_> = up.iter().map(|i| i.id.as_str()).collect();
        assert_eq!(ids, ["in"]);
    }
}
