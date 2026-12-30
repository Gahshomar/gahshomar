//! Golden tests: the core against the real-world calendar.

use gahshomar_core::day::{is_leap_year, month_length, MAX_PERSIAN_YEAR, MIN_PERSIAN_YEAR};
use gahshomar_core::{CalendarKind, Day, Error};

/// Nowruz (1 Farvardin) as observed in Iran. The year starts on the day of the
/// March equinox when it happens before noon Tehran time, otherwise the day
/// after. 1403 was a leap year although the old 2820-year arithmetic said 1404,
/// and 1408 (not 1407) is the next one: both are pinned here.
const NOWRUZ: &[(i32, &str)] = &[
    (1354, "1975-03-21"),
    (1375, "1996-03-20"),
    (1379, "2000-03-20"),
    (1390, "2011-03-21"),
    (1391, "2012-03-20"),
    (1395, "2016-03-20"),
    (1396, "2017-03-21"),
    (1398, "2019-03-21"),
    (1399, "2020-03-20"),
    (1400, "2021-03-21"),
    (1401, "2022-03-21"),
    (1402, "2023-03-21"),
    (1403, "2024-03-20"),
    (1404, "2025-03-21"),
    (1405, "2026-03-21"),
    (1406, "2027-03-21"),
    (1407, "2028-03-20"),
    (1408, "2029-03-20"),
    (1409, "2030-03-21"),
];

#[test]
fn nowruz_matches_the_official_calendar() {
    for &(y, g) in NOWRUZ {
        assert_eq!(Day::from_persian(y, 1, 1).unwrap().to_iso(), g, "Nowruz {y}");
    }
    let leap: Vec<i32> = (1395..=1412).filter(|&y| is_leap_year(CalendarKind::Persian, y)).collect();
    assert_eq!(leap, [1395, 1399, 1403, 1408, 1412]);
}

/// Nowruz and the leap years of 1206 to 1498 AP against the table of the
/// Calendar Center of the University of Tehran's Institute of Geophysics, the
/// body that works out Iran's official calendar
/// (`data/nowruz_calendar_center.txt`, which says where the table is and how
/// it was read).
///
/// This is the one check here that does not come from ICU. The core's dates
/// are ICU4X's and `data/nowruz_icu4c.txt` is ICU4C's, two programs from the
/// same project: where those two agree, they could still be wrong together.
/// The table is the Calendar Center's own work and the file was read from the
/// Center's document, with nothing taken from ICU, so agreeing with it year
/// by year says the dates are right, not only the same everywhere.
#[test]
fn nowruz_and_leap_years_match_the_calendar_center() {
    let data = include_str!("data/nowruz_calendar_center.txt");
    let mut years = Vec::new();
    let mut last_leap = None;
    for line in data.lines().filter(|l| !l.starts_with('#')) {
        let cols: Vec<&str> = line.split(' ').collect();
        let [y, nowruz, mark] = cols[..] else { panic!("three columns: {line}") };
        let (y, mark): (i32, u8) = (y.parse().unwrap(), mark.parse().unwrap());
        assert_eq!(Day::from_persian(y, 1, 1).unwrap().to_iso(), nowruz, "Nowruz {y}");
        assert_eq!(Day::parse_iso(nowruz).unwrap().persian().year, y, "{nowruz}");
        assert_eq!(is_leap_year(CalendarKind::Persian, y), mark != 0, "leap {y}");
        assert_eq!(month_length(CalendarKind::Persian, y, 12), Some(if mark != 0 { 30 } else { 29 }), "Esfand {y}");
        // One star: four years after the leap year before; two stars: five years after.
        if mark != 0 {
            if let Some(before) = last_leap {
                assert_eq!(y - before, 3 + mark as i32, "the leap year before {y}");
            }
            last_leap = Some(y);
        }
        years.push(y);
    }
    assert_eq!(years, (1206..=1498).collect::<Vec<i32>>());
}

/// Nowruz for 1179 to 1779 AP as the browsers' ICU4C (Intl.DateTimeFormat with
/// the persian calendar, Node 22) gives it: the web prototype used that, so the
/// web app shows the same dates. ICU4C and the core's ICU4X share their origin,
/// so this shows that the two agree; the Calendar Center's table above is the
/// check from outside.
#[test]
fn nowruz_matches_browser_icu4c() {
    let data = include_str!("data/nowruz_icu4c.txt");
    let mut n = 0;
    for line in data.lines() {
        let (y, g) = line.split_once(' ').unwrap();
        let y: i32 = y.parse().unwrap();
        if y > MAX_PERSIAN_YEAR {
            continue;
        }
        assert_eq!(Day::from_persian(y, 1, 1).unwrap().to_iso(), g, "Nowruz {y}");
        n += 1;
    }
    assert!(n > 590);
}

/// Every day of the supported range, from 1 Farvardin 1178 to the last day
/// of 3000 AP, converts both ways in both calendars, and the days run on
/// without gaps: after each day comes the next day of the month, the first of
/// the next month, or Nowruz.
#[test]
fn round_trip_every_day() {
    let mut prev: Option<gahshomar_core::Ymd> = None;
    let mut n = 0;
    for d in Day::MIN.through(Day::MAX) {
        let p = d.persian();
        assert_eq!(Day::from_persian(p.year, p.month, p.day), Ok(d));
        let g = d.gregorian();
        assert_eq!(Day::from_gregorian(g.year, g.month, g.day), Ok(d));
        if let Some(prev) = prev {
            let next_ok = (p.year == prev.year && p.month == prev.month && p.day == prev.day + 1)
                || (p.year == prev.year && p.month == prev.month + 1 && p.day == 1)
                || (p.year == prev.year + 1 && p.month == 1 && p.day == 1 && prev.month == 12);
            assert!(next_ok, "{prev:?} -> {p:?}");
        }
        prev = Some(p);
        n += 1;
    }
    assert_eq!(n, 665_837);
    assert_eq!(Day::MIN.persian().year, MIN_PERSIAN_YEAR);
    assert_eq!(prev.map(|p| (p.year, p.month, p.day)), Some((MAX_PERSIAN_YEAR, 12, 30)));
}

/// One day outside the range, on either side and by any road, is an error:
/// the core gives no Persian date it has not checked.
#[test]
fn nothing_converts_outside_the_range() {
    assert_eq!(Day::from_gregorian(1799, 3, 20), Err(Error::OutOfRange));
    assert_eq!(Day::from_gregorian(3622, 3, 21), Err(Error::OutOfRange));
    assert_eq!(Day::parse_iso("1799-03-20"), Err(Error::OutOfRange));
    assert_eq!(Day::parse_iso("3622-03-21"), Err(Error::OutOfRange));
    assert_eq!(Day::from_persian(MIN_PERSIAN_YEAR - 1, 12, 29), Err(Error::OutOfRange));
    assert_eq!(Day::from_persian(MAX_PERSIAN_YEAR + 1, 1, 1), Err(Error::OutOfRange));
    assert_eq!(Day::MIN.add_days(-1), Err(Error::OutOfRange));
    assert_eq!(Day::MAX.add_days(1), Err(Error::OutOfRange));
    assert_eq!(Day::from_unix_days(Day::MIN.unix_days() - 1), Err(Error::OutOfRange));
    assert_eq!(Day::from_unix_days(Day::MAX.unix_days() + 1), Err(Error::OutOfRange));
}
