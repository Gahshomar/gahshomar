# gahshomar-mcp

Gahshomar's local [Model Context Protocol](https://modelcontextprotocol.io) server, on
standard input and output. It gives AI assistants on the user's own computer (Claude
Desktop, Claude Code, editors, Linux desktops) the same date operations as the OS
assistants, all from the shared core ([`../core`](../core)) and all offline. Licence: MIT.

On Linux, macOS and Windows it is `gahshomar mcp` (the [command line](../linux/cli), which also
follows the app's month-name setting). Without the app, use the `gahshomar-mcp` binary:

```sh
cargo build --release -p gahshomar-mcp      # target/release/gahshomar-mcp
claude mcp add gahshomar -- /path/to/gahshomar-mcp
```

or in a client's JSON configuration:

```json
{ "mcpServers": { "gahshomar": { "command": "/path/to/gahshomar-mcp" } } }
```

## Windows

The Windows app brings the command with it: once Gahshomar is installed, `gahshomar mcp` works in
any terminal and reads the events the app saved. The app does not announce the server to any
assistant, so you add it by hand:

```sh
claude mcp add gahshomar -- gahshomar mcp
```

or in a client's JSON configuration:

```json
{ "mcpServers": { "gahshomar": { "command": "gahshomar", "args": ["mcp"] } } }
```

A client that cannot find `gahshomar` needs the whole path,
`%LOCALAPPDATA%\Microsoft\WindowsApps\gahshomar.exe`.

Windows' on-device agent registry is not used yet. Microsoft still marks it as a preview (Windows 11
build 26220.7262 or later), and it runs a packaged app's server under a separate account, which
cannot see the user's own files and settings. Registering there is planned for when it is released.

## Tools

| Tool | What it does |
|---|---|
| `today_date` | Today in both calendars, with the weekday (computer's time zone) |
| `convert_date` | A Persian or Gregorian date in both calendars, in English and Persian |
| `days_between` | Days from one date to another (either calendar; today when left out) |
| `add_days` | A date plus or minus some days |
| `next_occurrence` | The next returns of a yearly date (birthday, anniversary, memorial), with "N years" |
| `occasions` | Cultural occasions (Nowruz, Yalda, Chaharshanbe Suri...) that fall in a Persian year or a date range |
| `upcoming` | The user's own yearly events and the occasions in the next days |
| `export_ics` | The text of an .ics file of yearly events, one dated entry per year with reminders |

Dates are `year-month-day` (`1405-09-28`, `2026-12-19`; Persian digits and `/` work too).
Without a `calendar`, a year before 1799 is read as Persian, 1799 and later as Gregorian, and
every answer says which it used (the core's rule, the same as in the apps' searches).
Answers are structured (each tool has an output schema)
and give every day in both calendars. Bad input is a tool error the model can read.

Dates run from 1 Farvardin 1178 (21 March 1799) to the last day of 3000 (20 March 3622);
a date outside, given or reached by adding days, is a tool error that names the range.
The server tells the model how sure the Persian dates are: 1206 to 1498 match the official
table of the University of Tehran's Calendar Center, years up to 1502 (2123) are set by
astronomy, later years are projections that may move by one day, and dates before 1304
(1925) can differ by a day from documents of the time. Every answer for such a day has a
`note` (and `note_fa`) that says so. In 1290 to 1303 a Persian date is the day as written
then, when months had 29 to 32 days: "3 Esfand 1299" is Monday 21 February 1921. Those
months are reconstructed (see [`../core`](../core/README.md)), and converters that count
back with today's months differ from Gahshomar by a day on about half the days of those
years. Before 1290 the dates are counted back with today's month lengths.

The user's events come from `--events FILE` (a Gahshomar backup or event list), or else
from the Linux app's `$XDG_DATA_HOME/gahshomar/events.json` when it exists. The file is
read on every call. The server writes no files: every tool only reads. `--month-names afghan` uses the Afghan month names.

Tool schemas are kept portable (single types, no integer formats), so clients that map
them onto a narrower dialect, such as Gemini's, accept them.

## Tests

- `cargo test -p gahshomar-mcp`: each tool against known dates, and the real binary
  spoken to over stdio by rmcp's client (`tests/stdio.rs`).
- `tests/inspector/check.sh target/debug/gahshomar-mcp` (or `target/debug/gahshomar mcp`): the official MCP Inspector (the
  TypeScript SDK) as a second, independent client, with `--strict` schema portability.

`GAHSHOMAR_TODAY=2026-12-19` fixes "today" for tests and demos.
