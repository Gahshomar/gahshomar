//! The COSMIC panel applet: today's Persian date, and the month in a popup.
mod applet;
mod service;

fn main() -> cosmic::iced::Result {
    cosmic::applet::run::<applet::Applet>(())
}
