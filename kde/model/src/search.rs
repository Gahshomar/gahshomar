//! KRunner search: what to show for a query typed in Plasma's search.
//!
//! A query finds the user's yearly events and the cultural occasions by name (in either
//! language, so "yalda" works in the Persian UI too), a date typed in either calendar
//! ("1405/9/30", "2026-12-21", Persian digits too) and "today"/"امروز". Each result is a day:
//! KRunner shows it with that day's Persian date page as its icon and opens the app on it.

use gahshomar_core::format::{month_name, normalize_digits};
use gahshomar_core::occasions::occasion_name;
use gahshomar_core::{CalendarKind, Day, EventBook, Filter, ItemKind, Lang};
use serde::Serialize;

use crate::store::Store;
use crate::{coming_within, Fmt};

/// One KRunner result.
#[derive(Debug, Clone, Serialize, PartialEq)]
pub struct Hit {
    pub iso: String,
    pub title: String,
    pub sub: String,
    /// For the icon: the Persian day number and month name, in the UI language.
    pub day: String,
    pub month: String,
    pub relevance: f64,
}

/// Results for `query`, best first. Reads the events and settings as they are on disk.
pub fn search(store: &Store, locale: &str, today: Day, query: &str) -> Vec<Hit> {
    let (prefs, _) = store.load_prefs(locale);
    let book = store.read_events().ok().flatten().unwrap_or_default();
    let fmt = Fmt { lang: prefs.lang, names: prefs.month_names };
    search_in(&book, &fmt, &Filter { occasions: prefs.occasions }, today, query)
}

pub fn search_in(book: &EventBook, fmt: &Fmt, filter: &Filter, today: Day, query: &str) -> Vec<Hit> {
    let q = normalize_digits(query.trim()).to_lowercase();
    if q.chars().count() < 2 {
        return Vec::new();
    }
    let hit = |d: Day, title: String, sub: String, relevance: f64| Hit {
        iso: d.to_iso(),
        title,
        sub,
        day: fmt.num(d.ymd(CalendarKind::Persian).day as i64),
        month: month_name(CalendarKind::Persian, d.ymd(CalendarKind::Persian).month, fmt.lang, fmt.names).to_string(),
        relevance,
    };
    // "Mon 30 Azar 1405 · in 3 days"
    let when = |d: Day| {
        format!(
            "{} {}{}{}",
            fmt.wshort(d),
            fmt.long(d, CalendarKind::Persian),
            fmt.sep(),
            fmt.countdown(today.days_until(d), true)
        )
    };
    let mut out = Vec::new();

    if ["today", "امروز"].iter().any(|w| w.starts_with(&q)) {
        out.push(hit(
            today,
            format!("{} {}", fmt.wday(today), fmt.long(today, CalendarKind::Persian)),
            fmt.long(today, CalendarKind::Gregorian),
            1.0,
        ));
    }

    // A typed date: shown in the other calendar, with the typed one under it.
    if let Some((d, cal)) = parse_date(&q) {
        let other = Fmt::other(cal);
        let n = today.days_until(d);
        let sub = match n {
            0 => fmt.long(d, cal),
            n if n < 0 => format!(
                "{}{}{}",
                fmt.long(d, cal),
                fmt.sep(),
                crate::strings::fill(&fmt.t("earlier"), &[&fmt.days(-n as i64)])
            ),
            n => format!("{}{}{}", fmt.long(d, cal), fmt.sep(), fmt.countdown(n, true)),
        };
        out.push(hit(d, format!("{} {}", fmt.wday(d), fmt.long(d, other)), sub, 1.0));
    }

    // Search finds every event and occasion, however far: each one comes within a year.
    for it in coming_within(book, today, 366, filter) {
        let names: Vec<String> = match it.kind {
            ItemKind::Event => match book.get(&it.id) {
                Some(e) => [Lang::Fa, Lang::En].iter().map(|l| e.display_title(*l).to_string()).collect(),
                None => continue,
            },
            ItemKind::Occasion => {
                [Lang::Fa, Lang::En].iter().filter_map(|l| occasion_name(&it.id, *l)).map(String::from).collect()
            }
        };
        let best = names
            .iter()
            .map(|n| {
                let n = n.to_lowercase();
                if n.starts_with(&q) || n.split_whitespace().any(|w| w.starts_with(&q)) {
                    0.9
                } else if n.contains(&q) {
                    0.7
                } else {
                    0.0
                }
            })
            .fold(0.0, f64::max);
        if best > 0.0 {
            out.push(hit(it.date, fmt.item_title(&it, book), when(it.date), best));
        }
    }
    out.sort_by(|a, b| b.relevance.total_cmp(&a.relevance));
    out
}

/// "1405/9/30", "2026-12-21", "1405.09.30": years before 1799 are Persian. The core reads it
/// (`gahshomar_core::typed`), as it does for GNOME's search, Walker, the Windows Command
/// Palette and the MCP server, so the same text finds the same day in all of them, and a day
/// outside the core's range finds nothing.
fn parse_date(q: &str) -> Option<(Day, CalendarKind)> {
    gahshomar_core::typed::typed_day(q, None)
}

#[cfg(test)]
mod tests {
    use super::*;
    use gahshomar_core::MonthNames;

    fn fmt(lang: Lang) -> Fmt {
        Fmt { lang, names: MonthNames::Iranian }
    }
    fn today() -> Day {
        Day::parse_iso("2026-12-18").unwrap()
    }

    #[test]
    fn finds_occasions_in_either_language() {
        let book = EventBook::new();
        let f = Filter { occasions: true };
        let en = search_in(&book, &fmt(Lang::En), &f, today(), "yalda");
        assert_eq!(en[0].title, "Yalda night");
        assert_eq!(en[0].sub, "Mon 30 Azar 1405 · in 3 days");
        assert_eq!((en[0].day.as_str(), en[0].month.as_str()), ("30", "Azar"));
        let fa = search_in(&book, &fmt(Lang::Fa), &f, today(), "yalda");
        assert_eq!(fa[0].title, "شب یلدا");
        assert_eq!(fa[0].sub, "دوشنبه ۳۰ آذر ۱۴۰۵، ۳ روز دیگر");
        assert_eq!((fa[0].day.as_str(), fa[0].month.as_str()), ("۳۰", "آذر"));
        assert!(search_in(&book, &fmt(Lang::En), &Filter { occasions: false }, today(), "yalda").is_empty());
    }

    #[test]
    fn finds_occasions_beyond_coming_up() {
        // Nowruz is 93 days away: past Coming up's 60 days, but search still finds it.
        let book = EventBook::new();
        let hits = search_in(&book, &fmt(Lang::En), &Filter { occasions: true }, today(), "nowruz");
        assert_eq!(hits[0].title, "Nowruz");
    }

    #[test]
    fn finds_events_and_dates() {
        let book = EventBook::from_json(r#"{"app":"gahshomar","v":2,"events":[{"id":"sara","title":"Sara’s birthday","cal":"persian","m":9,"d":28,"y":1371,"alarm":1,"note":""}]}"#).unwrap();
        let f = Filter { occasions: true };
        let r = search_in(&book, &fmt(Lang::En), &f, today(), "sara");
        assert_eq!(r[0].title, "Sara’s birthday");
        assert_eq!(r[0].iso, "2026-12-19");
        let d = search_in(&book, &fmt(Lang::En), &f, today(), "1405/9/30");
        assert_eq!(d[0].title, "Monday December 21, 2026");
        assert_eq!(d[0].iso, "2026-12-21");
        assert_eq!(d[0].sub, "30 Azar 1405 · in 3 days");
        let past = search_in(&book, &fmt(Lang::En), &f, today(), "1405-1-1");
        assert_eq!(
            (past[0].title.as_str(), past[0].sub.as_str()),
            ("Saturday March 21, 2026", "1 Farvardin 1405 · 272 days earlier")
        );
        let g = search_in(&book, &fmt(Lang::Fa), &f, today(), "۲۰۲۷-۰۳-۲۱");
        assert_eq!(g[0].title, "یکشنبه ۱ فروردین ۱۴۰۶");
        assert_eq!(search_in(&book, &fmt(Lang::Fa), &f, today(), "امروز")[0].title, "جمعه ۲۷ آذر ۱۴۰۵");
        assert!(search_in(&book, &fmt(Lang::En), &f, today(), "s").is_empty());
    }

    /// The core's range and its guess of the calendar, as KRunner meets them: the same
    /// answers as GNOME's search (linux/common/src/search.rs has the same test).
    #[test]
    fn typed_dates_at_the_edges_of_the_range() {
        let (book, f) = (EventBook::new(), Filter { occasions: true });
        let find = |q: &str| search_in(&book, &fmt(Lang::En), &f, today(), q);
        let first = &find("1178/1/1")[0];
        assert_eq!(
            (first.iso.as_str(), first.title.as_str(), first.sub.as_str()),
            ("1799-03-21", "Thursday March 21, 1799", "1 Farvardin 1178 · 83182 days earlier")
        );
        assert_eq!(find("3622-03-20")[0].title, "Sunday 30 Esfand 3000");
        // one day outside, on either side, and far outside: nothing, and nothing made up
        for q in ["1177/12/29", "3622-03-21", "1000/1/1", "0001-01-01", "9999-12-31", "3623/1/1"] {
            assert!(find(q).is_empty(), "{q}");
        }
        // The first day typed the Gregorian way is the same day: 1799, the year the Gregorian
        // days begin in, is read as Gregorian, and a year before it as Persian (1798 AP is 2419 AD).
        assert_eq!(find("1799-03-21")[0].title, "Thursday 1 Farvardin 1178");
        assert_eq!(find("1799-12-31")[0].title, "Tuesday 10 Dey 1178");
        assert_eq!(find("1798/1/1")[0].iso, "2419-03-21");
        // the days of 1799 before the first one find nothing, and not the Persian year 1799
        for q in ["1799-03-20", "1799-01-01", "1799/1/1"] {
            assert!(find(q).is_empty(), "{q}");
        }
    }
}
