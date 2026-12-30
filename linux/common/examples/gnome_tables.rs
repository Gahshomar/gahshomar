//! Writes what the GNOME Shell extension takes from the core and the shared
//! strings (`linux/gnome-shell/gahshomar@gahshomar.org/tables.js`): Persian year
//! lengths, the months of 1290 to 1303 and the sentence shown with their dates, month, weekday and calendar
//! names, the occasions, the menu's words,
//! and golden dates and panel texts its tests compare against. The extension
//! runs on its own (without the app), so it cannot call this crate; it does
//! only simple arithmetic on these tables.
//!
//!     cargo run -q -p gahshomar-linux --example gnome_tables > linux/gnome-shell/gahshomar@gahshomar.org/tables.js
//!
//! CI regenerates it and fails when the committed file differs.

use gahshomar_core::day::DateNote;
use gahshomar_core::day::{is_leap_year, month_length, FIRST_RECONSTRUCTED_YEAR, LAST_RECONSTRUCTED_YEAR};
use gahshomar_core::format::{calendar_name, date_note, date_note_text, month_name, weekday_name};
use gahshomar_core::occasions::{occasion_keys, occasion_name, occasions_in_year};
use gahshomar_core::{CalendarKind, Day, Lang, MonthNames, Weekday};
use gahshomar_linux::i18n::strings;
use gahshomar_linux::panel::{panel_text, PanelStyle};
use gahshomar_linux::view::{weekday_narrow, Ctx};
use gahshomar_linux::Prefs;
use serde_json::{json, Value};

const FIRST: i32 = 1300;
const LAST: i32 = 1500;

fn months(cal: CalendarKind, lang: Lang, names: MonthNames) -> Value {
    json!((1..=12).map(|m| month_name(cal, m, lang, names)).collect::<Vec<_>>())
}

fn lang_tables(lang: Lang) -> Value {
    let t = strings(lang);
    // Weekdays from Sunday (JavaScript's getUTCDay order).
    let week: Vec<Weekday> = (0..7).map(Weekday::from_index).collect();
    json!({
        "months": {
            "iranian": months(CalendarKind::Persian, lang, MonthNames::Iranian),
            "afghan": months(CalendarKind::Persian, lang, MonthNames::Afghan),
        },
        "gmonths": months(CalendarKind::Gregorian, lang, MonthNames::Iranian),
        "weekdays": week.iter().map(|w| weekday_name(*w, lang, false)).collect::<Vec<_>>(),
        "narrow": week.iter().map(|w| weekday_narrow(*w, lang)).collect::<Vec<_>>(),
        "calendars": [calendar_name(CalendarKind::Persian, lang), calendar_name(CalendarKind::Gregorian, lang)],
        "occasions": occasion_keys().iter().map(|k| occasion_name(k, lang).unwrap_or("")).collect::<Vec<_>>(),
        // The sentence under a date of 1300 to 1303 (the extension has no year before 1300).
        "oldDate": date_note_text(DateNote::Reconstructed, lang),
        "s": {
            "today": t.today, "todayWord": t.today_w, "tomorrow": t.tomorrow, "comingUp": t.coming,
            "noUpcoming": t.no_up, "openApp": t.open_app, "newEvent": t.new_ev, "settings": t.settings,
            "prevMonth": t.prev_month, "nextMonth": t.next_month, "month": t.month, "year": t.year,
            "calendar": t.calendar, "inN": t.in_n("{}"), "day": days_unit(lang, 1), "days": days_unit(lang, 2),
        },
    })
}

/// "{} day" / "{} days" / "{} روز".
fn days_unit(lang: Lang, n: i64) -> String {
    gahshomar_core::format::days_text(n, lang).replacen(&gahshomar_core::format::number(n, lang), "{}", 1)
}

fn main() {
    let first = Day::from_persian(FIRST, 1, 1).expect("in range");
    let leaps: String =
        (FIRST..=LAST).map(|y| if is_leap_year(CalendarKind::Persian, y) { '1' } else { '0' }).collect();
    // Occasions: month and day; 0, 0 = the evening before the last Wednesday of the year.
    let occ: Vec<Value> = occasions_in_year(1405)
        .iter()
        .map(|o| {
            let (m, d) =
                if o.key == "chaharshanbe-suri" { (0, 0) } else { (o.date.persian().month, o.date.persian().day) };
            json!({ "key": o.key, "m": m, "d": d })
        })
        .collect();
    // Golden values for the extension's tests: Persian dates, occasions and panel texts.
    let mut golden_days = Vec::new();
    let mut d = first;
    let last = Day::from_persian(LAST, 12, 29).expect("in range");
    while d <= last {
        let p = d.persian();
        golden_days.push(json!([d.unix_days(), p.year, p.month, p.day]));
        // The table ends centuries before the core's last day, so each step is in range.
        let nowruz = Day::from_persian(p.year + 1, 1, 1).unwrap_or(last);
        let eve = nowruz.add_days(-1).expect("in range");
        let step = d.add_days(61).expect("in range");
        d = if step < eve {
            step
        } else if d < eve {
            eve
        } else {
            nowruz
        };
    }
    // The first and the last day of every month of the years with other month lengths.
    for y in FIRST_RECONSTRUCTED_YEAR.max(FIRST)..=LAST_RECONSTRUCTED_YEAR {
        for m in 1..=12 {
            let length = month_length(CalendarKind::Persian, y, m).expect("in range");
            for day_of_month in [1, length] {
                let d = Day::from_persian(y, m, day_of_month).expect("in range");
                golden_days.push(json!([d.unix_days(), y, m, day_of_month]));
            }
        }
    }
    // The lengths of the months of 1290 to 1303, a character a month: the days over 29.
    let old_months: String = (FIRST_RECONSTRUCTED_YEAR..=LAST_RECONSTRUCTED_YEAR)
        .flat_map(|y| (1..=12).map(move |m| month_length(CalendarKind::Persian, y, m).expect("in range")))
        .map(|l| char::from(b'0' + l - 29))
        .collect();
    let golden_occ: Vec<Value> = [1300, 1303, 1404, 1405, 1406, 1420]
        .iter()
        .flat_map(|y| occasions_in_year(*y))
        .map(|o| json!([o.key, o.date.unix_days()]))
        .collect();
    let mut golden_text = Vec::new();
    for iso in ["2026-12-18", "2027-03-21", "2025-03-20", "2030-01-01"] {
        let day = Day::parse_iso(iso).unwrap();
        for lang in [Lang::En, Lang::Fa] {
            for afghan in [false, true] {
                let ctx = Ctx::new(&Prefs::for_lang(lang, afghan));
                for style in PanelStyle::ALL {
                    golden_text.push(json!([
                        day.unix_days(),
                        code(lang),
                        afghan,
                        style.name(),
                        panel_text(&ctx, day, style)
                    ]));
                }
                golden_text.push(json!([
                    day.unix_days(),
                    code(lang),
                    afghan,
                    "gregorian",
                    ctx.long(day, CalendarKind::Gregorian)
                ]));
            }
        }
    }
    // The sentence under a date before 1304, or none: the first and last days of 1300 to 1303,
    // 32 Khordad 1302, Nowruz 1304 and a day of today's calendar.
    let mut golden_notes = Vec::new();
    for iso in ["1921-03-21", "1923-06-22", "1925-03-20", "1925-03-21", "2026-12-18"] {
        let day = Day::parse_iso(iso).unwrap();
        for lang in [Lang::En, Lang::Fa] {
            golden_notes.push(json!([day.unix_days(), code(lang), date_note(day, lang).unwrap_or("")]));
        }
    }
    let tables = json!({
        "firstYear": FIRST,
        "lastYear": LAST,
        "firstNowruz": first.unix_days(),
        "leaps": leaps,
        "oldFirstYear": FIRST_RECONSTRUCTED_YEAR,
        "oldLastYear": LAST_RECONSTRUCTED_YEAR,
        "oldMonths": old_months,
        "occasions": occ,
        "en": lang_tables(Lang::En),
        "fa": lang_tables(Lang::Fa),
        "eventColor": gahshomar_linux::EVENT_COLOR,
        "occasionColor": gahshomar_linux::OCCASION_COLOR,
    });
    let golden = json!({ "days": golden_days, "occasions": golden_occ, "texts": golden_text, "notes": golden_notes });
    println!("// Generated by linux/common/examples/gnome_tables.rs from gahshomar-core. Do not edit.");
    println!("export const TABLES = {};", serde_json::to_string_pretty(&tables).unwrap());
    println!("export const GOLDEN = {};", serde_json::to_string(&golden).unwrap());
}

fn code(lang: Lang) -> &'static str {
    match lang {
        Lang::Fa => "fa",
        Lang::En => "en",
    }
}
