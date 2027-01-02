//! Today, in the local time zone. Everything else gets "today" passed in.
//!
//! `GAHSHOMAR_TODAY=YYYY-MM-DD` pins the date, for screenshots and tests.

use gahshomar_core::Day;
use std::path::Path;

/// The time here. jiff keeps the time zone for five minutes, so after a change of it the apps would show the old
/// zone's day that long: it is read anew every time, which is one link (/etc/localtime) and about a microsecond.
fn now() -> jiff::ZonedDateTime {
    if let Some(zone) = flatpak_zone(Path::new("/")).filter(|_| std::env::var_os("TZ").is_none()) {
        return jiff::Timestamp::now().to_zoned_datetime(zone);
    }
    jiff::tz::reset_system_time_zone_cache();
    jiff::ZonedDateTime::now()
}

/// The computer's time zone as Flatpak tells it to a running app: in there /etc/localtime stays what it was when the
/// app started. None outside a Flatpak. kde/app/src/bridge.rs does the same with Qt.
fn flatpak_zone(root: &Path) -> Option<jiff::tz::TimeZone> {
    if !root.join(".flatpak-info").exists() {
        return None;
    }
    let name = std::fs::read_to_string(root.join("run/host/monitor/timezone")).ok()?;
    jiff::tz::TimeZone::get(name.trim()).ok()
}

/// Today's date in the local time zone (or `GAHSHOMAR_TODAY`).
pub fn today() -> Day {
    if let Some(d) = std::env::var("GAHSHOMAR_TODAY").ok().and_then(|s| Day::parse_iso(&s).ok()) {
        return d;
    }
    let now = now().date();
    // A clock set centuries wrong, outside the days the core has, shows 1970-01-01 as a clock without a battery does.
    Day::from_gregorian(now.year() as i32, now.month() as u8, now.day() as u8)
        .or_else(|_| Day::from_unix_days(0))
        .unwrap_or(Day::MIN)
}

/// Seconds until the next local midnight (at least 1), to wake up when the date changes.
pub fn seconds_to_midnight() -> u64 {
    let now = now();
    // One second into the next day, so that the date has changed for certain on waking.
    match now.tomorrow().and_then(|t| t.start_of_day()) {
        Ok(next) => (now.duration_until(&next).as_secs() + 1).max(1) as u64,
        Err(_) => 3600,
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_flatpak_follows_the_zone_of_the_computer() {
        let root = tempfile::tempdir().unwrap();
        let zone = || flatpak_zone(root.path()).map(|z| z.iana_name().unwrap().to_string());
        let file = root.path().join("run/host/monitor/timezone");
        std::fs::create_dir_all(file.parent().unwrap()).unwrap();
        std::fs::write(&file, "Asia/Tehran\n").unwrap();
        assert_eq!(zone(), None, "not in a Flatpak");
        std::fs::write(root.path().join(".flatpak-info"), "").unwrap();
        assert_eq!(zone().as_deref(), Some("Asia/Tehran"));
        std::fs::write(&file, "Pacific/Honolulu\n").unwrap();
        assert_eq!(zone().as_deref(), Some("Pacific/Honolulu"));
        // No such zone, or no file: as outside a Flatpak.
        std::fs::write(&file, "Nowhere/At_all\n").unwrap();
        assert_eq!(zone(), None);
        std::fs::remove_file(&file).unwrap();
        assert_eq!(zone(), None);
    }
}
