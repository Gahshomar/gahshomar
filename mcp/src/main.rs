//! `gahshomar-mcp`: the local MCP server on its own. The `gahshomar` command
//! runs the same server as `gahshomar mcp`.

use std::path::PathBuf;
use std::process::ExitCode;

use gahshomar_core::MonthNames;

const USAGE: &str = "\
Usage: gahshomar-mcp [--events FILE] [--month-names iranian|afghan]

Runs Gahshomar's MCP server on standard input and output, for AI assistants
on this computer. Everything stays offline.

Options:
  --events FILE        A Gahshomar backup (or event list) to read the user's yearly
                       events from. Read again on every call, never written.
                       Default: $XDG_DATA_HOME/gahshomar/events.json when it exists.
  --month-names NAMES  Persian month names: iranian (Farvardin…, default) or
                       afghan (Hamal…).
  -h, --help           Show this help.
  -V, --version        Show the version.
";

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let opts = match parse(&args) {
        Ok(o) => o,
        Err(msg) => {
            eprintln!("gahshomar-mcp: {msg}\n\n{USAGE}");
            return ExitCode::from(2);
        }
    };
    if opts.help {
        print!("{USAGE}");
        return ExitCode::SUCCESS;
    }
    if opts.version {
        println!("gahshomar-mcp {}", env!("CARGO_PKG_VERSION"));
        return ExitCode::SUCCESS;
    }
    match gahshomar_mcp::serve_stdio(opts.events, opts.month_names) {
        Ok(()) => ExitCode::SUCCESS,
        Err(e) => {
            eprintln!("gahshomar-mcp: {e}");
            ExitCode::FAILURE
        }
    }
}

#[derive(Debug, Default, PartialEq)]
struct Options {
    events: Option<PathBuf>,
    month_names: MonthNames,
    help: bool,
    version: bool,
}

fn parse(args: &[String]) -> Result<Options, String> {
    let mut opts = Options::default();
    let mut it = args.iter();
    while let Some(a) = it.next() {
        let (key, inline) = match a.split_once('=') {
            Some((k, v)) if k.starts_with("--") => (k, Some(v.to_string())),
            _ => (a.as_str(), None),
        };
        let mut value =
            |name: &str| inline.clone().or_else(|| it.next().cloned()).ok_or(format!("{name} needs a value"));
        match key {
            "--events" => opts.events = Some(PathBuf::from(value("--events")?)),
            "--month-names" => {
                opts.month_names = match value("--month-names")?.as_str() {
                    "iranian" => MonthNames::Iranian,
                    "afghan" => MonthNames::Afghan,
                    v => return Err(format!("--month-names is iranian or afghan, not `{v}`")),
                }
            }
            "-h" | "--help" => opts.help = true,
            "-V" | "--version" => opts.version = true,
            _ => return Err(format!("unknown option `{a}`")),
        }
    }
    Ok(opts)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn args(s: &[&str]) -> Vec<String> {
        s.iter().map(|a| a.to_string()).collect()
    }

    #[test]
    fn parses_options() {
        assert_eq!(parse(&[]).unwrap(), Options::default());
        let o = parse(&args(&["--events", "a.json", "--month-names=afghan"])).unwrap();
        assert_eq!(o.events, Some(PathBuf::from("a.json")));
        assert_eq!(o.month_names, MonthNames::Afghan);
        assert!(parse(&args(&["--events"])).is_err());
        assert!(parse(&args(&["--month-names", "x"])).is_err());
        assert!(parse(&args(&["--nope"])).is_err());
        assert!(parse(&args(&["-V"])).unwrap().version);
    }
}
