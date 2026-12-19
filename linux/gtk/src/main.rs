//! Gahshomar for GTK desktops (GNOME, Phosh, Xfce, Cinnamon, Budgie, MATE...).
//!
//! The window follows the mockups on the design canvas (Linux page): on a
//! phone, Calendar and Pinned views with a bottom switcher; from 860 sp the
//! month and pinned dates beside a side column for the selected day; from
//! 1440 sp three panes. Stock libadwaita widgets and the system accent only:
//! Gahshomar has no colours, fonts or branding of its own.

mod app;
mod dialogs;
mod grid;
mod pins;
mod side;
mod testing;
mod tour;
mod ui;

use adw::prelude::*;

pub const APP_ID: &str = "org.gahshomar.Gahshomar";

fn main() -> gtk::glib::ExitCode {
    let app = adw::Application::builder()
        .application_id(APP_ID)
        .flags(gtk::gio::ApplicationFlags::HANDLES_COMMAND_LINE)
        .build();
    app.connect_startup(|_| ui::load_css());
    // Started by D-Bus activation (the desktop's launcher) or `gapplication launch`.
    app.connect_activate(|app| ui::present(app, None));
    app.connect_command_line(|app, cmd| {
        // An optional YYYY-MM-DD argument opens the app on that day (`gahshomar open 2027-03-21`).
        let day = cmd
            .arguments()
            .iter()
            .skip(1)
            .filter_map(|a| a.to_str())
            .find_map(|a| gahshomar_core::Day::parse_iso(a).ok());
        ui::present(app, day);
        gtk::glib::ExitCode::SUCCESS
    });
    app.run()
}
