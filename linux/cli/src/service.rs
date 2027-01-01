//! The D-Bus service `org.gahshomar.Gahshomar.Service` on the session bus.
//!
//! D-Bus starts it on demand (`share/dbus-1/services/org.gahshomar.Gahshomar.Service.service`).
//! The GNOME Shell extension and the Plasma applet ask it for today, a month,
//! a day and what is coming up; every answer is JSON (see `gahshomar_linux::view`).
//! It tells them when the date changes (`DayChanged`, also after a resume or a
//! time-zone change) and when events or settings change (`EventsChanged`; `SettingsChanged`
//! too when a setting of `Settings` is another). The extension, which cannot read the
//! settings file of an app that is a Flatpak, follows the settings through these.
//! The same process answers GNOME's Activities search (`search_provider.rs`).
//! The interface is described in `linux/dbus/org.gahshomar.Gahshomar.Service1.xml`.

use std::sync::{Arc, Mutex};
use std::time::{Duration, SystemTime};

use gahshomar_core::{CalendarKind, Day, EventBook, Lang, Month};
use gahshomar_linux::view::{coming_up, day_view, labels_view, month_view, settings_view, today_view, Ctx};
use gahshomar_linux::{clock, Prefs, Store};
use zbus::object_server::SignalEmitter;
use zbus::{connection, fdo, interface};

pub const BUS_NAME: &str = "org.gahshomar.Gahshomar.Service";
pub const OBJECT_PATH: &str = "/org/gahshomar/Gahshomar/Service";

pub struct State {
    store: Store,
    prefs: Prefs,
    pub book: EventBook,
    pub today: Day,
    stamps: (Option<SystemTime>, Option<SystemTime>),
}

impl State {
    fn load(store: Store) -> Self {
        let today = clock::today();
        let (prefs, _) = store.load_prefs();
        let book = store.load_book(today, false);
        let stamps = stamps(&store);
        State { store, prefs, book, today, stamps }
    }
    pub fn ctx(&self, lang: &str) -> Ctx {
        let l = match lang {
            "fa" => Some(Lang::Fa),
            "en" => Some(Lang::En),
            _ => None,
        };
        Ctx::new(&self.prefs).with_lang(l)
    }
}

fn stamps(store: &Store) -> (Option<SystemTime>, Option<SystemTime>) {
    let m = |p: &std::path::Path| std::fs::metadata(p).and_then(|m| m.modified()).ok();
    (m(&store.events_path), m(&store.prefs_path))
}

pub struct Service {
    state: Arc<Mutex<State>>,
}

fn bad(msg: &str) -> fdo::Error {
    fdo::Error::InvalidArgs(msg.into())
}

fn cal_of(s: &str) -> fdo::Result<CalendarKind> {
    match s {
        "persian" | "" => Ok(CalendarKind::Persian),
        "gregorian" => Ok(CalendarKind::Gregorian),
        _ => Err(bad("calendar is \"persian\" or \"gregorian\"")),
    }
}

fn json<T: serde::Serialize>(v: &T) -> String {
    serde_json::to_string(v).unwrap_or_default()
}

/// What `gahshomar open` is given for `OpenApp`'s argument.
fn open_args(what: &str) -> Vec<&str> {
    let is_day = |s: &str| Day::parse_iso(s).is_ok();
    match what.strip_prefix("--new=") {
        Some(day) if is_day(day) => vec![day, "--new"],
        Some(_) => vec!["--new"],
        None if matches!(what, "--new" | "--settings") || is_day(what) => vec![what],
        None => vec![],
    }
}

#[interface(name = "org.gahshomar.Gahshomar.Service1")]
impl Service {
    /// Today: {iso, persian, gregorian, text (the panel label), month, day, weekday, long, other}.
    async fn today(&self, lang: &str) -> String {
        let s = self.state.lock().unwrap();
        json(&today_view(&s.ctx(lang), s.today))
    }

    /// The words around the data, for a panel applet: {lang, rtl, app, today, persian, comingUp, openApp, ...}.
    async fn labels(&self, lang: &str) -> String {
        json(&labels_view(&self.state.lock().unwrap().ctx(lang)))
    }

    /// A month of `calendar` ("persian" or "gregorian"), laid out in weeks.
    async fn month_grid(&self, calendar: &str, year: i32, month: u8, lang: &str) -> fdo::Result<String> {
        let s = self.state.lock().unwrap();
        let m = Month::new(cal_of(calendar)?, year, month).map_err(|e| bad(e.code()))?;
        Ok(json(&month_view(&s.ctx(lang), &s.book, m, s.today)))
    }

    /// One day (YYYY-MM-DD), its dates and items, in `calendar`'s wording.
    async fn day(&self, iso: &str, calendar: &str, lang: &str) -> fdo::Result<String> {
        let s = self.state.lock().unwrap();
        let d = Day::parse_iso(iso).map_err(|e| bad(e.code()))?;
        Ok(json(&day_view(&s.ctx(lang), &s.book, d, cal_of(calendar)?, s.today)))
    }

    /// What comes from today within `days` days (at most 366), each item once.
    async fn coming_up(&self, days: u32, lang: &str) -> String {
        let s = self.state.lock().unwrap();
        json(&coming_up(&s.ctx(lang), &s.book, s.today, days.min(366), CalendarKind::Persian, s.today))
    }

    /// The settings a top bar or panel follows, as `prefs.json` names them: {lang, calendar, weekStart, monthNames, occasions, panelStyle}.
    async fn settings(&self) -> String {
        // Read from the file at each call: a caller that also watches the file itself (the GNOME
        // extension, when the app is no Flatpak) must never get an older answer than the file's.
        let (prefs, _) = self.state.lock().unwrap().store.load_prefs();
        json(&settings_view(&prefs))
    }

    /// Opens the app: on a day when `what` is a date (YYYY-MM-DD), on a new event or the settings when it is that option of `gahshomar open` (new=YYYY-MM-DD: an event on that day), else on today.
    // No two dashes in a row above: zbus publishes these lines as XML comments, where they are an
    // error, and Plasma then finds no argument to send.
    async fn open_app(&self, what: &str) -> fdo::Result<()> {
        crate::tray::open(&open_args(what)).map_err(|e| fdo::Error::Failed(e.to_string()))
    }

    /// The saved language ("fa" or "en").
    #[zbus(property)]
    async fn lang(&self) -> String {
        match self.state.lock().unwrap().prefs.lang {
            Lang::Fa => "fa".into(),
            Lang::En => "en".into(),
        }
    }

    /// Today's date, ISO.
    #[zbus(property)]
    async fn today_iso(&self) -> String {
        self.state.lock().unwrap().today.to_iso()
    }

    #[zbus(signal)]
    async fn day_changed(emitter: &SignalEmitter<'_>, iso: &str) -> zbus::Result<()>;

    #[zbus(signal)]
    async fn events_changed(emitter: &SignalEmitter<'_>) -> zbus::Result<()>;

    /// A setting of `Settings` changed.
    #[zbus(signal)]
    async fn settings_changed(emitter: &SignalEmitter<'_>) -> zbus::Result<()>;
}

pub fn run() -> i32 {
    match async_io::block_on(serve()) {
        Ok(()) => 0,
        Err(e) => {
            eprintln!("gahshomar service: {e}");
            1
        }
    }
}

async fn serve() -> zbus::Result<()> {
    let state = Arc::new(Mutex::new(State::load(Store::new())));
    let conn = connection::Builder::session()?
        .serve_at(OBJECT_PATH, Service { state: state.clone() })?
        .serve_at(crate::search_provider::OBJECT_PATH, crate::search_provider::SearchProvider::new(state.clone()))?
        .name(BUS_NAME)?
        .build()
        .await?;
    let iface = conn.object_server().interface::<_, Service>(OBJECT_PATH).await?;
    // Every two seconds: has the date changed (midnight, resume, time zone), or has
    // another program changed the events or settings?
    loop {
        async_io::Timer::after(Duration::from_secs(2)).await;
        let (day, files, settings) = {
            let mut s = state.lock().unwrap();
            let today = clock::today();
            let day = (today != s.today).then(|| {
                s.today = today;
                today
            });
            let now = stamps(&s.store);
            let files = now != s.stamps;
            let mut settings = false;
            if files {
                let store = s.store.clone();
                let (prefs, _) = store.load_prefs();
                s.book = store.load_book(today, false);
                settings = settings_view(&prefs) != settings_view(&s.prefs);
                s.prefs = prefs;
                s.stamps = now;
            }
            (day, files, settings)
        };
        let em = iface.signal_emitter();
        if let Some(d) = day {
            Service::day_changed(em, &d.to_iso()).await?;
            iface.get().await.today_iso_changed(em).await?;
        }
        if files {
            Service::events_changed(em).await?;
            iface.get().await.lang_changed(em).await?;
        }
        if settings {
            Service::settings_changed(em).await?;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::open_args;

    /// The Plasma applet opens every part of the app through `OpenApp`.
    #[test]
    fn open_app_arguments() {
        assert_eq!(open_args("2026-12-21"), ["2026-12-21"]);
        assert_eq!(open_args("--new=2026-12-21"), ["2026-12-21", "--new"]);
        assert_eq!(open_args("--new"), ["--new"]);
        assert_eq!(open_args("--settings"), ["--settings"]);
        assert_eq!(open_args("--new=soon"), ["--new"]);
        // Anything else opens the app plainly; nothing unknown reaches the command line.
        for other in ["", "today", "--help", "2026-02-30"] {
            assert!(open_args(other).is_empty(), "{other}");
        }
    }
}
