//! Days, calendars and conversion.
//!
//! A [`Day`] is one civil day with no time and no time zone. Every other module
//! works in days, and only this module talks to ICU4X, which does the actual
//! calendar arithmetic. ICU4X's Persian calendar follows the official Iranian
//! (astronomical, Tehran meridian) calendar from 1178 to 3000 AP.

use core::fmt;
use core::str::FromStr;

use icu_calendar::cal::{Gregorian, Persian};
use icu_calendar::types::RataDie;
use icu_calendar::Date;
use serde::{Deserialize, Serialize};

use crate::Error;

/// Rata Die (days since 0001-01-01 proleptic Gregorian, which is day 1) of 1970-01-01.
const UNIX_EPOCH_RD: i64 = 719_163;

/// The earliest and latest Persian years the core accepts. Inside this range the
/// Persian calendar matches the official astronomical calendar.
pub const MIN_PERSIAN_YEAR: i32 = 1178;
/// See [`MIN_PERSIAN_YEAR`].
pub const MAX_PERSIAN_YEAR: i32 = 3000;

/// One civil day, stored as the number of days since 1970-01-01.
///
/// It crosses the WebAssembly and JSON boundaries as an ISO 8601 date string
/// (`"2026-12-18"`), always in the Gregorian calendar.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[serde(into = "String", try_from = "String")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify), tsify(type = "string"))]
pub struct Day(i32);

/// The two calendars Gahshomar shows.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub enum CalendarKind {
    /// The Persian (Solar Hijri, شمسی) calendar.
    #[default]
    Persian,
    /// The Gregorian calendar.
    Gregorian,
}

impl CalendarKind {
    /// The other calendar.
    pub fn other(self) -> Self {
        match self {
            Self::Persian => Self::Gregorian,
            Self::Gregorian => Self::Persian,
        }
    }
}

/// A year, month (1 to 12) and day of month in one calendar.
#[derive(Clone, Copy, Debug, PartialEq, Eq, PartialOrd, Ord, Hash, Serialize, Deserialize)]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub struct Ymd {
    pub year: i32,
    pub month: u8,
    pub day: u8,
}

/// Day of the week. Serialized as its English name in lower case.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub enum Weekday {
    Sunday,
    Monday,
    Tuesday,
    Wednesday,
    Thursday,
    Friday,
    Saturday,
}

impl Weekday {
    /// All weekdays, Sunday first.
    pub const ALL: [Weekday; 7] =
        [Self::Sunday, Self::Monday, Self::Tuesday, Self::Wednesday, Self::Thursday, Self::Friday, Self::Saturday];

    /// 0 for Sunday up to 6 for Saturday, like JavaScript's `Date.getDay()`.
    pub fn index(self) -> u8 {
        self as u8
    }

    /// The inverse of [`Weekday::index`]; wraps modulo 7.
    pub fn from_index(i: u8) -> Self {
        Self::ALL[(i % 7) as usize]
    }

    /// How many days after `start` this weekday comes, 0 to 6.
    pub fn days_since(self, start: Weekday) -> u8 {
        (self.index() + 7 - start.index()) % 7
    }
}

impl Day {
    /// The day `n` days after 1970-01-01.
    pub const fn from_unix_days(n: i32) -> Self {
        Day(n)
    }

    /// Days since 1970-01-01.
    pub const fn unix_days(self) -> i32 {
        self.0
    }

    fn rd(self) -> RataDie {
        RataDie::new(self.0 as i64 + UNIX_EPOCH_RD)
    }

    fn from_rd(rd: RataDie) -> Self {
        Day((rd.to_i64_date() - UNIX_EPOCH_RD) as i32)
    }

    /// The Gregorian day `year-month-day`.
    pub fn from_gregorian(year: i32, month: u8, day: u8) -> Result<Self, Error> {
        if !(1..=9999).contains(&year) {
            return Err(Error::OutOfRange);
        }
        Date::try_new_gregorian(year, month, day)
            .map(|d| Self::from_rd(d.to_rata_die()))
            .map_err(|_| Error::InvalidDate)
    }

    /// The Persian day `year/month/day`. 30 Esfand is an error in a common year.
    pub fn from_persian(year: i32, month: u8, day: u8) -> Result<Self, Error> {
        if !(MIN_PERSIAN_YEAR..=MAX_PERSIAN_YEAR).contains(&year) {
            return Err(Error::OutOfRange);
        }
        Date::try_new_persian(year, month, day).map(|d| Self::from_rd(d.to_rata_die())).map_err(|_| Error::InvalidDate)
    }

    /// The day `year/month/day` in `calendar`.
    pub fn from_ymd(calendar: CalendarKind, year: i32, month: u8, day: u8) -> Result<Self, Error> {
        match calendar {
            CalendarKind::Persian => Self::from_persian(year, month, day),
            CalendarKind::Gregorian => Self::from_gregorian(year, month, day),
        }
    }

    /// This day in the Gregorian calendar.
    pub fn gregorian(self) -> Ymd {
        let d = Date::from_rata_die(self.rd(), Gregorian);
        Ymd { year: d.year().extended_year(), month: d.month().ordinal, day: d.day_of_month().0 }
    }

    /// This day in the Persian calendar.
    pub fn persian(self) -> Ymd {
        let d = Date::from_rata_die(self.rd(), Persian);
        Ymd { year: d.year().extended_year(), month: d.month().ordinal, day: d.day_of_month().0 }
    }

    /// This day in `calendar`.
    pub fn ymd(self, calendar: CalendarKind) -> Ymd {
        match calendar {
            CalendarKind::Persian => self.persian(),
            CalendarKind::Gregorian => self.gregorian(),
        }
    }

    /// Day of the week.
    pub fn weekday(self) -> Weekday {
        // 1970-01-01 was a Thursday.
        Weekday::from_index((self.0.rem_euclid(7) as u8 + 4) % 7)
    }

    /// The day `n` days later (or earlier when `n` is negative).
    pub fn add_days(self, n: i32) -> Self {
        Day(self.0 + n)
    }

    /// Days from `self` to `other`: positive when `other` is later.
    pub fn days_until(self, other: Day) -> i32 {
        other.0 - self.0
    }

    /// ISO 8601 date, for example `2026-12-18`.
    pub fn to_iso(self) -> String {
        let g = self.gregorian();
        format!("{:04}-{:02}-{:02}", g.year, g.month, g.day)
    }

    /// Parses an ISO 8601 date (`YYYY-MM-DD`).
    pub fn parse_iso(s: &str) -> Result<Self, Error> {
        let b = s.as_bytes();
        if b.len() != 10 || b[4] != b'-' || b[7] != b'-' {
            return Err(Error::BadIsoDate);
        }
        let num = |r: core::ops::Range<usize>| -> Result<u32, Error> {
            let part = &s[r];
            if !part.bytes().all(|c| c.is_ascii_digit()) {
                return Err(Error::BadIsoDate);
            }
            part.parse().map_err(|_| Error::BadIsoDate)
        };
        Self::from_gregorian(num(0..4)? as i32, num(5..7)? as u8, num(8..10)? as u8).map_err(|_| Error::BadIsoDate)
    }
}

impl fmt::Display for Day {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str(&self.to_iso())
    }
}

impl FromStr for Day {
    type Err = Error;
    fn from_str(s: &str) -> Result<Self, Error> {
        Day::parse_iso(s)
    }
}

impl From<Day> for String {
    fn from(d: Day) -> String {
        d.to_iso()
    }
}

impl TryFrom<String> for Day {
    type Error = Error;
    fn try_from(s: String) -> Result<Self, Error> {
        Day::parse_iso(&s)
    }
}

/// Whether `year` is a leap year in `calendar` (Persian: Esfand has 30 days).
pub fn is_leap_year(calendar: CalendarKind, year: i32) -> bool {
    match calendar {
        CalendarKind::Persian => month_length(calendar, year, 12) == Some(30),
        CalendarKind::Gregorian => month_length(calendar, year, 2) == Some(29),
    }
}

/// Number of days in a month, or `None` when the year is out of range or the
/// month is not 1 to 12.
pub fn month_length(calendar: CalendarKind, year: i32, month: u8) -> Option<u8> {
    if !(1..=12).contains(&month) {
        return None;
    }
    match calendar {
        CalendarKind::Persian => {
            if !(MIN_PERSIAN_YEAR..=MAX_PERSIAN_YEAR).contains(&year) {
                return None;
            }
            Date::try_new_persian(year, month, 1).ok().map(|d| d.days_in_month())
        }
        CalendarKind::Gregorian => {
            if !(1..=9999).contains(&year) {
                return None;
            }
            Date::try_new_gregorian(year, month, 1).ok().map(|d| d.days_in_month())
        }
    }
}

/// The longest a month can be in any year (Persian Esfand: 30; Gregorian February: 29).
pub fn max_month_length(calendar: CalendarKind, month: u8) -> u8 {
    match (calendar, month) {
        (CalendarKind::Persian, 1..=6) => 31,
        (CalendarKind::Persian, 7..=12) => 30,
        (CalendarKind::Gregorian, 2) => 29,
        (CalendarKind::Gregorian, 4 | 6 | 9 | 11) => 30,
        (CalendarKind::Gregorian, 1..=12) => 31,
        _ => 0,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn epoch_and_weekday() {
        let d = Day::from_gregorian(1970, 1, 1).unwrap();
        assert_eq!(d.unix_days(), 0);
        assert_eq!(d.weekday(), Weekday::Thursday);
        assert_eq!(Day::from_unix_days(-1).weekday(), Weekday::Wednesday);
        assert_eq!(Day::parse_iso("2026-12-18").unwrap().weekday(), Weekday::Friday);
    }

    #[test]
    fn iso_round_trip() {
        for s in ["2026-12-18", "1970-01-01", "2000-02-29", "1821-03-21"] {
            assert_eq!(Day::parse_iso(s).unwrap().to_iso(), s);
        }
        for s in ["2026-13-01", "2026-02-30", "20261218", "2026-1-18", "abcd-ef-gh", "+202-12-18"] {
            assert!(Day::parse_iso(s).is_err(), "{s}");
        }
    }

    #[test]
    fn leap_years() {
        assert!(is_leap_year(CalendarKind::Persian, 1403));
        assert!(!is_leap_year(CalendarKind::Persian, 1404));
        assert!(is_leap_year(CalendarKind::Gregorian, 2024));
        assert!(!is_leap_year(CalendarKind::Gregorian, 2100));
        assert_eq!(month_length(CalendarKind::Persian, 1404, 12), Some(29));
        assert_eq!(month_length(CalendarKind::Persian, 1404, 6), Some(31));
        assert_eq!(month_length(CalendarKind::Persian, 1404, 7), Some(30));
        assert!(Day::from_persian(1404, 12, 30).is_err());
    }
}
