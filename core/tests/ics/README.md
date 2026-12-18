# Independent checks of the .ics export

The unit tests in `core/src/ics.rs` check the text the core writes. These checks
answer a different question: do real calendar software and an independent
calendar engine agree that the files are right?

1. `cargo run -p gahshomar-core --example ics_fixtures -- <dir>` exports edge-case
   events (30 Esfand, 29 February, 31 Shahrivar, Nowruz day, a long Persian title,
   commas, semicolons, backslashes and newlines in text, every reminder choice)
   to three files: English with reminders, Persian without, Persian with Afghan
   month names starting on a 30 Esfand. `manifest.json` lists the events' rules.
2. `node check.mjs <dir>` parses each file with ical.js (Mozilla's parser, used by
   Thunderbird), recomputes every date from the rules with Node's ICU calendar
   (ICU4C, independent of the ICU4X the core uses), and checks that the export
   holds exactly those days, all-day DTSTART/DTEND, stable unique UIDs, titles,
   counts, reminders at 9:00 on the right day, UTF-8, CRLF and 75-octet lines.
3. `python check.py <dir>` parses each file with icalendar, ical (strict RFC 5545
   model) and vobject (with validation), then imports each into a Radicale
   CalDAV server and uses the server's own time-range search to find events on
   their day and not the next.

CI runs all three on every change to the core (`.github/workflows/core.yml`).
