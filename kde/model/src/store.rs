//! Where the Linux apps keep things. Agreed with the GTK app and its D-Bus service, so both
//! Linux apps (and the Plasma applet, through the service) see the same events and settings:
//!
//! - `$XDG_DATA_HOME/gahshomar/events.json`: the events, in the core's backup format.
//! - `$XDG_CONFIG_HOME/gahshomar/prefs.json`: `{lang, weekStart, monthNames, occasions, calendar}`.
//! - `$XDG_STATE_HOME/gahshomar/kde.json`: this app's own window state (pins, pane widths, tour).
//!
//! Every write goes to a temporary file first and is then renamed over the old one, so a reader
//! never sees half a file. Unknown fields are ignored.

use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};
use std::time::SystemTime;

use gahshomar_core::{CalendarKind, EventBook, Lang, MonthNames, Weekday};
use serde::{Deserialize, Serialize};
use serde_json::Value;

/// The settings shared by the Linux apps.
#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Prefs {
    pub lang: Lang,
    pub week_start: Weekday,
    pub month_names: MonthNames,
    pub occasions: bool,
    /// The calendar the month is shown in.
    pub calendar: CalendarKind,
}

impl Prefs {
    /// What a first run starts with: the system's language, that language's calendar and week.
    pub fn for_locale(locale: &str) -> Prefs {
        let tag = locale.to_lowercase().replace('_', "-");
        let base = tag.split(['-', '.', '@']).next().unwrap_or("");
        let region = tag.split(['-', '.', '@']).nth(1).unwrap_or("");
        let fa = matches!(base, "fa" | "prs" | "per");
        let afghan = base == "prs" || (fa && region == "af");
        if fa {
            Prefs {
                lang: Lang::Fa,
                week_start: Weekday::Saturday,
                month_names: if afghan { MonthNames::Afghan } else { MonthNames::Iranian },
                occasions: true,
                calendar: CalendarKind::Persian,
            }
        } else {
            Prefs {
                lang: Lang::En,
                week_start: Weekday::Monday,
                month_names: MonthNames::Iranian,
                occasions: true,
                calendar: CalendarKind::Gregorian,
            }
        }
    }

    /// Reads prefs.json over the defaults; a value that is missing or wrong keeps its default.
    /// A saved language brings that language's defaults first.
    pub fn read(json: &str, locale: &str) -> Prefs {
        let v: Value = serde_json::from_str(json).unwrap_or(Value::Null);
        let s = |k: &str| v.get(k).and_then(Value::as_str);
        let mut p = match s("lang") {
            Some("fa") => Prefs::for_locale("fa"),
            Some("en") => Prefs::for_locale("en"),
            _ => Prefs::for_locale(locale),
        };
        if let Some(w) = s("weekStart").and_then(weekday_from) {
            p.week_start = w;
        }
        match s("monthNames") {
            Some("afghan") => p.month_names = MonthNames::Afghan,
            Some("iranian") => p.month_names = MonthNames::Iranian,
            _ => {}
        }
        if let Some(b) = v.get("occasions").and_then(Value::as_bool) {
            p.occasions = b;
        }
        match s("calendar") {
            Some("persian") => p.calendar = CalendarKind::Persian,
            Some("gregorian") => p.calendar = CalendarKind::Gregorian,
            _ => {}
        }
        p
    }

    pub fn to_json(&self) -> String {
        serde_json::json!({
            "lang": if self.lang == Lang::Fa { "fa" } else { "en" },
            "weekStart": weekday_key(self.week_start),
            "monthNames": if self.month_names == MonthNames::Afghan { "afghan" } else { "iranian" },
            "occasions": self.occasions,
            "calendar": if self.calendar == CalendarKind::Persian { "persian" } else { "gregorian" },
        })
        .to_string()
    }
}

pub fn weekday_key(w: Weekday) -> &'static str {
    ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"][w.index() as usize]
}

pub fn weekday_from(s: &str) -> Option<Weekday> {
    Weekday::ALL.iter().copied().find(|w| weekday_key(*w) == s)
}

/// This app's own state: not shared with the GTK app.
#[derive(Clone, Debug, Default, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase", default)]
pub struct WindowState {
    /// Pinned dates (ISO), in the user's order.
    pub pins: Vec<String>,
    /// Width of the side column, in pixels (0 = default).
    pub side: f64,
    /// Widths of the month and side panes in the three-pane layout (0 = default).
    pub month3: f64,
    pub side3: f64,
    /// The guided tour was shown once.
    pub toured: bool,
}

/// The three files. `Store::at` points at a directory for tests.
#[derive(Clone, Debug)]
pub struct Store {
    pub events: PathBuf,
    pub prefs: PathBuf,
    pub state: PathBuf,
}

fn xdg(var: &str, fallback: &str) -> PathBuf {
    match std::env::var_os(var) {
        Some(v) if Path::new(&v).is_absolute() => PathBuf::from(v),
        _ => PathBuf::from(std::env::var_os("HOME").unwrap_or_default()).join(fallback),
    }
}

impl Store {
    /// The real places, from the XDG base directories.
    pub fn from_env() -> Store {
        Store {
            events: xdg("XDG_DATA_HOME", ".local/share").join("gahshomar/events.json"),
            prefs: xdg("XDG_CONFIG_HOME", ".config").join("gahshomar/prefs.json"),
            state: xdg("XDG_STATE_HOME", ".local/state").join("gahshomar/kde.json"),
        }
    }

    /// All three files in one directory.
    pub fn at(dir: &Path) -> Store {
        Store { events: dir.join("events.json"), prefs: dir.join("prefs.json"), state: dir.join("kde.json") }
    }

    /// The events, or `None` on a first run (no file yet). An unreadable file is kept aside
    /// (renamed with `.unreadable`) so it is never saved over, and an empty book is used.
    pub fn load_events(&self) -> Option<EventBook> {
        match self.read_events() {
            Ok(b) => b,
            Err(()) => {
                keep_aside(&self.events);
                Some(EventBook::new())
            }
        }
    }

    /// The events as they are on disk, without touching the file: `Ok(None)` when there is
    /// none, `Err` when there is one that does not read. For readers that must not move it (KRunner, reloads).
    pub(crate) fn read_events(&self) -> Result<Option<EventBook>, ()> {
        match read_text(&self.events)? {
            Some(text) => EventBook::from_json(&text).map(Some).map_err(|_| ()),
            None => Ok(None),
        }
    }

    /// Saves the events. A file there that does not read is kept aside first, not overwritten.
    pub fn save_events(&self, book: &EventBook) -> std::io::Result<()> {
        if self.read_events().is_err() {
            keep_aside(&self.events);
        }
        write_atomic(&self.events, book.to_backup_json().as_bytes())
    }

    pub fn load_prefs(&self, locale: &str) -> (Prefs, bool) {
        match fs::read_to_string(&self.prefs) {
            Ok(t) => (Prefs::read(&t, locale), true),
            Err(_) => (Prefs::for_locale(locale), false),
        }
    }

    /// Read, modify, write: keys only the GTK app knows (its pane widths, panel format…) stay.
    pub fn save_prefs(&self, p: &Prefs) -> std::io::Result<()> {
        let mut all: serde_json::Map<String, Value> = fs::read_to_string(&self.prefs)
            .ok()
            .and_then(|t| serde_json::from_str::<Value>(&t).ok())
            .and_then(|v| v.as_object().cloned())
            .unwrap_or_default();
        if let Ok(Value::Object(mine)) = serde_json::from_str::<Value>(&p.to_json()) {
            all.extend(mine);
        }
        write_atomic(&self.prefs, Value::Object(all).to_string().as_bytes())
    }

    /// `None` when nothing (readable) was saved yet.
    pub fn load_state(&self) -> Option<WindowState> {
        self.read_state().ok().flatten()
    }

    fn read_state(&self) -> Result<Option<WindowState>, ()> {
        match read_text(&self.state)? {
            Some(text) => serde_json::from_str(&text).map(Some).map_err(|_| ()),
            None => Ok(None),
        }
    }

    /// Saves the pinned dates and pane widths. As with the events, a file there that does not
    /// read is kept aside first.
    pub fn save_state(&self, s: &WindowState) -> std::io::Result<()> {
        if self.read_state().is_err() {
            keep_aside(&self.state);
        }
        write_atomic(&self.state, serde_json::to_string(s).unwrap_or_default().as_bytes())
    }

    /// Keeps a copy of the saved pinned dates and pane widths beside the file, before a pinned
    /// date the app leaves out is saved away.
    pub fn copy_state(&self) {
        let _ = fs::copy(&self.state, self.state.with_extension(format!("unreadable.{}", now_secs())));
    }

    /// When the shared files last changed, to notice edits made by the other Linux app.
    pub fn stamp(&self) -> (Option<SystemTime>, Option<SystemTime>) {
        let m = |p: &Path| fs::metadata(p).and_then(|m| m.modified()).ok();
        (m(&self.events), m(&self.prefs))
    }
}

/// The file's text: `Ok(None)` when there is no file, `Err` when it is there but is not
/// readable text.
fn read_text(path: &Path) -> Result<Option<String>, ()> {
    match fs::read_to_string(path) {
        Ok(text) => Ok(Some(text)),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(None),
        Err(_) => Err(()),
    }
}

/// Renames a file that does not read, so nothing is saved over it.
fn keep_aside(path: &Path) {
    let _ = fs::rename(path, path.with_extension(format!("unreadable.{}", now_secs())));
}

fn now_secs() -> u64 {
    SystemTime::now().duration_since(SystemTime::UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0)
}

/// Writes `path` through a temporary file in the same directory and a rename.
pub fn write_atomic(path: &Path, bytes: &[u8]) -> std::io::Result<()> {
    if let Some(dir) = path.parent() {
        fs::create_dir_all(dir)?;
    }
    let tmp = path.with_extension(format!("tmp.{}", std::process::id()));
    {
        let mut f = fs::File::create(&tmp)?;
        f.write_all(bytes)?;
        f.sync_all()?;
    }
    fs::rename(&tmp, path)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn locale_defaults() {
        let p = Prefs::for_locale("fa_IR.UTF-8");
        assert_eq!((p.lang, p.calendar, p.week_start), (Lang::Fa, CalendarKind::Persian, Weekday::Saturday));
        assert_eq!(Prefs::for_locale("fa_AF").month_names, MonthNames::Afghan);
        assert_eq!(Prefs::for_locale("prs").month_names, MonthNames::Afghan);
        assert_eq!(Prefs::for_locale("de_CH.UTF-8").lang, Lang::En);
        assert_eq!(Prefs::for_locale("").lang, Lang::En);
    }

    #[test]
    fn prefs_round_trip_and_leniency() {
        let mut p = Prefs::for_locale("en_US");
        p.week_start = Weekday::Sunday;
        p.occasions = false;
        assert_eq!(Prefs::read(&p.to_json(), "fa"), p);
        let q = Prefs::read(r#"{"lang":"fa","weekStart":"funday","calendar":7,"extra":1}"#, "en");
        assert_eq!(q, Prefs::for_locale("fa"));
        assert_eq!(Prefs::read("not json", "fa_IR"), Prefs::for_locale("fa"));
    }

    #[test]
    fn files() {
        let dir = std::env::temp_dir().join(format!("gahshomar-kde-test-{}", std::process::id()));
        let _ = fs::remove_dir_all(&dir);
        let s = Store::at(&dir);
        assert!(s.load_events().is_none());
        let today = gahshomar_core::Day::parse_iso("2026-12-18").unwrap();
        let b = EventBook::with_welcome(today);
        s.save_events(&b).unwrap();
        assert_eq!(s.load_events().unwrap().events(), b.events());
        fs::write(&s.events, "[{}]").unwrap();
        assert_eq!(s.load_events().unwrap().events().len(), 0);
        assert!(fs::read_dir(&dir).unwrap().any(|e| e.unwrap().file_name().to_string_lossy().contains("unreadable")));
        fs::write(&s.prefs, r#"{"panelFormat":"%d %B","lang":"en"}"#).unwrap();
        s.save_prefs(&Prefs::for_locale("fa")).unwrap();
        let kept: Value = serde_json::from_str(&fs::read_to_string(&s.prefs).unwrap()).unwrap();
        assert_eq!((kept["panelFormat"].as_str(), kept["lang"].as_str()), (Some("%d %B"), Some("fa")));
        let st = WindowState { pins: vec!["2026-12-18".into()], side: 380.0, ..Default::default() };
        s.save_state(&st).unwrap();
        assert_eq!(s.load_state().as_ref(), Some(&st));
        // Pinned dates that do not read are kept beside the new ones, never saved over.
        for bad in [&b"{\"pins\":"[..], b"\xff\xfe"] {
            let _ = fs::remove_dir_all(&dir);
            fs::create_dir_all(&dir).unwrap();
            fs::write(&s.state, bad).unwrap();
            assert_eq!(s.load_state(), None);
            s.save_state(&st).unwrap();
            assert_eq!(s.load_state().as_ref(), Some(&st));
            let kept = fs::read_dir(&dir).unwrap().map(|e| e.unwrap().path());
            let kept: Vec<_> = kept.filter(|p| p.to_string_lossy().contains("kde.unreadable")).collect();
            assert_eq!(kept.len(), 1);
            assert_eq!(fs::read(&kept[0]).unwrap(), bad);
        }
        let _ = fs::remove_dir_all(&dir);
    }
}
