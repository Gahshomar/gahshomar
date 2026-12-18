//! Months and the month grid.

use serde::{Deserialize, Serialize};

use crate::day::{month_length, CalendarKind, Day, Weekday, Ymd};
use crate::events::{EventBook, Filter, ListId};
use crate::Error;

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
    /// 29 to 31.
    pub length: u8,
}

impl Month {
    /// The month `year`/`month` of `calendar`.
    pub fn new(calendar: CalendarKind, year: i32, month: u8) -> Result<Self, Error> {
        let length = month_length(calendar, year, month).ok_or(Error::OutOfRange)?;
        let first_day = Day::from_ymd(calendar, year, month, 1)?;
        Ok(Month { calendar, year, month, first_day, length })
    }

    /// The month of `calendar` that holds `day`.
    pub fn containing(calendar: CalendarKind, day: Day) -> Result<Self, Error> {
        let Ymd { year, month, .. } = day.ymd(calendar);
        Self::new(calendar, year, month)
    }

    /// The last day of the month.
    pub fn last_day(&self) -> Day {
        self.first_day.add_days(self.length as i32 - 1)
    }

    /// Whether `day` falls in this month.
    pub fn contains(&self, day: Day) -> bool {
        day >= self.first_day && day <= self.last_day()
    }

    /// The month after this one.
    pub fn next(&self) -> Result<Self, Error> {
        if self.month == 12 {
            Self::new(self.calendar, self.year + 1, 1)
        } else {
            Self::new(self.calendar, self.year, self.month + 1)
        }
    }

    /// The month before this one.
    pub fn prev(&self) -> Result<Self, Error> {
        if self.month == 1 {
            Self::new(self.calendar, self.year - 1, 12)
        } else {
            Self::new(self.calendar, self.year, self.month - 1)
        }
    }

    /// The same month in another year (the year picker).
    pub fn with_year(&self, year: i32) -> Result<Self, Error> {
        Self::new(self.calendar, year, self.month)
    }

    /// The twelve months of `year` (the month picker).
    pub fn months_of_year(calendar: CalendarKind, year: i32) -> Result<Vec<Self>, Error> {
        (1..=12).map(|m| Self::new(calendar, year, m)).collect()
    }

    /// The same day of month in this month, clamped to its length. Used to keep
    /// the selected day when the user moves to another month.
    pub fn clamp_day(&self, day_of_month: u8) -> Day {
        self.first_day.add_days(day_of_month.clamp(1, self.length) as i32 - 1)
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
    /// Which lists have something on this day, in first-seen order, for the dots.
    pub lists: Vec<ListId>,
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
    pub fn new(month: Month, week_start: Weekday, today: Day, book: Option<(&EventBook, &Filter)>) -> Self {
        let lead = month.first_day.weekday().days_since(week_start) as i32;
        let total = ((lead + month.length as i32 + 6) / 7) * 7;
        let start = month.first_day.add_days(-lead);
        let end = start.add_days(total - 1);
        let items = book.map(|(b, f)| b.items_between(start, end, f)).unwrap_or_default();
        let other_cal = month.calendar.other();
        let days = (0..total)
            .map(|i| {
                let date = start.add_days(i);
                let mut lists: Vec<ListId> = Vec::new();
                for it in items.iter().filter(|it| it.date == date) {
                    if !lists.contains(&it.list) {
                        lists.push(it.list);
                    }
                }
                GridDay {
                    date,
                    day_of_month: date.ymd(month.calendar).day,
                    in_month: month.contains(date),
                    is_today: date == today,
                    weekday: date.weekday(),
                    other: date.ymd(other_cal),
                    lists,
                }
            })
            .collect();
        let weekdays = (0..7).map(|i| Weekday::from_index(week_start.index() + i)).collect();
        MonthGrid { month, weekdays, days }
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
        let g = MonthGrid::new(m, Weekday::Saturday, Day::parse_iso("2026-12-18").unwrap(), None);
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
            assert_eq!(w[0].last_day().add_days(1), w[1].first_day);
        }
    }
}
