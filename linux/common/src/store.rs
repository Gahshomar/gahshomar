//! Where events and settings live, and reading and writing them safely.
//!
//! - events: `$XDG_DATA_HOME/gahshomar/events.json` (default `~/.local/share`),
//!   in the core's backup format, the same file a backup download makes;
//! - settings: `$XDG_CONFIG_HOME/gahshomar/prefs.json` (default `~/.config`).
//!
//! `GAHSHOMAR_HOME` puts both in one folder instead (tests, screenshots).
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

/// The two files and what was read from them.
#[derive(Clone, Debug)]
pub struct Store {
    pub events_path: PathBuf,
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
        Store {
            events_path: xdg("XDG_DATA_HOME", ".local/share").join("gahshomar/events.json"),
            prefs_path: xdg("XDG_CONFIG_HOME", ".config").join("gahshomar/prefs.json"),
            native: cfg!(any(target_os = "macos", windows)),
        }
    }

    /// Both files in one folder.
    pub fn in_dir(dir: &Path) -> Self {
        Store { events_path: dir.join("events.json"), prefs_path: dir.join("prefs.json"), native: false }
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
        match fs::read_to_string(&self.events_path) {
            Ok(s) => match EventBook::from_json(&s) {
                Ok(b) => b,
                Err(_) => {
                    if for_app {
                        // Only the app writes; keep the unreadable text before it saves over it.
                        let aside = self.events_path.with_extension(format!("json.unreadable-{}", unix_now()));
                        let _ = fs::copy(&self.events_path, aside);
                    }
                    EventBook::new()
                }
            },
            Err(_) if welcome => EventBook::with_welcome(today),
            Err(_) => EventBook::new(),
        }
    }

    /// Settings and events, as the app reads them at start.
    pub fn load(&self, today: Day) -> Loaded {
        let (prefs, first_run) = self.load_prefs();
        let book = self.read_book(today, first_run, true);
        Loaded { book, prefs, first_run }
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
}
