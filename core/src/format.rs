//! Names, digits and the few phrases the core itself writes (in .ics files and
//! in event descriptions). Interface strings belong to each app.
//!
//! The Persian interface always uses Persian digits.

use serde::{Deserialize, Serialize};

use crate::day::{CalendarKind, DateNote, Day, Weekday};
use crate::events::YearlyEvent;

/// Languages the core can write. More can be added by extending the tables here.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub enum Lang {
    #[default]
    Fa,
    En,
}

/// Which names to use for the Persian months.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub enum MonthNames {
    /// Farvardin, Ordibehesht… (فروردین، اردیبهشت…)
    #[default]
    Iranian,
    /// Hamal, Sawr… (حمل، ثور…), as used in Afghanistan.
    Afghan,
}

/// How long a formatted date is.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Hash, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub enum DateStyle {
    /// "28 Azar 1405", "December 18, 2026", "۲۸ آذر ۱۴۰۵".
    #[default]
    Long,
    /// "28 Azar", "December 18", "۲۸ آذر".
    DayMonth,
    /// "Azar 1405", "December 2026": a month heading.
    MonthYear,
}

const IR_EN: [&str; 12] = [
    "Farvardin",
    "Ordibehesht",
    "Khordad",
    "Tir",
    "Mordad",
    "Shahrivar",
    "Mehr",
    "Aban",
    "Azar",
    "Dey",
    "Bahman",
    "Esfand",
];
const IR_FA: [&str; 12] =
    ["فروردین", "اردیبهشت", "خرداد", "تیر", "مرداد", "شهریور", "مهر", "آبان", "آذر", "دی", "بهمن", "اسفند"];
const AF_EN: [&str; 12] =
    ["Hamal", "Sawr", "Jawza", "Saratan", "Asad", "Sunbula", "Mizan", "Aqrab", "Qaws", "Jadi", "Dalw", "Hut"];
const AF_FA: [&str; 12] = ["حمل", "ثور", "جوزا", "سرطان", "اسد", "سنبله", "میزان", "عقرب", "قوس", "جدی", "دلو", "حوت"];
const GR_EN: [&str; 12] = [
    "January",
    "February",
    "March",
    "April",
    "May",
    "June",
    "July",
    "August",
    "September",
    "October",
    "November",
    "December",
];
const GR_FA: [&str; 12] =
    ["ژانویه", "فوریه", "مارس", "آوریل", "مه", "ژوئن", "ژوئیه", "اوت", "سپتامبر", "اکتبر", "نوامبر", "دسامبر"];
// Sunday first, like Weekday::index.
const WD_EN: [&str; 7] = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"];
const WD_EN_SHORT: [&str; 7] = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
const WD_FA: [&str; 7] = ["یکشنبه", "دوشنبه", "سه‌شنبه", "چهارشنبه", "پنجشنبه", "جمعه", "شنبه"];

/// The name of month 1 to 12 of `calendar`. `names` only matters for Persian.
/// Returns an empty string for a month outside 1 to 12.
pub fn month_name(calendar: CalendarKind, month: u8, lang: Lang, names: MonthNames) -> &'static str {
    let table = match (calendar, names, lang) {
        (CalendarKind::Persian, MonthNames::Iranian, Lang::En) => &IR_EN,
        (CalendarKind::Persian, MonthNames::Iranian, Lang::Fa) => &IR_FA,
        (CalendarKind::Persian, MonthNames::Afghan, Lang::En) => &AF_EN,
        (CalendarKind::Persian, MonthNames::Afghan, Lang::Fa) => &AF_FA,
        (CalendarKind::Gregorian, _, Lang::En) => &GR_EN,
        (CalendarKind::Gregorian, _, Lang::Fa) => &GR_FA,
    };
    table.get((month as usize).wrapping_sub(1)).copied().unwrap_or("")
}

/// The name of a weekday. Persian has no separate short names.
pub fn weekday_name(weekday: Weekday, lang: Lang, short: bool) -> &'static str {
    let i = weekday.index() as usize;
    match (lang, short) {
        (Lang::En, false) => WD_EN[i],
        (Lang::En, true) => WD_EN_SHORT[i],
        (Lang::Fa, _) => WD_FA[i],
    }
}

/// The name of a calendar: "شمسی" / "Persian", "میلادی" / "Gregorian".
pub fn calendar_name(calendar: CalendarKind, lang: Lang) -> &'static str {
    match (calendar, lang) {
        (CalendarKind::Persian, Lang::Fa) => "شمسی",
        (CalendarKind::Persian, Lang::En) => "Persian",
        (CalendarKind::Gregorian, Lang::Fa) => "میلادی",
        (CalendarKind::Gregorian, Lang::En) => "Gregorian",
    }
}

/// Writes the ASCII digits of `s` in the digits of `lang` (Persian: ۰۱۲۳۴۵۶۷۸۹).
pub fn localize_digits(s: &str, lang: Lang) -> String {
    match lang {
        Lang::En => s.to_string(),
        Lang::Fa => s
            .chars()
            .map(|c| match c {
                '0'..='9' => char::from_u32('۰' as u32 + (c as u32 - '0' as u32)).unwrap_or(c),
                _ => c,
            })
            .collect(),
    }
}

/// Turns Persian (۰–۹) and Arabic-Indic (٠–٩) digits into ASCII digits, for
/// reading what a user typed in a number field such as the year.
pub fn normalize_digits(s: &str) -> String {
    s.chars()
        .map(|c| match c {
            '۰'..='۹' => char::from_u32('0' as u32 + (c as u32 - '۰' as u32)).unwrap_or(c),
            '٠'..='٩' => char::from_u32('0' as u32 + (c as u32 - '٠' as u32)).unwrap_or(c),
            _ => c,
        })
        .collect()
}

/// A whole number without grouping, in the digits of `lang`.
pub fn number(n: i64, lang: Lang) -> String {
    localize_digits(&n.to_string(), lang)
}

/// A date in `calendar`, for example "28 Azar 1405" or "December 18, 2026".
pub fn format_date(day: Day, calendar: CalendarKind, style: DateStyle, lang: Lang, names: MonthNames) -> String {
    let ymd = day.ymd(calendar);
    let m = month_name(calendar, ymd.month, lang, names);
    let d = number(ymd.day as i64, lang);
    let y = number(ymd.year as i64, lang);
    match (calendar, lang, style) {
        (_, _, DateStyle::MonthYear) => format!("{m} {y}"),
        (CalendarKind::Gregorian, Lang::En, DateStyle::Long) => format!("{m} {d}, {y}"),
        (CalendarKind::Gregorian, Lang::En, DateStyle::DayMonth) => format!("{m} {d}"),
        (_, _, DateStyle::Long) => format!("{d} {m} {y}"),
        (_, _, DateStyle::DayMonth) => format!("{d} {m}"),
    }
}

/// The sentence to show with a Persian date before 1304 AP
/// ([`Day::persian_note`]): how the date was worked out, and that a document
/// of the time may differ by a day. Every app and the assistants' answers use
/// these words.
pub fn date_note_text(note: DateNote, lang: Lang) -> &'static str {
    match (note, lang) {
        (DateNote::BackCalculated, Lang::En) => {
            "Before 1304 (1925) the Persian months had other lengths. This date is counted back with today's months \
             and may differ by a day from documents of the time."
        }
        (DateNote::BackCalculated, Lang::Fa) => {
            "پیش از ۱۳۰۴ ماه‌های شمسی طول دیگری داشتند. این تاریخ با ماه‌های امروزی به عقب حساب شده است و شاید با \
             نوشته‌های آن زمان یک روز فرق کند."
        }
        (DateNote::Reconstructed, Lang::En) => {
            "From 1290 to 1303 (1911 to 1925) the Persian months had 29 to 32 days. This date uses the months of \
             the time as reconstructed, so it may differ by a day from a document of the time, and from converters \
             that count back with today's months."
        }
        (DateNote::Reconstructed, Lang::Fa) => {
            "از ۱۲۹۰ تا ۱۳۰۳ ماه‌های شمسی ۲۹ تا ۳۲ روز داشتند. این تاریخ با ماه‌های بازسازی‌شدهٔ همان سال‌ها حساب شده \
             است و شاید با نوشته‌ای از آن زمان، و با مبدل‌هایی که ماه‌های امروزی را به عقب می‌برند، یک روز فرق کند."
        }
    }
}

/// [`date_note_text`] for `day`, or `None` from Nowruz 1304 on.
pub fn date_note(day: Day, lang: Lang) -> Option<&'static str> {
    day.persian_note().map(|n| date_note_text(n, lang))
}

/// "1 day", "12 days", "۱۲ روز". Counts are shown without sign.
pub fn days_text(n: i64, lang: Lang) -> String {
    // unsigned, so that the most negative number has an absolute value too
    let n = n.unsigned_abs();
    match lang {
        Lang::En => format!("{n} {}", if n == 1 { "day" } else { "days" }),
        Lang::Fa => format!("{} روز", localize_digits(&n.to_string(), lang)),
    }
}

/// How many years an event has been running on its `n`th yearly return:
/// "1 year", "25 years", "۲۵ سال". Empty when `n` is 0. Events have no type
/// (birthday, anniversary...), so the wording is the same for all of them.
pub fn years_text(n: u32, lang: Lang) -> String {
    if n == 0 {
        return String::new();
    }
    match lang {
        Lang::En => format!("{n} {}", if n == 1 { "year" } else { "years" }),
        Lang::Fa => format!("{} سال", number(n as i64, lang)),
    }
}

/// "Every 28 Azar", "هر سال ۲۸ آذر": how an event repeats.
pub fn every_text(event: &YearlyEvent, lang: Lang, names: MonthNames) -> String {
    let m = month_name(event.calendar, event.month, lang, names);
    let d = number(event.day as i64, lang);
    match (lang, event.calendar) {
        (Lang::En, CalendarKind::Gregorian) => format!("Every {m} {d}"),
        (Lang::En, _) => format!("Every {d} {m}"),
        (Lang::Fa, _) => format!("هر سال {d} {m}"),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn d(s: &str) -> Day {
        Day::parse_iso(s).unwrap()
    }

    #[test]
    fn dates() {
        let x = d("2026-12-18");
        let ir = MonthNames::Iranian;
        assert_eq!(format_date(x, CalendarKind::Persian, DateStyle::Long, Lang::En, ir), "27 Azar 1405");
        assert_eq!(format_date(x, CalendarKind::Persian, DateStyle::Long, Lang::Fa, ir), "۲۷ آذر ۱۴۰۵");
        assert_eq!(format_date(x, CalendarKind::Persian, DateStyle::Long, Lang::Fa, MonthNames::Afghan), "۲۷ قوس ۱۴۰۵");
        // Same text as the browser's Intl.DateTimeFormat for these locales.
        assert_eq!(format_date(x, CalendarKind::Gregorian, DateStyle::Long, Lang::En, ir), "December 18, 2026");
        assert_eq!(format_date(x, CalendarKind::Gregorian, DateStyle::Long, Lang::Fa, ir), "۱۸ دسامبر ۲۰۲۶");
        assert_eq!(format_date(x, CalendarKind::Gregorian, DateStyle::DayMonth, Lang::Fa, ir), "۱۸ دسامبر");
        assert_eq!(format_date(x, CalendarKind::Gregorian, DateStyle::DayMonth, Lang::En, ir), "December 18");
        assert_eq!(format_date(x, CalendarKind::Persian, DateStyle::MonthYear, Lang::En, ir), "Azar 1405");
    }

    /// A day before 1304 carries a note, in both languages; today's calendar has none.
    #[test]
    fn notes_before_1304() {
        let note = |iso: &str| d(iso).persian_note();
        assert_eq!(note("1925-03-21"), None);
        assert_eq!(note("2026-12-18"), None);
        assert_eq!(note("1925-03-20"), Some(DateNote::Reconstructed));
        assert_eq!(note("1911-03-22"), Some(DateNote::Reconstructed));
        assert_eq!(note("1911-03-21"), Some(DateNote::BackCalculated));
        assert_eq!(note("1799-03-21"), Some(DateNote::BackCalculated));
        assert_eq!(date_note(d("2026-12-18"), Lang::En), None);
        for n in [DateNote::BackCalculated, DateNote::Reconstructed] {
            for lang in [Lang::En, Lang::Fa] {
                assert!(date_note_text(n, lang).len() > 40);
            }
            assert!(date_note_text(n, Lang::En).contains("may differ by a day"));
            assert!(date_note_text(n, Lang::Fa).contains("یک روز فرق کند"));
            assert!(!date_note_text(n, Lang::Fa).contains(|c: char| c.is_ascii_digit()));
        }
        assert!(date_note(d("1921-02-21"), Lang::En).unwrap().contains("1290 to 1303"));
        assert!(date_note(d("1906-08-05"), Lang::En).unwrap().contains("counted back"));
    }

    #[test]
    fn digits() {
        assert_eq!(localize_digits("1405/09/27", Lang::Fa), "۱۴۰۵/۰۹/۲۷");
        assert_eq!(normalize_digits("۱۳۷۱"), "1371");
        assert_eq!(normalize_digits("١٣٧١"), "1371");
        assert_eq!(number(-5, Lang::Fa), "-۵");
    }

    #[test]
    fn ordinals() {
        assert_eq!(years_text(1, Lang::En), "1 year");
        assert_eq!(years_text(34, Lang::En), "34 years");
        assert_eq!(years_text(34, Lang::Fa), "۳۴ سال");
        assert_eq!(years_text(0, Lang::En), "");
        assert_eq!(days_text(-1, Lang::En), "1 day");
        assert_eq!(days_text(12, Lang::Fa), "۱۲ روز");
        assert_eq!(days_text(i64::MIN, Lang::En), "9223372036854775808 days");
    }
}
