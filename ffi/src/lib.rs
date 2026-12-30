//! UniFFI bindings of `gahshomar-core` for the native apps (Kotlin on Android).
//!
//! Conventions across the boundary, the same as the WebAssembly bindings:
//! - Dates are ISO 8601 strings (`"2026-12-18"`), always Gregorian.
//! - The core never reads the clock: callers pass "today".
//! - Errors are [`CoreError`], whose variants match the core's stable codes.
//! - A date outside the core's range (1799-03-21 to 3622-03-20, the Persian
//!   years 1178 to 3000) fails with `OutOfRange` wherever it is given: there is
//!   no day the core takes and then converts unchecked.

use std::sync::Mutex;

use gahshomar_core as core;
use gahshomar_core::Day;

uniffi::setup_scaffolding!();

// ---------- errors ----------

#[derive(Debug, Clone, Copy, PartialEq, Eq, uniffi::Error)]
pub enum CoreError {
    InvalidDate,
    OutOfRange,
    BadIsoDate,
    BadJson,
    NotABackup,
    BadEvent,
}

impl std::fmt::Display for CoreError {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{self:?}")
    }
}

impl std::error::Error for CoreError {}

impl From<core::Error> for CoreError {
    fn from(e: core::Error) -> Self {
        match e {
            core::Error::InvalidDate => CoreError::InvalidDate,
            core::Error::OutOfRange => CoreError::OutOfRange,
            core::Error::BadIsoDate => CoreError::BadIsoDate,
            core::Error::BadJson => CoreError::BadJson,
            core::Error::NotABackup => CoreError::NotABackup,
            core::Error::BadEvent => CoreError::BadEvent,
        }
    }
}

type R<T> = Result<T, CoreError>;

fn day(iso: &str) -> R<Day> {
    Ok(Day::parse_iso(iso)?)
}

// ---------- plain enums, mirrored ----------

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, uniffi::Enum)]
pub enum CalendarKind {
    Persian,
    Gregorian,
}

impl From<CalendarKind> for core::CalendarKind {
    fn from(c: CalendarKind) -> Self {
        match c {
            CalendarKind::Persian => core::CalendarKind::Persian,
            CalendarKind::Gregorian => core::CalendarKind::Gregorian,
        }
    }
}

impl From<core::CalendarKind> for CalendarKind {
    fn from(c: core::CalendarKind) -> Self {
        match c {
            core::CalendarKind::Persian => CalendarKind::Persian,
            core::CalendarKind::Gregorian => CalendarKind::Gregorian,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, uniffi::Enum)]
pub enum Weekday {
    Sunday,
    Monday,
    Tuesday,
    Wednesday,
    Thursday,
    Friday,
    Saturday,
}

impl From<Weekday> for core::Weekday {
    fn from(w: Weekday) -> Self {
        core::Weekday::from_index(w as u8)
    }
}

impl From<core::Weekday> for Weekday {
    fn from(w: core::Weekday) -> Self {
        [
            Weekday::Sunday,
            Weekday::Monday,
            Weekday::Tuesday,
            Weekday::Wednesday,
            Weekday::Thursday,
            Weekday::Friday,
            Weekday::Saturday,
        ][w.index() as usize]
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, uniffi::Enum)]
pub enum Lang {
    Fa,
    En,
}

impl From<Lang> for core::Lang {
    fn from(l: Lang) -> Self {
        match l {
            Lang::Fa => core::Lang::Fa,
            Lang::En => core::Lang::En,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, uniffi::Enum)]
pub enum MonthNames {
    Iranian,
    Afghan,
}

impl From<MonthNames> for core::MonthNames {
    fn from(n: MonthNames) -> Self {
        match n {
            MonthNames::Iranian => core::MonthNames::Iranian,
            MonthNames::Afghan => core::MonthNames::Afghan,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, uniffi::Enum)]
pub enum DateStyle {
    Long,
    DayMonth,
    MonthYear,
}

impl From<DateStyle> for core::DateStyle {
    fn from(s: DateStyle) -> Self {
        match s {
            DateStyle::Long => core::DateStyle::Long,
            DateStyle::DayMonth => core::DateStyle::DayMonth,
            DateStyle::MonthYear => core::DateStyle::MonthYear,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, uniffi::Enum)]
pub enum EventProblem {
    EmptyId,
    BadId,
    EmptyTitle,
    BadMonth,
    BadDay,
    BadYear,
    BadAlarm,
    TooLong,
}

impl From<core::EventProblem> for EventProblem {
    fn from(p: core::EventProblem) -> Self {
        use core::EventProblem as P;
        match p {
            P::EmptyId => EventProblem::EmptyId,
            P::BadId => EventProblem::BadId,
            P::EmptyTitle => EventProblem::EmptyTitle,
            P::BadMonth => EventProblem::BadMonth,
            P::BadDay => EventProblem::BadDay,
            P::BadYear => EventProblem::BadYear,
            P::BadAlarm => EventProblem::BadAlarm,
            P::TooLong => EventProblem::TooLong,
        }
    }
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, uniffi::Enum)]
pub enum ItemKind {
    Event,
    Occasion,
}

// ---------- records ----------

#[derive(Debug, Clone, Copy, PartialEq, Eq, Hash, uniffi::Record)]
pub struct Ymd {
    pub year: i32,
    pub month: u8,
    pub day: u8,
}

impl From<core::Ymd> for Ymd {
    fn from(y: core::Ymd) -> Self {
        Ymd { year: y.year, month: y.month, day: y.day }
    }
}

/// A month of one calendar.
#[derive(Debug, Clone, PartialEq, Eq, Hash, uniffi::Record)]
pub struct Month {
    pub calendar: CalendarKind,
    pub year: i32,
    /// 1 to 12.
    pub month: u8,
    /// ISO date of the first day.
    pub first_day: String,
    pub length: u8,
}

impl From<core::Month> for Month {
    fn from(m: core::Month) -> Self {
        Month {
            calendar: m.calendar.into(),
            year: m.year,
            month: m.month,
            first_day: m.first_day.to_iso(),
            length: m.length,
        }
    }
}

fn month_in(m: &Month) -> R<core::Month> {
    Ok(core::Month::new(m.calendar.into(), m.year, m.month)?)
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct GridDay {
    pub date: String,
    pub day_of_month: u8,
    pub in_month: bool,
    pub is_today: bool,
    pub weekday: Weekday,
    /// The same day in the other calendar.
    pub other: Ymd,
    pub has_events: bool,
    pub has_occasions: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct MonthGrid {
    pub month: Month,
    /// The weekday of each column.
    pub weekdays: Vec<Weekday>,
    /// Whole weeks, row by row.
    pub days: Vec<GridDay>,
}

impl From<core::MonthGrid> for MonthGrid {
    fn from(g: core::MonthGrid) -> Self {
        MonthGrid {
            month: g.month.into(),
            weekdays: g.weekdays.into_iter().map(Into::into).collect(),
            days: g
                .days
                .into_iter()
                .map(|d| GridDay {
                    date: d.date.to_iso(),
                    day_of_month: d.day_of_month,
                    in_month: d.in_month,
                    is_today: d.is_today,
                    weekday: d.weekday.into(),
                    other: d.other.into(),
                    has_events: d.has_events,
                    has_occasions: d.has_occasions,
                })
                .collect(),
        }
    }
}

/// An event that repeats every year on the same date of its calendar.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct YearlyEvent {
    pub id: String,
    pub title: String,
    pub title_en: Option<String>,
    pub calendar: CalendarKind,
    pub month: u8,
    pub day: u8,
    /// The year it started, in the same calendar (optional).
    pub year: Option<i32>,
    /// -1 none, 0 on the day, or 1, 3, 7 days before (at 9:00).
    pub alarm: i8,
    pub note: String,
    pub sample: bool,
}

impl From<&core::YearlyEvent> for YearlyEvent {
    fn from(e: &core::YearlyEvent) -> Self {
        YearlyEvent {
            id: e.id.clone(),
            title: e.title.clone(),
            title_en: e.title_en.clone(),
            calendar: e.calendar.into(),
            month: e.month,
            day: e.day,
            year: e.year,
            alarm: e.alarm,
            note: e.note.clone(),
            sample: e.sample,
        }
    }
}

impl From<&YearlyEvent> for core::YearlyEvent {
    fn from(e: &YearlyEvent) -> Self {
        core::YearlyEvent {
            id: e.id.clone(),
            title: e.title.clone(),
            title_en: e.title_en.clone(),
            calendar: e.calendar.into(),
            month: e.month,
            day: e.day,
            year: e.year,
            alarm: e.alarm,
            note: e.note.clone(),
            sample: e.sample,
        }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct Occurrence {
    pub date: String,
    pub year: i32,
    pub ordinal: Option<u32>,
    pub clamped: bool,
}

impl From<core::Occurrence> for Occurrence {
    fn from(o: core::Occurrence) -> Self {
        Occurrence { date: o.date.to_iso(), year: o.year, ordinal: o.ordinal, clamped: o.clamped }
    }
}

/// Something on a day: a return of a yearly event, or an occasion.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct Item {
    pub date: String,
    pub kind: ItemKind,
    /// The event id, or the occasion key (see `occasion_name`).
    pub id: String,
    pub year: i32,
    pub ordinal: Option<u32>,
}

impl From<core::Item> for Item {
    fn from(i: core::Item) -> Self {
        Item {
            date: i.date.to_iso(),
            kind: match i.kind {
                core::ItemKind::Event => ItemKind::Event,
                core::ItemKind::Occasion => ItemKind::Occasion,
            },
            id: i.id,
            year: i.year,
            ordinal: i.ordinal,
        }
    }
}

/// A typed date: the day it names, and the calendar it was read in.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct TypedDate {
    pub date: String,
    pub calendar: CalendarKind,
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct PinRow {
    pub date: String,
    /// Days from the row above; negative when earlier; none on the first row.
    pub from_previous: Option<i32>,
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct Occasion {
    pub key: String,
    pub date: String,
    pub persian_year: i32,
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct IcsOptions {
    pub from: String,
    pub years: u32,
    pub include_reminders: bool,
    pub lang: Lang,
    pub month_names: MonthNames,
    /// DTSTAMP in UTC, `YYYYMMDDTHHMMSSZ`.
    pub stamp: String,
}

#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct IcsExport {
    /// The file contents, with CRLF line ends.
    pub text: String,
    pub events: u32,
    pub dates: u32,
    pub until: String,
}

/// One date an export writes, for apps that put the events into the phone's calendar themselves.
#[derive(Debug, Clone, PartialEq, Eq, uniffi::Record)]
pub struct CalendarDate {
    pub event_id: String,
    pub date: String,
    pub title: String,
    pub description: String,
    /// Days before to remind, at 9:00 (0: on the day); none without a reminder.
    pub alarm: Option<u8>,
}

fn ics_opts(o: &IcsOptions) -> R<core::IcsOptions> {
    Ok(core::IcsOptions {
        from: day(&o.from)?,
        years: o.years,
        include_reminders: o.include_reminders,
        lang: o.lang.into(),
        month_names: o.month_names.into(),
        stamp: o.stamp.clone(),
    })
}

fn ics_out(e: core::IcsExport) -> IcsExport {
    IcsExport { text: e.text, events: e.events, dates: e.dates, until: e.until.to_iso() }
}

// ---------- days and conversion ----------

#[uniffi::export]
pub fn ymd_of(iso: &str, calendar: CalendarKind) -> R<Ymd> {
    Ok(day(iso)?.ymd(calendar.into()).into())
}

/// Fails with `InvalidDate` for a day that does not exist, `OutOfRange` outside the supported range.
#[uniffi::export]
pub fn from_ymd(calendar: CalendarKind, year: i32, month: u8, day_of_month: u8) -> R<String> {
    Ok(Day::from_ymd(calendar.into(), year, month, day_of_month)?.to_iso())
}

/// A date typed into a search ("1405/9/30", "2026-12-21", Persian digits too):
/// the day it names and the calendar it was read in, a year before 1799 as
/// Persian, 1799 and later as Gregorian. None when the text is not a date or
/// the day is not one the core has. Every search reads typed dates through the
/// core, so they all find the same days.
#[uniffi::export]
pub fn read_typed_date(text: &str) -> Option<TypedDate> {
    core::typed::typed_day(text, None)
        .map(|(day, calendar)| TypedDate { date: day.to_iso(), calendar: calendar.into() })
}

#[uniffi::export]
pub fn weekday_of(iso: &str) -> R<Weekday> {
    Ok(day(iso)?.weekday().into())
}

/// How far ahead the Coming up list looks, in days.
#[uniffi::export]
pub fn coming_up_days() -> u32 {
    gahshomar_core::events::COMING_UP_DAYS
}

/// The day `n` days later (earlier when negative). Fails with `OutOfRange` when
/// that is past either end of the supported range.
#[uniffi::export]
pub fn add_days(iso: &str, n: i32) -> R<String> {
    Ok(day(iso)?.add_days(n)?.to_iso())
}

/// Days from `from` to `to`: positive when `to` is later.
#[uniffi::export]
pub fn days_between(from: &str, to: &str) -> R<i32> {
    Ok(day(from)?.days_until(day(to)?))
}

/// Whether the year has 366 days. It does not say how long Esfand is in 1290
/// to 1303: ask `month_length`.
#[uniffi::export]
pub fn is_leap_year(calendar: CalendarKind, year: i32) -> bool {
    core::day::is_leap_year(calendar.into(), year)
}

/// The days of one month of one year, 28 to 32 (a Persian month of 1290 to
/// 1303 can have 32). None when the year is outside the range or the month is
/// not 1 to 12.
#[uniffi::export]
pub fn month_length(calendar: CalendarKind, year: i32, month: u8) -> Option<u8> {
    core::day::month_length(calendar.into(), year, month)
}

/// What to say with the Persian date of a day before Nowruz 1304 (1925): how
/// the date was worked out, and that a document of the time may differ by a
/// day. None from 1304 on.
#[uniffi::export]
pub fn date_note(iso: &str, lang: Lang) -> R<Option<String>> {
    Ok(core::format::date_note(day(iso)?, lang.into()).map(str::to_string))
}

/// The longest a month is in today's calendar: the days a yearly event can be
/// on, for the event editor's day picker (Esfand 30, February 29).
#[uniffi::export]
pub fn max_month_length(calendar: CalendarKind, month: u8) -> u8 {
    core::day::max_month_length(calendar.into(), month)
}

// ---------- months ----------

#[uniffi::export]
pub fn month_of(calendar: CalendarKind, iso: &str) -> R<Month> {
    Ok(core::Month::containing(calendar.into(), day(iso)?)?.into())
}

#[uniffi::export]
pub fn make_month(calendar: CalendarKind, year: i32, month: u8) -> R<Month> {
    Ok(core::Month::new(calendar.into(), year, month)?.into())
}

#[uniffi::export]
pub fn next_month(month: &Month) -> R<Month> {
    Ok(month_in(month)?.next()?.into())
}

#[uniffi::export]
pub fn prev_month(month: &Month) -> R<Month> {
    Ok(month_in(month)?.prev()?.into())
}

/// The same month in another year.
#[uniffi::export]
pub fn month_with_year(month: &Month, year: i32) -> R<Month> {
    Ok(month_in(month)?.with_year(year)?.into())
}

/// The twelve months of a year (the 3x4 month picker).
#[uniffi::export]
pub fn months_of_year(calendar: CalendarKind, year: i32) -> R<Vec<Month>> {
    Ok(core::Month::months_of_year(calendar.into(), year)?.into_iter().map(Into::into).collect())
}

/// The day of `month` closest to `day_of_month` (the last day when the month is shorter).
#[uniffi::export]
pub fn clamp_day(month: &Month, day_of_month: u8) -> R<String> {
    Ok(month_in(month)?.clamp_day(day_of_month).to_iso())
}

/// A month grid without event markers. Use `EventBook.month_grid` for markers.
#[uniffi::export]
pub fn month_grid(month: &Month, week_start: Weekday, today: &str) -> R<MonthGrid> {
    Ok(core::MonthGrid::new(month_in(month)?, week_start.into(), day(today)?, None)?.into())
}

// ---------- occasions ----------

#[uniffi::export]
pub fn occasions_between(from: &str, to: &str) -> R<Vec<Occasion>> {
    Ok(core::occasions::occasions_between(day(from)?, day(to)?)
        .into_iter()
        .map(|o| Occasion { key: o.key, date: o.date.to_iso(), persian_year: o.persian_year })
        .collect())
}

#[uniffi::export]
pub fn occasion_name(key: &str, lang: Lang) -> Option<String> {
    core::occasions::occasion_name(key, lang.into()).map(String::from)
}

// ---------- pins ----------

/// The pinned-dates table rows, in the user's order.
#[uniffi::export]
pub fn pin_rows(pins: Vec<String>) -> R<Vec<PinRow>> {
    let days: Vec<Day> = pins.iter().map(|s| day(s)).collect::<R<_>>()?;
    Ok(core::pins::pin_rows(&days)
        .into_iter()
        .map(|r| PinRow { date: r.date.to_iso(), from_previous: r.from_previous })
        .collect())
}

// ---------- names, digits, phrases ----------

#[uniffi::export]
pub fn month_name(calendar: CalendarKind, month: u8, lang: Lang, names: MonthNames) -> String {
    core::format::month_name(calendar.into(), month, lang.into(), names.into()).into()
}

#[uniffi::export]
pub fn weekday_name(weekday: Weekday, lang: Lang, abbreviated: bool) -> String {
    core::format::weekday_name(weekday.into(), lang.into(), abbreviated).into()
}

#[uniffi::export]
pub fn calendar_name(calendar: CalendarKind, lang: Lang) -> String {
    core::format::calendar_name(calendar.into(), lang.into()).into()
}

#[uniffi::export]
pub fn format_date(iso: &str, calendar: CalendarKind, style: DateStyle, lang: Lang, names: MonthNames) -> R<String> {
    Ok(core::format::format_date(day(iso)?, calendar.into(), style.into(), lang.into(), names.into()))
}

#[uniffi::export]
pub fn format_number(n: i64, lang: Lang) -> String {
    core::format::number(n, lang.into())
}

#[uniffi::export]
pub fn localize_digits(s: &str, lang: Lang) -> String {
    core::format::localize_digits(s, lang.into())
}

#[uniffi::export]
pub fn normalize_digits(s: &str) -> String {
    core::format::normalize_digits(s)
}

#[uniffi::export]
pub fn days_text(n: i32, lang: Lang) -> String {
    core::format::days_text(n as i64, lang.into())
}

#[uniffi::export]
pub fn years_text(n: u32, lang: Lang) -> String {
    core::format::years_text(n, lang.into())
}

#[uniffi::export]
pub fn every_text(event: &YearlyEvent, lang: Lang, names: MonthNames) -> String {
    core::format::every_text(&event.into(), lang.into(), names.into())
}

/// The title to show (English title of a sample when the language is English).
#[uniffi::export]
pub fn display_title(event: &YearlyEvent, lang: Lang) -> String {
    core::YearlyEvent::from(event).display_title(lang.into()).into()
}

// ---------- events ----------

/// Checks an event before saving; none when it is fine.
#[uniffi::export]
pub fn validate_event(event: &YearlyEvent, today: &str) -> R<Option<EventProblem>> {
    Ok(core::YearlyEvent::from(event).validate(day(today)?).err().map(Into::into))
}

#[uniffi::export]
pub fn occurrences(event: &YearlyEvent, from: &str, to: &str) -> R<Vec<Occurrence>> {
    Ok(core::YearlyEvent::from(event).occurrences(day(from)?, day(to)?).into_iter().map(Into::into).collect())
}

#[uniffi::export]
pub fn next_occurrence(event: &YearlyEvent, from: &str) -> R<Option<Occurrence>> {
    Ok(core::YearlyEvent::from(event).next_occurrence(day(from)?).map(Into::into))
}

/// The last day an export of `years` years from `from` covers (the last day of
/// the supported range at the latest).
#[uniffi::export]
pub fn export_until(from: &str, years: u32) -> R<String> {
    Ok(core::ics::export_until(day(from)?, years).to_iso())
}

// ---------- the event book ----------

/// The user's yearly events. Keep one instance and save `to_json()` after each change.
#[derive(uniffi::Object)]
pub struct EventBook(Mutex<core::EventBook>);

impl EventBook {
    fn lock(&self) -> std::sync::MutexGuard<'_, core::EventBook> {
        self.0.lock().unwrap_or_else(|p| p.into_inner())
    }

    /// The events with these ids (all events when `ids` is empty).
    fn picked(&self, ids: &[String]) -> Vec<core::YearlyEvent> {
        self.lock().events().iter().filter(|e| ids.is_empty() || ids.contains(&e.id)).cloned().collect()
    }
}

#[uniffi::export]
impl EventBook {
    /// An empty book.
    #[uniffi::constructor]
    pub fn new() -> Self {
        EventBook(Mutex::new(core::EventBook::new()))
    }

    /// A book for a first run: one example event on today's Persian date.
    #[uniffi::constructor]
    pub fn with_welcome(today: &str) -> R<Self> {
        Ok(EventBook(Mutex::new(core::EventBook::with_welcome(day(today)?))))
    }

    /// Reads a saved book: a bare event array, or an object with an `events` array.
    /// Strict: fails with `BadEvent` when any event is malformed.
    #[uniffi::constructor]
    pub fn from_json(json: &str) -> R<Self> {
        Ok(EventBook(Mutex::new(core::EventBook::from_json(json)?)))
    }

    /// The events as a JSON array, for storage.
    pub fn to_json(&self) -> String {
        self.lock().to_json()
    }

    /// A backup file (`{"app":"gahshomar","v":2,"events":[…]}`).
    pub fn to_backup_json(&self) -> String {
        self.lock().to_backup_json()
    }

    /// Adds the events of a backup that are not in the book yet; returns how many.
    pub fn merge_backup(&self, json: &str) -> R<u32> {
        Ok(self.lock().merge_backup(json)? as u32)
    }

    pub fn events(&self) -> Vec<YearlyEvent> {
        self.lock().events().iter().map(Into::into).collect()
    }

    pub fn get(&self, id: &str) -> Option<YearlyEvent> {
        self.lock().get(id).map(Into::into)
    }

    /// Adds or replaces (by id) an event. Returns the problem, or none when saved.
    pub fn upsert(&self, event: YearlyEvent, today: &str) -> R<Option<EventProblem>> {
        let today = day(today)?;
        Ok(self.lock().upsert((&event).into(), today).err().map(Into::into))
    }

    /// Removes an event; returns whether there was one.
    pub fn remove(&self, id: &str) -> bool {
        self.lock().remove(id)
    }

    pub fn has_samples(&self) -> bool {
        self.lock().has_samples()
    }

    pub fn remove_samples(&self) {
        self.lock().remove_samples()
    }

    /// Everything from `from` to `to` (both included), by date.
    pub fn items_between(&self, from: &str, to: &str, occasions: bool) -> R<Vec<Item>> {
        let f = core::Filter { occasions };
        Ok(self.lock().items_between(day(from)?, day(to)?, &f).into_iter().map(Into::into).collect())
    }

    pub fn items_on(&self, iso: &str, occasions: bool) -> R<Vec<Item>> {
        let f = core::Filter { occasions };
        Ok(self.lock().items_on(day(iso)?, &f).into_iter().map(Into::into).collect())
    }

    /// From `from` up to `days` days later.
    pub fn upcoming(&self, from: &str, days: u32, occasions: bool) -> R<Vec<Item>> {
        let f = core::Filter { occasions };
        Ok(self.lock().upcoming(day(from)?, days, &f).into_iter().map(Into::into).collect())
    }

    /// The month grid with markers for days that have events or occasions.
    pub fn month_grid(&self, month: &Month, week_start: Weekday, today: &str, occasions: bool) -> R<MonthGrid> {
        let f = core::Filter { occasions };
        let book = self.lock();
        Ok(core::MonthGrid::new(month_in(month)?, week_start.into(), day(today)?, Some((&book, &f)))?.into())
    }

    /// The dates `export_ics` would write, event by event.
    pub fn calendar_dates(&self, ids: Vec<String>, options: IcsOptions) -> R<Vec<CalendarDate>> {
        let picked = self.picked(&ids);
        Ok(core::calendar_dates(&picked, &ics_opts(&options)?)
            .into_iter()
            .map(|d| CalendarDate {
                event_id: d.event_id,
                date: d.date.to_iso(),
                title: d.title,
                description: d.description,
                alarm: d.alarm,
            })
            .collect())
    }

    /// Writes an .ics file of the events with these ids (all events when `ids` is empty).
    pub fn export_ics(&self, ids: Vec<String>, options: IcsOptions) -> R<IcsExport> {
        Ok(ics_out(core::export_ics(&self.picked(&ids), &ics_opts(&options)?)))
    }
}

impl Default for EventBook {
    fn default() -> Self {
        Self::new()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn round_trip() {
        assert_eq!(ymd_of("2026-12-18", CalendarKind::Persian).unwrap(), Ymd { year: 1405, month: 9, day: 27 });
        assert_eq!(from_ymd(CalendarKind::Persian, 1405, 9, 27).unwrap(), "2026-12-18");
        assert_eq!(from_ymd(CalendarKind::Persian, 1405, 7, 31), Err(CoreError::InvalidDate));
        assert_eq!(weekday_of("2026-12-18").unwrap(), Weekday::Friday);
        assert_eq!(days_between("2026-12-18", "2027-03-21").unwrap(), 93);
    }

    /// 1290 to 1303, as the apps meet them: the months of the time, and the note for the date.
    #[test]
    fn months_of_the_time() {
        assert_eq!(from_ymd(CalendarKind::Persian, 1299, 12, 3).unwrap(), "1921-02-21");
        assert_eq!(ymd_of("1923-06-22", CalendarKind::Persian).unwrap(), Ymd { year: 1302, month: 3, day: 32 });
        let m = make_month(CalendarKind::Persian, 1302, 3).unwrap();
        assert_eq!((m.length, clamp_day(&m, 40).unwrap().as_str()), (32, "1923-06-22"));
        assert_eq!(next_month(&m).unwrap().first_day, "1923-06-23");
        assert_eq!(month_length(CalendarKind::Persian, 1303, 12), Some(30));
        assert_eq!(month_length(CalendarKind::Persian, 1405, 13), None);
        assert!(is_leap_year(CalendarKind::Persian, 1300) && !is_leap_year(CalendarKind::Persian, 1303));
        assert_eq!(max_month_length(CalendarKind::Persian, 3), 31);
        assert!(date_note("1921-02-21", Lang::En).unwrap().unwrap().contains("may differ by a day"));
        assert_eq!(date_note("1925-03-21", Lang::Fa).unwrap(), None);
    }

    /// The edges of the range, as the apps meet them: an error, never an unchecked date.
    #[test]
    fn outside_the_range_is_an_error() {
        let (first, last) = ("1799-03-21", "3622-03-20");
        assert_eq!(ymd_of(first, CalendarKind::Persian).unwrap(), Ymd { year: 1178, month: 1, day: 1 });
        assert_eq!(ymd_of(last, CalendarKind::Persian).unwrap(), Ymd { year: 3000, month: 12, day: 30 });
        for iso in ["1799-03-20", "3622-03-21", "1700-01-01", "0001-01-01", "9999-12-31"] {
            assert_eq!(ymd_of(iso, CalendarKind::Persian), Err(CoreError::OutOfRange), "{iso}");
            assert_eq!(ymd_of(iso, CalendarKind::Gregorian), Err(CoreError::OutOfRange), "{iso}");
            assert_eq!(weekday_of(iso), Err(CoreError::OutOfRange), "{iso}");
            assert_eq!(pin_rows(vec![first.into(), iso.into()]), Err(CoreError::OutOfRange), "{iso}");
            assert!(format_date(iso, CalendarKind::Persian, DateStyle::Long, Lang::En, MonthNames::Iranian).is_err());
            assert!(month_of(CalendarKind::Gregorian, iso).is_err());
        }
        assert_eq!(ymd_of("2026-02-30", CalendarKind::Persian), Err(CoreError::BadIsoDate));
        assert_eq!(from_ymd(CalendarKind::Persian, 1177, 12, 29), Err(CoreError::OutOfRange));
        assert_eq!(from_ymd(CalendarKind::Gregorian, 3622, 3, 21), Err(CoreError::OutOfRange));
        assert_eq!(add_days(first, -1), Err(CoreError::OutOfRange));
        assert_eq!(add_days(last, 1), Err(CoreError::OutOfRange));
        assert_eq!(add_days("2026-12-18", i32::MAX), Err(CoreError::OutOfRange));
        assert_eq!(add_days("2026-12-18", i32::MIN), Err(CoreError::OutOfRange));
        assert_eq!(days_between(first, last).unwrap(), 665_836);
        assert_eq!(export_until("2026-12-18", u32::MAX).unwrap(), last);
        // Months: the first and last with a page, and no step past them.
        let m = make_month(CalendarKind::Persian, 1178, 2).unwrap();
        assert_eq!(prev_month(&m), Err(CoreError::OutOfRange));
        assert!(month_grid(&m, Weekday::Saturday, first).unwrap().days.iter().all(|d| d.date.as_str() >= first));
        assert_eq!(make_month(CalendarKind::Persian, 1178, 1), Err(CoreError::OutOfRange));
        assert_eq!(next_month(&make_month(CalendarKind::Gregorian, 3622, 2).unwrap()), Err(CoreError::OutOfRange));
        assert_eq!(month_with_year(&m, 1177), Err(CoreError::OutOfRange));
        assert_eq!(months_of_year(CalendarKind::Persian, 1178), Err(CoreError::OutOfRange));
        assert_eq!(months_of_year(CalendarKind::Persian, 1179).unwrap().len(), 12);
        let b = EventBook::new();
        assert!(b.upcoming(last, u32::MAX, true).unwrap().is_empty());
        assert_eq!(b.items_on("1799-03-20", true), Err(CoreError::OutOfRange));
    }

    #[test]
    fn typed_dates() {
        let typed = |date: &str, calendar| Some(TypedDate { date: date.into(), calendar });
        assert_eq!(read_typed_date("1405/9/30"), typed("2026-12-21", CalendarKind::Persian));
        assert_eq!(read_typed_date("۲۰۲۷-۰۳-۲۱"), typed("2027-03-21", CalendarKind::Gregorian));
        assert_eq!(read_typed_date("1178/1/1"), typed("1799-03-21", CalendarKind::Persian));
        assert_eq!(read_typed_date("1799-03-21"), typed("1799-03-21", CalendarKind::Gregorian));
        for text in ["1405/13/1", "1177/12/29", "1799-03-20", "3622-03-21", "1700", "6.0.0", "yalda"] {
            assert_eq!(read_typed_date(text), None, "{text}");
        }
    }

    /// An occasion's year is the Persian year it falls in, and Mehregan is on 10 Mehr.
    #[test]
    fn occasions() {
        let l = occasions_between("2027-03-01", "2027-03-31").unwrap();
        let got: Vec<_> = l.iter().map(|o| (o.key.as_str(), o.date.as_str(), o.persian_year)).collect();
        assert_eq!(got, [("chaharshanbe-suri", "2027-03-16", 1405), ("nowruz", "2027-03-21", 1406)]);
        let mehr = occasions_between("2026-10-01", "2026-10-09").unwrap();
        assert_eq!((mehr.len(), mehr[0].key.as_str(), mehr[0].date.as_str()), (1, "mehregan", "2026-10-02"));
    }

    #[test]
    fn book() {
        let b = EventBook::with_welcome("2026-12-18").unwrap();
        assert_eq!(b.events().len(), 1);
        assert!(b.has_samples());
        let m = month_of(CalendarKind::Persian, "2026-12-18").unwrap();
        let g = b.month_grid(&m, Weekday::Saturday, "2026-12-18", true).unwrap();
        assert_eq!(g.days.len() % 7, 0);
        assert!(g.days.iter().any(|d| d.is_today && d.has_events));
        let json = b.to_json();
        let c = EventBook::from_json(&json).unwrap();
        assert_eq!(c.events(), b.events());
        assert!(matches!(EventBook::from_json("[{}]"), Err(CoreError::BadEvent)));
        let opts = || IcsOptions {
            from: "2026-12-18".into(),
            years: 5,
            include_reminders: true,
            lang: Lang::En,
            month_names: MonthNames::Iranian,
            stamp: "20261218T000000Z".into(),
        };
        let ics = b.export_ics(vec![], opts()).unwrap();
        assert_eq!(b.calendar_dates(vec![], opts()).unwrap().len() as u32, ics.dates);
        assert!(ics.text.starts_with("BEGIN:VCALENDAR"));
        let none = b.calendar_dates(vec!["no such id".into()], opts());
        assert!(none.unwrap().is_empty());
    }
}
