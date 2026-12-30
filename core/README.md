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
- **1290 to 1303 AP (1911 to 1925)**: a Persian date is the day as written at
  the time. Until Nowruz 1304 a month began when the sun entered its sign of
  the zodiac, so months had 29 to 32 days and changed from year to year. The
  core has a table of those fourteen years (`day::RECONSTRUCTED_MONTHS`),
  worked out by the rule the documents of the time follow: a month begins on
  the day the sun enters the sign when that is before true noon in Tehran, and
  on the next day otherwise. Two months are set by documents against that
  rule: 1 Ordibehesht 1303 is 20 April 1924 and 1 Khordad 1303 is 21 May 1924.
  So "3 Esfand 1299" is Monday 21 February 1921, "4 Aban 1298" is 28 October
  1919, and 32 Khordad 1302 and 30 Esfand 1303 are days. Nowruz of every year
  is unchanged, and no day moves by more than one. On 2,287 of the 5,113 days
  of those years the core differs by one day from converters that run today's
  months backwards (as the core itself did before 30 December 2026).
- **Before 1290 AP (1911)**: counted back with today's month lengths. Solar
  dates were rare then, and nothing fixes them to the day.

Dates before 1304 (1925) may differ by a day from documents of the time. For
1290 to 1303 the table is a reconstruction: the printed almanacs were not
found, and a month whose sign the sun entered within about an hour of noon may
have begun a day earlier or later than the table says. It gives 392 of the 422
dated documents of those years that fix a day
(`tests/data/dated_documents.txt`; the 30 it does not give are in
`tests/data/dated_documents_not_matched.txt`, each with the reason), where
today's months run backwards give 197 of 412. The 422 are what is left of the
documents found after 30 more pairs were set aside as transcription slips:
three or more days from both this table and today's months, or with a weekday
that does not fit the lunar date. So part of that sieve is the table itself;
every daytime pair that is one or two days off is among the 30 not given, not
among the 30 set aside. The only document that writes a 32nd day, 32 Khordad
1302, is a night sitting, whose heading alone does not fix the day; the
daytime heading of the day before and a masthead of the next month do.
`Day::persian_note` says which of the two a day falls under, and
`format::date_note` has the sentence the apps and the assistants' answers show
with such a date.

The month names are today's in every year: the months were named after the
signs then (Hut for Esfand), and books cite those dates with today's names and
the old day numbers. The Afghan names setting works as in any other year; the
table is Tehran's and was not checked against Afghan documents.

## API at a glance

| Need in the app | Rust | WebAssembly (JS) |
|---|---|---|
| A day; convert | `Day::from_persian / from_gregorian / from_ymd`, `.persian()`, `.gregorian()`, `.ymd(cal)` | `fromYmd(cal, y, m, d)`, `ymdOf(iso, cal)` |
| Days in a month; the note for a date before 1304 | `day::month_length(cal, y, m)`, `.persian_note()`, `format::date_note(day, lang)` | `monthLength(cal, y, m)`, `dateNote(iso, lang)` |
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
- **In 1290 to 1303 events and occasions keep their month and day number.** An event
  on 3 Esfand is on 3 Esfand 1299 as written then (21 February 1921), and Mehregan is
  10 Mehr of that year's Mehr. A day that year's month lacks is the month's last day,
  as above: 31 Farvardin is 30 Farvardin 1290, and Yalda (30 Azar) is 29 Azar in the
  seven of those years whose Azar had 29 days. An event's day is a day of today's
  calendar (`max_month_length`: 31 in the first six Persian months, 30 in the others),
  so nothing returns on 32 Khordad or 31 Mehr, which only those years had; such a
  day still converts and has its place in the month page (`month_length`).
- **A leap year has 366 days** (`is_leap_year`). From 1304 on that is the same as
  Esfand having 30 days; in 1290 to 1303 Esfand always had 30, so ask `month_length`
  for the length of a month.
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
