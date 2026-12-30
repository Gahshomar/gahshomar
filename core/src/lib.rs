//! # gahshomar-core
//!
//! The shared, offline core of Gahshomar: a companion to the user's own calendar
//! for the Persian (شمسی) and Gregorian calendars. Every app (the web app on
//! gahshomar.org through WebAssembly, and the native apps) uses this crate for:
//!
//! - [`day`]: days, conversion between the two calendars, weekdays and day maths.
//!   The calendar arithmetic is ICU4X's (`icu_calendar`). It also says which
//!   days the core covers and how far the Persian dates are known.
//! - [`month`]: months, month navigation and the month grid.
//! - [`occasions`]: the built-in Persian cultural occasions (no public holidays).
//! - [`events`]: personal yearly events on Persian (or Gregorian) dates, the
//!   event book, what falls on which day, and JSON backup and restore.
//! - [`pins`]: the pinned-dates table and its day counts.
//! - [`ics`]: one-time .ics export with reminders.
//! - [`format`]: month and weekday names (Iranian and Afghan sets), digits, and
//!   the few phrases the core writes itself.
//! - [`typed`]: dates as people type them into a search or give to an assistant.
//!
//! The core never reads the clock or the time zone: callers pass "today".

pub mod day;
pub mod events;
pub mod format;
pub mod ics;
pub mod month;
pub mod occasions;
pub mod pins;
pub mod typed;

pub use day::{CalendarKind, Day, Weekday, Ymd};
pub use events::{EventBook, EventProblem, Filter, Item, ItemKind, Occurrence, YearlyEvent};
pub use format::{DateStyle, Lang, MonthNames};
pub use ics::{calendar_dates, export_ics, CalendarDate, IcsExport, IcsOptions};
pub use month::{GridDay, Month, MonthGrid};
pub use occasions::Occasion;
pub use pins::PinRow;

/// What can go wrong in the core.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Error {
    /// The date does not exist (such as 31 Mehr or 30 Esfand in a common year,
    /// or 31 Farvardin 1290, when Farvardin had 30 days).
    InvalidDate,
    /// The day, month or year is outside the supported range: 1 Farvardin 1178
    /// (1799-03-21) to the last day of 3000 AP (3622-03-20). See [`day`].
    OutOfRange,
    /// The text is not an ISO 8601 date (`YYYY-MM-DD`).
    BadIsoDate,
    /// The text is not JSON.
    BadJson,
    /// The JSON is not a Gahshomar backup or event list.
    NotABackup,
    /// An event in the JSON is malformed (nothing was read or added).
    BadEvent,
}

impl Error {
    /// A stable code for the error, for apps to map to their own messages.
    pub fn code(self) -> &'static str {
        match self {
            Error::InvalidDate => "invalidDate",
            Error::OutOfRange => "outOfRange",
            Error::BadIsoDate => "badIsoDate",
            Error::BadJson => "badJson",
            Error::NotABackup => "notABackup",
            Error::BadEvent => "badEvent",
        }
    }
}

impl core::fmt::Display for Error {
    fn fmt(&self, f: &mut core::fmt::Formatter<'_>) -> core::fmt::Result {
        f.write_str(self.code())
    }
}

impl std::error::Error for Error {}
