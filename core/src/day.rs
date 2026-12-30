//! Days, calendars and conversion.
//!
//! A [`Day`] is one civil day with no time and no time zone. Every other module
//! works in days, and only this module talks to ICU4X, which does the actual
//! calendar arithmetic.
//!
//! # The range, and how far the dates are known
//!
//! The core covers the Persian years 1178 to 3000 AP: from 1 Farvardin 1178
//! (1799-03-21) to the last day of 3000 (3622-03-20). A [`Day`] cannot be
//! outside that range, in either calendar: making one fails with
//! [`Error::OutOfRange`] instead of giving a date nobody has checked.
//!
//! What is known about the Persian dates inside the range:
//!
//! - **1206 to 1498 AP**: Nowruz and the leap years match the table of the
//!   Calendar Center of the University of Tehran's Institute of Geophysics,
//!   year by year (`tests/data/nowruz_calendar_center.txt`).
//! - **Through 1502 AP (2123)**: the years are set by astronomy. The year
//!   begins on the day of the March equinox when the equinox comes before noon
//!   in Iran, and on the next day otherwise; up to here the equinox is far
//!   enough from noon to leave no doubt.
//! - **From 1503 AP (2124) on**: projections. In 1503 the equinox comes within
//!   seconds of noon, closer than the Earth's rotation can be foretold, and the
//!   same happens in later years. Such a year, and the days after it, may move
//!   by one day once the rotation has been measured.
//! - **Before 1304 AP (1925)**: the dates use today's month lengths (six
//!   months of 31 days, five of 30, then Esfand). Those became law in 1304;
//!   before that the months had other lengths, so a date written at the time
//!   can differ by a day from what the core gives. The core does not model
//!   that period.

use core::fmt;
use core::str::FromStr;

use icu_calendar::cal::{Gregorian, Persian};
use icu_calendar::types::RataDie;
use icu_calendar::Date;
use serde::{Deserialize, Serialize};

use crate::Error;

/// Rata Die (days since 0001-01-01 proleptic Gregorian, which is day 1) of 1970-01-01.
const UNIX_EPOCH_RD: i64 = 719_163;

/// The earliest and latest Persian years the core accepts: ICU4X's Persian
/// calendar is checked against astronomy for exactly these years. The module
/// documentation says how far the dates in them are known.
pub const MIN_PERSIAN_YEAR: i32 = 1178;
/// See [`MIN_PERSIAN_YEAR`].
pub const MAX_PERSIAN_YEAR: i32 = 3000;

/// Days since 1970-01-01 of 1 Farvardin 1178 (1799-03-21).
const MIN_UNIX_DAYS: i32 = -62_377;
/// Days since 1970-01-01 of the last day of 3000 AP (3622-03-20).
const MAX_UNIX_DAYS: i32 = 603_459;

/// One civil day, stored as the number of days since 1970-01-01.
///
/// A `Day` is always inside the supported range, [`Day::MIN`] to [`Day::MAX`],
/// so it has a date in both calendars: every way of making one checks the
/// range and fails with [`Error::OutOfRange`] outside it.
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
    /// The first day the core covers: 1 Farvardin 1178, 1799-03-21.
    pub const MIN: Day = Day(MIN_UNIX_DAYS);
    /// The last day the core covers: the last day of 3000 AP, 3622-03-20.
    pub const MAX: Day = Day(MAX_UNIX_DAYS);

    /// The day `n` days after 1970-01-01.
    pub const fn from_unix_days(n: i32) -> Result<Self, Error> {
        if n < MIN_UNIX_DAYS || n > MAX_UNIX_DAYS {
            return Err(Error::OutOfRange);
        }
        Ok(Day(n))
    }

    /// Days since 1970-01-01.
    pub const fn unix_days(self) -> i32 {
        self.0
    }

    fn rd(self) -> RataDie {
        RataDie::new(self.0 as i64 + UNIX_EPOCH_RD)
    }

    fn from_rd(rd: RataDie) -> Result<Self, Error> {
        let n = rd.to_i64_date() - UNIX_EPOCH_RD;
        i32::try_from(n).map_err(|_| Error::OutOfRange).and_then(Self::from_unix_days)
    }

    /// The Gregorian day `year-month-day`: `InvalidDate` when there is no such
    /// day (30 February), `OutOfRange` for a day before [`Day::MIN`] or after
    /// [`Day::MAX`].
    pub fn from_gregorian(year: i32, month: u8, day: u8) -> Result<Self, Error> {
        // ICU4X takes years up to 9999 here; none of those is in the range anyway.
        if !(1..=9999).contains(&year) {
            return Err(Error::OutOfRange);
        }
        let d = Date::try_new_gregorian(year, month, day).map_err(|_| Error::InvalidDate)?;
        Self::from_rd(d.to_rata_die())
    }

    /// The Persian day `year/month/day`. 30 Esfand is an error in a common year.
    pub fn from_persian(year: i32, month: u8, day: u8) -> Result<Self, Error> {
        if !(MIN_PERSIAN_YEAR..=MAX_PERSIAN_YEAR).contains(&year) {
            return Err(Error::OutOfRange);
        }
        let d = Date::try_new_persian(year, month, day).map_err(|_| Error::InvalidDate)?;
        Self::from_rd(d.to_rata_die())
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

    /// This day in the Persian calendar. Every `Day` has one: a day outside the
    /// Persian years the core covers cannot be made.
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

    /// The day `n` days later (or earlier when `n` is negative): `OutOfRange`
    /// when that is before [`Day::MIN`] or after [`Day::MAX`], whatever `n` is.
    pub fn add_days(self, n: i32) -> Result<Self, Error> {
        self.0.checked_add(n).ok_or(Error::OutOfRange).and_then(Self::from_unix_days)
    }

    /// The day `n` days later, or the end of the range when that is nearer:
    /// for "up to `n` days from here", where nothing lies past the end anyway.
    pub fn add_days_clamped(self, n: i32) -> Self {
        Day(self.0.saturating_add(n).clamp(MIN_UNIX_DAYS, MAX_UNIX_DAYS))
    }

    /// Every day from `self` to `last`, both included, in order; none when
    /// `last` is earlier.
    pub fn through(self, last: Day) -> impl DoubleEndedIterator<Item = Day> + Clone {
        (self.0..=last.0).map(Day)
    }

    /// Days from `self` to `other`: positive when `other` is later. The range
    /// is under two thousand years long, so the count always fits.
    pub fn days_until(self, other: Day) -> i32 {
        other.0 - self.0
    }

    /// ISO 8601 date, for example `2026-12-18`.
    pub fn to_iso(self) -> String {
        let g = self.gregorian();
        format!("{:04}-{:02}-{:02}", g.year, g.month, g.day)
    }

    /// Parses an ISO 8601 date (`YYYY-MM-DD`): `BadIsoDate` for anything that
    /// is not one or names a day that does not exist, `OutOfRange` for a real
    /// day outside the supported range.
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
        let (year, month, day) = (num(0..4)? as i32, num(5..7)? as u8, num(8..10)? as u8);
        if year == 0 {
            // 0000 is a year in ISO 8601 (a leap year), and far outside the range.
            let real = (1..=max_month_length(CalendarKind::Gregorian, month)).contains(&day);
            return Err(if real { Error::OutOfRange } else { Error::BadIsoDate });
        }
        Self::from_gregorian(year, month, day).map_err(|e| match e {
            Error::OutOfRange => Error::OutOfRange,
            _ => Error::BadIsoDate,
        })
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
        assert_eq!(Day::from_unix_days(-1).unwrap().weekday(), Weekday::Wednesday);
        assert_eq!(Day::parse_iso("2026-12-18").unwrap().weekday(), Weekday::Friday);
    }

    #[test]
    fn iso_round_trip() {
        for s in ["2026-12-18", "1970-01-01", "2000-02-29", "1821-03-21"] {
            assert_eq!(Day::parse_iso(s).unwrap().to_iso(), s);
        }
        for s in ["2026-13-01", "2026-02-30", "20261218", "2026-1-18", "abcd-ef-gh", "+202-12-18", "0000-02-30"] {
            assert_eq!(Day::parse_iso(s), Err(Error::BadIsoDate), "{s}");
        }
    }

    /// The first and last day, and one step past each, through every way of making a day.
    #[test]
    fn the_range_has_hard_edges() {
        let (first, last) = (Day::MIN, Day::MAX);
        assert_eq!((first.to_iso().as_str(), last.to_iso().as_str()), ("1799-03-21", "3622-03-20"));
        assert_eq!(first.persian(), Ymd { year: MIN_PERSIAN_YEAR, month: 1, day: 1 });
        assert_eq!(last.persian(), Ymd { year: MAX_PERSIAN_YEAR, month: 12, day: 30 });
        assert_eq!((first.weekday(), last.weekday()), (Weekday::Thursday, Weekday::Sunday));

        assert_eq!(Day::from_persian(MIN_PERSIAN_YEAR, 1, 1), Ok(first));
        assert_eq!(Day::from_persian(MAX_PERSIAN_YEAR, 12, 30), Ok(last));
        assert_eq!(Day::from_persian(MIN_PERSIAN_YEAR - 1, 12, 29), Err(Error::OutOfRange));
        assert_eq!(Day::from_persian(MAX_PERSIAN_YEAR + 1, 1, 1), Err(Error::OutOfRange));
        assert_eq!(Day::from_persian(i32::MIN, 1, 1), Err(Error::OutOfRange));
        assert_eq!(Day::from_persian(i32::MAX, 1, 1), Err(Error::OutOfRange));

        assert_eq!(Day::from_gregorian(1799, 3, 21), Ok(first));
        assert_eq!(Day::from_gregorian(3622, 3, 20), Ok(last));
        assert_eq!(Day::from_gregorian(1799, 3, 20), Err(Error::OutOfRange));
        assert_eq!(Day::from_gregorian(3622, 3, 21), Err(Error::OutOfRange));
        // A real Gregorian day, but one with no Persian date the core vouches for.
        for (y, m, d) in
            [(1, 1, 1), (622, 3, 22), (1582, 10, 15), (1700, 1, 1), (9999, 12, 31), (0, 1, 1), (10000, 1, 1)]
        {
            assert_eq!(Day::from_gregorian(y, m, d), Err(Error::OutOfRange), "{y}-{m}-{d}");
        }
        assert_eq!(Day::from_gregorian(i32::MIN, 1, 1), Err(Error::OutOfRange));
        assert_eq!(Day::from_gregorian(i32::MAX, 12, 31), Err(Error::OutOfRange));
        // A day that does not exist is that, inside the range.
        assert_eq!(Day::from_gregorian(1799, 2, 30), Err(Error::InvalidDate));
        assert_eq!(Day::from_gregorian(2026, 2, 29), Err(Error::InvalidDate));

        assert_eq!(Day::parse_iso("1799-03-21"), Ok(first));
        assert_eq!(Day::parse_iso("3622-03-20"), Ok(last));
        for s in ["1799-03-20", "3622-03-21", "0001-01-01", "0000-01-01", "0000-02-29", "1700-01-01", "9999-12-31"] {
            assert_eq!(Day::parse_iso(s), Err(Error::OutOfRange), "{s}");
        }
        assert_eq!("1799-03-20".parse::<Day>(), Err(Error::OutOfRange));
        assert!(serde_json::from_str::<Day>("\"1799-03-20\"").is_err());
        assert_eq!(serde_json::from_str::<Day>("\"1799-03-21\"").unwrap(), first);

        assert_eq!(Day::from_unix_days(first.unix_days()), Ok(first));
        assert_eq!(Day::from_unix_days(last.unix_days()), Ok(last));
        assert_eq!(Day::from_unix_days(first.unix_days() - 1), Err(Error::OutOfRange));
        assert_eq!(Day::from_unix_days(last.unix_days() + 1), Err(Error::OutOfRange));
        assert_eq!(Day::from_unix_days(i32::MIN), Err(Error::OutOfRange));
        assert_eq!(Day::from_unix_days(i32::MAX), Err(Error::OutOfRange));
    }

    /// Day maths gives an error at the edges; it never wraps round or panics.
    #[test]
    fn day_maths_stops_at_the_edges() {
        let (first, last) = (Day::MIN, Day::MAX);
        assert_eq!(first.add_days(-1), Err(Error::OutOfRange));
        assert_eq!(last.add_days(1), Err(Error::OutOfRange));
        assert_eq!(first.add_days(0), Ok(first));
        assert_eq!(last.add_days(0), Ok(last));
        let span = first.days_until(last);
        assert_eq!(span, 665_836);
        assert_eq!(last.days_until(first), -span);
        assert_eq!(first.add_days(span), Ok(last));
        assert_eq!(last.add_days(-span), Ok(first));
        assert_eq!(first.add_days(span + 1), Err(Error::OutOfRange));
        let today = Day::parse_iso("2026-12-18").unwrap();
        for n in [i32::MIN, i32::MIN + 1, -3_000_000, 3_000_000, i32::MAX - 1, i32::MAX] {
            assert_eq!(today.add_days(n), Err(Error::OutOfRange), "{n}");
            assert_eq!(first.add_days(n), Err(Error::OutOfRange), "{n}");
            assert_eq!(last.add_days(n), Err(Error::OutOfRange), "{n}");
        }
        assert_eq!(today.add_days_clamped(i32::MAX), last);
        assert_eq!(today.add_days_clamped(i32::MIN), first);
        assert_eq!(last.add_days_clamped(1), last);
        assert_eq!(first.add_days_clamped(-1), first);
        assert_eq!(today.add_days_clamped(60), today.add_days(60).unwrap());

        assert_eq!(first.through(last).count() as i32, span + 1);
        assert_eq!(last.through(first).count(), 0);
        let week: Vec<String> = today.through(today.add_days(2).unwrap()).map(Day::to_iso).collect();
        assert_eq!(week, ["2026-12-18", "2026-12-19", "2026-12-20"]);
        assert_eq!(first.through(last).next_back(), Some(last));
    }

    /// Month lengths and leap years answer for the years of the range only.
    #[test]
    fn lengths_only_inside_the_range() {
        assert_eq!(month_length(CalendarKind::Persian, MIN_PERSIAN_YEAR, 1), Some(31));
        assert_eq!(month_length(CalendarKind::Persian, MAX_PERSIAN_YEAR, 12), Some(30));
        assert_eq!(month_length(CalendarKind::Persian, MIN_PERSIAN_YEAR - 1, 12), None);
        assert_eq!(month_length(CalendarKind::Persian, MAX_PERSIAN_YEAR + 1, 1), None);
        assert_eq!(month_length(CalendarKind::Persian, 1405, 0), None);
        assert_eq!(month_length(CalendarKind::Persian, 1405, 13), None);
        assert!(is_leap_year(CalendarKind::Persian, MAX_PERSIAN_YEAR));
        assert!(!is_leap_year(CalendarKind::Persian, MAX_PERSIAN_YEAR + 1));
        // The Gregorian calendar alone needs no Persian date: it answers for any year it has.
        assert_eq!(month_length(CalendarKind::Gregorian, 1600, 2), Some(29));
        assert_eq!(month_length(CalendarKind::Gregorian, 1700, 2), Some(28));
        assert!(is_leap_year(CalendarKind::Gregorian, 4000));
        assert_eq!(month_length(CalendarKind::Gregorian, 0, 1), None);
        assert_eq!(month_length(CalendarKind::Gregorian, 10000, 1), None);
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
