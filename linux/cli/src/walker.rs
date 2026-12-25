//! Results for the Walker launcher (Omarchy): its data provider, Elephant, runs
//! `linux/walker/gahshomar.lua` for each query, which asks `gahshomar search --walker`.

use gahshomar_core::{Day, EventBook, Lang};
use gahshomar_linux::i18n::strings;
use gahshomar_linux::search::{self, Hit};
use gahshomar_linux::view::Ctx;
use serde_json::json;
use std::path::PathBuf;

use crate::tray::{page_icon, system_font};

/// Walker cuts a line that is too long for its window: longer results go on over more lines.
const LINE: usize = 44;

pub fn hits(ctx: &Ctx, book: &EventBook, today: Day, query: &str) -> Vec<Hit> {
    let keys = if query.trim().is_empty() {
        search::suggestions(ctx, book, today)
    } else {
        search::find(ctx, book, today, query)
    };
    keys.iter().filter_map(|k| search::hit(ctx, book, today, k)).collect()
}

/// The entries of an Elephant menu, as JSON.
pub fn results(ctx: &Ctx, book: &EventBook, today: Day, query: &str) -> String {
    let entries: Vec<_> = hits(ctx, book, today, query)
        .into_iter()
        .enumerate()
        .map(|(n, h)| {
            // Elephant scores each entry by how well it matches the query, a little lower for each
            // keyword before the matching one: the query itself keeps every result, after as
            // many empty ones as keep the results in order, and an app of that name first.
            let mut keywords = vec![""; (n + 1).min(5)];
            keywords.push(query);
            json!({
                "Text": text(&h, strings(ctx.lang).sep()),
                "Value": h.day.to_iso(),
                "Icon": icon(ctx.lang, &ctx.num(h.day.persian().day as i64)).unwrap_or("x-office-calendar".into()),
                "Keywords": keywords,
            })
        })
        .collect();
    json!(entries).to_string()
}

/// The file with a day's number on a calendar page, drawn once.
fn icon(lang: Lang, day: &str) -> Option<String> {
    let cache = std::env::var_os("XDG_CACHE_HOME")
        .map(PathBuf::from)
        .filter(|p| p.is_absolute())
        .or_else(|| Some(PathBuf::from(std::env::var_os("HOME")?).join(".cache")))?;
    let dir = cache.join("gahshomar").join(concat!("pages-", env!("CARGO_PKG_VERSION")));
    let file = dir.join(format!("{day}.svg"));
    if !file.exists() {
        let svg = page_icon(&system_font(lang)?, day);
        std::fs::create_dir_all(&dir).ok()?;
        // Several may run at once, one for each letter typed.
        let part = dir.join(format!("{day}.{}", std::process::id()));
        std::fs::write(&part, svg).and_then(|()| std::fs::rename(&part, &file)).ok()?;
    }
    file.to_str().map(String::from)
}

/// "Yalda night · 30 Azar · in 3 days"; when that is too long, the date has a line of its own.
fn text(h: &Hit, sep: &str) -> String {
    let title = wrap(&h.title);
    let last = title.lines().last().unwrap_or_default();
    let fits = last.chars().count() + sep.chars().count() + h.short.chars().count() <= LINE;
    format!("{title}{}{}", if fits { sep } else { "\n" }, h.short)
}

fn wrap(text: &str) -> String {
    let mut out = String::new();
    let mut width = 0;
    for word in text.split(' ') {
        let n = word.chars().count();
        if width > 0 && width + 1 + n > LINE {
            out.push('\n');
            width = 0;
        } else if width > 0 {
            out.push(' ');
            width += 1;
        }
        out.push_str(word);
        width += n;
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn long_results_wrap() {
        let hit = |title: &str| {
            let short = "3 Dey · in 6 days".to_string();
            text(
                &Hit { day: Day::parse_iso("2026-12-24").unwrap(), title: title.into(), sub: String::new(), short },
                " · ",
            )
        };
        assert_eq!(hit("Sara’s birthday"), "Sara’s birthday · 3 Dey · in 6 days");
        assert_eq!(hit("Grandfather’s wedding anniversary"), "Grandfather’s wedding anniversary\n3 Dey · in 6 days");
        assert_eq!(
            hit("Grandfather’s and grandmother’s wedding anniversary, with the whole family"),
            "Grandfather’s and grandmother’s wedding\nanniversary, with the whole family\n3 Dey · in 6 days"
        );
    }
}
