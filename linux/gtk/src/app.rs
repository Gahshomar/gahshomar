//! The app's state: settings, events, today, the selected day, the month on
//! screen and the pinned dates. Widgets only read it; every change goes
//! through `Ui::act`, which saves and redraws.

use gahshomar_core::{CalendarKind, Day, EventBook, Month};
use gahshomar_linux::store::pins_to_json;
use gahshomar_linux::view::Ctx;
use gahshomar_linux::{clock, Prefs, Store};

pub struct St {
    pub store: Store,
    pub prefs: Prefs,
    pub book: EventBook,
    pub today: Day,
    pub sel: Day,
    pub view: Month,
    /// Pinned dates, in the user's order.
    pub pins: Vec<Day>,
    /// What is on disk, so `save` writes only what changed (events and settings wake
    /// the panels through the D-Bus service).
    saved: std::cell::RefCell<Saved>,
}

/// The text of each file, as last read or written (empty: not there yet).
#[derive(Default)]
struct Saved {
    book: String,
    prefs: String,
    pins: String,
}

impl St {
    pub fn load(open_on: Option<Day>) -> Self {
        let store = Store::new();
        let today = clock::today();
        let l = store.load(today);
        let sel = open_on.unwrap_or(today);
        let view = Month::containing(l.prefs.cal, sel)
            .unwrap_or_else(|_| Month::containing(CalendarKind::Persian, today).unwrap());
        let mut saved = Saved::default();
        // A first start writes nothing until something changes; later starts know the files.
        if !l.first_run {
            (saved.book, saved.prefs) = (l.book.to_backup_json(), l.prefs.to_json());
        }
        if l.pins_saved {
            saved.pins = pins_to_json(&l.pins);
        }
        St { store, prefs: l.prefs, book: l.book, today, sel, view, pins: l.pins, saved: saved.into() }
    }

    pub fn ctx(&self) -> Ctx {
        Ctx::new(&self.prefs)
    }

    pub fn cal(&self) -> CalendarKind {
        self.prefs.cal
    }

    /// Writes the events, the settings and the pinned dates, each only when it changed.
    pub fn save(&self) {
        let mut saved = self.saved.borrow_mut();
        let Saved { book, prefs, pins } = &mut *saved;
        let write = |old: &mut String, new: String, what: &str, save: &dyn Fn() -> std::io::Result<()>| {
            if *old != new {
                match save() {
                    Ok(()) => *old = new,
                    Err(e) => eprintln!("gahshomar: could not save {what}: {e}"),
                }
            }
        };
        write(book, self.book.to_backup_json(), "events", &|| self.store.save_book(&self.book));
        write(prefs, self.prefs.to_json(), "settings", &|| self.store.save_prefs(&self.prefs));
        write(pins, pins_to_json(&self.pins), "pinned dates", &|| self.store.save_pins(&self.pins));
    }

    /// Selects a day and shows its month.
    pub fn select(&mut self, d: Day) {
        self.sel = d;
        if let Ok(m) = Month::containing(self.cal(), d) {
            self.view = m;
        }
    }

    pub fn set_cal(&mut self, c: CalendarKind) {
        self.prefs.cal = c;
        if let Ok(m) = Month::containing(c, self.sel) {
            self.view = m;
        }
    }

    /// Shows another month and keeps the selection on the same day of month there.
    pub fn show_month(&mut self, m: Month) {
        let dom = self.sel.ymd(m.calendar).day;
        self.view = m;
        self.sel = m.clamp_day(dom);
    }

    pub fn toggle_pin(&mut self, d: Day) {
        gahshomar_core::pins::toggle_pin(&mut self.pins, d);
    }
}
