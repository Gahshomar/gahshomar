//! # gahshomar-mcp
//!
//! Gahshomar's local [Model Context Protocol](https://modelcontextprotocol.io)
//! server, on standard input and output. AI assistants on the user's computer
//! (Claude Desktop, Claude Code, editors, the Linux desktop) get the same
//! operations as the OS assistants: convert a date between the Persian and
//! Gregorian calendars, count and add days, find the next return of a yearly
//! date, list the cultural occasions and what is coming up, and write an .ics
//! file. Everything is the shared core (`gahshomar-core`) and stays offline.
//!
//! Run it with `gahshomar mcp` (the Linux command) or the `gahshomar-mcp` binary.

mod server;
mod today;

use std::path::PathBuf;

use gahshomar_core::MonthNames;

pub use server::{Events, Gahshomar};

/// Serves MCP on standard input and output until the client hangs up.
///
/// `events` is the user's events file (a Gahshomar backup or event list), read
/// on every call and never written. Without it, the Linux app's file
/// (`$XDG_DATA_HOME/gahshomar/events.json`) is used when it exists.
pub fn serve_stdio(events: Option<PathBuf>, month_names: MonthNames) -> Result<(), Box<dyn std::error::Error>> {
    server::serve(events.or_else(default_events_file).map(Events::File), month_names)
}

/// Like [`serve_stdio`], with the events from any source (the command line on
/// macOS and Windows reads what the Mac or Windows app saved).
pub fn serve_stdio_with(events: Option<Events>, month_names: MonthNames) -> Result<(), Box<dyn std::error::Error>> {
    server::serve(events, month_names)
}

/// `$XDG_DATA_HOME/gahshomar/events.json` (or `~/.local/share/...`), when it exists.
pub fn default_events_file() -> Option<PathBuf> {
    let base = std::env::var_os("XDG_DATA_HOME")
        .filter(|v| !v.is_empty())
        .map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".local/share")))?;
    let file = base.join("gahshomar").join("events.json");
    file.is_file().then_some(file)
}
