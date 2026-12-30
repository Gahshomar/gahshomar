//! Where events, pinned dates and settings live, and reading and writing them safely.
//!
//! - events: `$XDG_DATA_HOME/gahshomar/events.json` (default `~/.local/share`),
//!   in the core's backup format, the same file a backup download makes;
//! - the GTK app's pinned dates: `pins.json` beside the events (`{"v":1,"pins":["2026-12-19"]}`,
//!   in the user's order; panels don't show them, so writing them wakes nobody);
//! - settings: `$XDG_CONFIG_HOME/gahshomar/prefs.json` (default `~/.config`).
//!
//! `GAHSHOMAR_HOME` puts all in one folder instead (tests, screenshots).
//!
//! On macOS and Windows the command line reads what the Mac or Windows app
//! saved instead ([`crate::native`]), and never writes it.
//! Writes go to a temporary file that is then renamed over the old one, so a
//! reader never sees half a file. A file that cannot be read is never written
//! over: it is copied aside first (`events.json.unreadable-<time>`).

use std::fs;
use std::io::Write;
use std::path::{Path, PathBuf};

use gahshomar_core::{Day, EventBook};

use crate::native;
use crate::prefs::Prefs;

/// The files.
#[derive(Clone, Debug)]
pub struct Store {
    pub events_path: PathBuf,
    pub pins_path: PathBuf,
    pub prefs_path: PathBuf,
    /// Read the Mac or Windows app's saved values instead of the two files.
    pub native: bool,
}

fn xdg(var: &str, fallback: &str) -> PathBuf {
    match std::env::var_os(var) {
        Some(p) if Path::new(&p).is_absolute() => PathBuf::from(p),
        _ => {
            let home = std::env::var_os("HOME").map(PathBuf::from).unwrap_or_else(|| PathBuf::from("/tmp"));
            home.join(fallback)
        }
    }
}

/// What [`Store::load`] found.
pub struct Loaded {
    pub book: EventBook,
    /// Pinned dates, in the user's order.
    pub pins: Vec<Day>,
    /// The pinned dates were read from a file, not the ones the table starts with.
    pub pins_saved: bool,
    pub prefs: Prefs,
    /// No settings were stored yet: the app runs for the first time.
    pub first_run: bool,
}

impl Default for Store {
    fn default() -> Self {
        Self::new()
    }
}

impl Store {
    /// The standard places (or `GAHSHOMAR_HOME`).
    pub fn new() -> Self {
        if let Some(h) = std::env::var_os("GAHSHOMAR_HOME") {
            return Store::in_dir(Path::new(&h));
        }
        let data = xdg("XDG_DATA_HOME", ".local/share").join("gahshomar");
        Store {
            events_path: data.join("events.json"),
            pins_path: data.join("pins.json"),
            prefs_path: xdg("XDG_CONFIG_HOME", ".config").join("gahshomar/prefs.json"),
            native: cfg!(any(target_os = "macos", windows)),
        }
    }

    /// Every file in one folder.
    pub fn in_dir(dir: &Path) -> Self {
        Store {
            events_path: dir.join("events.json"),
            pins_path: dir.join("pins.json"),
            prefs_path: dir.join("prefs.json"),
            native: false,
        }
    }

    /// The folders to watch for changes made by another program.
    pub fn dirs(&self) -> Vec<PathBuf> {
        let mut v: Vec<PathBuf> =
            [&self.events_path, &self.prefs_path].iter().filter_map(|p| p.parent().map(Path::to_path_buf)).collect();
        v.dedup();
        v
    }

    /// Settings as stored, or a first start's defaults.
    pub fn load_prefs(&self) -> (Prefs, bool) {
        if self.native {
            return match native::read_installed_app().and_then(|s| s.prefs).and_then(|j| native::prefs_from_app(&j)) {
                Some(p) => (p, false),
                None => (Prefs::from_env(), true),
            };
        }
        match fs::read_to_string(&self.prefs_path).ok().and_then(|s| Prefs::from_json(&s)) {
            Some(p) => (p, false),
            None => (Prefs::from_env(), true),
        }
    }

    /// The event book. With no file yet: `welcome` decides whether it starts
    /// with the one example event (the app's first start) or empty (a panel or
    /// the command line, which never write the file).
    pub fn load_book(&self, today: Day, welcome: bool) -> EventBook {
        self.read_book(today, welcome, false)
    }

    /// `for_app`: the caller will save the book, so an unreadable file is copied
    /// aside first and never lost.
    fn read_book(&self, today: Day, welcome: bool, for_app: bool) -> EventBook {
        if self.native {
            return match native::read_installed_app().and_then(|s| s.events) {
                Some(j) => EventBook::from_json(&j).unwrap_or_default(),
                None if welcome => EventBook::with_welcome(today),
                None => EventBook::new(),
            };
        }
        match read_text(&self.events_path) {
            Ok(None) if welcome => return EventBook::with_welcome(today),
            Ok(None) => return EventBook::new(),
            Ok(Some(s)) => {
                if let Ok(b) = EventBook::from_json(&s) {
                    return b;
                }
            }
            Err(_) => {}
        }
        if for_app {
            // Only the app writes; keep the unreadable file before it saves over it.
            copy_aside(&self.events_path);
        }
        EventBook::new()
    }

    /// The pinned dates, and whether they were saved before. An emptied table stays empty.
    /// With nothing saved, the table starts with only today.
    fn load_pins(&self, today: Day) -> (Vec<Day>, bool) {
        match read_text(&self.pins_path) {
            Ok(Some(s)) => match pins_from_json(&s) {
                Some((pins, all)) => {
                    // Never lose a pin the app leaves out (one pinned before it stopped at the
                    // days it has in both calendars, say): keep the file, then save the rest, so
                    // the next start finds nothing to copy.
                    if !all {
                        copy_aside(&self.pins_path);
                        let _ = self.save_pins(&pins);
                    }
                    return (pins, true);
                }
                None => copy_aside(&self.pins_path),
            },
            Ok(None) => {}
            Err(_) => copy_aside(&self.pins_path),
        }
        (vec![today], false)
    }

    /// Settings, events and pinned dates, as the app reads them at start.
    pub fn load(&self, today: Day) -> Loaded {
        let (prefs, first_run) = self.load_prefs();
        let book = self.read_book(today, first_run, true);
        let (pins, pins_saved) = self.load_pins(today);
        Loaded { book, pins, pins_saved, prefs, first_run }
    }

    pub fn save_pins(&self, pins: &[Day]) -> std::io::Result<()> {
        self.writable()?;
        write_atomic(&self.pins_path, pins_to_json(pins).as_bytes())
    }

    pub fn save_book(&self, book: &EventBook) -> std::io::Result<()> {
        self.writable()?;
        write_atomic(&self.events_path, book.to_backup_json().as_bytes())
    }

    /// Saves the settings, keeping keys this app does not know (the KDE app shares the file).
    pub fn save_prefs(&self, prefs: &Prefs) -> std::io::Result<()> {
        self.writable()?;
        let mut obj = fs::read_to_string(&self.prefs_path)
            .ok()
            .and_then(|s| serde_json::from_str::<serde_json::Map<String, serde_json::Value>>(&s).ok())
            .unwrap_or_default();
        if let Ok(serde_json::Value::Object(mine)) = serde_json::to_value(prefs) {
            obj.extend(mine);
        }
        let text = serde_json::to_string_pretty(&obj).unwrap_or_default();
        write_atomic(&self.prefs_path, text.as_bytes())
    }
}

impl Store {
    /// Only the Mac and Windows apps write their own saved values.
    fn writable(&self) -> std::io::Result<()> {
        if self.native {
            return Err(std::io::Error::new(std::io::ErrorKind::Unsupported, "the app's own data is read only here"));
        }
        Ok(())
    }
}

/// A file's text: `None` when there is no file, an error when there is one that is not text.
fn read_text(path: &Path) -> std::io::Result<Option<String>> {
    match fs::read_to_string(path) {
        Ok(s) => Ok(Some(s)),
        Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(None),
        Err(e) => Err(e),
    }
}

/// Keeps a copy of a file that cannot be read, before the app saves over it.
fn copy_aside(path: &Path) {
    let _ = fs::copy(path, path.with_extension(format!("json.unreadable-{}", unix_now())));
}

/// The pinned dates as they are stored.
pub fn pins_to_json(pins: &[Day]) -> String {
    let isos: Vec<String> = pins.iter().map(|d| d.to_iso()).collect();
    serde_json::json!({ "v": 1, "pins": isos }).to_string()
}

/// Reads stored pinned dates, each once; an entry that is no date the app has is left out.
/// Also says whether every entry was a date.
fn pins_from_json(json: &str) -> Option<(Vec<Day>, bool)> {
    let v: serde_json::Value = serde_json::from_str(json).ok()?;
    let saved = v.get("pins")?.as_array()?;
    let days: Vec<Day> = saved.iter().filter_map(|x| Day::parse_iso(x.as_str()?).ok()).collect();
    let all = days.len() == saved.len();
    let mut pins = Vec::new();
    for d in days {
        if !pins.contains(&d) {
            pins.push(d);
        }
    }
    Some((pins, all))
}

fn unix_now() -> u64 {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_secs()).unwrap_or(0)
}

/// Writes `bytes` to `path` through a temporary file in the same folder and a rename.
pub fn write_atomic(path: &Path, bytes: &[u8]) -> std::io::Result<()> {
    let dir = path.parent().unwrap_or(Path::new("."));
    fs::create_dir_all(dir)?;
    let tmp = dir.join(format!(
        ".{}.{}.tmp",
        path.file_name().and_then(|n| n.to_str()).unwrap_or("file"),
        std::process::id()
    ));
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
    use gahshomar_core::Lang;

    #[test]
    fn round_trip_and_first_run() {
        let dir = tempfile::tempdir().unwrap();
        let s = Store::in_dir(dir.path());
        let today = Day::parse_iso("2026-12-19").unwrap();
        let l = s.load(today);
        assert!(l.first_run);
        assert!(l.book.has_samples());
        // Panels and the command line start empty and write nothing.
        assert!(s.load_book(today, false).events().is_empty());
        let mut p = l.prefs.clone();
        p.lang = Lang::Fa;
        fs::write(&s.prefs_path, r#"{"kdeOnly": 3}"#).unwrap();
        s.save_prefs(&p).unwrap();
        assert!(fs::read_to_string(&s.prefs_path).unwrap().contains("kdeOnly"));
        s.save_book(&l.book).unwrap();
        let again = s.load(today);
        assert!(!again.first_run);
        assert_eq!(again.prefs.lang, Lang::Fa);
        assert_eq!(again.book, l.book);
    }

    #[test]
    fn unreadable_is_kept() {
        let dir = tempfile::tempdir().unwrap();
        let s = Store::in_dir(dir.path());
        fs::write(&s.events_path, "{broken").unwrap();
        // Settings already there (not a first start): the app still keeps the file.
        fs::write(&s.prefs_path, r#"{"lang":"en"}"#).unwrap();
        let today = Day::parse_iso("2026-12-19").unwrap();
        assert!(s.load_book(today, false).events().is_empty());
        assert!(s.load(today).book.events().is_empty());
        let kept = fs::read_dir(dir.path())
            .unwrap()
            .filter(|e| e.as_ref().unwrap().file_name().to_string_lossy().contains("unreadable"))
            .count();
        assert_eq!(kept, 1);
    }

    #[test]
    fn pins_are_kept() {
        let dir = tempfile::tempdir().unwrap();
        let s = Store::in_dir(dir.path());
        let d = |iso| Day::parse_iso(iso).unwrap();
        let today = d("2026-12-19");
        // Nothing saved: only today.
        let l = s.load(today);
        assert_eq!((l.pins, l.pins_saved), (vec![today], false));
        // The user's order, not sorted, also on another day.
        let mine = vec![d("2026-12-31"), d("2025-11-14"), d("2027-03-21")];
        s.save_pins(&mine).unwrap();
        let l = s.load(d("2027-01-05"));
        assert_eq!((l.pins, l.pins_saved), (mine, true));
        // An emptied table stays empty.
        s.save_pins(&[]).unwrap();
        assert!(s.load(today).pins.is_empty());
        // A wrong entry or a repeated date costs only itself.
        fs::write(&s.pins_path, r#"{"v":1,"pins":["2026-12-31","soon",7,"2026-12-31","2025-11-14"]}"#).unwrap();
        assert_eq!(s.load(today).pins, vec![d("2026-12-31"), d("2025-11-14")]);
    }

    /// A day pinned before the app stopped at 21 March 1799 is left out, and the saved file is
    /// copied before the app saves over it.
    #[test]
    fn pins_left_out_are_copied() {
        let d = |iso| Day::parse_iso(iso).unwrap();
        let copies = |dir: &Path| -> Vec<PathBuf> {
            let all = fs::read_dir(dir).unwrap().map(|e| e.unwrap().path());
            all.filter(|p| p.file_name().unwrap().to_string_lossy().starts_with("pins.json.unreadable-")).collect()
        };
        let dir = tempfile::tempdir().unwrap();
        let s = Store::in_dir(dir.path());
        // The first and the last day the app has, and one pinned twice: nothing to keep.
        fs::write(&s.pins_path, r#"{"v":1,"pins":["1799-03-21","3622-03-20","1799-03-21"]}"#).unwrap();
        assert_eq!(s.load(d("2026-12-19")).pins, vec![d("1799-03-21"), d("3622-03-20")]);
        assert!(copies(dir.path()).is_empty());
        let old = r#"{"v":1,"pins":["1789-07-14","2026-12-31","3622-03-21"]}"#;
        fs::write(&s.pins_path, old).unwrap();
        let l = s.load(d("2026-12-19"));
        assert_eq!((l.pins, l.pins_saved), (vec![d("2026-12-31")], true));
        let kept = copies(dir.path());
        assert_eq!(kept.len(), 1);
        assert_eq!(fs::read_to_string(&kept[0]).unwrap(), old);
        // The file now holds only what the app shows: a later start copies nothing more.
        assert_eq!(fs::read_to_string(&s.pins_path).unwrap(), pins_to_json(&[d("2026-12-31")]));
        fs::remove_file(&kept[0]).unwrap();
        assert_eq!(s.load(d("2026-12-19")).pins, vec![d("2026-12-31")]);
        assert!(copies(dir.path()).is_empty());
    }

    #[test]
    fn unreadable_files_are_copied() {
        for bytes in [&b"{broken"[..], &b"\xff\xfe not text"[..]] {
            let dir = tempfile::tempdir().unwrap();
            let s = Store::in_dir(dir.path());
            fs::write(&s.pins_path, bytes).unwrap();
            fs::write(&s.events_path, bytes).unwrap();
            let l = s.load(Day::parse_iso("2026-12-19").unwrap());
            assert!(l.pins.len() == 1 && !l.pins_saved && l.book.events().is_empty());
            for name in ["pins.json.unreadable-", "events.json.unreadable-"] {
                let copy = fs::read_dir(dir.path())
                    .unwrap()
                    .map(|e| e.unwrap().path())
                    .find(|p| p.file_name().unwrap().to_string_lossy().starts_with(name))
                    .unwrap_or_else(|| panic!("no {name} copy"));
                assert_eq!(fs::read(copy).unwrap(), bytes);
            }
        }
    }
}
