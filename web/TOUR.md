# First-run tour

One control or idea per step. Each step spotlights exactly the element its text is about:
the rest of the page is dimmed and the element gets an accent ring. The steps and targets
live in `src/tourSpec.ts`, the text in `src/i18n.ts` (`tour`). A test checks that this table
matches the code, and the e2e tests check, for every step in Persian and English on phone and
desktop, that the named element is the one spotlighted and that it and the popover are on screen.

| Step | Target | What it says (English) |
|------|--------|------------------------|
| calendar | `#calSeg` (Persian / Gregorian buttons) | Show the month in the Persian or the Gregorian calendar. |
| today | `#todayBtn` (Today button) | Go back to today, wherever you are in the calendar. |
| month | `#monthNav` (month name and arrows) | Arrows or a sideways swipe change the month; tap the name to jump to any month and year. |
| grid | `#grid` (the month) | Tap any day to select it. |
| day | `#big` (selected day, large) | The day you picked, with its weekday, in the calendar you are viewing. |
| other | `#altDate` (same day in the other calendar) | The same day in the other calendar; tap it to switch the month to that calendar. |
| events | `#evList` (events list) | This day's events, then what comes next, counted in days; tap your event to change it. |
| new | `#newBtn` (New yearly event) | Add a birthday, anniversary or memorial; it repeats on the same Persian date. |
| export | `#expBtn` (Add to my calendar) | Download your events for Google, Apple or Outlook calendar, with reminders. |
| pin | `#pinBtn` (Pin) | Pin the selected day to keep it in the table of pinned dates. |
| pins | `#pins` (pinned-dates table; on phones the Pinned tab, `#pinsTab`) | Pinned dates side by side, with the days between them; drag rows to reorder. |
| settings | `#menuBtn` (menu) | Language, week start, Afghan month names, occasions, backups, this tour again. |

When you add a control, give it its own step here and in `tourSpec.ts`. In the visual review,
check each step picture against this table: is the thing the text names the thing that is ringed?
