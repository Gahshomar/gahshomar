//! The one QObject QML talks to. Everything on screen is `view` (JSON from the model); user
//! actions go in through `act`. Dialogs ask for their own data (`editor`, `exportInfo`, …).

#[cxx_qt::bridge]
pub mod qobject {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
        include!("cxx-qt-lib/qurl.h");
        type QUrl = cxx_qt_lib::QUrl;
    }

    extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        #[qproperty(QString, view)]
        #[qproperty(QString, tour)]
        type Backend = super::BackendRust;
    }

    extern "RustQt" {
        /// Does a user action (see the model's `App::act`); returns its JSON result.
        #[qinvokable]
        fn act(self: Pin<&mut Backend>, name: &QString, arg: &QString) -> QString;
        /// Called every few seconds: a new day, or events/settings changed by the GTK app.
        #[qinvokable]
        fn tick(self: Pin<&mut Backend>);
        #[qinvokable]
        fn editor(self: &Backend, id: &QString) -> QString;
        #[qinvokable]
        fn editor_check(self: &Backend, draft: &QString) -> QString;
        #[qinvokable]
        fn export_info(self: &Backend) -> QString;
        #[qinvokable]
        fn export_summary(self: &Backend, arg: &QString) -> QString;
        /// Writes the .ics file; returns "" or the error message.
        #[qinvokable]
        fn export_save(self: &Backend, url: &QUrl, arg: &QString) -> QString;
        #[qinvokable]
        fn backup_save(self: &Backend, url: &QUrl) -> QString;
        /// Returns the result JSON ({ok, msg}).
        #[qinvokable]
        fn backup_restore(self: Pin<&mut Backend>, url: &QUrl) -> QString;
        /// The UI test driver to run, or "" (GAHSHOMAR_DRIVE).
        #[qinvokable]
        fn drive_script(self: &Backend) -> QString;
        /// Saves a window grab for the test driver.
        #[qinvokable]
        fn log(self: &Backend, line: &QString);
    }
}

use core::pin::Pin;
use cxx_qt::CxxQtType;
use cxx_qt_lib::{QByteArray, QDateTime, QString, QTimeZone, QUrl};
use gahshomar_core::Day;
use gahshomar_kde_model::{store::Store, App};
use serde_json::Value;

extern "C" {
    fn gahshomar_kde_set_rtl(rtl: bool);
}

pub struct BackendRust {
    app: App,
    view: QString,
    tour: QString,
    rtl: Option<bool>,
}

/// Today on this computer's clock and time zone, unless GAHSHOMAR_TODAY fixes it (tests,
/// screenshots).
pub fn today() -> Day {
    if let Some(d) = std::env::var("GAHSHOMAR_TODAY").ok().and_then(|s| Day::parse_iso(&s).ok()) {
        return d;
    }
    if let Some(d) = flatpak_today() {
        return d;
    }
    let n = chrono::Local::now().date_naive();
    let s = n.format("%Y-%m-%d").to_string();
    Day::parse_iso(&s).expect("today's date")
}

/// Today in the computer's time zone as Flatpak tells it to a running app: in there /etc/localtime stays what it was
/// when the app started. None outside a Flatpak. linux/common/src/clock.rs does the same.
fn flatpak_today() -> Option<Day> {
    if std::env::var_os("TZ").is_some() || !std::path::Path::new("/.flatpak-info").exists() {
        return None;
    }
    let name = std::fs::read_to_string("/run/host/monitor/timezone").ok()?;
    let zone = QTimeZone::from_iana(&QByteArray::from(name.trim()));
    let zone = zone.as_ref().filter(|z| z.is_valid())?;
    let d = QDateTime::current_date_time_utc().to_time_zone(zone).date();
    Day::from_gregorian(d.year(), d.month() as u8, d.day() as u8).ok()
}

pub fn locale() -> String {
    ["LC_ALL", "LC_MESSAGES", "LANG", "LANGUAGE"]
        .iter()
        .find_map(|k| std::env::var(k).ok().filter(|v| !v.is_empty() && v != "C" && v != "POSIX"))
        .unwrap_or_default()
}

impl Default for BackendRust {
    fn default() -> Self {
        let app = App::open(Store::from_env(), today(), &locale());
        let mut b = BackendRust { app, view: QString::default(), tour: QString::default(), rtl: None };
        (b.view, b.tour) = b.render();
        b.sync_direction();
        b
    }
}

fn url_path(url: &QUrl) -> Option<std::path::PathBuf> {
    let s = String::from(&url.to_local_file()?);
    (!s.is_empty()).then(|| s.into())
}

fn parse(s: &QString) -> Value {
    serde_json::from_str(&String::from(s)).unwrap_or_else(|_| Value::String(String::from(s)))
}

impl BackendRust {
    /// The view and tour as they are now. The property setters compare with the stored value,
    /// so the new text must not be stored here first (that would swallow the change signal).
    fn render(&self) -> (QString, QString) {
        (QString::from(&self.app.view().to_string()), QString::from(&self.app.tour().to_string()))
    }

    fn sync_direction(&mut self) {
        let rtl = self.app.prefs.lang == gahshomar_core::Lang::Fa;
        if self.rtl != Some(rtl) {
            self.rtl = Some(rtl);
            // SAFETY: plain C function, called on the GUI thread.
            unsafe { gahshomar_kde_set_rtl(rtl) };
        }
    }
}

impl qobject::Backend {
    fn publish(mut self: Pin<&mut Self>) {
        let (view, tour) = {
            let mut r = self.as_mut().rust_mut();
            r.sync_direction();
            r.render()
        };
        self.as_mut().set_view(view);
        self.as_mut().set_tour(tour);
    }

    fn act(mut self: Pin<&mut Self>, name: &QString, arg: &QString) -> QString {
        let res = self.as_mut().rust_mut().app.act(&String::from(name), &parse(arg));
        self.publish();
        QString::from(&res.to_string())
    }

    fn tick(mut self: Pin<&mut Self>) {
        let changed = {
            let mut r = self.as_mut().rust_mut();
            let a = r.app.set_today(today());
            let b = r.app.reload_if_changed();
            a || b
        };
        if changed {
            self.publish();
        }
    }

    fn editor(&self, id: &QString) -> QString {
        QString::from(&self.rust().app.editor(&String::from(id)).to_string())
    }

    fn editor_check(&self, draft: &QString) -> QString {
        QString::from(&self.rust().app.editor_check(&parse(draft)).to_string())
    }

    fn export_info(&self) -> QString {
        QString::from(&self.rust().app.export_info().to_string())
    }

    fn export_summary(&self, arg: &QString) -> QString {
        QString::from(&self.rust().app.export_summary(&parse(arg)))
    }

    fn export_save(&self, url: &QUrl, arg: &QString) -> QString {
        let app = &self.rust().app;
        let fail = QString::from(&app.fmt().t("xFail"));
        let stamp = chrono::Utc::now().format("%Y%m%dT%H%M%SZ").to_string();
        match (url_path(url), app.export_text(&parse(arg), &stamp)) {
            (Some(p), Some(text)) => match gahshomar_kde_model::store::write_atomic(&p, text.as_bytes()) {
                Ok(()) => QString::default(),
                Err(_) => fail,
            },
            _ => fail,
        }
    }

    fn backup_save(&self, url: &QUrl) -> QString {
        let app = &self.rust().app;
        match url_path(url).map(|p| gahshomar_kde_model::store::write_atomic(&p, app.backup_text().as_bytes())) {
            Some(Ok(())) => QString::default(),
            _ => QString::from(&app.fmt().t("xFail")),
        }
    }

    fn backup_restore(mut self: Pin<&mut Self>, url: &QUrl) -> QString {
        let text = url_path(url).and_then(|p| std::fs::read_to_string(p).ok()).unwrap_or_default();
        let res = self.as_mut().rust_mut().app.restore(&text);
        self.publish();
        QString::from(&res.to_string())
    }

    fn drive_script(&self) -> QString {
        QString::from(&std::env::var("GAHSHOMAR_DRIVE").unwrap_or_default())
    }

    fn log(&self, line: &QString) {
        eprintln!("[drive] {}", String::from(line));
    }
}
