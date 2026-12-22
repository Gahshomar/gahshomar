//! The clock. The core never reads it; the command does, here only.

use gahshomar_core::Day;

/// Set to an ISO date (`2026-12-19`) to fix "today", for tests and demos.
pub const TODAY_ENV: &str = "GAHSHOMAR_TODAY";

/// Today in the computer's time zone, or the day `GAHSHOMAR_TODAY` names.
pub fn today() -> Day {
    if let Some(d) = fixed() {
        return d;
    }
    let d = jiff::ZonedDateTime::now().date();
    Day::from_gregorian(d.year() as i32, d.month() as u8, d.day() as u8).expect("the clock is in range")
}

/// The time of an export in UTC, as .ics DTSTAMP wants it (`20261219T143000Z`).
/// Midnight of the fixed day when `GAHSHOMAR_TODAY` is set, so files are repeatable.
pub fn stamp() -> String {
    match fixed() {
        Some(d) => format!("{}T000000Z", d.to_iso().replace('-', "")),
        None => jiff::Timestamp::now().strftime("%Y%m%dT%H%M%SZ").to_string(),
    }
}

fn fixed() -> Option<Day> {
    std::env::var(TODAY_ENV).ok().and_then(|s| Day::parse_iso(s.trim()).ok())
}
