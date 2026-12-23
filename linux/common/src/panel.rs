//! The one-line date for bars and panels (Waybar, Polybar, Xfce genmon,
//! i3blocks, LXQt), and the text month and Coming-up list for tooltips and
//! the terminal. Panels show only the Persian date: the desktop's own clock
//! already shows the Gregorian one.

use gahshomar_core::{CalendarKind, Day, EventBook, Lang, Month};
use serde::{Deserialize, Serialize};

use crate::i18n::strings;
use crate::view::{coming_up, month_view, today_view, Ctx, ItemView};

/// How the panel writes the date. Fixed styles only: no free patterns.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub enum PanelStyle {
    /// "27 Azar 1405".
    #[default]
    Date,
    /// "Friday 27 Azar 1405".
    Weekday,
    /// "27 Azar".
    Short,
    /// "1405/09/27".
    Numeric,
}

impl PanelStyle {
    pub const ALL: [PanelStyle; 4] = [PanelStyle::Date, PanelStyle::Weekday, PanelStyle::Short, PanelStyle::Numeric];

    /// Its name on the command line (`--style`).
    pub fn name(self) -> &'static str {
        match self {
            PanelStyle::Date => "date",
            PanelStyle::Weekday => "weekday",
            PanelStyle::Short => "short",
            PanelStyle::Numeric => "numeric",
        }
    }

    pub fn from_name(s: &str) -> Option<Self> {
        Self::ALL.into_iter().find(|p| p.name() == s)
    }
}

/// The panel text: the Persian date only, in `style`.
pub fn panel_text(ctx: &Ctx, today: Day, style: PanelStyle) -> String {
    let p = today.persian();
    match style {
        PanelStyle::Date => ctx.long(today, CalendarKind::Persian),
        PanelStyle::Weekday => format!("{} {}", ctx.weekday(today), ctx.long(today, CalendarKind::Persian)),
        PanelStyle::Short => ctx.day_month(today, CalendarKind::Persian),
        PanelStyle::Numeric => {
            gahshomar_core::format::localize_digits(&format!("{}/{:02}/{:02}", p.year, p.month, p.day), ctx.lang)
        }
    }
}

/// The month as text, for a terminal or a monospace tooltip. Right-to-left
/// languages put the first day of the week on the right; each Persian
/// weekday letter is wrapped in a left-to-right isolate so terminals and
/// Pango that apply the bidi algorithm keep the columns in place. `mark`
/// wraps today's number: `None` brackets it ("[28]") in plain text.
pub fn month_text(
    ctx: &Ctx,
    book: &EventBook,
    month: Month,
    today: Day,
    mark: Option<&dyn Fn(&str) -> String>,
) -> String {
    let v = month_view(ctx, book, month, today);
    let rtl = ctx.lang == Lang::Fa;
    let iso = |s: &str| if rtl { format!("\u{2066}{s}\u{2069}") } else { s.to_string() };
    // Two columns per cell and one before it, which brackets can take over.
    let row = |cells: Vec<(String, bool)>| -> String {
        let mut cells = cells;
        if rtl {
            cells.reverse();
        }
        let mut out = String::new();
        let mut prev_marked = false;
        for (text, marked) in &cells {
            let plain = mark.is_none() && *marked;
            out.push(if plain {
                '['
            } else if prev_marked && mark.is_none() {
                ']'
            } else {
                ' '
            });
            match (marked, mark) {
                (true, Some(m)) => out.push_str(&m(text)),
                _ => out.push_str(text),
            }
            prev_marked = *marked;
        }
        if prev_marked && mark.is_none() {
            out.push(']');
        }
        let out = out.trim_end().to_string();
        // A row is laid out left to right (its cells are already in visual order), so it starts
        // with a left-to-right mark: in Pango the digit-only rows would otherwise take the title's
        // right-to-left direction and come out mirrored.
        if rtl {
            format!("\u{200E}{out}")
        } else {
            out
        }
    };
    let pad = |s: &str| format!("{:>2}", s);
    let mut lines = vec![v.title.clone()];
    lines.push(row(v.weekdays_narrow.iter().map(|w| (iso(&pad(w)), false)).collect()));
    for week in v.days.chunks(7) {
        lines.push(row(week
            .iter()
            .map(|c| (if c.in_month { pad(&c.label) } else { "  ".into() }, c.in_month && c.today))
            .collect()));
    }
    lines.join("\n")
}

/// What is coming up in the next `days` days, one line each: "in 3 days  30 Azar  Yalda night".
pub fn coming_lines(ctx: &Ctx, book: &EventBook, today: Day, days: u32) -> Vec<(ItemView, String)> {
    coming_up(ctx, book, today, days, CalendarKind::Persian, today)
        .into_iter()
        .map(|i| {
            let line = format!("{}  {}  {}", i.in_text, i.date, i.title);
            (i, line)
        })
        .collect()
}

/// The panel's tooltip: the full date, the Gregorian date, the month (English
/// only), and what is coming in a month.
pub fn tooltip(ctx: &Ctx, book: &EventBook, today: Day, pango: bool) -> String {
    let t = today_view(ctx, today);
    let esc = |s: &str| if pango { escape_markup(s) } else { s.to_string() };
    let month = Month::containing(CalendarKind::Persian, today).ok();
    let mut out = if pango { format!("<b>{}</b>", esc(&t.long)) } else { t.long.clone() };
    out.push('\n');
    out.push_str(&esc(&t.other));
    // A text month grid only lines up in a fixed-width font, and there is none for
    // Persian digits and letters: Persian tooltips leave it out.
    let month = month.filter(|_| ctx.lang == Lang::En);
    if let Some(m) = month {
        let mark = |s: &str| format!("<u><b>{s}</b></u>");
        let grid = month_text(ctx, book, m, today, if pango { Some(&mark) } else { None });
        let grid = if pango {
            format!(
                "<tt>{}</tt>",
                grid.lines()
                    .map(|l| if l.contains("<u>") { l.to_string() } else { escape_markup(l) })
                    .collect::<Vec<_>>()
                    .join("\n")
            )
        } else {
            grid
        };
        out.push_str("\n\n");
        out.push_str(&grid);
    }
    let coming = coming_lines(ctx, book, today, gahshomar_core::events::COMING_UP_DAYS);
    if !coming.is_empty() {
        out.push_str("\n\n");
        out.push_str(&esc(strings(ctx.lang).coming));
        for (_, line) in coming.iter().take(6) {
            out.push('\n');
            out.push_str(&esc(line));
        }
    }
    out
}

/// Escapes text for Pango markup.
pub fn escape_markup(s: &str) -> String {
    s.replace('&', "&amp;").replace('<', "&lt;").replace('>', "&gt;")
}

/// The output formats of `gahshomar panel`.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum PanelFormat {
    /// The date alone (Polybar, i3status, LXQt Custom Command, swaybar).
    Text,
    /// Waybar `custom` module JSON: text, tooltip (Pango), class.
    Waybar,
    /// Xfce Generic Monitor (genmon) XML: text, tooltip, click opens the app.
    Genmon,
    /// i3blocks: full text, short text.
    I3blocks,
    /// Everything, for scripts: today's view as JSON.
    Json,
}

/// One panel update in `format`.
pub fn render(ctx: &Ctx, book: &EventBook, today: Day, style: PanelStyle, format: PanelFormat) -> String {
    let text = panel_text(ctx, today, style);
    match format {
        PanelFormat::Text => text,
        PanelFormat::Waybar => serde_json::json!({
            "text": text,
            "alt": today.to_iso(),
            "tooltip": tooltip(ctx, book, today, true),
            "class": "gahshomar",
        })
        .to_string(),
        PanelFormat::Genmon => format!(
            // genmon shows <tool> as Pango markup; the click opens the desktop's app.
            "<txt>{}</txt><tool>{}</tool><txtclick>gahshomar open</txtclick>",
            escape_markup(&text),
            tooltip(ctx, book, today, true)
        ),
        // Two lines (full, short); a third, empty one would be read as an empty colour.
        PanelFormat::I3blocks => format!("{text}\n{}", ctx.day_month(today, CalendarKind::Persian)),
        PanelFormat::Json => serde_json::to_string(&today_view(ctx, today)).unwrap_or_default(),
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::prefs::Prefs;

    fn d(s: &str) -> Day {
        Day::parse_iso(s).unwrap()
    }

    #[test]
    fn texts() {
        let en = Ctx::new(&Prefs::for_lang(Lang::En, false));
        let fa = Ctx::new(&Prefs::for_lang(Lang::Fa, false));
        let day = d("2026-12-18");
        assert_eq!(panel_text(&en, day, PanelStyle::Date), "27 Azar 1405");
        assert_eq!(panel_text(&fa, day, PanelStyle::Date), "۲۷ آذر ۱۴۰۵");
        assert_eq!(panel_text(&en, day, PanelStyle::Weekday), "Friday 27 Azar 1405");
        assert_eq!(panel_text(&fa, day, PanelStyle::Short), "۲۷ آذر");
        assert_eq!(panel_text(&fa, day, PanelStyle::Numeric), "۱۴۰۵/۰۹/۲۷");
        let book = EventBook::with_welcome(day);
        let w: serde_json::Value =
            serde_json::from_str(&render(&en, &book, day, PanelStyle::Date, PanelFormat::Waybar)).unwrap();
        assert_eq!(w["text"], "27 Azar 1405");
        assert!(w["tooltip"].as_str().unwrap().contains("Yalda night"));
        let g = render(&fa, &book, day, PanelStyle::Date, PanelFormat::Genmon);
        assert!(g.starts_with("<txt>۲۷ آذر ۱۴۰۵</txt>"));
    }

    #[test]
    fn month_grid_text() {
        let en = Ctx::new(&Prefs::for_lang(Lang::En, false));
        let day = d("2026-12-18");
        let m = Month::containing(CalendarKind::Persian, day).unwrap();
        let t = month_text(&en, &EventBook::new(), m, day, None);
        let lines: Vec<&str> = t.lines().collect();
        assert_eq!(lines[0], "Azar 1405");
        assert_eq!(lines[1], " Mo Tu We Th Fr Sa Su");
        assert_eq!(lines[6], " 23 24 25 26[27]28 29");
        // Persian rows run left to right, Saturday on the right, whatever the paragraph direction.
        let fa = Ctx::new(&Prefs::for_lang(Lang::Fa, false));
        let t = month_text(&fa, &EventBook::new(), m, day, None);
        let lines: Vec<&str> = t.lines().collect();
        assert!(lines[1..].iter().all(|l| l.starts_with('\u{200E}')), "{lines:?}");
        // 1 Azar 1405 is a Sunday: the first row ends with it (Saturday's cell, rightmost, is empty).
        assert!(lines[2].ends_with(" ۱"), "{:?}", lines[2]);
        assert!(lines[1].ends_with("\u{2066} ش\u{2069}"), "Saturday is the rightmost column: {:?}", lines[1]);
    }
}
