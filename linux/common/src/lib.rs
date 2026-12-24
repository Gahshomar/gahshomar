//! # gahshomar-linux
//!
//! What every Linux part of Gahshomar shares: the GTK app (`gahshomar-gtk`), the
//! command line and its background service (`gahshomar`), and through the
//! service the GNOME Shell extension and the Plasma applet.
//!
//! - [`store`]: where events and settings live on disk, read and written atomically.
//! - [`prefs`]: the settings and the language a first start picks from the locale.
//! - [`i18n`]: interface strings, worded like the web app.
//! - [`view`]: what each surface shows (today, a month, a day, what is coming up),
//!   as plain data that is also the JSON of the D-Bus service.
//! - [`panel`]: the one-line date for bars and panels, in their formats.
//! - [`search`]: what a desktop's search finds.
//! - [`native`]: what the Mac and Windows apps saved, for the command line there.
//! - [`clock`]: today in the local time zone. Only this module reads the clock.

pub mod clock;
pub mod i18n;
pub mod native;
pub mod panel;
pub mod prefs;
pub mod search;
pub mod store;
pub mod view;

pub use prefs::Prefs;
pub use store::Store;

/// The colour of the user's own events (dots, bars). GNOME palette orange 4.
pub const EVENT_COLOR: &str = "#e66100";
/// The colour of cultural occasions. GNOME palette purple 3.
pub const OCCASION_COLOR: &str = "#9141ac";
