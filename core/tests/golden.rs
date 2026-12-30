//! Golden tests: the core against the real-world calendar.

use gahshomar_core::day::{
    is_leap_year, month_length, DateNote, FIRST_RECONSTRUCTED_YEAR, LAST_RECONSTRUCTED_YEAR, MAX_PERSIAN_YEAR,
    MIN_PERSIAN_YEAR, RECONSTRUCTED_MONTHS,
};
use gahshomar_core::{CalendarKind, Day, Error, Weekday, Ymd};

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
        // A leap year has 366 days. The 366th is the 30th of Esfand, except in 1290 to 1303,
        // whose months had the lengths of the time and whose Esfand always had 30 days.
        let days = Day::from_persian(y, 1, 1).unwrap().days_until(Day::from_persian(y + 1, 1, 1).unwrap());
        assert_eq!(days, if mark != 0 { 366 } else { 365 }, "days in {y}");
        let old_months = (FIRST_RECONSTRUCTED_YEAR..=LAST_RECONSTRUCTED_YEAR).contains(&y);
        let esfand = if mark != 0 || old_months { 30 } else { 29 };
        assert_eq!(month_length(CalendarKind::Persian, y, 12), Some(esfand), "Esfand {y}");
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
    let mut prev: Option<Ymd> = None;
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

fn persian(y: i32, m: u8, d: u8) -> Result<String, Error> {
    Day::from_persian(y, m, d).map(Day::to_iso)
}

/// Today's months: six of 31 days, five of 30, then Esfand.
fn todays_month_and_day(day_of_year: i32) -> (u8, u8) {
    if day_of_year < 186 {
        (day_of_year as u8 / 31 + 1, day_of_year as u8 % 31 + 1)
    } else {
        ((day_of_year - 186) as u8 / 30 + 7, (day_of_year - 186) as u8 % 30 + 1)
    }
}

/// 1290 to 1303 AP: a Persian date means the day as written at the time, when a month began
/// as the sun entered its sign and had 29 to 32 days (decision of 2026-12-30).
#[test]
fn dates_of_1290_to_1303_are_the_days_written_then() {
    // The coup of 3 Esfand 1299 was on Monday 21 February 1921, and the treaty of 8 Esfand
    // was signed on 26 February. Today's months run backwards give a day later for both.
    let coup = Day::from_persian(1299, 12, 3).unwrap();
    assert_eq!((coup.to_iso().as_str(), coup.weekday()), ("1921-02-21", Weekday::Monday));
    assert_eq!(persian(1299, 12, 3).unwrap(), "1921-02-21");
    assert_eq!(persian(1299, 12, 8).unwrap(), "1921-02-26");
    assert_eq!(Day::parse_iso("1921-02-21").unwrap().persian(), Ymd { year: 1299, month: 12, day: 3 });
    // Days today's calendar does not have, and days only today's calendar has.
    assert_eq!(persian(1302, 3, 32).unwrap(), "1923-06-22");
    assert_eq!(persian(1302, 3, 33), Err(Error::InvalidDate));
    assert_eq!(persian(1303, 12, 30).unwrap(), "1925-03-20");
    assert_eq!(persian(1303, 12, 31), Err(Error::InvalidDate));
    assert_eq!(persian(1290, 1, 31), Err(Error::InvalidDate));
    assert_eq!(persian(1299, 9, 30), Err(Error::InvalidDate));
    assert_eq!(persian(1290, 7, 31).unwrap(), "1911-10-24");
    for bad in [(1300, 0, 1), (1300, 13, 1), (1300, 1, 0), (1300, 255, 255)] {
        assert_eq!(persian(bad.0, bad.1, bad.2), Err(Error::InvalidDate), "{bad:?}");
    }
    // The two months the documents set against the rule of noon.
    assert_eq!(persian(1303, 2, 1).unwrap(), "1924-04-20");
    assert_eq!(persian(1303, 3, 1).unwrap(), "1924-05-21");
    // The well-known "4 Aban 1298 = 26 October 1919" is a later convention: the day written
    // as 4 Aban (4 Aqrab) 1298 was 28 October.
    assert_eq!(persian(1298, 8, 4).unwrap(), "1919-10-28");
    // From Nowruz 1304 on nothing has changed, and nothing before Nowruz 1290.
    assert_eq!(persian(1304, 1, 1).unwrap(), "1925-03-21");
    assert_eq!(persian(1304, 1, 11).unwrap(), "1925-03-31");
    assert_eq!(Day::parse_iso("1925-03-31").unwrap().weekday(), Weekday::Tuesday);
    assert_eq!(persian(1289, 12, 2).unwrap(), "1911-02-22");
    assert_eq!(persian(1285, 5, 14).unwrap(), "1906-08-06");
}

/// The table of 1290 to 1303: every year keeps its Nowruz and its length, and every other
/// year of the range has today's months.
#[test]
fn the_months_of_1290_to_1303_fit_between_the_same_nowruz_days() {
    // Nowruz as the core gave it before the table (and as ICU4C gives it, see
    // `nowruz_matches_browser_icu4c`), 1290 to 1304.
    const NOWRUZ: [&str; 15] = [
        "1911-03-22",
        "1912-03-21",
        "1913-03-21",
        "1914-03-22",
        "1915-03-22",
        "1916-03-21",
        "1917-03-21",
        "1918-03-22",
        "1919-03-22",
        "1920-03-21",
        "1921-03-21",
        "1922-03-22",
        "1923-03-22",
        "1924-03-21",
        "1925-03-21",
    ];
    assert_eq!((FIRST_RECONSTRUCTED_YEAR, LAST_RECONSTRUCTED_YEAR), (1290, 1303));
    let mut changed = 0;
    let mut days = 0;
    for (i, lengths) in RECONSTRUCTED_MONTHS.iter().enumerate() {
        let y = FIRST_RECONSTRUCTED_YEAR + i as i32;
        let nowruz = Day::from_persian(y, 1, 1).unwrap();
        let next = Day::from_persian(y + 1, 1, 1).unwrap();
        assert_eq!((nowruz.to_iso().as_str(), next.to_iso().as_str()), (NOWRUZ[i], NOWRUZ[i + 1]), "Nowruz {y}");
        let year_length: i32 = lengths.iter().map(|&l| i32::from(l)).sum();
        assert_eq!(year_length, nowruz.days_until(next), "the months of {y} fill the year");
        assert_eq!(is_leap_year(CalendarKind::Persian, y), year_length == 366, "{y}");
        assert!(lengths.iter().all(|l| (29..=32).contains(l)), "{y}");
        for m in 1..=12u8 {
            let length = lengths[m as usize - 1];
            assert_eq!(month_length(CalendarKind::Persian, y, m), Some(length), "{y}/{m}");
            // No month begins more than a day from where today's months put it.
            let first = Day::from_persian(y, m, 1).unwrap();
            let todays = nowruz.add_days(if m <= 7 { (m as i32 - 1) * 31 } else { 186 + (m as i32 - 7) * 30 }).unwrap();
            assert!(todays.days_until(first).abs() <= 1, "{y}/{m}");
            assert_eq!(first.add_days(length as i32 - 1), Day::from_persian(y, m, length), "{y}/{m}");
            assert_eq!(Day::from_persian(y, m, length + 1), Err(Error::InvalidDate), "{y}/{m}");
        }
        for d in nowruz.through(next.add_days(-1).unwrap()) {
            let p = d.persian();
            assert_eq!(Day::from_persian(p.year, p.month, p.day), Ok(d), "{d}");
            assert_eq!(d.persian_note(), Some(DateNote::Reconstructed), "{d}");
            changed += i32::from((p.month, p.day) != todays_month_and_day(nowruz.days_until(d)));
            days += 1;
        }
    }
    // How far the core now is from converters that run today's months backwards.
    assert_eq!((changed, days), (2287, 5113));
    let leap: Vec<i32> = (1286..=1304).filter(|&y| is_leap_year(CalendarKind::Persian, y)).collect();
    assert_eq!(leap, [1288, 1292, 1296, 1300, 1304]);
    // Everywhere else the months are today's, day for day.
    for y in (MIN_PERSIAN_YEAR..FIRST_RECONSTRUCTED_YEAR).chain(LAST_RECONSTRUCTED_YEAR + 1..MAX_PERSIAN_YEAR) {
        let nowruz = Day::from_persian(y, 1, 1).unwrap();
        let year_length = nowruz.days_until(Day::from_persian(y + 1, 1, 1).unwrap());
        for m in 1..=12u8 {
            let want = if m <= 6 {
                31
            } else if m <= 11 {
                30
            } else {
                (year_length - 336) as u8
            };
            assert_eq!(month_length(CalendarKind::Persian, y, m), Some(want), "{y}/{m}");
        }
        for n in [0, 30, 31, 185, 186, 335, 336, year_length - 1] {
            let p = nowruz.add_days(n).unwrap().persian();
            assert_eq!((p.year, (p.month, p.day)), (y, todays_month_and_day(n)), "{y} day {n}");
        }
    }
    assert_eq!(Day::from_persian(1289, 12, 29).unwrap().persian_note(), Some(DateNote::BackCalculated));
    assert_eq!(Day::from_persian(1304, 1, 1).unwrap().persian_note(), None);
}

/// One row of `data/dated_documents*.txt`: the day or the weekday the document fixes, and
/// the Persian date as written.
struct Dated<'a> {
    day: Option<Day>,
    weekday: Weekday,
    persian: Ymd,
    /// A night sitting (`N`): the heading alone does not fix the day.
    night: bool,
    line: &'a str,
    reason: Option<&'a str>,
}

fn dated(data: &str) -> Vec<Dated<'_>> {
    data.lines()
        .filter(|l| !l.starts_with('#'))
        .map(|line| {
            let (row, reason) = match line.split_once(" | ") {
                Some((row, reason)) => (row, Some(reason)),
                None => (line, None),
            };
            let mut cols = row.splitn(4, ' ');
            let (first, date, how, source) =
                (cols.next().unwrap(), cols.next().unwrap(), cols.next().unwrap(), cols.next().unwrap());
            assert!(!source.trim().is_empty(), "{line}");
            let ymd: Vec<i32> = date.split('-').map(|p| p.parse().unwrap()).collect();
            let persian = Ymd { year: ymd[0], month: ymd[1] as u8, day: ymd[2] as u8 };
            let (day, weekday) = match how {
                "G" | "W" | "N" => {
                    let day = Day::parse_iso(first).unwrap();
                    (Some(day), day.weekday())
                }
                "w" => {
                    let i = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"].iter().position(|w| *w == first);
                    (None, Weekday::from_index(i.expect(line) as u8))
                }
                _ => panic!("how the day is known: {line}"),
            };
            Dated { day, weekday, persian, night: how == "N", line, reason }
        })
        .collect()
}

/// Whether the core gives the pair: the Persian date as written is that day (both ways), or
/// falls on that weekday when the document fixes no more.
fn reproduces(d: &Dated) -> bool {
    let Ok(core) = Day::from_persian(d.persian.year, d.persian.month, d.persian.day) else { return false };
    match d.day {
        Some(day) => core == day && day.persian() == d.persian,
        None => core.weekday() == d.weekday,
    }
}

/// The core against documents written at the time (`data/dated_documents.txt` says what they
/// are and how they were chosen): each Persian date as written is the day the document fixes.
/// The pairs the core does not give are not hidden: `data/dated_documents_not_matched.txt`
/// lists each with the reason, and one that starts to match must be moved.
#[test]
fn dated_documents_of_the_time() {
    let matched = dated(include_str!("data/dated_documents.txt"));
    for d in &matched {
        assert!(d.reason.is_none(), "{}", d.line);
        assert!(reproduces(d), "the core does not give {}", d.line);
    }
    // A night sitting does not fix its day by itself ("night of Friday" can be Thursday evening):
    // the only one kept, 32 Khordad 1302, has the daytime heading of the day before beside it.
    let nights: Vec<&Dated> = matched.iter().filter(|d| d.night).collect();
    assert_eq!(nights.len(), 1);
    for n in nights {
        assert_eq!(
            (n.persian, n.day),
            (Ymd { year: 1302, month: 3, day: 32 }, Some(Day::parse_iso("1923-06-22").unwrap()))
        );
        let before = Ymd { day: n.persian.day - 1, ..n.persian };
        let fixed =
            |x: &Dated| !x.night && x.persian == before && x.day.is_some_and(|d| d.days_until(n.day.unwrap()) == 1);
        assert!(matched.iter().any(fixed), "no daytime document for the day before {}", n.line);
    }
    let in_table = |d: &&Dated| (FIRST_RECONSTRUCTED_YEAR..=LAST_RECONSTRUCTED_YEAR).contains(&d.persian.year);
    assert_eq!((matched.len(), matched.iter().filter(in_table).count()), (464, 392));
    // Every one of the fourteen years but 1291 and 1292 has a document, and the months that
    // today's calendar does not have are among them.
    let years: Vec<i32> = (1290..=1303).filter(|y| !matched.iter().any(|d| d.persian.year == *y)).collect();
    assert_eq!(years, [1291, 1292]);
    for (y, m, d) in [(1299, 12, 3), (1299, 12, 8), (1302, 3, 32), (1303, 12, 30), (1304, 1, 11)] {
        assert!(matched.iter().any(|x| x.persian == Ymd { year: y, month: m, day: d }), "{y}-{m}-{d}");
    }

    let missed = dated(include_str!("data/dated_documents_not_matched.txt"));
    for d in &missed {
        assert!(d.reason.is_some_and(|r| r.len() > 20), "a reason: {}", d.line);
        assert!(in_table(&d), "{}", d.line);
        assert!(!reproduces(d), "the core now gives this pair; move it to dated_documents.txt: {}", d.line);
        // A miss is by a day or two (one masthead by three): never another month's worth.
        if let (Some(day), Ok(core)) = (d.day, Day::from_persian(d.persian.year, d.persian.month, d.persian.day)) {
            assert!((1..=3).contains(&day.days_until(core).abs()), "{}", d.line);
        }
    }
    assert_eq!(missed.len(), 30);
}
