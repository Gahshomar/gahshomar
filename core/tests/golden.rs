//! Golden tests: the core against the real-world calendar.

use gahshomar_core::day::is_leap_year;
use gahshomar_core::{CalendarKind, Day};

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

/// Nowruz for 1179 to 1779 AP as the browsers' ICU4C (Intl.DateTimeFormat with
/// the persian calendar, Node 22) gives it: the web prototype used that, so the
/// web app shows the same dates.
#[test]
fn nowruz_matches_browser_icu4c() {
    let data = include_str!("data/nowruz_icu4c.txt");
    let mut n = 0;
    for line in data.lines() {
        let (y, g) = line.split_once(' ').unwrap();
        let y: i32 = y.parse().unwrap();
        if y > gahshomar_core::day::MAX_PERSIAN_YEAR {
            continue;
        }
        assert_eq!(Day::from_persian(y, 1, 1).unwrap().to_iso(), g, "Nowruz {y}");
        n += 1;
    }
    assert!(n > 590);
}

/// Every day from 1300 to 1500 AP converts both ways and the days run on
/// without gaps.
#[test]
fn round_trip_every_day() {
    let start = Day::from_persian(1300, 1, 1).unwrap();
    let end = Day::from_persian(1500, 12, 29).unwrap();
    let mut prev = start.persian();
    let mut d = start.add_days(1);
    while d <= end {
        let p = d.persian();
        assert_eq!(Day::from_persian(p.year, p.month, p.day).unwrap(), d);
        let g = d.gregorian();
        assert_eq!(Day::from_gregorian(g.year, g.month, g.day).unwrap(), d);
        let next_ok = (p.year == prev.year && p.month == prev.month && p.day == prev.day + 1)
            || (p.year == prev.year && p.month == prev.month + 1 && p.day == 1)
            || (p.year == prev.year + 1 && p.month == 1 && p.day == 1 && prev.month == 12);
        assert!(next_ok, "{prev:?} -> {p:?}");
        prev = p;
        d = d.add_days(1);
    }
}
