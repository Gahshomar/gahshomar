//! One-time .ics export (RFC 5545).
//!
//! Calendar apps cannot repeat an event on a Persian date, so each year's date
//! is written as its own all-day event. Reminders are VALARMs at 9:00 local
//! time, on the day or some days before, and the user's calendar app shows them.

use serde::{Deserialize, Serialize};

use crate::day::{CalendarKind, Day};
use crate::events::YearlyEvent;
use crate::format::{every_text, format_date, years_text, DateStyle, Lang, MonthNames};

/// The export choices offered in the app.
pub const EXPORT_YEARS: [u32; 5] = [5, 10, 20, 30, 50];
/// The default number of years.
pub const DEFAULT_EXPORT_YEARS: u32 = 20;

/// Export settings.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub struct IcsOptions {
    /// The first day exported, normally today.
    pub from: Day,
    /// How many years ahead.
    pub years: u32,
    /// Write each event's reminder as a VALARM.
    pub include_reminders: bool,
    /// Language of titles and descriptions.
    pub lang: Lang,
    pub month_names: MonthNames,
    /// DTSTAMP, the time of export in UTC, as `YYYYMMDDTHHMMSSZ`. The core never reads the clock.
    pub stamp: String,
}

/// The exported file and a summary for the export dialog.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub struct IcsExport {
    /// The file contents, with CRLF line ends.
    pub text: String,
    /// How many events were exported.
    pub events: u32,
    /// How many dates (VEVENTs) the file holds.
    pub dates: u32,
    /// The last day covered.
    pub until: Day,
}

/// The last day an export of `years` years from `from` covers.
pub fn export_until(from: Day, years: u32) -> Day {
    from.add_days((years as f64 * 365.2422).round() as i32)
}

/// Escapes a TEXT value.
pub fn escape_text(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    let mut chars = s.chars().peekable();
    while let Some(c) = chars.next() {
        match c {
            '\\' => out.push_str("\\\\"),
            ';' => out.push_str("\\;"),
            ',' => out.push_str("\\,"),
            '\r' if chars.peek() == Some(&'\n') => {}
            '\n' | '\r' => out.push_str("\\n"),
            _ => out.push(c),
        }
    }
    out
}

/// Folds a content line so no physical line is longer than 75 octets, never
/// splitting a UTF-8 character.
pub fn fold_line(line: &str) -> String {
    let mut out = String::with_capacity(line.len() + line.len() / 70 * 3);
    let mut n = 0;
    for c in line.chars() {
        let b = c.len_utf8();
        if n + b > 75 {
            out.push_str("\r\n ");
            n = 1;
        }
        out.push(c);
        n += b;
    }
    out
}

fn ymd(d: Day) -> String {
    d.to_iso().replace('-', "")
}

/// The TRIGGER of a reminder `alarm` days before (0: on the day), at 9:00.
fn trigger(alarm: i8) -> String {
    if alarm == 0 {
        "PT9H".into()
    } else {
        format!("-PT{}H", 24 * alarm as i32 - 9)
    }
}

/// Writes the events' returns from `opts.from` for `opts.years` years.
pub fn export_ics(events: &[YearlyEvent], opts: &IcsOptions) -> IcsExport {
    let until = export_until(opts.from, opts.years);
    let app = match opts.lang {
        Lang::Fa => "گاه‌شمار",
        Lang::En => "Gahshomar",
    };
    let mut lines: Vec<String> = vec![
        "BEGIN:VCALENDAR".into(),
        "VERSION:2.0".into(),
        "PRODID:-//Gahshomar//Gahshomar//EN".into(),
        "CALSCALE:GREGORIAN".into(),
        "METHOD:PUBLISH".into(),
        format!("X-WR-CALNAME:{}", escape_text(app)),
    ];
    let mut dates = 0;
    for e in events {
        let every = every_text(e, opts.lang, opts.month_names);
        for o in e.occurrences(opts.from, until) {
            dates += 1;
            let ord = o.ordinal.map(|n| years_text(n, opts.lang)).unwrap_or_default();
            let title = if ord.is_empty() {
                e.display_title(opts.lang).to_string()
            } else {
                format!("{} ({ord})", e.display_title(opts.lang))
            };
            let on = format_date(o.date, e.calendar, DateStyle::Long, opts.lang, opts.month_names);
            // a middle dot reads like the Persian zero (۰), so Persian uses its comma
            let sep = if opts.lang == Lang::Fa { "، " } else { " · " };
            let mut desc = format!("{every}{sep}{on}");
            if e.calendar == CalendarKind::Gregorian {
                let p = format_date(o.date, CalendarKind::Persian, DateStyle::Long, opts.lang, opts.month_names);
                desc = format!("{desc} ({p})");
            }
            if !e.note.is_empty() {
                desc.push('\n');
                desc.push_str(&e.note);
            }
            desc.push('\n');
            desc.push_str(app);
            lines.extend([
                "BEGIN:VEVENT".into(),
                format!("UID:{}-{}@gahshomar.org", escape_text(&e.id.replace(char::is_control, "")), ymd(o.date)),
                format!("DTSTAMP:{}", opts.stamp),
                format!("DTSTART;VALUE=DATE:{}", ymd(o.date)),
                format!("DTEND;VALUE=DATE:{}", ymd(o.date.add_days(1))),
                format!("SUMMARY:{}", escape_text(&title)),
                format!("DESCRIPTION:{}", escape_text(&desc)),
                "TRANSP:TRANSPARENT".into(),
            ]);
            if opts.include_reminders && e.alarm >= 0 {
                lines.extend([
                    "BEGIN:VALARM".into(),
                    "ACTION:DISPLAY".into(),
                    format!("DESCRIPTION:{}", escape_text(&title)),
                    format!("TRIGGER:{}", trigger(e.alarm)),
                    "END:VALARM".into(),
                ]);
            }
            lines.push("END:VEVENT".into());
        }
    }
    lines.push("END:VCALENDAR".into());
    let mut text = lines.iter().map(|l| fold_line(l)).collect::<Vec<_>>().join("\r\n");
    text.push_str("\r\n");
    IcsExport { text, events: events.len() as u32, dates, until }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::day::CalendarKind;

    fn sara() -> Vec<YearlyEvent> {
        vec![YearlyEvent {
            id: "s1".into(),
            title: "تولد سارا".into(),
            title_en: Some("Sara's birthday".into()),
            calendar: CalendarKind::Persian,
            month: 9,
            day: 28,
            year: Some(1371),
            alarm: 1,
            note: String::new(),
            sample: true,
        }]
    }

    fn opts(lang: Lang) -> IcsOptions {
        IcsOptions {
            from: Day::parse_iso("2026-12-18").unwrap(),
            years: 5,
            include_reminders: true,
            lang,
            month_names: MonthNames::Iranian,
            stamp: "20261218T120000Z".into(),
        }
    }

    #[test]
    fn folding() {
        let long = "SUMMARY:".to_string() + &"آ".repeat(100);
        let f = fold_line(&long);
        for l in f.split("\r\n") {
            assert!(l.len() <= 75, "{} octets", l.len());
        }
        assert_eq!(f.replace("\r\n ", ""), long);
        assert_eq!(fold_line("short"), "short");
    }

    #[test]
    fn escaping() {
        assert_eq!(escape_text("a,b;c\\d\r\ne\nf"), "a\\,b\\;c\\\\d\\ne\\nf");
    }

    #[test]
    fn sara_birthday() {
        let ev = &sara();
        let x = export_ics(ev, &opts(Lang::En));
        assert_eq!(x.events, 1);
        assert_eq!(x.dates, 5); // 1405 to 1409; 28 Azar 1410 is 2031-12-19, after the last day
        assert_eq!(x.until.to_iso(), "2031-12-18");
        let t = &x.text;
        assert!(t.starts_with("BEGIN:VCALENDAR\r\n"));
        assert!(t.ends_with("END:VCALENDAR\r\n"));
        assert!(t.contains("DTSTART;VALUE=DATE:20261219\r\n"));
        assert!(t.contains("DTEND;VALUE=DATE:20261220\r\n"));
        assert!(t.contains("UID:s1-20261219@gahshomar.org\r\n"));
        assert!(t.contains("SUMMARY:Sara's birthday (34 years)\r\n"));
        assert!(t.contains("DESCRIPTION:Every 28 Azar · 28 Azar 1405\\nGahshomar\r\n"));
        assert!(t.contains("TRIGGER:-PT15H\r\n"));
        assert!(!t.contains("CATEGORIES"));
        assert_eq!(t.matches("BEGIN:VEVENT").count(), 5);
        assert_eq!(t.matches("BEGIN:VALARM").count(), 5);
        assert!(!t.contains("\n\r") && !t.replace("\r\n", "").contains('\n'));
    }

    #[test]
    fn persian_and_no_alarms() {
        let mut ev = sara();
        ev[0].alarm = 0;
        let mut o = opts(Lang::Fa);
        let x = export_ics(&ev[..1], &o);
        let unfolded = x.text.replace("\r\n ", "");
        assert!(unfolded.contains("SUMMARY:تولد سارا (۳۴ سال)\r\n"));
        assert!(unfolded.contains("TRIGGER:PT9H\r\n"));
        o.include_reminders = false;
        assert!(!export_ics(&ev, &o).text.contains("VALARM"));
    }
}
