//! The app's state: settings, events, today, the selected day, the month on
//! screen and the pinned dates. Widgets only read it; every change goes
//! through `Ui::act`, which saves and redraws.

use gahshomar_core::{CalendarKind, Day, EventBook, Month};
use gahshomar_linux::view::Ctx;
use gahshomar_linux::{clock, Prefs, Store};

pub struct St {
    pub store: Store,
    pub prefs: Prefs,
    pub book: EventBook,
    pub today: Day,
    pub sel: Day,
    pub view: Month,
    /// Pinned dates, in the user's order. Kept for this run only, like the web app.
    pub pins: Vec<Day>,
    /// What is on disk, so `save` writes only what changed (each write wakes the
    /// panels through the D-Bus service).
    saved: std::cell::RefCell<(String, String)>,
}

impl St {
    pub fn load(open_on: Option<Day>) -> Self {
        let store = Store::new();
        let today = clock::today();
        let l = store.load(today);
        let sel = open_on.unwrap_or(today);
        let view = Month::containing(l.prefs.cal, sel)
            .unwrap_or_else(|_| Month::containing(CalendarKind::Persian, today).unwrap());
        // Start with today and next Nowruz pinned, to show what the table is for.
        let nowruz = Day::from_persian(today.persian().year + 1, 1, 1).ok();
        let pins = std::iter::once(today).chain(nowruz).collect();
        let saved = std::cell::RefCell::new((String::new(), String::new()));
        let st = St { store, prefs: l.prefs, book: l.book, today, sel, view, pins, saved };
        // A first start writes nothing until something changes; later starts know the files.
        if !l.first_run {
            *st.saved.borrow_mut() = (st.book.to_backup_json(), st.prefs.to_json());
        }
        st
    }

    pub fn ctx(&self) -> Ctx {
        Ctx::new(&self.prefs)
    }

    pub fn cal(&self) -> CalendarKind {
        self.prefs.cal
    }

    /// Writes the events and the settings, each only when it changed.
    pub fn save(&self) {
        let (book, prefs) = (self.book.to_backup_json(), self.prefs.to_json());
        let mut saved = self.saved.borrow_mut();
        if book != saved.0 {
            match self.store.save_book(&self.book) {
                Ok(()) => saved.0 = book,
                Err(e) => eprintln!("gahshomar: could not save events: {e}"),
            }
        }
        if prefs != saved.1 {
            match self.store.save_prefs(&self.prefs) {
                Ok(()) => saved.1 = prefs,
                Err(e) => eprintln!("gahshomar: could not save settings: {e}"),
            }
        }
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
