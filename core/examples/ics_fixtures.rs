//! Writes .ics exports of edge-case events, plus a manifest describing them,
//! for the independent checks in `core/tests/ics/` (real parsers, a CalDAV
//! server, and the browser's ICU calendar).
//!
//!     cargo run -p gahshomar-core --example ics_fixtures -- <out-dir>

use std::fs;
use std::path::PathBuf;

use gahshomar_core::{export_ics, CalendarKind, Day, EventKind, IcsOptions, Lang, ListId, MonthNames, YearlyEvent};
use serde::Serialize;

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
struct FileInfo {
    file: String,
    from: Day,
    until: Day,
    years: u32,
    include_reminders: bool,
    lang: Lang,
    month_names: MonthNames,
    dates: u32,
}

#[derive(Serialize)]
struct Manifest {
    events: Vec<YearlyEvent>,
    files: Vec<FileInfo>,
}

#[allow(clippy::too_many_arguments)]
fn ev(
    id: &str,
    title: &str,
    kind: EventKind,
    calendar: CalendarKind,
    month: u8,
    day: u8,
    year: Option<i32>,
    alarm: i8,
    note: &str,
) -> YearlyEvent {
    YearlyEvent {
        id: id.into(),
        title: title.into(),
        title_en: None,
        kind,
        calendar,
        month,
        day,
        year,
        list: ListId::Personal,
        alarm,
        note: note.into(),
        sample: false,
    }
}

fn main() {
    let out = PathBuf::from(std::env::args().nth(1).expect("usage: ics_fixtures <out-dir>"));
    fs::create_dir_all(&out).unwrap();
    use CalendarKind::*;
    use EventKind::*;
    let events = vec![
        ev("sara", "تولد سارا", Birthday, Persian, 9, 28, Some(1371), 1, ""),
        // 30 Esfand: only in leap years; on 29 Esfand otherwise.
        ev(
            "esfand30",
            "Last day of the year, with, commas; semicolons \\ backslash",
            Other,
            Persian,
            12,
            30,
            None,
            0,
            "Line one\nLine two, with comma; and semicolon",
        ),
        // 29 February: on 28 February in common years.
        ev("leapday", "Leap-day birthday", Birthday, Gregorian, 2, 29, Some(2000), 7, ""),
        ev("nowruz", "سالگرد ازدواج", Anniversary, Persian, 1, 1, Some(1395), 3, "یادداشت فارسی"),
        ev("shahrivar31", "یادبود پدربزرگ", Memorial, Persian, 6, 31, Some(1380), -1, ""),
        // A long Persian title, to force folding inside multi-byte characters.
        ev(
            "long",
            "رویدادی با عنوانی بسیار بلند برای آزمودن شکستن خط‌ها در فایل تقویم، با حروف فارسی چندبایتی",
            Other,
            Persian,
            7,
            30,
            None,
            7,
            "",
        ),
    ];
    for e in &events {
        e.validate(Day::parse_iso("2026-12-18").unwrap()).unwrap_or_else(|p| panic!("{}: {p:?}", e.id));
    }
    let runs = [
        ("en-50y-reminders.ics", "2026-12-18", 50, true, Lang::En, MonthNames::Iranian),
        ("fa-50y-no-reminders.ics", "2026-12-18", 50, false, Lang::Fa, MonthNames::Iranian),
        // Starts on 30 Esfand 1403 (a leap year) to test the first-day boundary.
        ("fa-afghan-20y.ics", "2025-03-20", 20, true, Lang::Fa, MonthNames::Afghan),
    ];
    let mut files = Vec::new();
    for (file, from, years, include_reminders, lang, month_names) in runs {
        let from = Day::parse_iso(from).unwrap();
        let x = export_ics(
            &events,
            &IcsOptions { from, years, include_reminders, lang, month_names, stamp: "20261218T120000Z".into() },
        );
        fs::write(out.join(file), &x.text).unwrap();
        files.push(FileInfo {
            file: file.into(),
            from,
            until: x.until,
            years,
            include_reminders,
            lang,
            month_names,
            dates: x.dates,
        });
    }
    fs::write(out.join("manifest.json"), serde_json::to_string_pretty(&Manifest { events, files }).unwrap()).unwrap();
    println!("wrote fixtures to {}", out.display());
}
