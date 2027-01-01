//! Today, in the local time zone. Everything else gets "today" passed in.
//!
//! `GAHSHOMAR_TODAY=YYYY-MM-DD` pins the date, for screenshots and tests.

use gahshomar_core::Day;

/// Today's date in the local time zone (or `GAHSHOMAR_TODAY`).
pub fn today() -> Day {
    if let Some(d) = std::env::var("GAHSHOMAR_TODAY").ok().and_then(|s| Day::parse_iso(&s).ok()) {
        return d;
    }
    let now = jiff::ZonedDateTime::now().date();
    // A clock set centuries wrong, outside the days the core has, shows 1970-01-01 as a clock without a battery does.
    Day::from_gregorian(now.year() as i32, now.month() as u8, now.day() as u8)
        .or_else(|_| Day::from_unix_days(0))
        .unwrap_or(Day::MIN)
}

/// Seconds until the next local midnight (at least 1), to wake up when the date changes.
pub fn seconds_to_midnight() -> u64 {
    let now = jiff::ZonedDateTime::now();
    // One second into the next day, so that the date has changed for certain on waking.
    match now.tomorrow().and_then(|t| t.start_of_day()) {
        Ok(next) => (now.duration_until(&next).as_secs() + 1).max(1) as u64,
        Err(_) => 3600,
    }
}
