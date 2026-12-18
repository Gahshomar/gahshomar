# gahshomar-core

The shared, offline core of Gahshomar 6: everything about dates that the web app
(gahshomar.org, through [`../wasm`](../wasm)) and the native apps need, so they
all show the same dates and write the same files. Licence: MIT.

Scope follows the decided feature set: Persian (شمسی) and Gregorian calendars
only, cultural occasions but no public holidays, personal yearly events with a
one-time .ics export, the pinned-dates table, no server, no syncing.

The core never reads the clock or the time zone: callers pass "today".
Calendar arithmetic is ICU4X's (`icu_calendar`), whose Persian calendar follows
the official astronomical calendar from 1178 to 3000 AP.

## API at a glance

| Need in the app | Rust | WebAssembly (JS) |
|---|---|---|
| A day; convert | `Day::from_persian / from_gregorian / from_ymd`, `.persian()`, `.gregorian()`, `.ymd(cal)` | `fromYmd(cal, y, m, d)`, `ymdOf(iso, cal)` |
| Weekday, day maths | `.weekday()`, `.add_days(n)`, `.days_until(other)` | `weekdayOf`, `addDays`, `daysBetween` |
| Today | caller's job | `todayLocal()` (browser time zone) |
| Month and navigation | `Month::new / containing`, `.next()`, `.prev()`, `.with_year(y)`, `Month::months_of_year` | `makeMonth`, `monthOf`, `nextMonth`, `prevMonth`, `monthWithYear`, `monthsOfYear` |
| Month grid with dots | `MonthGrid::new(month, week_start, today, Some((&book, &filter)))` | `book.monthGrid(month, weekStart, today, filter)` |
| Cultural occasions | `occasions::occasions_in_year`, `occasions_between`, `occasion_name` | `occasionsInYear`, `occasionsBetween`, `occasionName` |
| Yearly events | `YearlyEvent` (`validate`, `occurrence_in`, `occurrences`, `next_occurrence`, `display_title`) | `validateEvent`, `occurrences`, `nextOccurrence`, `displayTitle` |
| The user's events | `EventBook` (`upsert`, `remove`, `get`, `events`, `has_samples`, `remove_samples`) | `EventBook` class, same methods |
| What is on a day / coming up | `book.items_on`, `items_between`, `upcoming(from, days, filter)` | `itemsOn`, `itemsBetween`, `upcoming` |
| Storage, backup, restore | `EventBook::from_json`, `to_json`, `to_backup_json`, `merge_backup` | `EventBook.fromJson`, `toJson`, `toBackupJson`, `mergeBackup` |
| Pinned-dates table | `pins::pin_rows`, `pin_span`, `toggle_pin`, `move_pin` | `pinRows`, `pinSpan` |
| .ics export | `ics::export_ics(events, &IcsOptions)` | `exportIcs(events, options)`, `book.exportIcs(ids, options)` |
| Names, digits | `format::month_name`, `weekday_name`, `calendar_name`, `format_date`, `localize_digits`, `normalize_digits`, `days_text`, `ordinal_text`, `every_text`, `kind_name` | same names in camelCase |

## Rules worth knowing

- **Events repeat on their own calendar's date.** In a year without that date
  (30 Esfand in a common year, 29 February) the event falls on the last day of
  the month, and the occurrence says `clamped`.
- **The start year is optional.** With it, each occurrence carries an `ordinal`
  (age, anniversary number). There are no occurrences before the start year.
- **On one day, events come before occasions**, events in book order.
- **Chaharshanbe Suri** is the eve (Tuesday evening) of the last Wednesday before Nowruz; when Nowruz is a Wednesday that is 8 days before it.
- **Event JSON** is `{id, title, titleEn?, cal?, m, d, y?, alarm: -1|0|1|3|7, note,
  sample?}`; backup files are `{"app":"gahshomar","v":2,"events":[…]}`. Events have
  no type and no list: there is one personal calendar, and occasions can be shown or
  hidden. Reading ignores unknown fields but is otherwise strict and all or nothing:
  one malformed event (wrong type, missing field, impossible date, bad id, year,
  reminder or over-long text) fails the read with `BadEvent`, so nothing is lost
  or changed silently. `upsert` shortens text itself. No older shapes are read (no users had data before 2026-12-18).
- **Counts read "N years"** (`years_text`), whatever the event.
- **.ics**: one all-day event per year from `from` for `years` years
  (`from + round(years × 365.2422)` days); UID `<id>-<YYYYMMDD>@gahshomar.org`;
  reminders as VALARM at 9:00 on the day (`PT9H`) or N days before
  (`-PT(24N−9)H`); lines folded at 75 octets without splitting characters.
  Titles and descriptions are written in Persian or English.

## Tests

`cargo test` runs unit tests in every module and golden tests in
[`tests/golden.rs`](tests/golden.rs): Nowruz as observed in Iran (including the
1403 and 1408 leap years that older arithmetic gets wrong), Nowruz for 1179 to
1779 AP exactly as browsers' ICU4C gives it (what the web prototype used), and a
both-ways round trip of every day from 1300 to 1500 AP.
