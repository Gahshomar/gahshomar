//! WebAssembly bindings of `gahshomar-core` for the web app.
//!
//! Conventions across the boundary:
//! - Dates are ISO 8601 strings (`"2026-12-18"`), never JS `Date`.
//! - Functions throw an `Error` whose message is a stable code (`invalidDate`,
//!   `outOfRange`, `badIsoDate`, `badJson`, `notABackup`, `badEvent`).
//! - A date outside the core's range (1799-03-21 to 3622-03-20, the Persian
//!   years 1178 to 3000) throws `outOfRange` wherever it is given: there is no
//!   day the core takes and then converts unchecked.
//! - Names are camelCase; data objects are plain JS objects described by the
//!   generated TypeScript types.

#![allow(non_snake_case)] // JavaScript parameter names

use gahshomar_core as core;
use gahshomar_core::{
    CalendarKind, DateStyle, Day, Filter, IcsOptions, Lang, Month, MonthGrid, MonthNames, Weekday, YearlyEvent, Ymd,
};
use serde::de::DeserializeOwned;
use serde::Serialize;
use tsify::{Ts, Tsify};
use wasm_bindgen::prelude::*;

fn err(e: core::Error) -> JsError {
    JsError::new(e.code())
}

fn day(iso: &str) -> Result<Day, JsError> {
    Day::parse_iso(iso).map_err(err)
}

fn days(isos: &[String]) -> Result<Vec<Day>, JsError> {
    isos.iter().map(|s| day(s)).collect()
}

fn to_js<T: Serialize>(v: &T) -> Result<JsValue, JsError> {
    serde_wasm_bindgen::to_value(v).map_err(|e| JsError::new(&e.to_string()))
}

fn r<T: Tsify + DeserializeOwned>(t: Ts<T>) -> Result<T, JsError>
where
    <T as Tsify>::JsType: Clone,
{
    t.to_rust().map_err(|e| JsError::new(&e.to_string()))
}

fn ts<T: Tsify + Serialize>(v: T) -> Result<Ts<T>, JsError> {
    Ts::from_rust(&v).map_err(|e| JsError::new(&e.to_string()))
}

fn from_js<T: DeserializeOwned>(v: JsValue) -> Result<T, JsError> {
    serde_wasm_bindgen::from_value(v).map_err(|e| JsError::new(&e.to_string()))
}

// ---------- days and conversion ----------

/// Today in the browser's local time zone.
#[wasm_bindgen(js_name = todayLocal)]
pub fn today_local() -> Result<String, JsError> {
    let now = js_sys::Date::new_0();
    Day::from_gregorian(now.get_full_year() as i32, now.get_month() as u8 + 1, now.get_date() as u8)
        .map(|d| d.to_iso())
        .map_err(err)
}

/// A day in one calendar.
#[wasm_bindgen(js_name = ymdOf)]
pub fn ymd_of(iso: &str, calendar: Ts<CalendarKind>) -> Result<Ts<Ymd>, JsError> {
    ts(day(iso)?.ymd(r(calendar)?))
}

/// The ISO date of `year/month/day` in `calendar`. Throws `invalidDate` for a day
/// that does not exist and `outOfRange` outside the supported range.
#[wasm_bindgen(js_name = fromYmd)]
pub fn from_ymd(calendar: Ts<CalendarKind>, year: i32, month: u8, dayOfMonth: u8) -> Result<String, JsError> {
    Day::from_ymd(r(calendar)?, year, month, dayOfMonth).map(|d| d.to_iso()).map_err(err)
}

#[wasm_bindgen(js_name = weekdayOf)]
pub fn weekday_of(iso: &str) -> Result<Ts<Weekday>, JsError> {
    ts(day(iso)?.weekday())
}

/// How far ahead the Coming up list looks, in days.
#[wasm_bindgen(js_name = comingUpDays)]
pub fn coming_up_days() -> u32 {
    gahshomar_core::events::COMING_UP_DAYS
}

/// The day `n` days later (earlier when negative). Throws `outOfRange` when
/// that is past either end of the supported range.
#[wasm_bindgen(js_name = addDays)]
pub fn add_days(iso: &str, n: i32) -> Result<String, JsError> {
    Ok(day(iso)?.add_days(n).map_err(err)?.to_iso())
}

/// Days from `from` to `to`: positive when `to` is later.
#[wasm_bindgen(js_name = daysBetween)]
pub fn days_between(from: &str, to: &str) -> Result<i32, JsError> {
    Ok(day(from)?.days_until(day(to)?))
}

/// Whether the year has 366 days. It does not say how long Esfand is in 1290
/// to 1303: ask `monthLength`.
#[wasm_bindgen(js_name = isLeapYear)]
pub fn is_leap_year(calendar: Ts<CalendarKind>, year: i32) -> Result<bool, JsError> {
    Ok(core::day::is_leap_year(r(calendar)?, year))
}

/// The days of one month of one year, 28 to 32 (a Persian month of 1290 to
/// 1303 can have 32). `undefined` when the year is outside the range or the
/// month is not 1 to 12.
#[wasm_bindgen(js_name = monthLength)]
pub fn month_length(calendar: Ts<CalendarKind>, year: i32, month: u8) -> Result<Option<u8>, JsError> {
    Ok(core::day::month_length(r(calendar)?, year, month))
}

/// What to say with the Persian date of a day before Nowruz 1304 (1925): how
/// the date was worked out, and that a document of the time may differ by a
/// day. `undefined` from 1304 on.
#[wasm_bindgen(js_name = dateNote)]
pub fn date_note(iso: &str, lang: Ts<Lang>) -> Result<Option<String>, JsError> {
    Ok(core::format::date_note(day(iso)?, r(lang)?).map(str::to_string))
}

/// The longest a month is in today's calendar: the days a yearly event can be
/// on, for the event editor's day picker (Esfand 30, February 29).
#[wasm_bindgen(js_name = maxMonthLength)]
pub fn max_month_length(calendar: Ts<CalendarKind>, month: u8) -> Result<u8, JsError> {
    Ok(core::day::max_month_length(r(calendar)?, month))
}

// ---------- months ----------

#[wasm_bindgen(js_name = monthOf)]
pub fn month_of(calendar: Ts<CalendarKind>, iso: &str) -> Result<Ts<Month>, JsError> {
    ts(Month::containing(r(calendar)?, day(iso)?).map_err(err)?)
}

#[wasm_bindgen(js_name = makeMonth)]
pub fn make_month(calendar: Ts<CalendarKind>, year: i32, month: u8) -> Result<Ts<Month>, JsError> {
    ts(Month::new(r(calendar)?, year, month).map_err(err)?)
}

#[wasm_bindgen(js_name = nextMonth)]
pub fn next_month(month: Ts<Month>) -> Result<Ts<Month>, JsError> {
    ts(r(month)?.next().map_err(err)?)
}

#[wasm_bindgen(js_name = prevMonth)]
pub fn prev_month(month: Ts<Month>) -> Result<Ts<Month>, JsError> {
    ts(r(month)?.prev().map_err(err)?)
}

/// The same month in another year (the year field of the month picker).
#[wasm_bindgen(js_name = monthWithYear)]
pub fn month_with_year(month: Ts<Month>, year: i32) -> Result<Ts<Month>, JsError> {
    ts(r(month)?.with_year(year).map_err(err)?)
}

/// The twelve months of a year (the month buttons of the month picker).
#[wasm_bindgen(js_name = monthsOfYear, unchecked_return_type = "Month[]")]
pub fn months_of_year(calendar: Ts<CalendarKind>, year: i32) -> Result<JsValue, JsError> {
    to_js(&Month::months_of_year(r(calendar)?, year).map_err(err)?)
}

/// A month grid without event markers. Use `EventBook.monthGrid` for markers.
#[wasm_bindgen(js_name = monthGrid)]
pub fn month_grid(month: Ts<Month>, weekStart: Ts<Weekday>, today: &str) -> Result<Ts<MonthGrid>, JsError> {
    ts(MonthGrid::new(r(month)?, r(weekStart)?, day(today)?, None).map_err(err)?)
}

// ---------- occasions ----------

#[wasm_bindgen(js_name = occasionsInYear, unchecked_return_type = "Occasion[]")]
pub fn occasions_in_year(persianYear: i32) -> Result<JsValue, JsError> {
    to_js(&core::occasions::occasions_in_year(persianYear))
}

#[wasm_bindgen(js_name = occasionsBetween, unchecked_return_type = "Occasion[]")]
pub fn occasions_between(from: &str, to: &str) -> Result<JsValue, JsError> {
    to_js(&core::occasions::occasions_between(day(from)?, day(to)?))
}

#[wasm_bindgen(js_name = occasionName)]
pub fn occasion_name(key: &str, lang: Ts<Lang>) -> Result<Option<String>, JsError> {
    Ok(core::occasions::occasion_name(key, r(lang)?).map(String::from))
}

// ---------- pins ----------

/// The pinned-dates table rows, in the user's order.
#[wasm_bindgen(js_name = pinRows, unchecked_return_type = "PinRow[]")]
pub fn pin_rows(pins: Vec<String>) -> Result<JsValue, JsError> {
    to_js(&core::pins::pin_rows(&days(&pins)?))
}

// ---------- names, digits, phrases ----------

#[wasm_bindgen(js_name = monthName)]
pub fn month_name(
    calendar: Ts<CalendarKind>,
    month: u8,
    lang: Ts<Lang>,
    names: Ts<MonthNames>,
) -> Result<String, JsError> {
    Ok(core::format::month_name(r(calendar)?, month, r(lang)?, r(names)?).into())
}

#[wasm_bindgen(js_name = weekdayName)]
pub fn weekday_name(weekday: Ts<Weekday>, lang: Ts<Lang>, short: bool) -> Result<String, JsError> {
    Ok(core::format::weekday_name(r(weekday)?, r(lang)?, short).into())
}

#[wasm_bindgen(js_name = calendarName)]
pub fn calendar_name(calendar: Ts<CalendarKind>, lang: Ts<Lang>) -> Result<String, JsError> {
    Ok(core::format::calendar_name(r(calendar)?, r(lang)?).into())
}

#[wasm_bindgen(js_name = formatDate)]
pub fn format_date(
    iso: &str,
    calendar: Ts<CalendarKind>,
    style: Ts<DateStyle>,
    lang: Ts<Lang>,
    names: Ts<MonthNames>,
) -> Result<String, JsError> {
    Ok(core::format::format_date(day(iso)?, r(calendar)?, r(style)?, r(lang)?, r(names)?))
}

#[wasm_bindgen(js_name = formatNumber)]
pub fn format_number(n: f64, lang: Ts<Lang>) -> Result<String, JsError> {
    Ok(core::format::number(n as i64, r(lang)?))
}

#[wasm_bindgen(js_name = localizeDigits)]
pub fn localize_digits(s: &str, lang: Ts<Lang>) -> Result<String, JsError> {
    Ok(core::format::localize_digits(s, r(lang)?))
}

#[wasm_bindgen(js_name = normalizeDigits)]
pub fn normalize_digits(s: &str) -> String {
    core::format::normalize_digits(s)
}

#[wasm_bindgen(js_name = daysText)]
pub fn days_text(n: i32, lang: Ts<Lang>) -> Result<String, JsError> {
    Ok(core::format::days_text(n as i64, r(lang)?))
}

#[wasm_bindgen(js_name = yearsText)]
pub fn years_text(n: u32, lang: Ts<Lang>) -> Result<String, JsError> {
    Ok(core::format::years_text(n, r(lang)?))
}

#[wasm_bindgen(js_name = everyText)]
pub fn every_text(event: Ts<YearlyEvent>, lang: Ts<Lang>, names: Ts<MonthNames>) -> Result<String, JsError> {
    Ok(core::format::every_text(&r(event)?, r(lang)?, r(names)?))
}

/// The title to show (English title of a sample when the language is English).
#[wasm_bindgen(js_name = displayTitle)]
pub fn display_title(event: Ts<YearlyEvent>, lang: Ts<Lang>) -> Result<String, JsError> {
    Ok(r(event)?.display_title(r(lang)?).into())
}

// ---------- events ----------

/// Checks an event before saving; undefined when it is fine.
#[wasm_bindgen(js_name = validateEvent, unchecked_return_type = "EventProblem | undefined")]
pub fn validate_event(event: Ts<YearlyEvent>, today: &str) -> Result<JsValue, JsError> {
    to_js(&r(event)?.validate(day(today)?).err())
}

#[wasm_bindgen(unchecked_return_type = "Occurrence[]")]
pub fn occurrences(event: Ts<YearlyEvent>, from: &str, to: &str) -> Result<JsValue, JsError> {
    to_js(&r(event)?.occurrences(day(from)?, day(to)?))
}

#[wasm_bindgen(js_name = nextOccurrence, unchecked_return_type = "Occurrence | undefined")]
pub fn next_occurrence(event: Ts<YearlyEvent>, from: &str) -> Result<JsValue, JsError> {
    to_js(&r(event)?.next_occurrence(day(from)?))
}

// ---------- .ics ----------

/// Writes an .ics file of the given events.
#[wasm_bindgen(js_name = exportIcs)]
pub fn export_ics(
    #[wasm_bindgen(unchecked_param_type = "YearlyEvent[]")] events: JsValue,
    options: Ts<IcsOptions>,
) -> Result<Ts<core::IcsExport>, JsError> {
    let events: Vec<YearlyEvent> = from_js(events)?;
    ts(core::export_ics(&events, &r(options)?))
}

/// The last day an export of `years` years from `from` covers (the last day of
/// the supported range at the latest).
#[wasm_bindgen(js_name = exportUntil)]
pub fn export_until(from: &str, years: u32) -> Result<String, JsError> {
    Ok(core::ics::export_until(day(from)?, years).to_iso())
}

// ---------- the event book ----------

/// The user's yearly events. Keep one instance and save `toJson()` to storage
/// after each change.
#[wasm_bindgen]
pub struct EventBook(core::EventBook);

#[wasm_bindgen]
impl EventBook {
    /// An empty book.
    #[wasm_bindgen(constructor)]
    pub fn new() -> EventBook {
        EventBook(core::EventBook::new())
    }

    /// A book for a first visit: one example event on today's Persian date.
    #[wasm_bindgen(js_name = withWelcome)]
    pub fn with_welcome(today: &str) -> Result<EventBook, JsError> {
        Ok(EventBook(core::EventBook::with_welcome(day(today)?)))
    }

    /// Reads a saved book: a bare event array, or an object with an `events` array
    /// (a backup file or the app's stored record). Strict: throws `badEvent` when any event is malformed.
    #[wasm_bindgen(js_name = fromJson)]
    pub fn from_json(json: &str) -> Result<EventBook, JsError> {
        core::EventBook::from_json(json).map(EventBook).map_err(err)
    }

    /// The events as a JSON array, for storage.
    #[wasm_bindgen(js_name = toJson)]
    pub fn to_json(&self) -> String {
        self.0.to_json()
    }

    /// A backup file (`{"app":"gahshomar","v":2,"events":[…]}`).
    #[wasm_bindgen(js_name = toBackupJson)]
    pub fn to_backup_json(&self) -> String {
        self.0.to_backup_json()
    }

    /// Adds the events of a backup file that are not in the book yet; returns
    /// how many. Throws `badJson`, `notABackup` or `badEvent` (then nothing is added).
    #[wasm_bindgen(js_name = mergeBackup)]
    pub fn merge_backup(&mut self, json: &str) -> Result<u32, JsError> {
        self.0.merge_backup(json).map(|n| n as u32).map_err(err)
    }

    #[wasm_bindgen(unchecked_return_type = "YearlyEvent[]")]
    pub fn events(&self) -> Result<JsValue, JsError> {
        to_js(&self.0.events())
    }

    #[wasm_bindgen(unchecked_return_type = "YearlyEvent | undefined")]
    pub fn get(&self, id: &str) -> Result<JsValue, JsError> {
        to_js(&self.0.get(id))
    }

    /// Adds or replaces (by id) an event. Returns the problem, or undefined when saved.
    #[wasm_bindgen(unchecked_return_type = "EventProblem | undefined")]
    pub fn upsert(&mut self, event: Ts<YearlyEvent>, today: &str) -> Result<JsValue, JsError> {
        let problem = self.0.upsert(r(event)?, day(today)?).err();
        to_js(&problem)
    }

    /// Removes an event; returns whether there was one.
    pub fn remove(&mut self, id: &str) -> bool {
        self.0.remove(id)
    }

    #[wasm_bindgen(js_name = hasSamples)]
    pub fn has_samples(&self) -> bool {
        self.0.has_samples()
    }

    #[wasm_bindgen(js_name = removeSamples)]
    pub fn remove_samples(&mut self) {
        self.0.remove_samples()
    }

    /// Everything from `from` to `to` (both included), by date; events before
    /// occasions on the same day.
    #[wasm_bindgen(js_name = itemsBetween, unchecked_return_type = "Item[]")]
    pub fn items_between(&self, from: &str, to: &str, filter: Ts<Filter>) -> Result<JsValue, JsError> {
        to_js(&self.0.items_between(day(from)?, day(to)?, &r(filter)?))
    }

    #[wasm_bindgen(js_name = itemsOn, unchecked_return_type = "Item[]")]
    pub fn items_on(&self, iso: &str, filter: Ts<Filter>) -> Result<JsValue, JsError> {
        to_js(&self.0.items_on(day(iso)?, &r(filter)?))
    }

    /// From `from` up to `days` days later (the app shows `comingUpDays()`).
    #[wasm_bindgen(unchecked_return_type = "Item[]")]
    pub fn upcoming(&self, from: &str, days: u32, filter: Ts<Filter>) -> Result<JsValue, JsError> {
        to_js(&self.0.upcoming(day(from)?, days, &r(filter)?))
    }

    /// The month grid with a dot per list that has something on each day.
    #[wasm_bindgen(js_name = monthGrid)]
    pub fn month_grid(
        &self,
        month: Ts<Month>,
        weekStart: Ts<Weekday>,
        today: &str,
        filter: Ts<Filter>,
    ) -> Result<Ts<MonthGrid>, JsError> {
        let filter = r(filter)?;
        ts(MonthGrid::new(r(month)?, r(weekStart)?, day(today)?, Some((&self.0, &filter))).map_err(err)?)
    }

    /// Writes an .ics file of the events with these ids (all events when `ids` is empty).
    #[wasm_bindgen(js_name = exportIcs)]
    pub fn export_ics(&self, ids: Vec<String>, options: Ts<IcsOptions>) -> Result<Ts<core::IcsExport>, JsError> {
        let picked: Vec<YearlyEvent> =
            self.0.events().iter().filter(|e| ids.is_empty() || ids.contains(&e.id)).cloned().collect();
        ts(core::export_ics(&picked, &r(options)?))
    }
}

impl Default for EventBook {
    fn default() -> Self {
        Self::new()
    }
}
