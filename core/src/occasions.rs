//! Persian cultural occasions. Gahshomar shows no public holidays, only these.
//!
//! An occasion on a fixed Persian date has the same month and day number in
//! every year, also in 1290 to 1303, whose months had other lengths (see
//! [`crate::day`]): Mehregan is 10 Mehr of that year's Mehr. Where that year's
//! month is too short for the day, the occasion is on the month's last day,
//! as a yearly event is: Yalda, 30 Azar, is on 29 Azar in the seven of those
//! years whose Azar had 29 days.

use serde::{Deserialize, Serialize};

use crate::day::{month_length, CalendarKind, Day, Weekday};
use crate::format::Lang;

/// When an occasion falls.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
enum Rule {
    /// A fixed Persian month and day.
    Fixed(u8, u8),
    /// Chaharshanbe Suri: the evening (Tuesday) before the last Wednesday of the year,
    /// so in the last days of Esfand.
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
    // 10 Mehr, as Iran's official calendar of occasions has it: the 196th day of the year, which
    // was 16 Mehr when every month had 30 days and is 10 Mehr now that the first six have 31.
    Def { key: "mehregan", en: "Mehregan", fa: "جشن مهرگان", rule: Rule::Fixed(7, 10) },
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
    /// The Persian year it falls in. Chaharshanbe Suri is in the last week of
    /// its year, before the Nowruz of the next one.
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

/// The occasions that fall in Persian year `year`, in the order of
/// [`occasion_keys`] (which is by date, as it happens). Empty when the year is
/// out of range.
pub fn occasions_in_year(year: i32) -> Vec<Occasion> {
    DEFS.iter()
        .filter_map(|d| {
            let date = match d.rule {
                Rule::Fixed(m, dd) => {
                    let length = month_length(CalendarKind::Persian, year, m)?;
                    Day::from_persian(year, m, dd.min(length)).ok()?
                }
                Rule::EveOfLastWednesday => {
                    // The last Wednesday of the year is the year's last day or
                    // up to six days before it; the eve is the day before that.
                    let esfand = month_length(CalendarKind::Persian, year, 12)?;
                    let last = Day::from_persian(year, 12, esfand).ok()?;
                    let back = last.weekday().days_since(Weekday::Wednesday) as i32;
                    last.add_days(-back - 1).ok()?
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
    // Every occasion falls in its own Persian year, so the years of the two ends are enough.
    let mut out: Vec<Occasion> = (from.persian().year..=to.persian().year)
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
        // Mehregan is on 10 Mehr.
        assert_eq!(on(1405, "mehregan"), "2026-10-02");
        assert_eq!(on(1405, "mehregan"), Day::from_persian(1405, 7, 10).unwrap().to_iso());
        assert_eq!(on(1403, "mehregan"), "2024-10-01");
    }

    /// Chaharshanbe Suri is the Tuesday evening before the last Wednesday of the year, and
    /// belongs to the year it falls in: the one of 1405 is in Esfand 1405, not before Nowruz 1405.
    #[test]
    fn chaharshanbe_suri_is_in_the_last_week_of_its_own_year() {
        let key = "chaharshanbe-suri";
        assert_eq!(on(1405, key), "2027-03-16");
        assert_eq!(on(1404, key), "2026-03-17");
        assert_eq!(on(1403, key), "2025-03-18");
        assert_eq!(on(1402, key), "2024-03-12");
        // Nowruz 1397 fell on a Wednesday, so the last Wednesday of 1396 was a week before it.
        assert_eq!(Day::from_persian(1397, 1, 1).unwrap().weekday(), Weekday::Wednesday);
        assert_eq!(on(1396, key), "2018-03-13");
        // 1403 ended on a Thursday and 1398 on a Wednesday itself: the eve is then two days, or
        // one day, before the last day of the year.
        assert_eq!(
            (on(1398, key).as_str(), Day::from_persian(1398, 12, 29).unwrap().to_iso().as_str()),
            ("2020-03-17", "2020-03-19")
        );
        let o = occasions_in_year(1405).into_iter().find(|o| o.key == key).unwrap();
        assert_eq!((o.persian_year, o.date.persian().year, o.date.persian().month), (1405, 1405, 12));
    }

    /// Every year of the range, the first and the last too, has all its occasions, each in
    /// that year; none is lost or made up at the edges.
    #[test]
    fn every_year_has_its_occasions_in_it() {
        use crate::day::{MAX_PERSIAN_YEAR, MIN_PERSIAN_YEAR};
        for year in MIN_PERSIAN_YEAR..=MAX_PERSIAN_YEAR {
            let l = occasions_in_year(year);
            assert_eq!(l.len(), DEFS.len(), "{year}");
            assert!(l.windows(2).all(|w| w[0].date < w[1].date), "{year}: in date order");
            for o in &l {
                assert_eq!((o.persian_year, o.date.persian().year), (year, year), "{} {year}", o.key);
            }
            let cs = l.last().unwrap();
            assert_eq!((cs.key.as_str(), cs.date.weekday()), ("chaharshanbe-suri", Weekday::Tuesday));
            let last_day = Day::from_persian(year, 12, month_length(CalendarKind::Persian, year, 12).unwrap()).unwrap();
            assert!((1..=7).contains(&cs.date.days_until(last_day)), "{year}");
        }
        assert!(occasions_in_year(MIN_PERSIAN_YEAR - 1).is_empty());
        assert!(occasions_in_year(MAX_PERSIAN_YEAR + 1).is_empty());
        assert!(occasions_in_year(i32::MIN).is_empty() && occasions_in_year(i32::MAX).is_empty());
        // Over the whole range: thirteen a year, in order, nothing twice.
        let all = occasions_between(Day::MIN, Day::MAX);
        assert_eq!(all.len(), DEFS.len() * (MAX_PERSIAN_YEAR - MIN_PERSIAN_YEAR + 1) as usize);
        assert!(all.windows(2).all(|w| w[0].date < w[1].date));
        assert_eq!((all[0].key.as_str(), all[0].date), ("nowruz", Day::MIN));
        assert_eq!(all.last().unwrap().key, "chaharshanbe-suri");
        assert!(occasions_between(Day::MAX, Day::MIN).is_empty());
    }

    /// In 1290 to 1303 an occasion keeps its month and day number in that year's months, and
    /// one whose day the month lacks is on the month's last day.
    #[test]
    fn occasions_in_the_years_of_other_month_lengths() {
        // 10 Mehr 1300: Mehr began a day later than today's months give.
        assert_eq!(on(1300, "mehregan"), Day::from_persian(1300, 7, 10).unwrap().to_iso());
        assert_eq!(on(1300, "mehregan"), "1921-10-03");
        // Azar had 29 days in 1299 and 30 in 1300.
        assert_eq!(month_length(CalendarKind::Persian, 1299, 9), Some(29));
        assert_eq!(on(1299, "yalda"), Day::from_persian(1299, 9, 29).unwrap().to_iso());
        assert_eq!(on(1300, "yalda"), Day::from_persian(1300, 9, 30).unwrap().to_iso());
        let short: Vec<i32> = (1290..=1303).filter(|&y| Day::from_persian(y, 9, 30).is_err()).collect();
        assert_eq!(short, [1290, 1291, 1294, 1295, 1298, 1299, 1303]);
        // Yalda is still the eve of the first of Dey in each of them.
        for y in 1290..=1303 {
            let yalda = occasions_in_year(y).into_iter().find(|o| o.key == "yalda").unwrap().date;
            assert_eq!(yalda.add_days(1), Day::from_persian(y, 10, 1), "{y}");
        }
    }

    #[test]
    fn between_is_sorted_and_bounded() {
        let from = Day::parse_iso("2026-03-01").unwrap();
        let to = Day::parse_iso("2026-04-30").unwrap();
        let l = occasions_between(from, to);
        let keys: Vec<_> = l.iter().map(|o| o.key.as_str()).collect();
        assert_eq!(keys, ["chaharshanbe-suri", "nowruz", "sizdah-bedar", "saadi"]);
        // The one before Nowruz 1405 is the Chaharshanbe Suri of 1404.
        assert_eq!((l[0].persian_year, l[1].persian_year), (1404, 1405));
    }

    #[test]
    fn names() {
        for k in occasion_keys() {
            assert!(occasion_name(k, Lang::Fa).is_some());
            assert!(occasion_name(k, Lang::En).is_some());
        }
    }
}
