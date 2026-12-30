//! The MCP server: tools and their inputs and outputs.
//!
//! The same operations the OS assistants get (Siri, Android, Windows): convert a
//! date, count days, add days, find the next return of a yearly date, list the
//! cultural occasions and what is coming up, and write an .ics file. All of it
//! is the shared core; this file only maps tool calls to it.

use std::path::{Path, PathBuf};

use gahshomar_core::day::{MAX_PERSIAN_YEAR, MIN_PERSIAN_YEAR};
use gahshomar_core::format::{date_note, format_date, month_name, weekday_name};
use gahshomar_core::occasions::{occasion_name, occasions_between};
use gahshomar_core::typed::read_typed_date;
use gahshomar_core::{
    export_ics, CalendarKind, DateStyle, Day, EventBook, EventProblem, Filter, IcsOptions, ItemKind, Lang, MonthNames,
    YearlyEvent,
};
use rmcp::handler::server::router::tool::ToolRouter;
use rmcp::handler::server::wrapper::Parameters;
use rmcp::model::{Implementation, ServerCapabilities, ServerConfig};
use rmcp::schemars::{self, JsonSchema};
use rmcp::{tool, tool_handler, tool_router, Json, ServiceExt};
use serde::{Deserialize, Serialize};

use crate::today;

/// Runs the server on standard input and output until the client hangs up.
pub(crate) fn serve(events: Option<Events>, month_names: MonthNames) -> Result<(), Box<dyn std::error::Error>> {
    let rt = tokio::runtime::Builder::new_current_thread().enable_all().build()?;
    rt.block_on(async {
        let server = Gahshomar::with_events(events, month_names, None);
        server.serve(rmcp::transport::stdio()).await?.waiting().await?;
        Ok(())
    })
}

const INSTRUCTIONS: &str = "\
Gahshomar: the Persian (Solar Hijri, شمسی) and Gregorian calendars, offline.
Dates are written year-month-day (1405-09-28, 2026-12-19; Persian digits and / work too). \
Give `calendar` (persian or gregorian) when you know it; without it a year before 1799 is read \
as Persian, 1799 and later as Gregorian, and the answer says which was used. \
Every answer gives the day in both calendars, in English and Persian. \
Dates run from 1 Farvardin 1178 (21 March 1799) to the end of 3000 (20 March 3622); a date outside is an error. \
How sure the Persian dates are: 1206 to 1498 match the official table of the University of Tehran's Calendar Center; \
years up to 1502 (2123) are set by astronomy; later years are projections that may move by one day; \
dates before 1304 (1925) can differ by a day from documents of the time, and such an answer carries a `note` that says so: pass it on. \
In 1290 to 1303 (1911 to 1925) a Persian date is the day as written then, when months had 29 to 32 days \
(3 Esfand 1299 is 21 February 1921; 32 Khordad 1302 is a day); those months are reconstructed, and other converters, \
which count back with today's months, differ by a day on about half the days of those years. \
Before 1290 the dates are counted back with today's month lengths. The month names are today's in every year. \
Gahshomar has no public holidays, only cultural occasions (Nowruz, Yalda...). \
Yearly dates repeat on the same day of their own calendar; 30 Esfand falls on 29 Esfand in common years, \
and in 1290 to 1303 a day that year's month lacks falls on the month's last day. \
To put yearly Persian dates into the user's calendar app, use export_ics and have them import the file.";

/// Longest range a list tool covers, in days.
const MAX_RANGE_DAYS: i32 = 366 * 5;
/// Most occurrences `next_occurrence` returns.
const MAX_COUNT: u32 = 100;
/// Longest .ics export, in years.
const MAX_EXPORT_YEARS: u32 = 50;

/// Where the user's events come from; read again on every call, never written.
#[derive(Clone)]
pub enum Events {
    /// A Gahshomar backup or event list on disk.
    File(PathBuf),
    /// Read by the caller (the Mac and Windows apps keep them in their own stores).
    Load(std::sync::Arc<dyn Fn() -> Result<EventBook, String> + Send + Sync>),
}

impl Events {
    fn read(&self) -> Result<EventBook, String> {
        match self {
            Events::File(path) => read_book(path),
            Events::Load(f) => f(),
        }
    }
}

#[derive(Clone)]
pub struct Gahshomar {
    events: Option<Events>,
    names: MonthNames,
    /// A fixed "today" for tests; the clock otherwise.
    fixed_today: Option<Day>,
    tool_router: ToolRouter<Self>,
}

// ---------------------------------------------------------------- inputs

/// A calendar: persian (Solar Hijri, شمسی) or gregorian.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Deserialize, Serialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum Cal {
    Persian,
    Gregorian,
}

impl From<Cal> for CalendarKind {
    fn from(c: Cal) -> Self {
        match c {
            Cal::Persian => CalendarKind::Persian,
            Cal::Gregorian => CalendarKind::Gregorian,
        }
    }
}

impl From<CalendarKind> for Cal {
    fn from(c: CalendarKind) -> Self {
        match c {
            CalendarKind::Persian => Cal::Persian,
            CalendarKind::Gregorian => Cal::Gregorian,
        }
    }
}

/// A language for the .ics file: fa (Persian) or en (English).
#[derive(Clone, Copy, Debug, PartialEq, Eq, Deserialize, Serialize, JsonSchema)]
#[serde(rename_all = "lowercase")]
pub enum Language {
    Fa,
    En,
}

#[derive(Debug, Deserialize, JsonSchema)]
pub struct ConvertParams {
    /// The date, year-month-day, such as "1405-09-28" or "2026-12-19".
    pub date: String,
    /// The calendar `date` is in. Optional: a year before 1799 is read as Persian, 1799 and later as Gregorian.
    pub calendar: Option<Cal>,
}

#[derive(Debug, Deserialize, JsonSchema)]
pub struct DaysBetweenParams {
    /// The first date, year-month-day. Today when left out.
    pub from: Option<String>,
    /// The calendar of `from`. Guessed from the year when left out.
    pub from_calendar: Option<Cal>,
    /// The second date, year-month-day. Today when left out.
    pub to: Option<String>,
    /// The calendar of `to`. Guessed from the year when left out.
    pub to_calendar: Option<Cal>,
}

#[derive(Debug, Deserialize, JsonSchema)]
pub struct AddDaysParams {
    /// The date to start from, year-month-day. Today when left out.
    pub date: Option<String>,
    /// The calendar of `date`. Guessed from the year when left out.
    pub calendar: Option<Cal>,
    /// Days to add; negative goes back.
    pub days: i32,
}

#[derive(Debug, Deserialize, JsonSchema)]
pub struct NextOccurrenceParams {
    /// Month of the yearly date, 1 to 12 (Persian: 1 Farvardin ... 12 Esfand).
    #[schemars(range(min = 1, max = 12))]
    pub month: u8,
    /// Day of month, 1 to 31.
    #[schemars(range(min = 1, max = 31))]
    pub day: u8,
    /// The calendar the date repeats in. Persian when left out.
    pub calendar: Option<Cal>,
    /// The year it first happened (birth year, wedding year), in the same calendar.
    /// With it each result says how many years it has been.
    pub start_year: Option<i32>,
    /// Look from this date on (year-month-day, inclusive). Today when left out.
    pub from: Option<String>,
    /// The calendar of `from`. Guessed from the year when left out.
    pub from_calendar: Option<Cal>,
    /// How many returns to list, 1 to 100. 1 when left out.
    #[schemars(range(min = 1, max = 100))]
    pub count: Option<u32>,
}

#[derive(Debug, Deserialize, JsonSchema)]
pub struct OccasionsParams {
    /// List the occasions that fall in this Persian year, from Nowruz to Chaharshanbe Suri in its last week.
    /// Leave out to use from/to.
    pub persian_year: Option<i32>,
    /// First day, year-month-day. Today when left out.
    pub from: Option<String>,
    /// The calendar of `from`. Guessed from the year when left out.
    pub from_calendar: Option<Cal>,
    /// Last day, year-month-day. A year after `from` when left out (at most five years).
    pub to: Option<String>,
    /// The calendar of `to`. Guessed from the year when left out.
    pub to_calendar: Option<Cal>,
}

#[derive(Debug, Deserialize, JsonSchema)]
pub struct UpcomingParams {
    /// How many days ahead to look, 1 to 1830. 60 when left out, as in the apps' Coming up.
    #[schemars(range(min = 1, max = 1830))]
    pub days: Option<u32>,
    /// Include the cultural occasions. True when left out.
    pub occasions: Option<bool>,
}

/// A yearly event to export.
#[derive(Debug, Deserialize, JsonSchema)]
pub struct EventInput {
    /// What it is, such as "Maman's birthday". At most 80 characters.
    pub title: String,
    /// Month, 1 to 12.
    #[schemars(range(min = 1, max = 12))]
    pub month: u8,
    /// Day of month, 1 to 31.
    #[schemars(range(min = 1, max = 31))]
    pub day: u8,
    /// The calendar it repeats in. Persian when left out.
    pub calendar: Option<Cal>,
    /// The year it first happened, in the same calendar; titles then say "(N years)".
    pub start_year: Option<i32>,
    /// Reminder: -1 none, 0 on the day at 9:00, or 1, 3 or 7 days before at 9:00. 0 when left out.
    #[schemars(range(min = -1, max = 7))]
    pub reminder_days_before: Option<i8>,
    /// A note for the description. At most 400 characters.
    pub note: Option<String>,
}

#[derive(Debug, Deserialize, JsonSchema)]
pub struct ExportParams {
    /// The yearly events to export.
    #[serde(default)]
    pub events: Vec<EventInput>,
    /// Also export the user's saved events (from the file the server was started with).
    #[serde(default)]
    pub include_saved_events: bool,
    /// How many years ahead, 1 to 50. 20 when left out.
    #[schemars(range(min = 1, max = 50))]
    pub years: Option<u32>,
    /// Add the reminders as alarms. True when left out.
    pub include_reminders: Option<bool>,
    /// Language of titles and descriptions. The system language when left out.
    pub language: Option<Language>,
}

// ---------------------------------------------------------------- outputs

/// A date in one calendar.
#[derive(Debug, Serialize, JsonSchema, PartialEq)]
pub struct CalDate {
    pub year: i32,
    #[schemars(range(min = 1, max = 12))]
    pub month: u8,
    /// 1 to 31; a Persian month of 1290 to 1303 can have 32 days.
    #[schemars(range(min = 1, max = 32))]
    pub day: u8,
    /// The month's name in English, such as "Azar" or "December".
    pub month_name: String,
    /// The month's name in Persian, such as "آذر" or "دسامبر".
    pub month_name_fa: String,
    /// The whole date in English, such as "28 Azar 1405" or "December 19, 2026".
    pub text: String,
    /// The whole date in Persian, such as "۲۸ آذر ۱۴۰۵".
    pub text_fa: String,
}

/// One day, in both calendars.
#[derive(Debug, Serialize, JsonSchema, PartialEq)]
pub struct DateInfo {
    /// ISO 8601 (Gregorian) date.
    pub iso: String,
    /// Weekday in English, such as "Saturday".
    pub weekday: String,
    /// Weekday in Persian, such as "شنبه".
    pub weekday_fa: String,
    pub persian: CalDate,
    pub gregorian: CalDate,
    /// Only for a day before Nowruz 1304 (21 March 1925): how the Persian date was worked out,
    /// and that a document of the time may differ by a day. Tell the user.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub note: Option<String>,
    /// The same note in Persian.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub note_fa: Option<String>,
}

#[derive(Debug, Serialize, JsonSchema)]
pub struct Converted {
    /// The calendar the input was read in.
    pub input_calendar: Cal,
    #[serde(flatten)]
    pub date: DateInfo,
}

#[derive(Debug, Serialize, JsonSchema)]
pub struct DaysBetween {
    /// Days from `from` to `to`: negative when `to` is earlier.
    pub days: i32,
    /// The same count in words, such as "17 days" (without sign).
    pub text: String,
    pub from: DateInfo,
    pub to: DateInfo,
}

#[derive(Debug, Serialize, JsonSchema)]
pub struct Return {
    pub date: DateInfo,
    /// The year of the event's calendar this return is in.
    pub year: i32,
    /// Years since the start year, when one was given.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub years_since_start: Option<u32>,
    /// True when the date does not exist that year and moved to the month's last day.
    pub moved_to_month_end: bool,
    /// Days from today (negative in the past).
    pub days_from_today: i32,
}

#[derive(Debug, Serialize, JsonSchema)]
pub struct Returns {
    /// How the date repeats, such as "Every 28 Azar".
    pub repeats: String,
    pub returns: Vec<Return>,
}

#[derive(Debug, Serialize, JsonSchema)]
pub struct OccasionOut {
    /// Stable id, such as "yalda".
    pub key: String,
    pub name: String,
    pub name_fa: String,
    /// The Persian year it falls in.
    pub persian_year: i32,
    pub date: DateInfo,
    /// Days from today (negative in the past).
    pub days_from_today: i32,
}

#[derive(Debug, Serialize, JsonSchema)]
pub struct Occasions {
    pub occasions: Vec<OccasionOut>,
}

#[derive(Debug, Serialize, JsonSchema)]
pub struct UpcomingItem {
    /// "event" (one of the user's yearly events) or "occasion".
    pub kind: String,
    /// The event's id, or the occasion's key.
    pub id: String,
    pub title: String,
    /// Years since the event's start year, when it has one.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub years_since_start: Option<u32>,
    pub date: DateInfo,
    pub days_from_today: i32,
}

#[derive(Debug, Serialize, JsonSchema)]
pub struct Upcoming {
    /// False when the server was started without the user's events (--events).
    pub saved_events_available: bool,
    pub items: Vec<UpcomingItem>,
}

#[derive(Debug, Serialize, JsonSchema)]
pub struct Exported {
    /// How many events were exported.
    pub events: u32,
    /// How many dated entries the file holds.
    pub dates: u32,
    /// The last day covered (ISO).
    pub until: String,
    /// The file's text: save it as a .ics file and import it into the calendar app.
    pub ics: String,
}

// ---------------------------------------------------------------- helpers

fn cal_date(day: Day, cal: CalendarKind, names: MonthNames) -> CalDate {
    let ymd = day.ymd(cal);
    CalDate {
        year: ymd.year,
        month: ymd.month,
        day: ymd.day,
        month_name: month_name(cal, ymd.month, Lang::En, names).to_string(),
        month_name_fa: month_name(cal, ymd.month, Lang::Fa, names).to_string(),
        text: format_date(day, cal, DateStyle::Long, Lang::En, names),
        text_fa: format_date(day, cal, DateStyle::Long, Lang::Fa, names),
    }
}

fn info(day: Day, names: MonthNames) -> DateInfo {
    let wd = day.weekday();
    let mut weekday = weekday_name(wd, Lang::En, false).to_string();
    if let Some(first) = weekday.get(..1) {
        weekday = first.to_uppercase() + &weekday[1..];
    }
    DateInfo {
        iso: day.to_iso(),
        weekday,
        weekday_fa: weekday_name(wd, Lang::Fa, false).to_string(),
        persian: cal_date(day, CalendarKind::Persian, names),
        gregorian: cal_date(day, CalendarKind::Gregorian, names),
        note: date_note(day, Lang::En).map(str::to_string),
        note_fa: date_note(day, Lang::Fa).map(str::to_string),
    }
}

/// What a date outside the core's range is answered with.
fn out_of_range(what: &str) -> String {
    format!(
        "{what} is outside the days Gahshomar supports: {} to {} ({MIN_PERSIAN_YEAR} to {MAX_PERSIAN_YEAR} in the Persian calendar)",
        Day::MIN,
        Day::MAX
    )
}

/// Reads "1405-09-28", "1405/9/28", "۱۴۰۵/۰۹/۲۸" or "2026.12.19", as the core reads a
/// typed date for every search: the same text is the same day everywhere.
fn parse_date(text: &str, calendar: Option<Cal>) -> Result<(Day, CalendarKind), String> {
    let typed = read_typed_date(text, calendar.map(Into::into))
        .ok_or_else(|| format!("`{text}` is not a date: write year-month-day, such as 1405-09-28 or 2026-12-19"))?;
    let cal = typed.calendar;
    match typed.day() {
        Ok(day) => Ok((day, cal)),
        // The calendar is named because a year read in the other calendar than the one meant
        // is the usual reason: the model can then ask again with `calendar`.
        Err(gahshomar_core::Error::OutOfRange) => {
            Err(out_of_range(&format!("{text}, read as a {} date,", cal_name(cal))))
        }
        Err(_) => Err(format!("{text} does not exist in the {} calendar", cal_name(cal))),
    }
}

fn cal_name(c: CalendarKind) -> &'static str {
    match c {
        CalendarKind::Persian => "Persian",
        CalendarKind::Gregorian => "Gregorian",
    }
}

fn problem_text(p: EventProblem) -> &'static str {
    match p {
        EventProblem::EmptyId | EventProblem::BadId => "bad id",
        EventProblem::EmptyTitle => "the title is empty",
        EventProblem::BadMonth => "the month must be 1 to 12",
        EventProblem::BadDay => "that day does not exist in that month",
        EventProblem::BadYear => "the start year is too early or in the future",
        EventProblem::BadAlarm => "reminder_days_before must be -1, 0, 1, 3 or 7",
        EventProblem::TooLong => "the title (80) or note (400 characters) is too long",
    }
}

/// The language of the system, as the apps choose it: Persian or Dari gives Persian.
fn system_lang() -> Lang {
    for var in ["LC_ALL", "LC_MESSAGES", "LANG", "LANGUAGE"] {
        if let Ok(v) = std::env::var(var) {
            if v.is_empty() {
                continue;
            }
            let v = v.to_ascii_lowercase();
            return if v.starts_with("fa") || v.starts_with("prs") { Lang::Fa } else { Lang::En };
        }
    }
    Lang::En
}

fn read_book(path: &Path) -> Result<EventBook, String> {
    let text =
        std::fs::read_to_string(path).map_err(|e| format!("cannot read the events file {}: {e}", path.display()))?;
    EventBook::from_json(&text).map_err(|e| format!("the events file {} is not readable ({e})", path.display()))
}

/// Makes a tool schema readable by every client, including those that map tool
/// schemas onto a single-`type` dialect (such as Gemini's OpenAPI subset):
/// optional values are written as their plain type rather than "this or null"
/// (an absent value means the default; null is still accepted), and Rust's
/// integer widths, which JSON Schema has no format for, are left out.
fn portable(schema: serde_json::Map<String, serde_json::Value>) -> serde_json::Map<String, serde_json::Value> {
    use serde_json::Value;
    fn fix(v: &mut Value) {
        match v {
            Value::Object(o) => {
                if let Some(Value::Array(types)) = o.get("type") {
                    let rest: Vec<Value> = types.iter().filter(|t| t.as_str() != Some("null")).cloned().collect();
                    if rest.len() == 1 {
                        o.insert("type".into(), rest[0].clone());
                    }
                }
                if let Some(Value::Array(branches)) = o.get("anyOf") {
                    let rest: Vec<Value> = branches
                        .iter()
                        .filter(|b| b.get("type").and_then(Value::as_str) != Some("null"))
                        .cloned()
                        .collect();
                    if rest.len() == 1 && rest.len() < branches.len() {
                        o.remove("anyOf");
                        if let Value::Object(only) = &rest[0] {
                            for (k, val) in only {
                                o.entry(k.clone()).or_insert_with(|| val.clone());
                            }
                        }
                    }
                }
                if o.get("format").and_then(Value::as_str).is_some_and(|f| {
                    matches!(
                        f,
                        "uint" | "uint8" | "uint16" | "uint32" | "uint64" | "int8" | "int16" | "int32" | "int64"
                    )
                }) {
                    o.remove("format");
                }
                o.values_mut().for_each(fix);
            }
            Value::Array(a) => a.iter_mut().for_each(fix),
            _ => {}
        }
    }
    let mut v = Value::Object(schema);
    fix(&mut v);
    match v {
        Value::Object(o) => o,
        _ => unreachable!(),
    }
}

// ---------------------------------------------------------------- tools

#[tool_router]
impl Gahshomar {
    pub fn new(events: Option<PathBuf>, names: MonthNames, fixed_today: Option<Day>) -> Self {
        Self::with_events(events.map(Events::File), names, fixed_today)
    }

    pub fn with_events(events: Option<Events>, names: MonthNames, fixed_today: Option<Day>) -> Self {
        let mut tool_router = Self::tool_router();
        for route in tool_router.map.values_mut() {
            let tool = &mut route.attr;
            tool.input_schema = std::sync::Arc::new(portable(tool.input_schema.as_ref().clone()));
            tool.output_schema = tool.output_schema.take().map(|o| std::sync::Arc::new(portable(o.as_ref().clone())));
        }
        Self { events, names, fixed_today, tool_router }
    }

    fn today(&self) -> Day {
        self.fixed_today.unwrap_or_else(today::today)
    }

    fn stamp(&self) -> String {
        match self.fixed_today {
            Some(d) => format!("{}T000000Z", d.to_iso().replace('-', "")),
            None => today::stamp(),
        }
    }

    fn date_or_today(&self, text: Option<&str>, cal: Option<Cal>) -> Result<Day, String> {
        match text {
            Some(t) if !t.trim().is_empty() => parse_date(t, cal).map(|(d, _)| d),
            _ => Ok(self.today()),
        }
    }

    #[tool(
        description = "Today's date in the Persian (Solar Hijri, شمسی) and Gregorian calendars, with the weekday, in the computer's time zone.",
        annotations(read_only_hint = true, open_world_hint = false)
    )]
    pub fn today_date(&self) -> Json<DateInfo> {
        Json(info(self.today(), self.names))
    }

    #[tool(
        description = "Convert a date between the Persian (Solar Hijri, شمسی) and Gregorian calendars. Returns the day in both calendars, its weekday and its written form in English and Persian. A day before 1304 (1925) comes with a note: it can differ by a day from documents of the time.",
        annotations(read_only_hint = true, open_world_hint = false)
    )]
    pub fn convert_date(&self, Parameters(p): Parameters<ConvertParams>) -> Result<Json<Converted>, String> {
        let (day, cal) = parse_date(&p.date, p.calendar)?;
        Ok(Json(Converted { input_calendar: cal.into(), date: info(day, self.names) }))
    }

    #[tool(
        description = "Count the days between two dates (each Persian or Gregorian). Leave a date out for today.",
        annotations(read_only_hint = true, open_world_hint = false)
    )]
    pub fn days_between(&self, Parameters(p): Parameters<DaysBetweenParams>) -> Result<Json<DaysBetween>, String> {
        let from = self.date_or_today(p.from.as_deref(), p.from_calendar)?;
        let to = self.date_or_today(p.to.as_deref(), p.to_calendar)?;
        let days = from.days_until(to);
        Ok(Json(DaysBetween {
            days,
            text: gahshomar_core::format::days_text(days as i64, Lang::En),
            from: info(from, self.names),
            to: info(to, self.names),
        }))
    }

    #[tool(
        description = "Add (or with a negative number, subtract) days to a Persian or Gregorian date; returns the resulting day in both calendars.",
        annotations(read_only_hint = true, open_world_hint = false)
    )]
    pub fn add_days(&self, Parameters(p): Parameters<AddDaysParams>) -> Result<Json<DateInfo>, String> {
        let start = self.date_or_today(p.date.as_deref(), p.calendar)?;
        // The core refuses a day past either end of its range, whatever the number.
        let day = start.add_days(p.days).map_err(|_| out_of_range("the result"))?;
        Ok(Json(info(day, self.names)))
    }

    #[tool(
        description = "When a yearly date next comes round: a birthday, anniversary or memorial kept on a Persian (or Gregorian) date. Lists the next returns from today (or `from`), with how many years it has been when the start year is given. 30 Esfand falls on 29 Esfand in common years.",
        annotations(read_only_hint = true, open_world_hint = false)
    )]
    pub fn next_occurrence(&self, Parameters(p): Parameters<NextOccurrenceParams>) -> Result<Json<Returns>, String> {
        let today = self.today();
        let from = self.date_or_today(p.from.as_deref(), p.from_calendar)?;
        let calendar: CalendarKind = p.calendar.map(Into::into).unwrap_or(CalendarKind::Persian);
        let event = YearlyEvent {
            id: "query".into(),
            title: "query".into(),
            title_en: None,
            calendar,
            month: p.month,
            day: p.day,
            year: p.start_year,
            alarm: -1,
            note: String::new(),
            sample: false,
        };
        // the start year may be after today's year only if `from` is later
        event.validate(today.max(from)).map_err(|e| problem_text(e).to_string())?;
        let count = p.count.unwrap_or(1).clamp(1, MAX_COUNT);
        let mut returns = Vec::new();
        // An event whose start year is after `from` first returns in that year (the core's rule).
        let mut at = from;
        while returns.len() < count as usize {
            let Some(o) = event.next_occurrence(at) else { break };
            returns.push(Return {
                date: info(o.date, self.names),
                year: o.year,
                years_since_start: o.ordinal,
                moved_to_month_end: o.clamped,
                days_from_today: today.days_until(o.date),
            });
            // the list ends with the core's last day
            let Ok(next) = o.date.add_days(1) else { break };
            at = next;
        }
        Ok(Json(Returns { repeats: gahshomar_core::format::every_text(&event, Lang::En, self.names), returns }))
    }

    #[tool(
        description = "The Persian cultural occasions (Nowruz, Sizdah Bedar, Tirgan, Mehregan, Yalda, Sadeh, Chaharshanbe Suri, poets' days...) that fall in a Persian year or between two dates; the next 12 months when nothing is given. Each carries the Persian year it falls in. Gahshomar lists no public holidays.",
        annotations(read_only_hint = true, open_world_hint = false)
    )]
    pub fn occasions(&self, Parameters(p): Parameters<OccasionsParams>) -> Result<Json<Occasions>, String> {
        let today = self.today();
        let list = if let Some(y) = p.persian_year {
            if Day::from_persian(y, 1, 1).is_err() {
                return Err(out_of_range(&format!("the Persian year {y}")));
            }
            let mut l = gahshomar_core::occasions::occasions_in_year(y);
            l.sort_by_key(|o| o.date);
            l
        } else {
            let from = self.date_or_today(p.from.as_deref(), p.from_calendar)?;
            let to = match p.to.as_deref() {
                Some(t) if !t.trim().is_empty() => parse_date(t, p.to_calendar)?.0,
                // a year on, or up to the core's last day
                _ => from.add_days_clamped(365),
            };
            if to < from {
                return Err("`to` is before `from`".into());
            }
            if from.days_until(to) > MAX_RANGE_DAYS {
                return Err("ask for at most five years at a time".into());
            }
            occasions_between(from, to)
        };
        let occasions = list
            .into_iter()
            .map(|o| OccasionOut {
                name: occasion_name(&o.key, Lang::En).unwrap_or_default().to_string(),
                name_fa: occasion_name(&o.key, Lang::Fa).unwrap_or_default().to_string(),
                persian_year: o.persian_year,
                days_from_today: today.days_until(o.date),
                date: info(o.date, self.names),
                key: o.key,
            })
            .collect();
        Ok(Json(Occasions { occasions }))
    }

    #[tool(
        description = "What is coming up in the next days: the user's own yearly events (when the server was started with their events file) and the cultural occasions, by date.",
        annotations(read_only_hint = true, open_world_hint = false)
    )]
    pub fn upcoming(&self, Parameters(p): Parameters<UpcomingParams>) -> Result<Json<Upcoming>, String> {
        let today = self.today();
        let days = p.days.unwrap_or(gahshomar_core::events::COMING_UP_DAYS).clamp(1, MAX_RANGE_DAYS as u32);
        let book = match &self.events {
            Some(e) => Some(e.read()?),
            None => None,
        };
        let filter = Filter { occasions: p.occasions.unwrap_or(true) };
        let empty = EventBook::new();
        let items = book
            .as_ref()
            .unwrap_or(&empty)
            .upcoming(today, days, &filter)
            .into_iter()
            .map(|it| {
                let (kind, title) = match it.kind {
                    ItemKind::Event => (
                        "event",
                        book.as_ref()
                            .and_then(|b| b.get(&it.id))
                            .map(|e| e.display_title(Lang::En).to_string())
                            .unwrap_or_default(),
                    ),
                    ItemKind::Occasion => ("occasion", occasion_name(&it.id, Lang::En).unwrap_or_default().to_string()),
                };
                UpcomingItem {
                    kind: kind.into(),
                    title,
                    years_since_start: it.ordinal,
                    days_from_today: today.days_until(it.date),
                    date: info(it.date, self.names),
                    id: it.id,
                }
            })
            .collect();
        Ok(Json(Upcoming { saved_events_available: book.is_some(), items }))
    }

    #[tool(
        description = "Write an .ics calendar file of yearly events on Persian (or Gregorian) dates, which calendar apps cannot repeat themselves: each year's date becomes its own all-day entry, with reminders. Returns the file's text; the user saves it as a .ics file and imports it into Google Calendar, Apple Calendar, Outlook or Thunderbird.",
        annotations(read_only_hint = true, open_world_hint = false)
    )]
    pub fn export_ics(&self, Parameters(p): Parameters<ExportParams>) -> Result<Json<Exported>, String> {
        let today = self.today();
        let mut events: Vec<YearlyEvent> = Vec::new();
        if p.include_saved_events {
            let Some(source) = &self.events else {
                return Err("the server was started without the user's events file (--events)".into());
            };
            events.extend(source.read()?.events().iter().cloned());
        }
        for (i, e) in p.events.iter().enumerate() {
            let ev = YearlyEvent {
                id: format!("mcp-{}", i + 1),
                title: e.title.trim().to_string(),
                title_en: None,
                calendar: e.calendar.map(Into::into).unwrap_or(CalendarKind::Persian),
                month: e.month,
                day: e.day,
                year: e.start_year,
                alarm: e.reminder_days_before.unwrap_or(0),
                note: e.note.clone().unwrap_or_default().trim().to_string(),
                sample: false,
            };
            ev.validate(today).map_err(|err| format!("event {} ({}): {}", i + 1, e.title, problem_text(err)))?;
            events.push(ev);
        }
        if events.is_empty() {
            return Err("no events to export".into());
        }
        let years = p.years.unwrap_or(gahshomar_core::ics::DEFAULT_EXPORT_YEARS);
        if !(1..=MAX_EXPORT_YEARS).contains(&years) {
            return Err(format!("years must be 1 to {MAX_EXPORT_YEARS}"));
        }
        let lang = match p.language {
            Some(Language::Fa) => Lang::Fa,
            Some(Language::En) => Lang::En,
            None => system_lang(),
        };
        let out = export_ics(
            &events,
            &IcsOptions {
                from: today,
                years,
                include_reminders: p.include_reminders.unwrap_or(true),
                lang,
                month_names: self.names,
                stamp: self.stamp(),
            },
        );
        Ok(Json(Exported { events: out.events, dates: out.dates, until: out.until.to_iso(), ics: out.text }))
    }
}

#[tool_handler(router = self.tool_router)]
impl rmcp::ServerHandler for Gahshomar {
    fn get_info(&self) -> ServerConfig {
        ServerConfig::new(ServerCapabilities::builder().enable_tools().build())
            .with_server_info(
                Implementation::new("gahshomar", env!("CARGO_PKG_VERSION"))
                    .with_title("Gahshomar")
                    .with_description("Persian (Solar Hijri) and Gregorian calendars, offline"),
            )
            .with_instructions(INSTRUCTIONS)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn server() -> Gahshomar {
        Gahshomar::new(None, MonthNames::Iranian, Some(Day::parse_iso("2026-12-19").unwrap()))
    }

    #[test]
    fn parses_dates_in_both_calendars() {
        assert_eq!(
            parse_date("1405-09-28", None).unwrap(),
            (Day::parse_iso("2026-12-19").unwrap(), CalendarKind::Persian)
        );
        assert_eq!(parse_date("۱۴۰۵/۰۹/۲۸", None).unwrap().0, Day::parse_iso("2026-12-19").unwrap());
        assert_eq!(parse_date("2026.12.19", None).unwrap().1, CalendarKind::Gregorian);
        // an explicit calendar wins over the guess
        assert_eq!(parse_date("1900-01-01", Some(Cal::Persian)).unwrap().1, CalendarKind::Persian);
        assert_eq!(parse_date("1700-01-01", None).unwrap().1, CalendarKind::Persian);
        assert!(parse_date("1404-12-30", None).unwrap_err().contains("does not exist"));
        assert!(parse_date("1403-12-30", None).is_ok());
        assert!(parse_date("yesterday", None).is_err());
        assert!(parse_date("1405-09", None).is_err());
        assert!(parse_date("1405-09-28-1", None).is_err());
        assert!(parse_date("100-01-01", None).unwrap_err().contains("outside"));
        // Gregorian years before 1178 AP (1799 AD) are outside too
        assert!(parse_date("1700-01-01", Some(Cal::Gregorian)).unwrap_err().contains("outside"));
        assert!(parse_date("0001-01-01", Some(Cal::Gregorian)).unwrap_err().contains("outside"));
        assert!(parse_date("1800-01-01", None).is_ok());
        // A year before 1799, where the Gregorian days begin, is read as Persian; 1799 and later
        // as Gregorian, so the first day of the range is the same day typed back.
        assert_eq!(parse_date("1798-01-01", None).unwrap().1, CalendarKind::Persian);
        assert_eq!(parse_date("1799-03-21", None).unwrap(), (Day::MIN, CalendarKind::Gregorian));
        assert_eq!(parse_date("1800-01-01", None).unwrap().1, CalendarKind::Gregorian);
        // Before 21 March, 1799 has no day. The error names the calendar the date was read in,
        // and the Persian year 1799 is there for the asking.
        let early = parse_date("1799-01-01", None).unwrap_err();
        assert!(early.starts_with("1799-01-01, read as a Gregorian date, is outside"), "{early}");
        assert!(parse_date("1177-12-29", None).unwrap_err().starts_with("1177-12-29, read as a Persian date, is"));
        assert_eq!(parse_date("1799-01-01", Some(Cal::Persian)).unwrap().0, Day::parse_iso("2420-03-20").unwrap());
    }

    /// 1290 to 1303: a Persian date is the day as written then, every answer for a day before
    /// 1304 says that a document may differ by a day, and later days carry no note.
    #[test]
    fn dates_before_1304_carry_a_note() {
        let s = server();
        let convert = |date: &str, calendar| s.convert_date(Parameters(ConvertParams { date: date.into(), calendar }));
        let Json(coup) = convert("1299-12-03", None).unwrap();
        assert_eq!((coup.date.iso.as_str(), coup.date.weekday.as_str()), ("1921-02-21", "Monday"));
        assert_eq!(coup.date.persian.text, "3 Esfand 1299");
        let note = coup.date.note.as_deref().unwrap();
        assert!(note.contains("1290 to 1303") && note.contains("may differ by a day"), "{note}");
        assert!(coup.date.note_fa.as_deref().unwrap().contains("۱۲۹۰"));
        let Json(back) = convert("1921-02-21", Some(Cal::Gregorian)).unwrap();
        assert_eq!((back.date.persian.year, back.date.persian.month, back.date.persian.day), (1299, 12, 3));
        // Days that only the months of the time had.
        let Json(long) = convert("1302-03-32", None).unwrap();
        assert_eq!((long.date.iso.as_str(), long.date.persian.day), ("1923-06-22", 32));
        assert_eq!(convert("1303-12-30", None).unwrap().0.date.iso, "1925-03-20");
        assert!(convert("1290-01-31", None).err().unwrap().contains("does not exist"));
        assert_eq!(convert("1298-08-04", None).unwrap().0.date.iso, "1919-10-28");
        // Before 1290: counted back, and said so.
        let Json(old) = convert("1285-05-14", None).unwrap();
        assert!(old.date.note.as_deref().unwrap().contains("counted back"));
        // From Nowruz 1304 on: no note, and none in the JSON.
        let Json(law) = convert("1304-01-11", None).unwrap();
        assert_eq!(
            (law.date.iso.as_str(), law.date.note.is_none(), law.date.note_fa.is_none()),
            ("1925-03-31", true, true)
        );
        let json = serde_json::to_value(&law).unwrap();
        assert!(json.get("note").is_none() && json.get("note_fa").is_none());
        assert!(serde_json::to_value(&coup).unwrap().get("note").is_some());
        assert!(s.today_date().0.note.is_none());
        // The instructions say it too, and the schema lets day 32 through.
        assert!(INSTRUCTIONS.contains("1290 to 1303") && INSTRUCTIONS.contains("`note`"));
        // A yearly date in those years keeps its month and day number.
        let Json(r) = s
            .next_occurrence(Parameters(NextOccurrenceParams {
                month: 12,
                day: 3,
                calendar: None,
                start_year: None,
                from: Some("1299-01-01".into()),
                from_calendar: None,
                count: None,
            }))
            .unwrap();
        assert_eq!(r.returns[0].date.iso, "1921-02-21");
        assert!(r.returns[0].date.note.is_some());
    }

    /// The first and last day of the core's range answer; one day past either end is a
    /// tool error that names the range, by every tool that takes or makes a date.
    #[test]
    fn the_range_is_the_cores() {
        let s = server();
        let convert = |date: &str, calendar| s.convert_date(Parameters(ConvertParams { date: date.into(), calendar }));
        let Json(first) = convert("1178-01-01", None).unwrap();
        assert_eq!((first.date.iso.as_str(), first.date.weekday.as_str()), ("1799-03-21", "Thursday"));
        let Json(first_g) = convert("1799-03-21", Some(Cal::Gregorian)).unwrap();
        assert_eq!(first_g.date.persian.text, "1 Farvardin 1178");
        let Json(last) = convert("3622-03-20", None).unwrap();
        assert_eq!(last.date.persian.text, "30 Esfand 3000");
        let Json(last_p) = convert("3000-12-30", Some(Cal::Persian)).unwrap();
        assert_eq!(last_p.date.iso, "3622-03-20");
        for (date, cal) in [
            ("1177-12-29", None),
            ("1799-03-20", Some(Cal::Gregorian)),
            ("3622-03-21", None),
            ("3001-01-01", Some(Cal::Persian)),
            ("9999-12-31", None),
        ] {
            let e = convert(date, cal).err().unwrap();
            assert!(e.contains("outside") && e.contains("1799-03-21 to 3622-03-20"), "{date}: {e}");
        }

        let add =
            |date: &str, days| s.add_days(Parameters(AddDaysParams { date: Some(date.into()), calendar: None, days }));
        assert_eq!(add("3622-03-19", 1).unwrap().0.iso, "3622-03-20");
        assert_eq!(add("1178-01-02", -1).unwrap().0.iso, "1799-03-21");
        for (date, days) in [("3622-03-20", 1), ("1178-01-01", -1), ("2026-12-19", i32::MAX), ("2026-12-19", i32::MIN)]
        {
            assert!(add(date, days).err().unwrap().contains("outside"), "{date} {days}");
        }
        let Json(span) = s
            .days_between(Parameters(DaysBetweenParams {
                from: Some("1178-01-01".into()),
                from_calendar: None,
                to: Some("3622-03-20".into()),
                to_calendar: None,
            }))
            .unwrap();
        assert_eq!(span.days, 665_836);

        // The last returns there are: the list ends with the range, short of the count.
        let Json(r) = s
            .next_occurrence(Parameters(NextOccurrenceParams {
                month: 12,
                day: 30,
                calendar: None,
                start_year: None,
                from: Some("3621-01-01".into()),
                from_calendar: None,
                count: Some(100),
            }))
            .unwrap();
        let isos: Vec<&str> = r.returns.iter().map(|x| x.date.iso.as_str()).collect();
        assert_eq!(isos, ["3621-03-19", "3622-03-20"]);

        let year = |y| {
            s.occasions(Parameters(OccasionsParams {
                persian_year: Some(y),
                from: None,
                from_calendar: None,
                to: None,
                to_calendar: None,
            }))
        };
        for y in [1178, 3000] {
            let Json(o) = year(y).unwrap();
            assert_eq!(o.occasions.len(), 13, "{y}");
            assert!(o.occasions.iter().all(|x| x.persian_year == y && x.date.persian.year == y));
        }
        assert!(year(1177).err().unwrap().contains("outside"));
        assert!(year(3001).err().unwrap().contains("outside"));
        // "a year from" the last days of the range stops at its last day
        let Json(end) = s
            .occasions(Parameters(OccasionsParams {
                persian_year: None,
                from: Some("3622-03-01".into()),
                from_calendar: None,
                to: None,
                to_calendar: None,
            }))
            .unwrap();
        let keys: Vec<&str> = end.occasions.iter().map(|x| x.key.as_str()).collect();
        assert_eq!(keys, ["chaharshanbe-suri"]);
    }

    #[test]
    fn converts_with_names_in_both_languages() {
        let Json(c) =
            server().convert_date(Parameters(ConvertParams { date: "2026-12-21".into(), calendar: None })).unwrap();
        assert_eq!(c.input_calendar, Cal::Gregorian);
        assert_eq!((c.date.persian.year, c.date.persian.month, c.date.persian.day), (1405, 9, 30));
        assert_eq!(c.date.persian.text, "30 Azar 1405");
        assert_eq!(c.date.persian.text_fa, "۳۰ آذر ۱۴۰۵");
        assert_eq!(c.date.gregorian.text, "December 21, 2026");
        assert_eq!(c.date.weekday, "Monday");
        assert_eq!(c.date.weekday_fa, "دوشنبه");
        let Json(t) = server().today_date();
        assert_eq!(t.persian.text, "28 Azar 1405");
        assert_eq!(t.weekday, "Saturday");
    }

    #[test]
    fn afghan_month_names() {
        let s = Gahshomar::new(None, MonthNames::Afghan, Some(Day::parse_iso("2026-12-19").unwrap()));
        assert_eq!(s.today_date().0.persian.month_name, "Qaws");
    }

    #[test]
    fn date_maths() {
        let s = server();
        let Json(d) = s
            .days_between(Parameters(DaysBetweenParams {
                from: None,
                from_calendar: None,
                to: Some("1406-01-01".into()),
                to_calendar: None,
            }))
            .unwrap();
        assert_eq!(d.to.iso, "2027-03-21");
        assert_eq!(d.days, 92);
        assert_eq!(d.text, "92 days");
        let Json(a) =
            s.add_days(Parameters(AddDaysParams { date: Some("1405-12-29".into()), calendar: None, days: 1 })).unwrap();
        assert_eq!(a.persian.text, "1 Farvardin 1406");
        let Json(b) = s.add_days(Parameters(AddDaysParams { date: None, calendar: None, days: -19 })).unwrap();
        assert_eq!(b.iso, "2026-11-30");
        assert!(s.add_days(Parameters(AddDaysParams { date: None, calendar: None, days: 2_000_000 })).is_err());
    }

    #[test]
    fn next_occurrences_count_years_and_clamp_esfand_30() {
        let Json(r) = server()
            .next_occurrence(Parameters(NextOccurrenceParams {
                month: 12,
                day: 30,
                calendar: None,
                start_year: Some(1370),
                from: None,
                from_calendar: None,
                count: Some(4),
            }))
            .unwrap();
        assert_eq!(r.repeats, "Every 30 Esfand");
        assert_eq!(r.returns.len(), 4);
        // 1405 is a common year: 29 Esfand; 1408 is a leap year
        assert_eq!(r.returns[0].date.persian.text, "29 Esfand 1405");
        assert!(r.returns[0].moved_to_month_end);
        assert_eq!(r.returns[0].years_since_start, Some(35));
        let leap = r.returns.iter().find(|x| x.year == 1408).unwrap();
        assert_eq!(leap.date.persian.day, 30);
        assert!(!leap.moved_to_month_end);

        let Json(today) = server()
            .next_occurrence(Parameters(NextOccurrenceParams {
                month: 9,
                day: 28,
                calendar: Some(Cal::Persian),
                start_year: None,
                from: None,
                from_calendar: None,
                count: None,
            }))
            .unwrap();
        assert_eq!(today.returns[0].days_from_today, 0);

        // looking from long before the start year begins at the start year
        let Json(early) = server()
            .next_occurrence(Parameters(NextOccurrenceParams {
                month: 1,
                day: 1,
                calendar: None,
                start_year: Some(1400),
                from: Some("1390-01-01".into()),
                from_calendar: None,
                count: Some(2),
            }))
            .unwrap();
        let years: Vec<i32> = early.returns.iter().map(|r| r.year).collect();
        assert_eq!(years, [1400, 1401]);
        assert_eq!(early.returns[0].years_since_start, Some(0));
        assert_eq!(today.returns[0].years_since_start, None);

        let bad = server().next_occurrence(Parameters(NextOccurrenceParams {
            month: 7,
            day: 31,
            calendar: None,
            start_year: None,
            from: None,
            from_calendar: None,
            count: None,
        }));
        assert!(bad.is_err());
    }

    #[test]
    fn lists_occasions() {
        let s = server();
        let Json(o) = s
            .occasions(Parameters(OccasionsParams {
                persian_year: None,
                from: None,
                from_calendar: None,
                to: Some("2026-12-31".into()),
                to_calendar: None,
            }))
            .unwrap();
        assert_eq!(o.occasions.len(), 1);
        assert_eq!(o.occasions[0].key, "yalda");
        assert_eq!(o.occasions[0].date.iso, "2026-12-21");
        assert_eq!(o.occasions[0].days_from_today, 2);
        assert_eq!(o.occasions[0].name_fa, "شب یلدا");

        let Json(y) = s
            .occasions(Parameters(OccasionsParams {
                persian_year: Some(1406),
                from: None,
                from_calendar: None,
                to: None,
                to_calendar: None,
            }))
            .unwrap();
        assert_eq!(y.occasions.len(), 13);
        // by date, all in 1406: from Nowruz to Chaharshanbe Suri in the year's last week
        assert_eq!((y.occasions[0].key.as_str(), y.occasions[0].date.iso.as_str()), ("nowruz", "2027-03-21"));
        assert_eq!(
            (y.occasions[12].key.as_str(), y.occasions[12].date.iso.as_str()),
            ("chaharshanbe-suri", "2028-03-14")
        );
        assert!(y.occasions.iter().all(|o| o.persian_year == 1406 && o.date.persian.year == 1406));
        let mehregan = y.occasions.iter().find(|o| o.key == "mehregan").unwrap();
        assert_eq!(mehregan.date.persian.text, "10 Mehr 1406");

        // The one in Esfand 1405 is the Chaharshanbe Suri of 1405.
        let Json(m) = s
            .occasions(Parameters(OccasionsParams {
                persian_year: None,
                from: Some("2027-03-01".into()),
                from_calendar: None,
                to: Some("2027-03-21".into()),
                to_calendar: None,
            }))
            .unwrap();
        let got: Vec<_> = m.occasions.iter().map(|o| (o.key.as_str(), o.date.iso.as_str(), o.persian_year)).collect();
        assert_eq!(got, [("chaharshanbe-suri", "2027-03-16", 1405), ("nowruz", "2027-03-21", 1406)]);
    }

    #[test]
    fn upcoming_reads_the_events_file() {
        let dir = std::env::temp_dir().join(format!("gahshomar-mcp-{}", std::process::id()));
        std::fs::create_dir_all(&dir).unwrap();
        let file = dir.join("backup.json");
        std::fs::write(
            &file,
            r#"{"app":"gahshomar","v":2,"events":[{"id":"a","title":"Maman","m":9,"d":29,"y":1340,"alarm":1,"note":""}]}"#,
        )
        .unwrap();
        let s = Gahshomar::new(Some(file.clone()), MonthNames::Iranian, Some(Day::parse_iso("2026-12-19").unwrap()));
        let Json(u) = s.upcoming(Parameters(UpcomingParams { days: Some(5), occasions: None })).unwrap();
        assert!(u.saved_events_available);
        let kinds: Vec<(&str, &str)> = u.items.iter().map(|i| (i.kind.as_str(), i.title.as_str())).collect();
        assert_eq!(kinds, [("event", "Maman"), ("occasion", "Yalda night")]);
        assert_eq!(u.items[0].years_since_start, Some(65));

        let Json(e) = s
            .export_ics(Parameters(ExportParams {
                events: vec![],
                include_saved_events: true,
                years: Some(5),
                include_reminders: None,
                language: Some(Language::En),
            }))
            .unwrap();
        assert_eq!((e.events, e.dates), (1, 5));
        assert!(e.ics.contains("TRIGGER:-PT15H\r\n"));

        std::fs::write(&file, "not json").unwrap();
        assert!(s.upcoming(Parameters(UpcomingParams { days: None, occasions: None })).is_err());
        std::fs::remove_dir_all(&dir).unwrap();

        let Json(none) = server().upcoming(Parameters(UpcomingParams { days: None, occasions: Some(false) })).unwrap();
        assert!(!none.saved_events_available);
        assert!(none.items.is_empty());
    }

    #[test]
    fn exports_ics_text() {
        let s = server();
        let params = || ExportParams {
            events: vec![EventInput {
                title: "Baba".into(),
                month: 1,
                day: 5,
                calendar: None,
                start_year: Some(1335),
                reminder_days_before: Some(3),
                note: Some("call him".into()),
            }],
            include_saved_events: false,
            years: Some(10),
            include_reminders: None,
            language: Some(Language::En),
        };
        let Json(e) = s.export_ics(Parameters(params())).unwrap();
        let text = e.ics;
        assert_eq!((e.events, e.dates), (1, 10));
        assert!(text.starts_with("BEGIN:VCALENDAR\r\n"));
        assert!(text.contains("DTSTART;VALUE=DATE:20270325"));
        assert!(text.contains("SUMMARY:Baba (71 years)"));
        assert!(text.contains("DTSTAMP:20261219T000000Z"));

        let mut bad = params();
        bad.events[0].reminder_days_before = Some(2);
        assert!(s.export_ics(Parameters(bad)).err().unwrap().contains("reminder"));
        let mut future = params();
        future.events[0].start_year = Some(1410);
        assert!(s.export_ics(Parameters(future)).is_err());
        let mut none = params();
        none.events.clear();
        assert!(s.export_ics(Parameters(none)).is_err());
        // saved events need the events file
        let mut saved = params();
        saved.include_saved_events = true;
        assert!(s.export_ics(Parameters(saved)).is_err());
    }
}
