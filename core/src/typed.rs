//! Dates as people type them: into a desktop's search (KRunner, GNOME's
//! Activities, Walker, the Windows Command Palette) or to an assistant (MCP).
//!
//! Every one of those reads a typed date here, so that the same text gives the
//! same day everywhere, and a day outside the core's range is found nowhere.
//!
//! A typed date is year, month and day, in that order, with `-`, `/` or `.`
//! between them, in Latin, Persian or Arabic digits: `1405/9/30`,
//! `2026-12-21`, `۱۴۰۵/۰۹/۳۰`. The year has up to four digits, the month and
//! the day up to two; a version number or an address has a part that is no
//! month or no day, and gives no date.

use crate::day::{CalendarKind, Day, Ymd};
use crate::format::normalize_digits;
use crate::Error;

/// Years below this are read as Persian when the calendar is not said, this
/// year and later ones as Gregorian. It is the year of the first Gregorian day
/// the core has ([`Day::MIN`], 21 March 1799).
///
/// The two calendars overlap in their year numbers: the Persian years go up to
/// 3000 and the Gregorian days begin in 1799. In the overlap the Gregorian
/// reading is the likely one (2026 is this decade; 2026 AP is 2647 AD), and
/// below it only the Persian calendar has days at all. So a date that the
/// core itself writes, such as the first day of its range, is read back as
/// the day it was. The days of 1799 before 21 March are outside the range,
/// like every Gregorian day before them: typed without a calendar they give
/// no day, and not the Persian year 1799 (2420 AD), which nobody meant.
pub const FIRST_GREGORIAN_GUESS: i32 = 1799;

/// The calendar a typed year is read in when nothing says which.
pub fn guess_calendar(year: i32) -> CalendarKind {
    if year < FIRST_GREGORIAN_GUESS {
        CalendarKind::Persian
    } else {
        CalendarKind::Gregorian
    }
}

/// Year, month and day as typed, and the calendar they were read in.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub struct TypedDate {
    pub calendar: CalendarKind,
    pub ymd: Ymd,
}

impl TypedDate {
    /// The day typed: `InvalidDate` when the calendar has no such day,
    /// `OutOfRange` when it is outside the supported range.
    pub fn day(&self) -> Result<Day, Error> {
        Day::from_ymd(self.calendar, self.ymd.year, self.ymd.month, self.ymd.day)
    }
}

/// Reads a typed date. `calendar` is the calendar when the person said it;
/// without it the year decides ([`guess_calendar`]). `None` when the text is
/// not three numbers written as a date; whether the day exists is
/// [`TypedDate::day`]'s answer.
pub fn read_typed_date(text: &str, calendar: Option<CalendarKind>) -> Option<TypedDate> {
    let text = normalize_digits(text.trim());
    let mut parts = text.split(['-', '/', '.']).map(str::trim);
    let (y, m, d) = (parts.next()?, parts.next()?, parts.next()?);
    if parts.next().is_some() {
        return None;
    }
    let digits = |p: &str, most: usize| (1..=most).contains(&p.len()) && p.bytes().all(|b| b.is_ascii_digit());
    if !digits(y, 4) || !digits(m, 2) || !digits(d, 2) {
        return None;
    }
    let ymd = Ymd { year: y.parse().ok()?, month: m.parse().ok()?, day: d.parse().ok()? };
    Some(TypedDate { calendar: calendar.unwrap_or_else(|| guess_calendar(ymd.year)), ymd })
}

/// The day a typed date names and its calendar, or `None` when the text is no
/// date or the day is not one the core has: what a search shows a result for.
pub fn typed_day(text: &str, calendar: Option<CalendarKind>) -> Option<(Day, CalendarKind)> {
    let typed = read_typed_date(text, calendar)?;
    typed.day().ok().map(|day| (day, typed.calendar))
}

#[cfg(test)]
mod tests {
    use super::*;
    use CalendarKind::{Gregorian, Persian};

    fn iso(text: &str) -> Option<(String, CalendarKind)> {
        typed_day(text, None).map(|(d, c)| (d.to_iso(), c))
    }

    #[test]
    fn reads_both_calendars_in_any_digits() {
        let azar = Some(("2026-12-21".to_string(), Persian));
        for text in ["1405/9/30", "1405-09-30", "1405.9.30", "۱۴۰۵/۰۹/۳۰", "١٤٠٥/٩/٣٠", " 1405 / 9 / 30 ", "1405-9/30"]
        {
            assert_eq!(iso(text), azar, "{text}");
        }
        assert_eq!(iso("2026-12-21"), Some(("2026-12-21".to_string(), Gregorian)));
        assert_eq!(iso("۲۰۲۷-۰۳-۲۱"), Some(("2027-03-21".to_string(), Gregorian)));
        // The calendar, when it is said, wins over the year.
        assert_eq!(typed_day("1900-01-01", Some(Persian)).unwrap().0.to_iso(), "2521-03-21");
        assert_eq!(typed_day("1405-09-30", Some(Gregorian)), None);
    }

    #[test]
    fn what_is_no_date_gives_none() {
        for text in [
            "",
            "today",
            "1405",
            "1405/9",
            "1405/9/30/1",
            "1405//30",
            "/9/30",
            "1405/9/",
            "14050/9/30",
            "1405/123/1",
            "1405/9/123",
            "+1405/9/30",
            "1405/9/3o",
            "1405,9,30",
            "1405 9 30",
            "6.0.0-dev.3",
            "192.168.1.1",
        ] {
            assert_eq!(read_typed_date(text, None), None, "{text:?}");
        }
        // Three numbers that look like a date are read; the day they name does not exist.
        for text in ["10.0.1", "1405/13/1", "1404/12/30", "2026-02-30", "1405/0/1", "1405/1/0"] {
            let t = read_typed_date(text, None).unwrap();
            assert!(matches!(t.day(), Err(Error::InvalidDate | Error::OutOfRange)), "{text}");
            assert_eq!(typed_day(text, None), None, "{text}");
        }
        assert_eq!(read_typed_date("1404/12/30", None).unwrap().day(), Err(Error::InvalidDate));
    }

    /// The guess and the core's range, at every border.
    #[test]
    fn the_guess_and_the_range() {
        // The border is the year the Gregorian days begin in.
        assert_eq!(FIRST_GREGORIAN_GUESS, Day::MIN.gregorian().year);
        assert_eq!((guess_calendar(1798), guess_calendar(1799)), (Persian, Gregorian));
        assert_eq!((guess_calendar(i32::MIN), guess_calendar(i32::MAX)), (Persian, Gregorian));
        // The first and last day of the range, typed in either calendar's own way...
        assert_eq!(iso("1178/1/1"), Some(("1799-03-21".to_string(), Persian)));
        assert_eq!(iso("1799-03-21"), Some(("1799-03-21".to_string(), Gregorian)));
        assert_eq!(iso("3622-03-20"), Some(("3622-03-20".to_string(), Gregorian)));
        // ...and one day outside, on either side.
        assert_eq!(read_typed_date("1177/12/29", None).unwrap().day(), Err(Error::OutOfRange));
        assert_eq!(read_typed_date("1799-03-20", None).unwrap().day(), Err(Error::OutOfRange));
        assert_eq!(read_typed_date("3622-03-21", None).unwrap().day(), Err(Error::OutOfRange));
        assert_eq!(
            (iso("1177/12/29"), iso("1799-03-20"), iso("3622-03-21"), iso("9999-12-31"), iso("0001-01-01")),
            (None, None, None, None, None)
        );
        // What the core writes for a day, it reads back as that day: every day of 1799 it has
        // (later years were never in doubt).
        for day in Day::MIN.through(Day::from_gregorian(1799, 12, 31).unwrap()) {
            assert_eq!(typed_day(&day.to_iso(), None), Some((day, Gregorian)), "{day}");
        }
        // 1799 is Gregorian all year: before 21 March it has no day, and the Persian year 1799
        // (2420 AD) is not what was typed. The last year read as Persian is 1798.
        assert_eq!((iso("1799-01-01"), iso("1799/1/1")), (None, None));
        assert_eq!(read_typed_date("1799-01-01", None).unwrap().calendar, Gregorian);
        assert_eq!(iso("1799-12-31"), Some(("1799-12-31".to_string(), Gregorian)));
        assert_eq!(iso("1798/1/1"), Some(("2419-03-21".to_string(), Persian)));
        // Persian years the guess gives to the Gregorian calendar need the calendar said.
        assert_eq!(typed_day("1799/1/1", Some(Persian)).map(|(d, _)| d.to_iso()), Some("2420-03-20".to_string()));
        assert_eq!(typed_day("3000/12/30", Some(Persian)).map(|(d, _)| d), Some(Day::MAX));
        assert_eq!(typed_day("3001/1/1", Some(Persian)), None);
        // Said to be Gregorian, a year below the border has no day.
        assert_eq!(typed_day("1799-03-21", Some(Gregorian)).map(|(d, _)| d), Some(Day::MIN));
        assert_eq!(typed_day("1799-03-20", Some(Gregorian)), None);
        assert_eq!(typed_day("1700-01-01", Some(Gregorian)), None);
    }
}
