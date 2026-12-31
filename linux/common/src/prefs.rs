//! The user's settings, shared by every Linux part of Gahshomar.
//!
//! A first start follows the desktop's language (Persian or Dari: Persian, with
//! Afghan month names for Dari and fa_AF; anything else: English). After that
//! the language picked in the app is kept. Unknown fields are ignored.

use gahshomar_core::{CalendarKind, Lang, MonthNames, Weekday};
use serde::{Deserialize, Serialize};

use crate::panel::PanelStyle;

/// Settings, stored as `prefs.json`.
#[derive(Clone, Debug, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct Prefs {
    pub lang: Lang,
    /// The calendar the month opens in.
    #[serde(rename = "calendar")]
    pub cal: CalendarKind,
    /// First day of the week: Saturday, Sunday or Monday (stored as "saturday"...).
    pub week_start: Weekday,
    pub month_names: MonthNames,
    /// Show the built-in cultural occasions.
    pub occasions: bool,
    /// The guided tour was seen (or skipped).
    pub tour_seen: bool,
    /// Width of the side column in two panes, in pixels (the user drags it).
    pub side: i32,
    /// Widths of the month and the side column in three panes.
    pub month3: i32,
    pub side3: i32,
    /// How panels, the tray and the top bar write the date.
    pub panel_style: PanelStyle,
}

/// The first days of the week offered, in the order of the settings menu.
pub const WEEK_STARTS: [Weekday; 3] = [Weekday::Saturday, Weekday::Sunday, Weekday::Monday];

/// Limits of the resizable widths.
pub const SIDE: (i32, i32, i32) = (270, 720, 340);
/// See [`SIDE`].
pub const MONTH3: (i32, i32, i32) = (340, 900, 400);
/// See [`SIDE`].
pub const SIDE3: (i32, i32, i32) = (300, 720, 320);

impl Default for Prefs {
    fn default() -> Self {
        Prefs::for_lang(Lang::En, false)
    }
}

impl Prefs {
    /// The defaults of a language: its main calendar and first day of the week.
    pub fn for_lang(lang: Lang, afghan: bool) -> Self {
        Prefs {
            lang,
            cal: match lang {
                Lang::Fa => CalendarKind::Persian,
                Lang::En => CalendarKind::Gregorian,
            },
            week_start: match lang {
                Lang::Fa => Weekday::Saturday,
                Lang::En => Weekday::Monday,
            },
            month_names: if afghan { MonthNames::Afghan } else { MonthNames::Iranian },
            occasions: true,
            tour_seen: false,
            side: SIDE.2,
            month3: MONTH3.2,
            side3: SIDE3.2,
            panel_style: PanelStyle::default(),
        }
    }

    /// The settings of a first start, from the desktop's locale environment.
    pub fn from_env() -> Self {
        let (lang, afghan) = detect_lang(&locale_tags());
        Prefs::for_lang(lang, afghan)
    }

    /// Reads stored settings. A stored language brings that language's defaults
    /// for anything else missing or out of range.
    pub fn from_json(json: &str) -> Option<Self> {
        let v: serde_json::Value = serde_json::from_str(json).ok()?;
        let lang = v.get("lang").cloned().and_then(|l| serde_json::from_value::<Lang>(l).ok());
        let mut base = match lang {
            Some(l) => Prefs::for_lang(l, false),
            None => Prefs::from_env(),
        };
        let o = v.as_object()?;
        let get = |k: &str| o.get(k).cloned();
        if let Some(c) = get("calendar").and_then(|x| serde_json::from_value(x).ok()) {
            base.cal = c;
        }
        if let Some(w) = get("weekStart").and_then(|x| serde_json::from_value::<Weekday>(x).ok()) {
            if WEEK_STARTS.contains(&w) {
                base.week_start = w;
            }
        }
        if let Some(n) = get("monthNames").and_then(|x| serde_json::from_value(x).ok()) {
            base.month_names = n;
        }
        if let Some(b) = get("occasions").and_then(|x| x.as_bool()) {
            base.occasions = b;
        }
        if let Some(b) = get("tourSeen").and_then(|x| x.as_bool()) {
            base.tour_seen = b;
        }
        let width = |k: &str, (lo, hi, _): (i32, i32, i32)| {
            get(k).and_then(|x| x.as_i64()).filter(|&w| w >= lo as i64 && w <= hi as i64).map(|w| w as i32)
        };
        if let Some(w) = width("side", SIDE) {
            base.side = w;
        }
        if let Some(w) = width("month3", MONTH3) {
            base.month3 = w;
        }
        if let Some(w) = width("side3", SIDE3) {
            base.side3 = w;
        }
        if let Some(s) = get("panelStyle").and_then(|x| serde_json::from_value(x).ok()) {
            base.panel_style = s;
        }
        Some(base)
    }

    pub fn to_json(&self) -> String {
        serde_json::to_string_pretty(self).unwrap_or_default()
    }

    /// The first day of the week.
    pub fn week_start_day(&self) -> Weekday {
        self.week_start
    }

    /// Whether the interface reads right to left.
    pub fn rtl(&self) -> bool {
        self.lang == Lang::Fa
    }
}

/// The desktop's preferred languages, most wanted first: `LANGUAGE` (a colon
/// list), then `LC_ALL`, `LC_MESSAGES` and `LANG`.
///
/// On macOS and Windows the system's preferred languages come first (a
/// terminal's `LANG` often says English whatever the system language is).
pub fn locale_tags() -> Vec<String> {
    let mut out = Vec::new();
    if cfg!(any(target_os = "macos", windows)) {
        out.extend(sys_locale::get_locales());
    }
    if let Ok(l) = std::env::var("LANGUAGE") {
        out.extend(l.split(':').filter(|s| !s.is_empty()).map(str::to_string));
    }
    for k in ["LC_ALL", "LC_MESSAGES", "LANG"] {
        if let Ok(v) = std::env::var(k) {
            if !v.is_empty() {
                out.push(v);
                break;
            }
        }
    }
    out
}

/// The language a first start opens in, and whether to use Afghan month names.
/// Same rule as the web app: the first preferred language Gahshomar has.
pub fn detect_lang(tags: &[String]) -> (Lang, bool) {
    for tag in tags {
        let t = tag.split(['.', '@']).next().unwrap_or("").to_lowercase();
        let mut parts = t.split(['-', '_']);
        let base = parts.next().unwrap_or("");
        let region = parts.find(|p| p.len() == 2 || (p.len() == 3 && p.chars().all(|c| c.is_ascii_digit())));
        match base {
            "prs" => return (Lang::Fa, true),
            "fa" | "per" => return (Lang::Fa, region == Some("af")),
            "en" => return (Lang::En, false),
            // "C" and "POSIX" say nothing about the language.
            _ => {}
        }
    }
    (Lang::En, false)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn tags(v: &[&str]) -> Vec<String> {
        v.iter().map(|s| s.to_string()).collect()
    }

    #[test]
    fn detects() {
        assert_eq!(detect_lang(&tags(&["fa_IR.UTF-8"])), (Lang::Fa, false));
        assert_eq!(detect_lang(&tags(&["fa_AF.UTF-8"])), (Lang::Fa, true));
        assert_eq!(detect_lang(&tags(&["prs"])), (Lang::Fa, true));
        assert_eq!(detect_lang(&tags(&["de_CH", "fa"])), (Lang::Fa, false));
        assert_eq!(detect_lang(&tags(&["de_CH.UTF-8"])), (Lang::En, false));
        assert_eq!(detect_lang(&tags(&["C.UTF-8"])), (Lang::En, false));
        assert_eq!(detect_lang(&tags(&["en_GB:fa"])), (Lang::En, false));
    }

    #[test]
    fn reads_and_defaults() {
        let p = Prefs::from_json(r#"{"lang":"fa","side":5000,"weekStart":"tuesday","extra":1}"#).unwrap();
        assert_eq!(p.lang, Lang::Fa);
        assert_eq!(p.cal, CalendarKind::Persian);
        assert_eq!(p.week_start, Weekday::Saturday);
        assert_eq!(Prefs::from_json(r#"{"weekStart":"sunday"}"#).unwrap().week_start, Weekday::Sunday);
        assert_eq!(p.side, SIDE.2);
        let back = Prefs::from_json(&p.to_json()).unwrap();
        assert_eq!(back, p);
        assert!(Prefs::from_json("nope").is_none());
    }
}
