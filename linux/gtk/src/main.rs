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
mod room;
mod side;
mod testing;
mod tour;
mod ui;

use adw::prelude::*;

pub const APP_ID: &str = "org.gahshomar.Gahshomar";

fn main() -> gtk::glib::ExitCode {
    // Persian is the only Arabic-script language here. Without this, Pango on a desktop in
    // another language may pick a font's Arabic digit shapes, where ۴ looks like ۳.
    if std::env::var_os("PANGO_LANGUAGE").is_none() {
        std::env::set_var("PANGO_LANGUAGE", "fa");
    }
    let app = adw::Application::builder()
        .application_id(APP_ID)
        .flags(gtk::gio::ApplicationFlags::HANDLES_COMMAND_LINE)
        .build();
    app.connect_startup(|_| ui::load_css());
    // Started by D-Bus activation (the desktop's launcher) or `gapplication launch`.
    app.connect_activate(|app| ui::present(app, None));
    app.connect_command_line(|app, cmd| {
        // An optional YYYY-MM-DD argument opens the app on that day (`gahshomar open 2027-03-21`);
        // --new and --settings open the new-event dialog or the settings (the launcher's actions).
        let args: Vec<String> = cmd.arguments().iter().skip(1).filter_map(|a| a.to_str().map(String::from)).collect();
        let day = args.iter().find_map(|a| gahshomar_core::Day::parse_iso(a).ok());
        ui::present(app, day);
        for (flag, action) in [("--new", "new-event"), ("--settings", "preferences")] {
            if args.iter().any(|a| a == flag) {
                app.activate_action(action, None);
            }
        }
        gtk::glib::ExitCode::SUCCESS
    });
    app.run()
}
