//! `gahshomar`: today's Persian date, the month and what is coming up in a
//! terminal; the date for panels and bars; the D-Bus service behind the GNOME
//! Shell extension and the Plasma applet; and the launcher of the app.
//!
//! The same command runs on macOS and Windows, where it reads the events saved
//! in the Mac or Windows app. The service and the tray icon are Linux only.

#[cfg(target_os = "linux")]
mod applet;
#[cfg(target_os = "linux")]
mod search_provider;
#[cfg(target_os = "linux")]
mod service;
#[cfg(target_os = "linux")]
mod tray;
mod visual;
#[cfg(target_os = "linux")]
mod walker;

use std::io::IsTerminal;
#[cfg(not(windows))]
use std::process::Command;
#[cfg(target_os = "linux")]
use std::process::Stdio;

use clap::{Parser, Subcommand, ValueEnum};
use gahshomar_core::ics::{export_ics, IcsOptions, DEFAULT_EXPORT_YEARS};
use gahshomar_core::{CalendarKind, Day, Lang, Month};
use gahshomar_linux::panel::{coming_lines, month_text, render, PanelFormat, PanelStyle};
#[cfg(windows)]
use gahshomar_linux::search::parse_date;
use gahshomar_linux::view::{today_view, Ctx};
use gahshomar_linux::{clock, Store};

/// Set on a Windows console showing Persian: lines go out in display order (visual.rs).
static VISUAL: std::sync::atomic::AtomicBool = std::sync::atomic::AtomicBool::new(false);

// Every line this file prints goes through `emit`.
macro_rules! println {
    ($($t:tt)*) => {
        emit(&format!($($t)*))
    };
}

fn emit(text: &str) {
    use std::io::Write;
    let mut out = std::io::stdout().lock();
    if VISUAL.load(std::sync::atomic::Ordering::Relaxed) {
        for l in text.lines() {
            let _ = writeln!(out, "{}", visual::line(l));
        }
        if text.is_empty() {
            let _ = writeln!(out);
        }
    } else {
        let _ = writeln!(out, "{text}");
    }
    let _ = out.flush();
}

#[derive(Parser)]
#[command(name = "gahshomar", version, about = "Persian (شمسی) and Gregorian dates in the terminal and in panels", long_about = None)]
struct Cli {
    /// Language of the output (default: the one chosen in the app, or the desktop's)
    #[arg(long, global = true, value_enum)]
    lang: Option<LangArg>,
    #[command(subcommand)]
    cmd: Option<Cmd>,
}

#[derive(Clone, Copy, ValueEnum)]
enum LangArg {
    Fa,
    En,
}

#[derive(Clone, Copy, ValueEnum)]
enum CalArg {
    Persian,
    Gregorian,
}

#[derive(Clone, Copy, ValueEnum)]
enum FormatArg {
    /// The date alone (Polybar, swaybar, i3status, LXQt Custom Command)
    Text,
    /// Waybar custom module JSON with a tooltip
    #[cfg(target_os = "linux")]
    Waybar,
    /// Xfce Generic Monitor (genmon)
    #[cfg(target_os = "linux")]
    Genmon,
    /// i3blocks
    #[cfg(target_os = "linux")]
    I3blocks,
    /// Today as JSON, for scripts
    Json,
}

#[derive(Subcommand)]
enum Cmd {
    /// Today's date in both calendars (the default)
    Today,
    /// The month, with today marked
    Month {
        /// Year and month in the chosen calendar (default: this month)
        year: Option<i32>,
        month: Option<u8>,
        #[arg(long, value_enum, default_value = "persian")]
        calendar: CalArg,
    },
    /// Your yearly events and the cultural occasions coming up
    Upcoming {
        #[arg(long, default_value_t = gahshomar_core::events::COMING_UP_DAYS)]
        days: u32,
    },
    /// A date in the other calendar: YYYY-MM-DD (years before 1799 are read as Persian; a date before 1304 comes with a note)
    Convert {
        date: String,
        /// Read the date in this calendar instead of guessing from the year
        #[arg(long, value_enum)]
        from: Option<CalArg>,
    },
    /// The date for a panel or bar
    Panel {
        #[arg(long, value_enum, default_value = "text")]
        format: FormatArg,
        /// short (27 Azar), date (27 Azar 1405), weekday or numeric (1405/09/27); default: the app's setting
        #[arg(long)]
        style: Option<String>,
        /// Keep running and print again only when the date changes (midnight, resume, time zone)
        #[arg(long)]
        watch: bool,
    },
    /// Your events as an .ics file for Google, GNOME, Apple or Outlook calendar
    Export {
        #[arg(long, default_value_t = DEFAULT_EXPORT_YEARS)]
        years: u32,
        #[arg(long)]
        no_reminders: bool,
        /// Write here instead of to standard output
        #[arg(short, long)]
        output: Option<std::path::PathBuf>,
    },
    /// Open the app (on a day, YYYY-MM-DD). On Linux: the Plasma app on KDE, the GTK app elsewhere
    Open {
        date: Option<String>,
        /// Open the new yearly event dialog
        #[arg(long)]
        new: bool,
        /// Open the settings
        #[arg(long)]
        settings: bool,
    },
    /// Find an event or occasion by name, or a date in the other calendar
    #[cfg(target_os = "linux")]
    Search {
        /// yalda, 1405/9/30, 2026-12-21, today; nothing lists today and what is coming up
        query: Vec<String>,
        /// The results for the Walker launcher, as linux/walker/gahshomar.lua reads them
        #[arg(long)]
        walker: bool,
    },
    /// Run the local MCP server on standard input and output, for AI assistants on this computer
    Mcp {
        /// Read the yearly events from this Gahshomar backup instead of the app's own events
        #[arg(long)]
        events: Option<std::path::PathBuf>,
    },
    /// Run the D-Bus service (started on demand by D-Bus; not for direct use)
    #[cfg(target_os = "linux")]
    Service,
    /// Answer a panel applet that can only start programs (Omarchy's shell; not for direct use)
    #[cfg(target_os = "linux")]
    #[command(hide = true)]
    Applet,
    /// Show today's date in the system tray (KDE, Waybar, Xfce, LXQt, Cinnamon...)
    #[cfg(target_os = "linux")]
    Tray,
}

fn lang_of(a: Option<LangArg>) -> Option<Lang> {
    a.map(|l| match l {
        LangArg::Fa => Lang::Fa,
        LangArg::En => Lang::En,
    })
}

fn cal_of(c: CalArg) -> CalendarKind {
    match c {
        CalArg::Persian => CalendarKind::Persian,
        CalArg::Gregorian => CalendarKind::Gregorian,
    }
}

/// What `convert` prints for a day: the day in both calendars, and for a day before 1304
/// the core's note that a document of the time may differ by a day.
fn converted(ctx: &Ctx, d: Day) -> Vec<String> {
    let mut lines: Vec<String> = [CalendarKind::Persian, CalendarKind::Gregorian]
        .iter()
        .map(|c| format!("{}  {}", ctx.weekday(d), ctx.long(d, *c)))
        .collect();
    lines.extend(gahshomar_core::format::date_note(d, ctx.lang).map(str::to_string));
    lines
}

/// What `convert` says about a real date outside the core's range. It names the calendar the
/// date was read in, because a year read in the other calendar than the one meant is the usual
/// reason (the year decides unless `--from` says), then the range in both calendars, and the
/// way to say the calendar.
fn outside_range(date: &str, read_as: CalendarKind) -> String {
    let persian = |d: Day| {
        let p = d.persian();
        format!("{}/{}/{}", p.year, p.month, p.day)
    };
    let calendar = match read_as {
        CalendarKind::Persian => "Persian",
        CalendarKind::Gregorian => "Gregorian",
    };
    format!(
        "gahshomar: {date}, read as a {calendar} date, is outside the days Gahshomar has: {} to {} \
         ({} to {} in the Persian calendar); --from persian or --from gregorian says which calendar a date is in",
        Day::MIN,
        Day::MAX,
        persian(Day::MIN),
        persian(Day::MAX),
    )
}

fn main() {
    let cli = Cli::parse();
    let lang = lang_of(cli.lang);
    let code = match cli.cmd.unwrap_or(Cmd::Today) {
        #[cfg(target_os = "linux")]
        Cmd::Service => service::run(),
        #[cfg(target_os = "linux")]
        Cmd::Applet => applet::run(),
        #[cfg(target_os = "linux")]
        Cmd::Tray => tray::run(),
        Cmd::Mcp { events } => {
            // the app's own events and month-name setting, from the same places as the app
            let store = Store::new();
            let (prefs, _) = store.load_prefs();
            let served = match events {
                Some(file) => gahshomar_mcp::serve_stdio(Some(file), prefs.month_names),
                // macOS and Windows: what the Mac or Windows app saved, read on every call.
                None if store.native => gahshomar_mcp::serve_stdio_with(
                    Some(gahshomar_mcp::Events::Load(std::sync::Arc::new(move || {
                        // An error, not an empty list: the assistant must not say there are no events.
                        match gahshomar_linux::native::problem() {
                            Some(why) => Err(why),
                            None => Ok(store.load_book(clock::today(), false)),
                        }
                    }))),
                    prefs.month_names,
                ),
                None => {
                    let file = store.events_path.is_file().then(|| store.events_path.clone());
                    gahshomar_mcp::serve_stdio(file, prefs.month_names)
                }
            };
            match served {
                Ok(()) => 0,
                Err(e) => {
                    eprintln!("gahshomar mcp: {e}");
                    1
                }
            }
        }
        Cmd::Open { date, new, settings } => {
            let flags = [new.then_some("--new"), settings.then_some("--settings")];
            open(date.as_deref(), &flags.into_iter().flatten().collect::<Vec<_>>())
        }
        cmd => {
            let store = Store::new();
            let today = clock::today();
            let (prefs, _) = store.load_prefs();
            let book = store.load_book(today, false);
            if store.native {
                if let Some(why) = gahshomar_linux::native::problem() {
                    eprintln!("gahshomar: {why}");
                }
            }
            let ctx = Ctx::new(&prefs).with_lang(lang);
            run(cmd, &ctx, lang, &book, today, &store)
        }
    };
    std::process::exit(code);
}

/// `lang`: the language asked for with --lang, if any.
fn run(cmd: Cmd, ctx: &Ctx, lang: Option<Lang>, book: &gahshomar_core::EventBook, today: Day, store: &Store) -> i32 {
    let tty = std::io::stdout().is_terminal() && console_colours();
    // The Windows console and Windows Terminal have no bidi: lines with Persian in them (the
    // Persian output, or Persian event titles in English output) are reordered here. Persian
    // output goes without styles (their escape codes would be reordered with the text); English
    // lines read left to right, so theirs stay in place.
    // GAHSHOMAR_BIDI_TERMINAL=1 leaves it to a terminal that does bidi itself.
    let visual = cfg!(windows) && tty && std::env::var("GAHSHOMAR_BIDI_TERMINAL").as_deref() != Ok("1");
    VISUAL.store(visual, std::sync::atomic::Ordering::Relaxed);
    let tty = tty && !(visual && ctx.lang == Lang::Fa);
    let bold = |s: &str| if tty { format!("\x1b[1m{s}\x1b[0m") } else { s.to_string() };
    match cmd {
        Cmd::Today => {
            let t = today_view(ctx, today);
            println!("{}", bold(&t.long));
            println!("{} {}", ctx.weekday(today), t.other);
            0
        }
        Cmd::Month { year, month, calendar } => {
            let cal = cal_of(calendar);
            let m = match (year, month) {
                (Some(y), Some(mo)) => Month::new(cal, y, mo),
                (Some(y), None) => Month::containing(cal, today).and_then(|m| m.with_year(y)),
                _ => Month::containing(cal, today),
            };
            match m {
                Ok(m) => {
                    let mark = |s: &str| format!("\x1b[7m{s}\x1b[0m");
                    println!("{}", month_text(ctx, book, m, today, if tty { Some(&mark) } else { None }));
                    0
                }
                Err(e) => {
                    eprintln!("gahshomar: {e}");
                    2
                }
            }
        }
        Cmd::Upcoming { days } => {
            let items: Vec<_> = coming_lines(ctx, book, today, days).into_iter().map(|(i, _)| i).collect();
            let cells = if visual { visual::cells_shown } else { visual::cells };
            let width =
                |f: fn(&gahshomar_linux::view::ItemView) -> &str| items.iter().map(|i| cells(f(i))).max().unwrap_or(0);
            let (w_in, w_date, w_title) = (width(|i| &i.in_text), width(|i| &i.date), width(|i| &i.title));
            let pad = |s: &str, w: usize| " ".repeat(w.saturating_sub(cells(s)));
            for i in &items {
                if ctx.lang == Lang::Fa {
                    // Terminals lay each line out left to right (as for the month): the columns
                    // go right to left, each field in a right-to-left isolate so "۳ روز دیگر"
                    // keeps its number first.
                    let rl = |s: &str| format!("\u{2067}{s}\u{2069}");
                    println!(
                        "{}{}  {}{}  {}{}",
                        pad(&i.title, w_title),
                        rl(&i.title),
                        pad(&i.date, w_date),
                        rl(&i.date),
                        pad(&i.in_text, w_in),
                        bold(&rl(&i.in_text))
                    );
                } else {
                    println!(
                        "{}{}  {}{}  {}",
                        bold(&i.in_text),
                        pad(&i.in_text, w_in),
                        i.date,
                        pad(&i.date, w_date),
                        i.title
                    );
                }
            }
            0
        }
        #[cfg(target_os = "linux")]
        Cmd::Search { query, walker } => {
            let query = query.join(" ");
            if walker {
                println!("{}", walker::results(ctx, book, today, &query));
                return 0;
            }
            for h in walker::hits(ctx, book, today, &query) {
                println!("{}{}{}", h.title, gahshomar_linux::i18n::strings(ctx.lang).sep(), h.short);
            }
            0
        }
        Cmd::Convert { date, from } => {
            let typed = gahshomar_core::typed::read_typed_date(&date, from.map(cal_of));
            match typed.map(|t| (t.day(), t.calendar)) {
                Some((Ok(d), _)) => {
                    println!("{}", converted(ctx, d).join("\n"));
                    0
                }
                // A real date the core has no answer for is said to be that, not mistyped.
                Some((Err(gahshomar_core::Error::OutOfRange), read_as)) => {
                    eprintln!("{}", outside_range(&date, read_as));
                    2
                }
                _ => {
                    eprintln!("gahshomar: not a date: {date} (use YYYY-MM-DD)");
                    2
                }
            }
        }
        Cmd::Panel { format, style, watch } => {
            let style = match style.as_deref().map(PanelStyle::from_name) {
                None => ctx.panel_style,
                Some(Some(s)) => s,
                Some(None) => {
                    eprintln!("gahshomar: --style is one of date, weekday, short, numeric");
                    return 2;
                }
            };
            let format = match format {
                FormatArg::Text => PanelFormat::Text,
                #[cfg(target_os = "linux")]
                FormatArg::Waybar => PanelFormat::Waybar,
                #[cfg(target_os = "linux")]
                FormatArg::Genmon => PanelFormat::Genmon,
                #[cfg(target_os = "linux")]
                FormatArg::I3blocks => PanelFormat::I3blocks,
                FormatArg::Json => PanelFormat::Json,
            };
            if !watch {
                println!("{}", render(ctx, book, today, style, format));
                return 0;
            }
            // Print once, then again whenever the output changes: at midnight, after
            // a resume or a time-zone change, or when events or settings change.
            let mut last = String::new();
            loop {
                let today = clock::today();
                let (prefs, _) = store.load_prefs();
                let book = store.load_book(today, false);
                // The language as saved now, unless --lang chose one.
                let c = Ctx::new(&prefs).with_lang(lang);
                let out = render(&c, &book, today, style, format);
                if out != last {
                    println!("{out}");
                    last = out;
                }
                std::thread::sleep(std::time::Duration::from_secs(clock::seconds_to_midnight().min(30)));
            }
        }
        Cmd::Export { years, no_reminders, output } => {
            let stamp = format!("{}T000000Z", today.to_iso().replace('-', ""));
            let x = export_ics(
                book.events(),
                &IcsOptions {
                    from: today,
                    years,
                    include_reminders: !no_reminders,
                    lang: ctx.lang,
                    month_names: ctx.names,
                    stamp,
                },
            );
            match output {
                Some(p) => match std::fs::write(&p, x.text) {
                    Ok(()) => 0,
                    Err(e) => {
                        eprintln!("gahshomar: {}: {e}", p.display());
                        1
                    }
                },
                None => {
                    print!("{}", x.text);
                    0
                }
            }
        }
        #[cfg(target_os = "linux")]
        Cmd::Service | Cmd::Applet | Cmd::Tray => unreachable!(),
        Cmd::Open { .. } | Cmd::Mcp { .. } => unreachable!(),
    }
}

/// Whether bold and reverse (ANSI escapes) show in this terminal. On Windows the
/// console must be asked to read them; where it cannot, the text goes plain.
#[cfg(windows)]
fn console_colours() -> bool {
    use windows_sys::Win32::System::Console::{
        GetConsoleMode, GetStdHandle, SetConsoleMode, ENABLE_VIRTUAL_TERMINAL_PROCESSING, STD_OUTPUT_HANDLE,
    };
    // SAFETY: plain calls on this process's own console handle.
    unsafe {
        let h = GetStdHandle(STD_OUTPUT_HANDLE);
        let mut mode = 0;
        GetConsoleMode(h, &mut mode) != 0 && SetConsoleMode(h, mode | ENABLE_VIRTUAL_TERMINAL_PROCESSING) != 0
    }
}

#[cfg(not(windows))]
fn console_colours() -> bool {
    true
}

#[cfg(target_os = "linux")]
/// Which app `open` starts: the Plasma (Qt) app on KDE, the GTK app elsewhere.
/// `GAHSHOMAR_UI=qt` or `gtk` decides instead.
fn ui_binary() -> &'static str {
    let ui = std::env::var("GAHSHOMAR_UI").unwrap_or_default();
    let desktop = std::env::var("XDG_CURRENT_DESKTOP").unwrap_or_default().to_uppercase();
    match ui.as_str() {
        "qt" | "kde" => "gahshomar-kde",
        "gtk" => "gahshomar-gtk",
        _ if desktop.split(':').any(|d| d == "KDE") => "gahshomar-kde",
        _ => "gahshomar-gtk",
    }
}

#[cfg(target_os = "linux")]
fn open(date: Option<&str>, flags: &[&str]) -> i32 {
    let bin = ui_binary();
    // Look next to this program first (Flatpak, AUR, a build folder), then on PATH.
    let local = std::env::current_exe().ok().and_then(|p| p.parent().map(|d| d.join(bin))).filter(|p| p.exists());
    let fallback = if bin == "gahshomar-kde" { "gahshomar-gtk" } else { "gahshomar-kde" };
    let mut tried = Vec::new();
    for cand in [local.map(|p| p.into_os_string()), Some(bin.into()), Some(fallback.into())].into_iter().flatten() {
        let mut c = Command::new(&cand);
        match date {
            // The KDE app takes one argument: a new event on a day is `--new=DAY` there.
            Some(d) if flags == ["--new"] && std::path::Path::new(&cand).ends_with("gahshomar-kde") => {
                c.arg(format!("--new={d}"));
            }
            _ => {
                c.args(date).args(flags);
            }
        }
        // The app outlives this command: it must not hold a pipe the caller reads to its end.
        // Its start-up errors still show in a terminal.
        c.stdin(Stdio::null()).stdout(Stdio::null());
        if !std::io::stderr().is_terminal() {
            c.stderr(Stdio::null());
        }
        match c.spawn() {
            Ok(_) => return 0,
            Err(_) => tried.push(cand),
        }
    }
    eprintln!("gahshomar: could not start the app (tried {tried:?})");
    1
}

/// The Mac app, by its bundle id (it opens on today; a day or a page is not passed on).
#[cfg(target_os = "macos")]
fn open(date: Option<&str>, flags: &[&str]) -> i32 {
    if date.is_some() || !flags.is_empty() {
        eprintln!("gahshomar: the Mac app opens on today");
    }
    match Command::new("open").args(["-b", gahshomar_linux::native::MAC_BUNDLE]).status() {
        Ok(s) if s.success() => 0,
        _ => {
            eprintln!("gahshomar: could not start the Gahshomar app; is it installed?");
            1
        }
    }
}

/// The Windows app, started by Windows as itself (`<package family>!App`, as from Start) with
/// the day or page to open. Started any other way it would run as this command's entry of
/// the package and hold this command's console and pipes.
#[cfg(windows)]
fn open(date: Option<&str>, flags: &[&str]) -> i32 {
    let mut args = Vec::new();
    if let Some(d) = date {
        match parse_date(d, None) {
            Some((d, _)) => args.push(format!("--select={}", d.to_iso())),
            None => {
                eprintln!("gahshomar: not a date: {d} (use YYYY-MM-DD)");
                return 2;
            }
        }
    }
    for f in flags {
        args.push(
            match *f {
                "--new" => "--new-event",
                "--settings" => "--page=settings",
                other => other,
            }
            .to_string(),
        );
    }
    let aumid = format!("{}!App", gahshomar_linux::native::windows_family());
    match activate(&aumid, &args.join(" ")) {
        Ok(()) => 0,
        Err(e) => {
            eprintln!("gahshomar: could not start the Gahshomar app ({e}); is it installed?");
            1
        }
    }
}

#[cfg(windows)]
fn activate(aumid: &str, args: &str) -> windows::core::Result<()> {
    use windows::core::HSTRING;
    use windows::Win32::System::Com::{
        CoCreateInstance, CoInitializeEx, CLSCTX_LOCAL_SERVER, COINIT_APARTMENTTHREADED,
    };
    use windows::Win32::UI::Shell::{ApplicationActivationManager, IApplicationActivationManager, AO_NONE};
    // SAFETY: COM is set up on this thread before the activation manager is used.
    unsafe {
        let _ = CoInitializeEx(None, COINIT_APARTMENTTHREADED);
        let manager: IApplicationActivationManager =
            CoCreateInstance(&ApplicationActivationManager, None, CLSCTX_LOCAL_SERVER)?;
        manager.ActivateApplication(&HSTRING::from(aumid), &HSTRING::from(args), AO_NONE)?;
    }
    Ok(())
}

#[cfg(not(any(target_os = "linux", target_os = "macos", windows)))]
fn open(_date: Option<&str>, _flags: &[&str]) -> i32 {
    eprintln!("gahshomar: no app to open on this system");
    1
}

#[cfg(test)]
mod tests {
    use super::*;
    use gahshomar_core::typed::typed_day;

    /// A date of 1290 to 1303 is the day as written then, and every date before 1304 comes
    /// with the note; later dates are two lines as before.
    #[test]
    fn convert_says_when_a_document_may_differ() {
        let ctx = Ctx::new(&gahshomar_linux::Prefs::for_lang(gahshomar_core::Lang::En, false));
        let (coup, _) = typed_day("1299/12/3", None).unwrap();
        let lines = converted(&ctx, coup);
        assert_eq!(&lines[..2], ["Monday  3 Esfand 1299", "Monday  February 21, 1921"]);
        assert!(lines[2].contains("1290 to 1303") && lines[2].contains("may differ by a day"), "{}", lines[2]);
        assert!(converted(&ctx, typed_day("1285/5/14", None).unwrap().0)[2].contains("counted back"));
        assert_eq!(
            converted(&ctx, typed_day("1304/1/11", None).unwrap().0),
            ["Tuesday  11 Farvardin 1304", "Tuesday  March 31, 1925"]
        );
        assert_eq!(typed_day("1302/3/32", None).map(|(d, _)| d.to_iso()), Some("1923-06-22".to_string()));
        let fa = Ctx::new(&gahshomar_linux::Prefs::for_lang(gahshomar_core::Lang::Fa, false));
        assert!(converted(&fa, coup)[2].contains("۱۲۹۰"));
    }

    /// The message for a date outside the range leads back inside it: each end of the range it
    /// names is read as that day when typed back the way the message says.
    #[test]
    fn the_range_in_the_message_can_be_typed_back() {
        let text = outside_range("1799-01-01", CalendarKind::Gregorian);
        assert_eq!(
            text,
            "gahshomar: 1799-01-01, read as a Gregorian date, is outside the days Gahshomar has: \
             1799-03-21 to 3622-03-20 (1178/1/1 to 3000/12/30 in the Persian calendar); \
             --from persian or --from gregorian says which calendar a date is in"
        );
        assert!(outside_range("1177/12/29", CalendarKind::Persian).contains("1177/12/29, read as a Persian date,"));
        assert_eq!(typed_day("1799-03-21", None).map(|(d, _)| d), Some(Day::MIN));
        assert_eq!(typed_day("3622-03-20", None).map(|(d, _)| d), Some(Day::MAX));
        assert_eq!(typed_day("1178/1/1", Some(CalendarKind::Persian)).map(|(d, _)| d), Some(Day::MIN));
        assert_eq!(typed_day("3000/12/30", Some(CalendarKind::Persian)).map(|(d, _)| d), Some(Day::MAX));
    }
}
