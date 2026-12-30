//! Months and the month grid.
//!
//! A month has a page when every day its grid can show is a day the core has:
//! the month itself and the days of the neighbouring months that fill its first
//! and last week, whatever day the week starts on. That holds for every month
//! but the ones at the two ends of the range (see [`crate::day`]): the first
//! Persian month is Ordibehesht 1178 and the last is Bahman 3000, the first
//! Gregorian month April 1799 and the last February 3622. The days of the
//! months left out still convert; they have no month page of their own, and
//! [`Month::containing`] opens the page next to them.

use serde::{Deserialize, Serialize};

use crate::day::{month_length, CalendarKind, Day, Weekday, Ymd};
use crate::events::{EventBook, Filter, ItemKind};
use crate::Error;

/// The most days of a neighbouring month a grid shows before the first of the
/// month or after its last day: a week less one day.
const GRID_MARGIN: i32 = 6;

/// One month of one calendar, with its first day and length.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub struct Month {
    pub calendar: CalendarKind,
    pub year: i32,
    /// 1 to 12.
    pub month: u8,
    pub first_day: Day,
    /// 28 to 31; a Persian month of 1290 to 1303 has 29 to 32 (see [`crate::day`]).
    pub length: u8,
}

impl Month {
    /// The month `year`/`month` of `calendar`: `OutOfRange` when the month, or a
    /// day its grid could show, is outside the supported range (the module
    /// documentation names the first and last months).
    pub fn new(calendar: CalendarKind, year: i32, month: u8) -> Result<Self, Error> {
        let length = month_length(calendar, year, month).ok_or(Error::OutOfRange)?;
        let first_day = Day::from_ymd(calendar, year, month, 1)?;
        first_day.add_days(-GRID_MARGIN)?;
        first_day.add_days(length as i32 - 1 + GRID_MARGIN)?;
        Ok(Month { calendar, year, month, first_day, length })
    }

    /// The month page to open for `day`: the month of `calendar` that holds it.
    ///
    /// A day in the first or the last month of the range, which has no page,
    /// gets the page next to that month, so that every day has a page to open
    /// (selecting such a day or changing the calendar on it never fails); the
    /// day itself is then not in the month. It does not fail for any `Day`;
    /// it returns a `Result` like every other way of making a month.
    pub fn containing(calendar: CalendarKind, day: Day) -> Result<Self, Error> {
        let Ymd { year, month, .. } = day.ymd(calendar);
        let (after, before) = (following(year, month), preceding(year, month));
        Self::new(calendar, year, month)
            .or_else(|_| Self::new(calendar, after.0, after.1))
            .or_else(|_| Self::new(calendar, before.0, before.1))
    }

    /// The last day of the month.
    pub fn last_day(&self) -> Day {
        // In range for every month `new` makes; clamped so that a month put
        // together by hand cannot make this fail.
        self.first_day.add_days_clamped(self.length as i32 - 1)
    }

    /// Whether `day` falls in this month.
    pub fn contains(&self, day: Day) -> bool {
        day >= self.first_day && day <= self.last_day()
    }

    /// The month after this one: `OutOfRange` after the last month.
    pub fn next(&self) -> Result<Self, Error> {
        let (year, month) = following(self.year, self.month);
        Self::new(self.calendar, year, month)
    }

    /// The month before this one: `OutOfRange` before the first month.
    pub fn prev(&self) -> Result<Self, Error> {
        let (year, month) = preceding(self.year, self.month);
        Self::new(self.calendar, year, month)
    }

    /// The same month in another year (the year picker).
    pub fn with_year(&self, year: i32) -> Result<Self, Error> {
        Self::new(self.calendar, year, self.month)
    }

    /// The twelve months of `year` (the month picker): `OutOfRange` unless the
    /// year has all twelve.
    pub fn months_of_year(calendar: CalendarKind, year: i32) -> Result<Vec<Self>, Error> {
        (1..=12).map(|m| Self::new(calendar, year, m)).collect()
    }

    /// The same day of month in this month, clamped to its length. Used to keep
    /// the selected day when the user moves to another month.
    pub fn clamp_day(&self, day_of_month: u8) -> Day {
        self.first_day.add_days_clamped(day_of_month.clamp(1, self.length.max(1)) as i32 - 1)
    }
}

/// The year and month after `year`/`month`. Past the last year a number can
/// hold, the year stays, with a month that does not exist, so that
/// `Month::new` refuses it.
fn following(year: i32, month: u8) -> (i32, u8) {
    match (month >= 12, year.checked_add(1)) {
        (false, _) => (year, month + 1),
        (true, Some(next)) => (next, 1),
        (true, None) => (year, 13),
    }
}

/// The year and month before `year`/`month`; as [`following`] at the other end.
fn preceding(year: i32, month: u8) -> (i32, u8) {
    match (month <= 1, year.checked_sub(1)) {
        (false, _) => (year, month - 1),
        (true, Some(prev)) => (prev, 12),
        (true, None) => (year, 0),
    }
}

/// One cell of the month grid.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub struct GridDay {
    pub date: Day,
    /// The day of month in the grid's calendar: the number to show.
    pub day_of_month: u8,
    /// False for the leading and trailing days of the neighbouring months.
    pub in_month: bool,
    pub is_today: bool,
    pub weekday: Weekday,
    /// The same day in the other calendar.
    pub other: Ymd,
    /// Whether one of the user's events falls on this day (a dot in the grid).
    pub has_events: bool,
    /// Whether a cultural occasion falls on this day.
    pub has_occasions: bool,
}

/// A month laid out in full weeks.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub struct MonthGrid {
    pub month: Month,
    /// The seven column headings, starting with the chosen first day of the week.
    pub weekdays: Vec<Weekday>,
    /// Whole weeks (28, 35 or 42 days), row by row.
    pub days: Vec<GridDay>,
}

impl MonthGrid {
    /// Lays out `month` in weeks starting on `week_start`, with markers from
    /// `book` filtered by `filter`. Pass `None` for a grid with no markers.
    ///
    /// Every day of the grid is a day of the supported range, so each cell has
    /// both dates. A month made by [`Month::new`] always has such a grid; the
    /// error is for a month put together by hand at the edge of the range.
    pub fn new(
        month: Month,
        week_start: Weekday,
        today: Day,
        book: Option<(&EventBook, &Filter)>,
    ) -> Result<Self, Error> {
        let lead = month.first_day.weekday().days_since(week_start) as i32;
        let total = ((lead + month.length as i32 + 6) / 7) * 7;
        let start = month.first_day.add_days(-lead)?;
        let end = start.add_days(total - 1)?;
        let items = book.map(|(b, f)| b.items_between(start, end, f)).unwrap_or_default();
        let other_cal = month.calendar.other();
        let days = start
            .through(end)
            .map(|date| {
                let on = |k: ItemKind| items.iter().any(|it| it.date == date && it.kind == k);
                GridDay {
                    date,
                    day_of_month: date.ymd(month.calendar).day,
                    in_month: month.contains(date),
                    is_today: date == today,
                    weekday: date.weekday(),
                    other: date.ymd(other_cal),
                    has_events: on(ItemKind::Event),
                    has_occasions: on(ItemKind::Occasion),
                }
            })
            .collect();
        let weekdays = (0..7).map(|i| Weekday::from_index(week_start.index() + i)).collect();
        Ok(MonthGrid { month, weekdays, days })
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn azar_1405() {
        let m = Month::new(CalendarKind::Persian, 1405, 9).unwrap();
        assert_eq!(m.first_day.to_iso(), "2026-11-22");
        assert_eq!(m.length, 30);
        assert_eq!(m.next().unwrap().first_day.to_iso(), "2026-12-22");
        assert_eq!(m.prev().unwrap().month, 8);
        let g = MonthGrid::new(m, Weekday::Saturday, Day::parse_iso("2026-12-18").unwrap(), None).unwrap();
        assert_eq!(g.days.len() % 7, 0);
        // 1 Azar 1405 is a Sunday, so one leading day when weeks start on Saturday.
        assert!(!g.days[0].in_month);
        assert_eq!(g.days[1].day_of_month, 1);
        assert_eq!(g.days.iter().filter(|d| d.is_today).count(), 1);
        assert_eq!(g.weekdays[0], Weekday::Saturday);
        assert_eq!(g.weekdays[6], Weekday::Friday);
    }

    #[test]
    fn year_wrap() {
        let m = Month::new(CalendarKind::Persian, 1404, 12).unwrap();
        assert_eq!(m.length, 29);
        let n = m.next().unwrap();
        assert_eq!((n.year, n.month), (1405, 1));
        assert_eq!(n.first_day.to_iso(), "2026-03-21");
        assert_eq!(n.prev().unwrap(), m);
        let g = Month::new(CalendarKind::Gregorian, 2026, 1).unwrap().prev().unwrap();
        assert_eq!((g.year, g.month, g.length), (2025, 12, 31));
    }

    #[test]
    fn months_of_year() {
        let ms = Month::months_of_year(CalendarKind::Persian, 1403).unwrap();
        assert_eq!(ms.len(), 12);
        assert_eq!(ms[11].length, 30);
        for w in ms.windows(2) {
            assert_eq!(w[0].last_day().add_days(1), Ok(w[1].first_day));
        }
    }

    /// What a grid shows: every cell's date in both calendars, checked against the core itself.
    fn check_grid(m: Month) {
        for week_start in [Weekday::Saturday, Weekday::Sunday, Weekday::Monday] {
            let g = MonthGrid::new(m, week_start, Day::MIN, None).unwrap();
            assert!(matches!(g.days.len(), 28 | 35 | 42), "{m:?}");
            assert_eq!(g.days[0].weekday, week_start);
            assert_eq!(g.days.iter().filter(|d| d.in_month).count(), m.length as usize);
            for (i, d) in g.days.iter().enumerate() {
                assert!(d.date >= Day::MIN && d.date <= Day::MAX);
                assert_eq!(g.days[0].date.add_days(i as i32), Ok(d.date));
                let (own, other) = (d.date.ymd(m.calendar), d.date.ymd(m.calendar.other()));
                assert_eq!((d.day_of_month, d.other), (own.day, other));
                // the core takes back each date it showed
                assert_eq!(Day::from_ymd(m.calendar, own.year, own.month, own.day), Ok(d.date));
                assert_eq!(Day::from_ymd(m.calendar.other(), other.year, other.month, other.day), Ok(d.date));
                assert_eq!(d.in_month, (own.year, own.month) == (m.year, m.month));
            }
        }
    }

    /// The months of 1290 to 1303 had 29 to 32 days: each has a page with all its days, one
    /// after the other, and the grid of a month of 32 days has a place for the 32nd.
    #[test]
    fn months_of_29_to_32_days() {
        let khordad = Month::new(CalendarKind::Persian, 1302, 3).unwrap();
        assert_eq!((khordad.length, khordad.first_day.to_iso().as_str()), (32, "1923-05-22"));
        assert_eq!(khordad.last_day().persian(), Ymd { year: 1302, month: 3, day: 32 });
        assert_eq!(khordad.clamp_day(32), khordad.last_day());
        assert_eq!(khordad.next().unwrap().first_day.to_iso(), "1923-06-23");
        let g = MonthGrid::new(khordad, Weekday::Saturday, Day::MIN, None).unwrap();
        let last = g.days.iter().rfind(|d| d.in_month).unwrap();
        assert_eq!((last.day_of_month, last.date), (32, khordad.last_day()));
        assert_eq!(Month::containing(CalendarKind::Persian, khordad.last_day()), Ok(khordad));
        let mut lengths = std::collections::BTreeSet::new();
        let mut m = Month::new(CalendarKind::Persian, 1289, 12).unwrap();
        while m.year < 1304 {
            let next = m.next().unwrap();
            assert_eq!(m.last_day().add_days(1), Ok(next.first_day), "{m:?}");
            assert_eq!(next.prev(), Ok(m));
            check_grid(next);
            if next.year < 1304 {
                lengths.insert(next.length);
            }
            m = next;
        }
        assert_eq!(lengths.into_iter().collect::<Vec<u8>>(), [29, 30, 31, 32]);
        // A month of 32 days that begins on the week's last day still fits in six weeks.
        for week_start in [Weekday::Saturday, Weekday::Sunday, Weekday::Monday] {
            for y in 1290..=1303 {
                for m in Month::months_of_year(CalendarKind::Persian, y).unwrap() {
                    assert!(MonthGrid::new(m, week_start, Day::MIN, None).unwrap().days.len() <= 42);
                }
            }
        }
        // The selected day stays where the next month has it: 32 Khordad, a month on, is 31 Tir.
        assert_eq!(khordad.next().unwrap().clamp_day(32).persian(), Ymd { year: 1302, month: 4, day: 31 });
    }

    /// The first and last month of each calendar: their grids hold no day the core rejects,
    /// and there is no month before the first or after the last.
    #[test]
    fn first_and_last_months() {
        use CalendarKind::{Gregorian, Persian};
        let edges = [(Persian, (1178, 2), (3000, 11)), (Gregorian, (1799, 4), (3622, 2))];
        for (cal, (fy, fm), (ly, lm)) in edges {
            let (first, last) = (Month::new(cal, fy, fm).unwrap(), Month::new(cal, ly, lm).unwrap());
            check_grid(first);
            check_grid(last);
            check_grid(first.next().unwrap());
            check_grid(last.prev().unwrap());
            assert_eq!(first.prev(), Err(Error::OutOfRange), "{cal:?}");
            assert_eq!(last.next(), Err(Error::OutOfRange), "{cal:?}");
            assert_eq!(first.next().unwrap().prev(), Ok(first));
            assert_eq!(last.prev().unwrap().next(), Ok(last));
            // the whole years just inside have all twelve months, the two at the ends do not
            assert_eq!(Month::months_of_year(cal, fy + 1).unwrap().len(), 12);
            assert_eq!(Month::months_of_year(cal, ly - 1).unwrap().len(), 12);
            assert_eq!(Month::months_of_year(cal, fy), Err(Error::OutOfRange));
            assert_eq!(Month::months_of_year(cal, ly), Err(Error::OutOfRange));
            assert_eq!(first.with_year(fy - 1), Err(Error::OutOfRange));
            assert_eq!(last.with_year(ly + 1), Err(Error::OutOfRange));
        }
        // Farvardin 1178 and Esfand 3000 are inside the range, but the first week of the one
        // and the last week of the other would need days outside it.
        assert_eq!(Month::new(Persian, 1178, 1), Err(Error::OutOfRange));
        assert_eq!(Month::new(Persian, 3000, 12), Err(Error::OutOfRange));
        assert_eq!(Month::new(Persian, 1177, 12), Err(Error::OutOfRange));
        assert_eq!(Month::new(Persian, 3001, 1), Err(Error::OutOfRange));
        // March 1799 starts before the range and March 3622 ends after it.
        assert_eq!(Month::new(Gregorian, 1799, 3), Err(Error::OutOfRange));
        assert_eq!(Month::new(Gregorian, 3622, 3), Err(Error::OutOfRange));
        assert_eq!(Month::new(Gregorian, 1700, 1), Err(Error::OutOfRange));
        assert_eq!(Month::new(Gregorian, 9999, 12), Err(Error::OutOfRange));
        for cal in [Persian, Gregorian] {
            assert_eq!(Month::new(cal, i32::MIN, 1), Err(Error::OutOfRange));
            assert_eq!(Month::new(cal, i32::MAX, 12), Err(Error::OutOfRange));
            assert_eq!(Month::new(cal, 1405, 0), Err(Error::OutOfRange));
            assert_eq!(Month::new(cal, 1405, 13), Err(Error::OutOfRange));
        }
        // The days of the months without a page still convert, and open the page next to
        // their month: every day of the range has a page, in both calendars.
        assert_eq!(Day::MIN.persian().day, 1);
        for (cal, (fy, fm), (ly, lm)) in edges {
            let (first, last) = (Month::new(cal, fy, fm).unwrap(), Month::new(cal, ly, lm).unwrap());
            assert_eq!(Month::containing(cal, Day::MIN), Ok(first));
            assert_eq!(Month::containing(cal, first.first_day.add_days(-1).unwrap()), Ok(first));
            assert_eq!(Month::containing(cal, first.first_day), Ok(first));
            assert_eq!(Month::containing(cal, Day::MAX), Ok(last));
            assert_eq!(Month::containing(cal, last.last_day().add_days(1).unwrap()), Ok(last));
            assert_eq!(Month::containing(cal, last.last_day()), Ok(last));
        }
        for day in Day::MIN.through(Day::MAX) {
            for cal in [Persian, Gregorian] {
                let m = Month::containing(cal, day).unwrap();
                let at_an_end = day < Day::MIN.add_days(31).unwrap() || day > Day::MAX.add_days(-31).unwrap();
                assert!(m.contains(day) || at_an_end, "{day} {cal:?}");
            }
        }
    }

    /// A month that `Month::new` would refuse, put together by hand: the grid is an error,
    /// not a row of made-up days, and nothing panics.
    #[test]
    fn a_month_made_by_hand_cannot_reach_past_the_range() {
        let forged = |cal, year, month, first_day, length| Month { calendar: cal, year, month, first_day, length };
        let first = forged(CalendarKind::Persian, 1178, 1, Day::MIN, 31);
        // 1 Farvardin 1178 was a Thursday: only a week that starts on Thursday has no day before it.
        assert_eq!(MonthGrid::new(first, Weekday::Saturday, Day::MIN, None), Err(Error::OutOfRange));
        assert_eq!(MonthGrid::new(first, Weekday::Thursday, Day::MIN, None).unwrap().days[0].date, Day::MIN);
        let last = forged(CalendarKind::Persian, 3000, 12, Day::from_persian(3000, 12, 1).unwrap(), 30);
        assert_eq!(MonthGrid::new(last, Weekday::Saturday, Day::MIN, None), Err(Error::OutOfRange));
        assert_eq!(last.last_day(), Day::MAX);
        let wild = forged(CalendarKind::Gregorian, i32::MAX, 12, Day::MAX, 255);
        assert_eq!(wild.last_day(), Day::MAX);
        assert_eq!(wild.clamp_day(200), Day::MAX);
        assert!(wild.next().is_err() && MonthGrid::new(wild, Weekday::Monday, Day::MIN, None).is_err());
        let low = forged(CalendarKind::Gregorian, i32::MIN, 1, Day::MIN, 0);
        assert!(low.prev().is_err());
        assert_eq!((following(i32::MAX, 12), preceding(i32::MIN, 1)), ((i32::MAX, 13), (i32::MIN, 0)));
        assert_eq!(low.clamp_day(0), Day::MIN);
    }
}
