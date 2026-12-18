//! Persian cultural occasions. Gahshomar shows no public holidays, only these.

use serde::{Deserialize, Serialize};

use crate::day::{Day, Weekday};
use crate::format::Lang;

/// When an occasion falls.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Rule {
    /// A fixed Persian month and day.
    Fixed(u8, u8),
    /// Chaharshanbe Suri: the evening (Tuesday) before the last Wednesday of the year.
    EveOfLastWednesday,
}

struct Def {
    key: &'static str,
    en: &'static str,
    fa: &'static str,
    rule: Rule,
}

const DEFS: &[Def] = &[
    Def { key: "nowruz", en: "Nowruz", fa: "نوروز", rule: Rule::Fixed(1, 1) },
    Def { key: "sizdah-bedar", en: "Sizdah Bedar", fa: "سیزده‌به‌در", rule: Rule::Fixed(1, 13) },
    Def { key: "saadi", en: "Saadi Day", fa: "روز بزرگداشت سعدی", rule: Rule::Fixed(2, 1) },
    Def { key: "ferdowsi", en: "Ferdowsi Day", fa: "روز بزرگداشت فردوسی", rule: Rule::Fixed(2, 25) },
    Def { key: "khayyam", en: "Khayyam Day", fa: "روز بزرگداشت خیام", rule: Rule::Fixed(2, 28) },
    Def { key: "tirgan", en: "Tirgan", fa: "جشن تیرگان", rule: Rule::Fixed(4, 13) },
    Def { key: "rumi", en: "Rumi Day", fa: "روز بزرگداشت مولوی", rule: Rule::Fixed(7, 8) },
    Def { key: "mehregan", en: "Mehregan", fa: "جشن مهرگان", rule: Rule::Fixed(7, 16) },
    Def { key: "hafez", en: "Hafez Day", fa: "روز بزرگداشت حافظ", rule: Rule::Fixed(7, 20) },
    Def { key: "yalda", en: "Yalda night", fa: "شب یلدا", rule: Rule::Fixed(9, 30) },
    Def { key: "sadeh", en: "Sadeh", fa: "جشن سده", rule: Rule::Fixed(11, 10) },
    Def { key: "sepandarmazgan", en: "Sepandarmazgan", fa: "سپندارمذگان", rule: Rule::Fixed(11, 29) },
    Def {
        key: "chaharshanbe-suri",
        en: "Chaharshanbe Suri (evening)",
        fa: "چهارشنبه‌سوری (شب)",
        rule: Rule::EveOfLastWednesday,
    },
];

/// One occasion on one day.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
#[cfg_attr(feature = "wasm", derive(tsify::Tsify))]
pub struct Occasion {
    /// Stable id, such as `"yalda"`.
    pub key: String,
    pub date: Day,
    /// The Persian year it belongs to. Chaharshanbe Suri of year Y falls at the
    /// end of year Y - 1, just before Nowruz of Y.
    pub persian_year: i32,
}

/// The keys of all occasions, in display order.
pub fn occasion_keys() -> Vec<&'static str> {
    DEFS.iter().map(|d| d.key).collect()
}

/// The name of an occasion, or `None` for an unknown key.
pub fn occasion_name(key: &str, lang: Lang) -> Option<&'static str> {
    DEFS.iter().find(|d| d.key == key).map(|d| match lang {
        Lang::Fa => d.fa,
        Lang::En => d.en,
    })
}

/// The occasions of Persian year `year`, in the order of [`occasion_keys`]
/// (not sorted by date). Empty when the year is out of range.
pub fn occasions_in_year(year: i32) -> Vec<Occasion> {
    DEFS.iter()
        .filter_map(|d| {
            let date = match d.rule {
                Rule::Fixed(m, dd) => Day::from_persian(year, m, dd).ok()?,
                Rule::EveOfLastWednesday => {
                    // The eve of the last Wednesday of the year: the Tuesday
                    // before the last Wednesday strictly before Nowruz.
                    let nowruz = Day::from_persian(year, 1, 1).ok()?;
                    let back = nowruz.weekday().days_since(Weekday::Wednesday);
                    nowruz.add_days(-(if back == 0 { 7 } else { back as i32 }) - 1)
                }
            };
            Some(Occasion { key: d.key.to_string(), date, persian_year: year })
        })
        .collect()
}

/// Every occasion from `from` to `to`, both included, sorted by date.
pub fn occasions_between(from: Day, to: Day) -> Vec<Occasion> {
    if to < from {
        return Vec::new();
    }
    let mut out: Vec<Occasion> = (from.persian().year..=to.persian().year + 1)
        .flat_map(occasions_in_year)
        .filter(|o| o.date >= from && o.date <= to)
        .collect();
    out.sort_by_key(|o| o.date);
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    fn on(year: i32, key: &str) -> String {
        occasions_in_year(year).into_iter().find(|o| o.key == key).unwrap().date.to_iso()
    }

    #[test]
    fn known_dates() {
        assert_eq!(on(1405, "nowruz"), "2026-03-21");
        assert_eq!(on(1405, "yalda"), "2026-12-21");
        assert_eq!(on(1403, "yalda"), "2024-12-20");
        // Chaharshanbe Suri: the Tuesday evening before the last Wednesday of the year.
        assert_eq!(on(1404, "chaharshanbe-suri"), "2025-03-18");
        assert_eq!(on(1405, "chaharshanbe-suri"), "2026-03-17");
        assert_eq!(on(1403, "chaharshanbe-suri"), "2024-03-12");
        // Nowruz 1403 and 1397 fell on a Wednesday, so the last Wednesday was a week earlier.
        assert_eq!(on(1397, "chaharshanbe-suri"), "2018-03-13");
    }

    #[test]
    fn between_is_sorted_and_bounded() {
        let from = Day::parse_iso("2026-03-01").unwrap();
        let to = Day::parse_iso("2026-04-30").unwrap();
        let l = occasions_between(from, to);
        let keys: Vec<_> = l.iter().map(|o| o.key.as_str()).collect();
        assert_eq!(keys, ["chaharshanbe-suri", "nowruz", "sizdah-bedar", "saadi"]);
    }

    #[test]
    fn names() {
        for k in occasion_keys() {
            assert!(occasion_name(k, Lang::Fa).is_some());
            assert!(occasion_name(k, Lang::En).is_some());
        }
    }
}
