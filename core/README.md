# gahshomar-core

The shared, offline core of Gahshomar 6: everything about dates that the web app
(gahshomar.org, through [`../wasm`](../wasm)) and the native apps need, so they
all show the same dates and write the same files. Licence: MIT.

Scope follows the decided feature set: Persian (شمسی) and Gregorian calendars
only, cultural occasions but no public holidays, personal yearly events with a
one-time .ics export, the pinned-dates table, no server, no syncing.

The core never reads the clock or the time zone: callers pass "today".
Calendar arithmetic is ICU4X's (`icu_calendar`).

## The range, and how far the dates are known

The core covers the Persian years 1178 to 3000 AP: from 1 Farvardin 1178
(21 March 1799) to the last day of 3000 (20 March 3622). A `Day` cannot be
outside that range in either calendar. Making one (`from_persian`,
`from_gregorian`, `parse_iso`, `add_days`, reading JSON) fails with
`Error::OutOfRange` there, so no date is given that nobody has checked.

What is known about the Persian dates inside the range:

- **1206 to 1498 AP**: Nowruz and the leap years match, year by year, the
  table of the Calendar Center of the University of Tehran's Institute of
  Geophysics, which works out Iran's official calendar.
- **Through 1502 AP (2123)**: the years are set by astronomy. A year begins on
  the day of the March equinox when the equinox comes before noon in Iran, and
  on the next day otherwise; up to here the equinox is far enough from noon to
  leave no doubt.
- **From 1503 AP (2124) on**: projections. In 1503 the equinox comes within
  seconds of noon, closer than the Earth's rotation can be foretold, and the
  same happens in later years. Such a year and the days after it may move by
  one day once the rotation has been measured.
- **Before 1304 AP (1925)**: the dates use today's month lengths. Those became
  law in 1304; before that the months had other lengths, so a date written at
  the time can differ by a day from what the core gives. The core does not
  model that period.

## API at a glance

| Need in the app | Rust | WebAssembly (JS) |
|---|---|---|
| A day; convert | `Day::from_persian / from_gregorian / from_ymd`, `.persian()`, `.gregorian()`, `.ymd(cal)` | `fromYmd(cal, y, m, d)`, `ymdOf(iso, cal)` |
| Weekday, day maths | `.weekday()`, `.add_days(n)` (an error past either end; `.add_days_clamped(n)` stops there), `.days_until(other)`, `first.through(last)` | `weekdayOf`, `addDays`, `daysBetween` |
| Today | caller's job | `todayLocal()` (browser time zone) |
| Month and navigation | `Month::new / containing`, `.next()`, `.prev()`, `.with_year(y)`, `Month::months_of_year` | `makeMonth`, `monthOf`, `nextMonth`, `prevMonth`, `monthWithYear`, `monthsOfYear` |
| Month grid with dots | `MonthGrid::new(month, week_start, today, Some((&book, &filter)))` | `book.monthGrid(month, weekStart, today, filter)` |
| Cultural occasions | `occasions::occasions_in_year`, `occasions_between`, `occasion_name` | `occasionsInYear`, `occasionsBetween`, `occasionName` |
| Yearly events | `YearlyEvent` (`validate`, `occurrence_in`, `occurrences`, `next_occurrence`, `display_title`) | `validateEvent`, `occurrences`, `nextOccurrence`, `displayTitle` |
| The user's events | `EventBook` (`upsert`, `remove`, `get`, `events`, `has_samples`, `remove_samples`) | `EventBook` class, same methods |
| What is on a day / coming up | `book.items_on`, `items_between`, `upcoming(from, days, filter)` | `itemsOn`, `itemsBetween`, `upcoming` |
| Storage, backup, restore | `EventBook::from_json`, `to_json`, `to_backup_json`, `merge_backup` | `EventBook.fromJson`, `toJson`, `toBackupJson`, `mergeBackup` |
| Pinned-dates table | `pins::pin_rows`, `toggle_pin`, `move_pin` | `pinRows` |
| .ics export | `ics::export_ics(events, &IcsOptions)` | `exportIcs(events, options)`, `book.exportIcs(ids, options)` |
| A date typed into a search | `typed::read_typed_date`, `typed_day`, `guess_calendar` | (UniFFI: `read_typed_date`) |
| Names, digits | `format::month_name`, `weekday_name`, `calendar_name`, `format_date`, `localize_digits`, `normalize_digits`, `days_text`, `ordinal_text`, `every_text`, `kind_name` | same names in camelCase |

## Rules worth knowing

- **Events repeat on their own calendar's date.** In a year without that date
  (30 Esfand in a common year, 29 February) the event falls on the last day of
  the month, and the occurrence says `clamped`.
- **The start year is optional.** With it, each occurrence carries an `ordinal`
  (age, anniversary number). There are no occurrences before the start year.
- **On one day, events come before occasions**, events in book order.
- **The first event of a later start year.** `next_occurrence(from)` of an event whose
  start year is after `from` is its first one, in that year, however far away.
- **Month pages stop one month short of each end.** A month has a page (`Month::new`,
  `MonthGrid`) when it and the days of other months that fill its grid, up to six on
  each side, are all inside the range: the first pages are Ordibehesht 1178 and April
  1799, the last Bahman 3000 and February 3622. So a grid never has a day the core
  cannot convert. The days of Farvardin 1178 and Esfand 3000 still convert, and
  `Month::containing` opens the page next to them, so every day has a page to open.
- **An occasion belongs to the Persian year it falls in.** `occasions_in_year(1405)` is
  everything from Nowruz 1405 to Chaharshanbe Suri in Esfand 1405, and an occasion's
  `persian_year` is the year of its date.
- **Chaharshanbe Suri** is the eve (Tuesday evening) of the last Wednesday of the year; when
  the next Nowruz is a Wednesday that is 8 days before it.
- **Mehregan** is on 10 Mehr, as in Iran's official calendar of occasions.
- **A typed date** (`typed`) is read the same way for every search and for the MCP
  server: year, month, day; a year before 1799, where the Gregorian days begin, is Persian,
  1799 and later Gregorian, unless the calendar is said.
- **Event JSON** is `{id, title, titleEn?, cal?, m, d, y?, alarm: -1|0|1|3|7, note,
  sample?}`; backup files are `{"app":"gahshomar","v":2,"events":[…]}`. Events have
  no type and no list: there is one personal calendar, and occasions can be shown or
  hidden. Reading ignores unknown fields but is otherwise strict and all or nothing:
  one malformed event (wrong type, missing field, impossible date, bad id, year,
  reminder or over-long text) fails the read with `BadEvent`, so nothing is lost
  or changed silently. `upsert` shortens text itself. No older shapes are read (no users had data before 2026-12-18).
- **Counts read "N years"** (`years_text`), whatever the event.
- **.ics**: one all-day event per year from `from` for `years` years
  (`from + round(years × 365.2422)` days, or up to the last day of the range);
  UID `<id>-<YYYYMMDD>@gahshomar.org`;
  reminders as VALARM at 9:00 on the day (`PT9H`) or N days before
  (`-PT(24N−9)H`); lines folded at 75 octets without splitting characters.
  Titles and descriptions are written in Persian or English.

## Tests

`cargo test` runs unit tests in every module and golden tests in
[`tests/golden.rs`](tests/golden.rs): Nowruz as observed in Iran (including the
1403 and 1408 leap years that older arithmetic gets wrong); Nowruz and the leap
years of 1206 to 1498 AP against the Calendar Center's table
([`tests/data/nowruz_calendar_center.txt`](tests/data/nowruz_calendar_center.txt),
read from the Center's own document, so it does not depend on ICU); Nowruz for
1179 to 1779 AP exactly as browsers' ICU4C gives it (what the web prototype used;
ICU4C and ICU4X share their Persian calendar, so this one is a check of the port,
not of the calendar); a both-ways round trip of every day of the range; and that
nothing converts outside it.
