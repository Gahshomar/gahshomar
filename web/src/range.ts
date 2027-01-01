// How far the app goes. Every day is shown in both calendars, so the app only opens months and
// days for which the core has both: today that is 1 Farvardin 1178 (21 March 1799) to the last
// day of Esfand 3000 (20 March 3622), the years in which the Persian calendar is the official
// one. No date is written down here: each answer comes from asking the core, so a core that
// covers more or fewer days needs no change in this file.
import { core, type Cal, type Month } from './core';

/** Whether the core has this day in both calendars. */
export function hasBoth(iso: string): boolean {
  try {
    core.monthOf('persian', iso);
    core.monthOf('gregorian', iso);
    return true;
  } catch {
    return false; // outside the years the core covers, or not a date at all
  }
}

/** Whether the month can be opened: the core lays it out, and at least one of its days has both calendars. */
export function showable(m: Month): boolean {
  try {
    core.monthGrid(m, 'saturday', m.firstDay);
    return hasBoth(m.firstDay) || hasBoth(core.addDays(m.firstDay, m.length - 1));
  } catch {
    return false;
  }
}

const orNone = (make: () => Month): Month | undefined => {
  try {
    const m = make();
    return showable(m) ? m : undefined;
  } catch {
    return undefined;
  }
};

/** The month before and the month after, each undefined where the app does not go. */
export function neighbours(m: Month): { prev?: Month; next?: Month } {
  return { prev: orNone(() => core.prevMonth(m)), next: orNone(() => core.nextMonth(m)) };
}

/** Month `month` (1 to 12) of `year`, or undefined where the app does not go. */
export const monthIn = (cal: Cal, year: number, month: number): Month | undefined => orNone(() => core.makeMonth(cal, year, month));

/**
 * The month to open for another year: the same month, or in a year that is only partly covered
 * (1799 starts in March) the nearest month that is. Undefined for a year that is not covered.
 */
export function monthInYear(m: Month, year: number): Month | undefined {
  for (let d = 0; d < 12; d++) {
    for (const month of d ? [m.month - d, m.month + d] : [m.month]) {
      const found = month >= 1 && month <= 12 ? monthIn(m.calendar, year, month) : undefined;
      if (found) return found;
    }
  }
  return undefined;
}

/**
 * The day to select when month `m` is opened: the day of the month that `iso` is in `m`'s calendar
 * (5 Dey gives 5 Bahman), the month's last day where it is shorter (31 gives 30, 30 Bahman gives
 * 29 Esfand), and in the first and the last month the nearest day the app covers. Undefined for a
 * month without such a day, or a text that is not a day.
 */
export function dayIn(m: Month, iso: string): string | undefined {
  let want: number;
  try { want = Math.min(core.ymdOf(iso, m.calendar).day, m.length); } catch { return undefined; }
  for (let off = 0; off < m.length; off++) {
    for (const day of off ? [want - off, want + off] : [want]) {
      if (day < 1 || day > m.length) continue;
      try {
        const d = core.addDays(m.firstDay, day - 1);
        if (hasBoth(d)) return d;
      } catch { /* a day past the end of the core's range */ }
    }
  }
  return undefined;
}
