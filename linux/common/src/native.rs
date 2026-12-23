//! The events and settings saved by the Mac and Windows apps, so that the
//! `gahshomar` command shows the same events there as the app does.
//!
//! Both apps keep a few string values under the same keys (`events.v2` holds the
//! events as the core's JSON list, `prefs.v1` the settings as JSON):
//!
//! - Mac: the app's shared defaults, a property list in its App Group container
//!   (`~/Library/Group Containers/group.org.gahshomar.Gahshomar/...`). Builds
//!   without the App Group keep them in the app's own container instead.
//! - Windows: `gahshomar.json` (an object of strings) in the app package's
//!   `LocalState` folder. The command is in the same package (Windows starts it
//!   for `gahshomar` through an App Execution Alias), so it asks Windows for the
//!   package's name; run from elsewhere it looks for the Store app's.
//!
//! The command only reads these; the app is the only one that writes them.

use std::path::{Path, PathBuf};

use gahshomar_core::{CalendarKind, EventBook, Lang, MonthNames, Weekday};

use crate::prefs::{detect_lang, locale_tags, Prefs, WEEK_STARTS};

/// The key of the events (the core's backup JSON).
pub const EVENTS_KEY: &str = "events.v2";
/// The key of the settings.
pub const PREFS_KEY: &str = "prefs.v1";

/// The Mac app's bundle id and App Group.
pub const MAC_BUNDLE: &str = "org.gahshomar.Gahshomar";
pub const MAC_GROUP: &str = "group.org.gahshomar.Gahshomar";

/// The Windows app's package family name (Microsoft Store identity).
pub const WINDOWS_FAMILY: &str = "Gahshomar.GahshomarPersianCalendar_2drmvw6tbs24j";

/// What the app saved; `None` where it saved nothing yet.
#[derive(Clone, Debug, Default, PartialEq, Eq)]
pub struct Saved {
    pub events: Option<String>,
    pub prefs: Option<String>,
}

impl Saved {
    fn is_empty(&self) -> bool {
        self.events.is_none() && self.prefs.is_none()
    }

    fn from_lookup(get: impl Fn(&str) -> Option<String>) -> Saved {
        Saved { events: get(EVENTS_KEY), prefs: get(PREFS_KEY) }
    }
}

/// Where the Mac app may keep its defaults, most likely first: the App Group
/// (the App Store and signed builds); the group's suite kept inside the app's
/// sandbox container (a build not entitled to the group, such as an ad hoc
/// signed one); and the app's own defaults, in its container and unsandboxed.
pub fn mac_candidates(home: &Path) -> Vec<PathBuf> {
    let lib = home.join("Library");
    let container = lib.join("Containers").join(MAC_BUNDLE).join("Data/Library/Preferences");
    vec![
        lib.join("Group Containers").join(MAC_GROUP).join("Library/Preferences").join(format!("{MAC_GROUP}.plist")),
        container.join(format!("{MAC_GROUP}.plist")),
        container.join(format!("{MAC_BUNDLE}.plist")),
        lib.join("Preferences").join(format!("{MAC_BUNDLE}.plist")),
    ]
}

/// The first of the Mac app's places that exists but this program may not read
/// (macOS asks before a program reads another app's data; it was refused).
pub fn mac_blocked(home: &Path) -> Option<PathBuf> {
    mac_candidates(home)
        .into_iter()
        .find(|p| matches!(std::fs::File::open(p), Err(e) if e.kind() == std::io::ErrorKind::PermissionDenied))
}

/// Why the app's events can't be shown, in words for the user: macOS refused access, or what
/// the app saved is not a list of events this version can read. `None` when all is well, also
/// when the app saved nothing yet.
pub fn problem() -> Option<String> {
    if let Some(saved) = read_installed_app() {
        return unreadable(&saved);
    }
    if !cfg!(target_os = "macos") {
        return None;
    }
    let p = mac_blocked(&PathBuf::from(std::env::var_os("HOME")?))?;
    Some(format!(
        "macOS did not let this program read the Gahshomar app's events ({}). \
         Allow it in System Settings > Privacy & Security, then try again.",
        p.display()
    ))
}

fn unreadable(saved: &Saved) -> Option<String> {
    let events = saved.events.as_deref()?;
    let e = EventBook::from_json(events).err()?;
    Some(format!("the events saved by the Gahshomar app could not be read ({e}). Is this command older than the app?"))
}

/// Where the Windows app of package family `family` keeps its values, from `%LOCALAPPDATA%`.
pub fn windows_path(local_app_data: &Path, family: &str) -> PathBuf {
    local_app_data.join("Packages").join(family).join("LocalState").join("gahshomar.json")
}

/// The Windows app's package family: this program's own package (the command
/// ships inside it), else the Store app's.
pub fn windows_family() -> String {
    own_package_family().unwrap_or_else(|| WINDOWS_FAMILY.to_string())
}

#[cfg(not(windows))]
fn own_package_family() -> Option<String> {
    None
}

/// The package family of this program, when Windows started it from an app package.
#[cfg(windows)]
fn own_package_family() -> Option<String> {
    use windows_sys::Win32::Foundation::ERROR_SUCCESS;
    use windows_sys::Win32::Storage::Packaging::Appx::GetCurrentPackageFamilyName;
    let mut len: u32 = 0;
    // SAFETY: a null buffer only asks for the length (APPMODEL_ERROR_NO_PACKAGE when unpackaged).
    unsafe { GetCurrentPackageFamilyName(&mut len, std::ptr::null_mut()) };
    if len == 0 {
        return None;
    }
    let mut buf = vec![0u16; len as usize];
    // SAFETY: `buf` holds `len` characters, as Windows asked.
    if unsafe { GetCurrentPackageFamilyName(&mut len, buf.as_mut_ptr()) } != ERROR_SUCCESS {
        return None;
    }
    let end = buf.iter().position(|&c| c == 0).unwrap_or(buf.len());
    String::from_utf16(&buf[..end]).ok()
}

/// The values in one of the Mac app's property lists (binary or XML).
pub fn read_plist(path: &Path) -> Option<Saved> {
    let v = plist::Value::from_file(path).ok()?;
    let dict = v.as_dictionary()?;
    let saved = Saved::from_lookup(|k| dict.get(k).and_then(|x| x.as_string()).map(str::to_string));
    (!saved.is_empty()).then_some(saved)
}

/// The values in the Windows app's `gahshomar.json`.
pub fn read_windows(path: &Path) -> Option<Saved> {
    let text = std::fs::read_to_string(path).ok()?;
    let map: serde_json::Map<String, serde_json::Value> = serde_json::from_str(&text).ok()?;
    let saved = Saved::from_lookup(|k| map.get(k).and_then(|x| x.as_str()).map(str::to_string));
    (!saved.is_empty()).then_some(saved)
}

/// The first of the Mac app's places that holds anything.
pub fn read_mac(home: &Path) -> Option<Saved> {
    mac_candidates(home).iter().find_map(|p| {
        #[cfg(target_os = "macos")]
        if let Some(saved) = read_defaults(p) {
            return Some(saved);
        }
        read_plist(p)
    })
}

/// The values of a preferences file as the system has them now. The app writes through
/// cfprefsd, which writes the file to disk only later, so the file alone can be out of date;
/// `defaults export` asks cfprefsd.
#[cfg(target_os = "macos")]
fn read_defaults(path: &Path) -> Option<Saved> {
    if !path.is_file() {
        return None;
    }
    let domain = path.with_extension("");
    let out = std::process::Command::new("/usr/bin/defaults")
        .arg("export")
        .arg(&domain)
        .arg("-")
        .stderr(std::process::Stdio::null())
        .output()
        .ok()?;
    if !out.status.success() {
        return None;
    }
    let v = plist::Value::from_reader(std::io::Cursor::new(out.stdout)).ok()?;
    let dict = v.as_dictionary()?;
    let saved = Saved::from_lookup(|k| dict.get(k).and_then(|x| x.as_string()).map(str::to_string));
    (!saved.is_empty()).then_some(saved)
}

/// The Mac and Windows apps' settings (`prefs.v1`):
/// `{"lang":"fa","calendar":"persian","occasions":true,"week":6,"afghanNames":false}`,
/// where `week` is the first day of the week (6 Saturday, 0 Sunday, 1 Monday).
/// Anything missing takes the defaults of the saved language.
pub fn prefs_from_app(json: &str) -> Option<Prefs> {
    let v: serde_json::Value = serde_json::from_str(json).ok()?;
    let o = v.as_object()?;
    let afghan = o.get("afghanNames").and_then(|x| x.as_bool());
    let mut p = match o.get("lang").and_then(|x| x.as_str()) {
        Some("fa") => Prefs::for_lang(Lang::Fa, afghan.unwrap_or(false)),
        Some("en") => Prefs::for_lang(Lang::En, afghan.unwrap_or(false)),
        _ => {
            let (lang, detected) = detect_lang(&locale_tags());
            Prefs::for_lang(lang, afghan.unwrap_or(detected))
        }
    };
    match o.get("calendar").and_then(|x| x.as_str()) {
        Some("persian") => p.cal = CalendarKind::Persian,
        Some("gregorian") => p.cal = CalendarKind::Gregorian,
        _ => {}
    }
    if let Some(b) = o.get("occasions").and_then(|x| x.as_bool()) {
        p.occasions = b;
    }
    let week = match o.get("week").and_then(|x| x.as_i64()) {
        Some(6) => Some(Weekday::Saturday),
        Some(0) => Some(Weekday::Sunday),
        Some(1) => Some(Weekday::Monday),
        _ => None,
    };
    if let Some(w) = week.filter(|w| WEEK_STARTS.contains(w)) {
        p.week_start = w;
    }
    if let Some(a) = afghan {
        p.month_names = if a { MonthNames::Afghan } else { MonthNames::Iranian };
    }
    Some(p)
}

/// What this computer's Gahshomar app saved: the Mac app on macOS, the
/// Windows app on Windows, nothing elsewhere (Linux uses [`crate::Store`]'s files).
pub fn read_installed_app() -> Option<Saved> {
    if cfg!(target_os = "macos") {
        read_mac(&PathBuf::from(std::env::var_os("HOME")?))
    } else {
        read_windows_app()
    }
}

#[cfg(windows)]
fn read_windows_app() -> Option<Saved> {
    let base = PathBuf::from(std::env::var_os("LOCALAPPDATA")?);
    read_windows(&windows_path(&base, &windows_family()))
}

#[cfg(not(windows))]
fn read_windows_app() -> Option<Saved> {
    None
}

#[cfg(test)]
mod tests {
    use super::*;

    const EVENTS: &str = r#"{"app":"gahshomar","v":2,"events":[{"id":"a","title":"تولد","cal":"persian","m":9,"d":30,"alarm":0,"note":""}]}"#;
    #[test]
    fn says_when_the_saved_events_cannot_be_read() {
        let saved = |events: Option<&str>| Saved { events: events.map(str::to_string), prefs: None };
        assert_eq!(unreadable(&saved(None)), None);
        assert_eq!(unreadable(&saved(Some(EVENTS))), None);
        assert!(unreadable(&saved(Some("not json"))).unwrap().contains("could not be read"));
    }

    const PREFS: &str = r#"{"lang":"fa","calendar":"gregorian","occasions":false,"week":1,"afghanNames":true}"#;

    #[test]
    fn mac_plist_binary_and_xml() {
        let dir = tempfile::tempdir().unwrap();
        let home = dir.path();
        // Only the last place (an unsandboxed build) holds anything: it is found.
        let mut d = plist::Dictionary::new();
        d.insert(EVENTS_KEY.into(), EVENTS.into());
        d.insert(PREFS_KEY.into(), PREFS.into());
        d.insert("tourSeen.v1".into(), true.into());
        let third = &mac_candidates(home)[3];
        std::fs::create_dir_all(third.parent().unwrap()).unwrap();
        plist::Value::Dictionary(d.clone()).to_file_binary(third).unwrap();
        let s = read_mac(home).unwrap();
        assert_eq!(s.events.as_deref(), Some(EVENTS));
        assert_eq!(s.prefs.as_deref(), Some(PREFS));
        // The App Group comes first.
        d.remove(PREFS_KEY);
        let group = &mac_candidates(home)[0];
        std::fs::create_dir_all(group.parent().unwrap()).unwrap();
        plist::Value::Dictionary(d).to_file_xml(group).unwrap();
        let s = read_mac(home).unwrap();
        assert_eq!(s.events.as_deref(), Some(EVENTS));
        assert_eq!(s.prefs, None);
    }

    #[test]
    fn mac_nothing_saved() {
        let dir = tempfile::tempdir().unwrap();
        assert_eq!(read_mac(dir.path()), None);
        // A property list without our keys counts as nothing.
        let p = &mac_candidates(dir.path())[0];
        std::fs::create_dir_all(p.parent().unwrap()).unwrap();
        plist::Value::Dictionary(plist::Dictionary::new()).to_file_xml(p).unwrap();
        assert_eq!(read_mac(dir.path()), None);
    }

    #[cfg(unix)]
    #[test]
    fn mac_refused_is_noticed() {
        use std::os::unix::fs::PermissionsExt;
        let dir = tempfile::tempdir().unwrap();
        let p = &mac_candidates(dir.path())[0];
        std::fs::create_dir_all(p.parent().unwrap()).unwrap();
        std::fs::write(p, "x").unwrap();
        assert_eq!(mac_blocked(dir.path()), None);
        std::fs::set_permissions(p, std::fs::Permissions::from_mode(0o000)).unwrap();
        // root reads anything: nothing to check then.
        if std::fs::File::open(p).is_err() {
            assert_eq!(mac_blocked(dir.path()).as_ref(), Some(p));
        }
    }

    #[test]
    fn windows_file() {
        let dir = tempfile::tempdir().unwrap();
        let p = windows_path(dir.path(), WINDOWS_FAMILY);
        assert!(p.ends_with("Packages/Gahshomar.GahshomarPersianCalendar_2drmvw6tbs24j/LocalState/gahshomar.json"));
        std::fs::create_dir_all(p.parent().unwrap()).unwrap();
        let body = serde_json::json!({ EVENTS_KEY: EVENTS, PREFS_KEY: PREFS, "pins.v1": "[]" });
        std::fs::write(&p, body.to_string()).unwrap();
        let s = read_windows(&p).unwrap();
        assert_eq!(s.events.as_deref(), Some(EVENTS));
        assert_eq!(s.prefs.as_deref(), Some(PREFS));
        std::fs::write(&p, "{broken").unwrap();
        assert_eq!(read_windows(&p), None);
    }

    #[test]
    fn app_prefs() {
        let p = prefs_from_app(PREFS).unwrap();
        assert_eq!(p.lang, Lang::Fa);
        assert_eq!(p.cal, CalendarKind::Gregorian);
        assert!(!p.occasions);
        assert_eq!(p.week_start, Weekday::Monday);
        assert_eq!(p.month_names, MonthNames::Afghan);
        // Missing values: the language's defaults.
        let p = prefs_from_app(r#"{"lang":"en"}"#).unwrap();
        assert_eq!((p.cal, p.week_start, p.occasions), (CalendarKind::Gregorian, Weekday::Monday, true));
        assert_eq!(prefs_from_app(r#"{"lang":"fa","week":6}"#).unwrap().week_start, Weekday::Saturday);
        assert_eq!(prefs_from_app(r#"{"lang":"fa","week":0}"#).unwrap().week_start, Weekday::Sunday);
        assert!(prefs_from_app("nope").is_none());
    }
}
