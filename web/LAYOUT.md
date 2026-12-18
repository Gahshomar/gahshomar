# Layout

Follows the "Web" page of the mockups canvas (boards Web-Desktop and Web-Phone). Every point below
has a test in `e2e/app.spec.ts` (behaviour) or a picture in `e2e/visual.spec.ts` (looks), which the
visual review checks against this list.

## Wide windows (720 px and up)

- Left: the quick controls, the month, and the pinned dates under the month (a table).
- Quick controls, in one row: Persian | Gregorian (one tap), the month button, the year button,
  previous and next month, Today.
- The month button opens the twelve months as a 3 × 4 grid. The year button opens twelve years as a
  3 × 4 grid, with arrows for earlier and later years and a field to type any year. Never a long list.
- Right: the side column: weekday above the selected date, Pin, one card with the date in the other
  calendar and the day's events followed by what comes next, then New yearly event and Add to my calendar.
- The line between the two can be dragged (mouse, pen, touch) or moved with the arrow keys when focused
  (Shift for bigger steps, Home and End for the narrowest and widest, double-click for the default).
  300 to 720 px, never so wide that the month has less than 420 px. The width is kept.

## Phones (under 720 px)

- Header: Today at the start, the menu at the end.
- Two views, switched by a tab bar fixed at the bottom: Calendar and Pinned (with a count badge).
- Calendar: Persian | Gregorian across the full width; the month and year buttons with previous and next
  month; the month; the selected date with its weekday and Pin; the two actions side by side; the card.
- Pinned: the title and Clear all; rows with a grip, the date and its weekday, the other calendar, the
  event, and the days from the row before; a hint on how to reorder. Choosing a row shows it on the calendar.
- Pickers open across the full width under the controls, so they never run off the screen.

## Everywhere

- The event editor's month is a button that opens the same 3 × 4 grid.
