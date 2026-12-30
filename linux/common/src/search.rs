//! What a desktop's own search finds in Gahshomar (GNOME's Activities; the launchers).
//!
//! A query finds the user's yearly events and the cultural occasions by name, in either
//! language ("yalda" works in the Persian interface too), a date typed in either calendar
//! ("1405/9/30", "2026-12-21", Persian digits too) and "today"/"امروز". Plasma's KRunner
//! (`kde/model/src/search.rs`) answers the same queries.
//!
//! A result is known by its key, which a launcher keeps and gives back: `today`,
//! `date/2026-12-21/persian`, `event/2026-12-19/<id>`, `occasion/2026-12-21/<id>`.

use gahshomar_core::format::normalize_digits;
use gahshomar_core::occasions::occasion_name;
use gahshomar_core::{CalendarKind, Day, EventBook, ItemKind, Lang};

use crate::i18n::strings;
use crate::view::Ctx;

/// One result, ready to show.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Hit {
    /// The day it opens the app on, whose Persian day number is its icon.
    pub day: Day,
    pub title: String,
    /// "Mon 30 Azar 1405 · in 3 days".
    pub sub: String,
    /// "30 Azar · in 3 days", to go after the title where there is only one line.
    pub short: String,
}

/// What a launcher lists before anything is typed: today, and what is coming up.
pub fn suggestions(ctx: &Ctx, book: &EventBook, today: Day) -> Vec<String> {
    let coming = book.upcoming(today, gahshomar_core::events::COMING_UP_DAYS, &ctx.filter());
    let key = |it: &gahshomar_core::Item| {
        let kind = if it.kind == ItemKind::Event { "event" } else { "occasion" };
        format!("{kind}/{}/{}", it.date.to_iso(), it.id)
    };
    std::iter::once("today".to_string()).chain(coming.iter().map(key)).collect()
}

/// The keys of the results for `query`, best first.
pub fn find(ctx: &Ctx, book: &EventBook, today: Day, query: &str) -> Vec<String> {
    let q = normalize_digits(query.trim()).to_lowercase();
    if q.chars().count() < 2 {
        return Vec::new();
    }
    let mut keys = Vec::new();
    if ["today", "امروز"].iter().any(|w| w.starts_with(&q)) {
        keys.push("today".to_string());
    }
    if let Some((day, cal)) = parse_date(&q, None) {
        keys.push(format!("date/{}/{}", day.to_iso(), cal_key(cal)));
    }
    // However far: each event and occasion comes within a year. Names that start with the
    // query (or have a word that does) come before those that only contain it.
    let (mut starts, mut contains) = (Vec::new(), Vec::new());
    let mut seen = std::collections::HashSet::new();
    for it in book.upcoming(today, 366, &ctx.filter()) {
        if !seen.insert((it.kind, it.id.clone())) {
            continue;
        }
        let langs = [Lang::Fa, Lang::En];
        let (kind, names): (_, Vec<String>) = match it.kind {
            ItemKind::Event => {
                let Some(e) = book.get(&it.id) else { continue };
                ("event", langs.iter().map(|l| e.display_title(*l).to_lowercase()).collect())
            }
            ItemKind::Occasion => {
                ("occasion", langs.iter().filter_map(|l| occasion_name(&it.id, *l)).map(|n| n.to_lowercase()).collect())
            }
        };
        let names: Vec<String> = names.iter().map(|n| normalize_digits(n)).collect();
        let key = format!("{kind}/{}/{}", it.date.to_iso(), it.id);
        if names.iter().any(|n| n.starts_with(&q) || n.split_whitespace().any(|w| w.starts_with(&q))) {
            starts.push(key);
        } else if names.iter().any(|n| n.contains(&q)) {
            contains.push(key);
        }
    }
    keys.extend(starts);
    keys.extend(contains);
    keys
}

/// The result a key stands for; `None` when its event is gone.
pub fn hit(ctx: &Ctx, book: &EventBook, today: Day, key: &str) -> Option<Hit> {
    let t = strings(ctx.lang);
    let weekday_and = |day: Day, cal| format!("{} {}", ctx.weekday(day), ctx.long(day, cal));
    if key == "today" {
        let (title, sub) = (weekday_and(today, CalendarKind::Persian), ctx.long(today, CalendarKind::Gregorian));
        return Some(Hit { day: today, title, short: sub.clone(), sub });
    }
    let (kind, rest) = key.split_once('/')?;
    let (iso, id) = rest.split_once('/')?;
    let day = Day::parse_iso(iso).ok()?;
    let n = today.days_until(day);
    let kind = match kind {
        // A typed date: in the other calendar, with the typed one under it.
        "date" => {
            let cal = if id == "persian" { CalendarKind::Persian } else { CalendarKind::Gregorian };
            let typed = ctx.long(day, cal);
            let away = if n < 0 {
                t.earlier(&gahshomar_core::format::days_text(-n as i64, ctx.lang))
            } else {
                ctx.countdown(n, true)
            };
            let (title, sub) = (weekday_and(day, cal.other()), format!("{typed}{}{away}", t.sep()));
            return Some(Hit { day, title, short: sub.clone(), sub });
        }
        "event" => ItemKind::Event,
        "occasion" => ItemKind::Occasion,
        _ => return None,
    };
    let item = book.items_on(day, &ctx.filter()).into_iter().find(|i| i.kind == kind && i.id == id)?;
    let (title, sep, away) = (ctx.item_title(&item, book), t.sep(), ctx.countdown(n, true));
    Some(Hit {
        day,
        sub: format!("{} {}{sep}{away}", ctx.weekday_short(day), ctx.long(day, CalendarKind::Persian)),
        short: format!("{}{sep}{away}", ctx.day_month(day, CalendarKind::Persian)),
        title,
    })
}

fn cal_key(cal: CalendarKind) -> &'static str {
    match cal {
        CalendarKind::Persian => "persian",
        CalendarKind::Gregorian => "gregorian",
    }
}

/// YYYY-MM-DD (also with "/" or "."), in Persian or other digits; years before 1799 are
/// Persian unless `from` says. The core reads it (`gahshomar_core::typed`), as it does for
/// KRunner, the Windows Command Palette and the MCP server, so the same text finds the same
/// day in all of them, and a day outside the core's range finds nothing.
pub fn parse_date(s: &str, from: Option<CalendarKind>) -> Option<(Day, CalendarKind)> {
    gahshomar_core::typed::typed_day(s, from)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::Prefs;

    fn ctx(lang: Lang) -> Ctx {
        Ctx::new(&Prefs::for_lang(lang, false))
    }
    fn today() -> Day {
        Day::parse_iso("2026-12-18").unwrap()
    }
    fn book() -> EventBook {
        EventBook::from_json(r#"{"app":"gahshomar","v":2,"events":[{"id":"a/b","title":"Sara’s birthday","cal":"persian","m":9,"d":28,"y":1371,"alarm":1,"note":""}]}"#).unwrap()
    }
    fn results(lang: Lang, q: &str) -> Vec<(String, String, String)> {
        let (c, b) = (ctx(lang), book());
        let keys = find(&c, &b, today(), q);
        keys.iter().map(|k| hit(&c, &b, today(), k).unwrap()).map(|h| (h.day.to_iso(), h.title, h.sub)).collect()
    }
    fn one(iso: &str, title: &str, sub: &str) -> Vec<(String, String, String)> {
        vec![(iso.into(), title.into(), sub.into())]
    }

    #[test]
    fn occasions_in_either_language() {
        assert_eq!(results(Lang::En, "yalda"), one("2026-12-21", "Yalda night", "Mon 30 Azar 1405 · in 3 days"));
        assert_eq!(results(Lang::En, "یلدا"), results(Lang::En, "yalda"));
        assert_eq!(results(Lang::Fa, "yalda"), one("2026-12-21", "شب یلدا", "دوشنبه ۳۰ آذر ۱۴۰۵، ۳ روز دیگر"));
        // Past Coming up's 60 days too.
        assert_eq!(results(Lang::En, "nowruz")[0].1, "Nowruz");
        let hidden = Ctx { filter_occasions: false, ..ctx(Lang::En) };
        assert!(find(&hidden, &book(), today(), "yalda").is_empty());
    }

    #[test]
    fn events_by_name() {
        let sara = one("2026-12-19", "Sara’s birthday", "Sat 28 Azar 1405 · Tomorrow");
        assert_eq!(results(Lang::En, "SARA"), sara);
        assert_eq!(results(Lang::En, "birth"), sara);
        assert_eq!(results(Lang::En, "thday"), sara);
        assert!(results(Lang::En, "s").is_empty());
        // Removed meanwhile.
        assert_eq!(hit(&ctx(Lang::En), &EventBook::new(), today(), "event/2026-12-19/a/b"), None);
    }

    #[test]
    fn typed_dates_and_today() {
        assert_eq!(
            results(Lang::En, "1405/9/30"),
            one("2026-12-21", "Monday December 21, 2026", "30 Azar 1405 · in 3 days")
        );
        assert_eq!(
            results(Lang::En, "1405-1-1"),
            one("2026-03-21", "Saturday March 21, 2026", "1 Farvardin 1405 · 272 days earlier")
        );
        assert_eq!(results(Lang::Fa, "۲۰۲۷-۰۳-۲۱")[0].1, "یکشنبه ۱ فروردین ۱۴۰۶");
        assert_eq!(results(Lang::Fa, "امروز"), one("2026-12-18", "جمعه ۲۷ آذر ۱۴۰۵", "۱۸ دسامبر ۲۰۲۶"));
        assert!(results(Lang::En, "1405/13/1").is_empty());
        assert_eq!(hit(&ctx(Lang::En), &book(), today(), "nonsense"), None);
    }

    #[test]
    fn short_for_launchers() {
        let lines = |lang, q: &str| {
            let (c, b) = (ctx(lang), book());
            let keys = if q.is_empty() { suggestions(&c, &b, today()) } else { find(&c, &b, today(), q) };
            keys.iter()
                .map(|k| hit(&c, &b, today(), k).unwrap())
                .map(|h| format!("{}|{}", h.title, h.short))
                .collect::<Vec<_>>()
        };
        assert_eq!(lines(Lang::En, "yalda"), ["Yalda night|30 Azar · in 3 days"]);
        assert_eq!(lines(Lang::Fa, "yalda"), ["شب یلدا|۳۰ آذر، ۳ روز دیگر"]);
        assert_eq!(lines(Lang::En, "1405/9/30"), ["Monday December 21, 2026|30 Azar 1405 · in 3 days"]);
        let first = [
            "Friday 27 Azar 1405|December 18, 2026",
            "Sara’s birthday|28 Azar · Tomorrow",
            "Yalda night|30 Azar · in 3 days",
        ];
        assert_eq!(lines(Lang::En, "")[..3], first);
    }

    #[test]
    fn dates_in_either_calendar() {
        let iso = |s, from| parse_date(s, from).map(|(d, _)| d.to_iso());
        assert_eq!(iso("1405-09-27", None).unwrap(), "2026-12-18");
        assert_eq!(iso("۱۴۰۵/۰۹/۲۷", None).unwrap(), "2026-12-18");
        assert_eq!(iso("2026-12-18", None).unwrap(), "2026-12-18");
        assert!(iso("1405-13-01", None).is_none());
        assert!(iso("nope", None).is_none());
    }

    /// The core's range and its guess of the calendar, as a search meets them.
    #[test]
    fn typed_dates_at_the_edges_of_the_range() {
        let first = one("1799-03-21", "Thursday March 21, 1799", "1 Farvardin 1178 · 83182 days earlier");
        assert_eq!(results(Lang::En, "1178/1/1"), first);
        assert_eq!(results(Lang::En, "3622-03-20")[0].1, "Sunday 30 Esfand 3000");
        // one day outside, on either side, and far outside: nothing, and nothing made up
        for q in ["1177/12/29", "3622-03-21", "1000/1/1", "0001-01-01", "9999-12-31", "3623/1/1"] {
            assert!(results(Lang::En, q).is_empty(), "{q}");
        }
        // The first day typed the Gregorian way is the same day: 1799, the year the Gregorian
        // days begin in, is read as Gregorian, and a year before it as Persian (1798 AP is 2419 AD).
        assert_eq!(results(Lang::En, "1799-03-21")[0].1, "Thursday 1 Farvardin 1178");
        assert_eq!(results(Lang::En, "1799-12-31")[0].1, "Tuesday 10 Dey 1178");
        assert_eq!(results(Lang::En, "1798/1/1")[0].0, "2419-03-21");
        // the days of 1799 before the first one find nothing, and not the Persian year 1799
        for q in ["1799-03-20", "1799-01-01", "1799/1/1"] {
            assert!(results(Lang::En, q).is_empty(), "{q}");
        }
        // a result kept by a launcher from before, for a day the core no longer has
        assert_eq!(hit(&ctx(Lang::En), &book(), today(), "date/1700-01-01/gregorian"), None);
    }
}
