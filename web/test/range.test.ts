// How far the app goes (src/range.ts), against the real WebAssembly build.
//
// No day or month of either end is written down here. Where the core's range ends is the core's
// business, and so is which months it has a page for there: one core lays out the month that is
// cut by the end of its range (the app then leaves the days past the end empty), another has no
// page for that month at all. So each test finds the first and the last day and month by asking,
// and checks what must hold there under either. A change of the core's range needs no change here.
import { readFileSync } from 'node:fs';
import { beforeAll, describe, expect, it } from 'vitest';
import { core, type Cal, type Month } from '../src/core';
import { dayIn, hasBoth, monthIn, monthInYear, neighbours, showable } from '../src/range';
import { readPins } from '../src/storage';

beforeAll(() => {
  core.initSync({ module: readFileSync(new URL('../node_modules/gahshomar-wasm/gahshomar_wasm_bg.wasm', import.meta.url)) });
});

const CALS: Cal[] = ['persian', 'gregorian'];
// A day well inside any range the core could have, and its year in each calendar.
const NOW = '2026-12-18';
const YEAR = { persian: 1405, gregorian: 2026 };
// The earliest and the latest day that can be written as a date at all.
const NEVER = { before: '0001-01-01', after: '9999-12-31' };

// Day arithmetic without the core, which may refuse a day outside its range.
const DAY = 86_400_000;
const at = (iso: string) => Date.parse(iso + 'T00:00:00Z');
const plus = (iso: string, n: number) => {
  const d = new Date(at(iso) + n * DAY);
  return `${String(d.getUTCFullYear()).padStart(4, '0')}-${String(d.getUTCMonth() + 1).padStart(2, '0')}-${String(d.getUTCDate()).padStart(2, '0')}`;
};
const daysOf = (m: Month) => Array.from({ length: m.length }, (_, i) => plus(m.firstDay, i));

/** The last day with both calendars on the way from `inside` (which has them) to `outside` (which has not). */
function lastCovered(inside: string, outside: string): string {
  let n = Math.round((at(outside) - at(inside)) / DAY); // `inside` plus n days is not covered
  let ok = 0; // `inside` plus ok days is
  while (Math.abs(n - ok) > 1) {
    const mid = Math.trunc((ok + n) / 2);
    if (hasBoth(plus(inside, mid))) ok = mid; else n = mid;
  }
  return plus(inside, ok);
}

const step = (m: Month, to: -1 | 1) => (to < 0 ? neighbours(m).prev : neighbours(m).next);

/**
 * The first (-1) or the last (1) month the app opens in a calendar, found as a person would:
 * year by year as far as the year picker goes, then arrow by arrow.
 */
function end(cal: Cal, to: -1 | 1): Month {
  let m = core.monthOf(cal, NOW);
  for (let y: Month | undefined; (y = monthInYear(m, m.year + to)); ) m = y;
  for (let n: Month | undefined; (n = step(m, to)); ) m = n;
  return m;
}

let firstDay: string, lastDay: string;
let ends: Record<Cal, { first: Month; last: Month }>;
beforeAll(() => {
  firstDay = lastCovered(NOW, NEVER.before);
  lastDay = lastCovered(NOW, NEVER.after);
  ends = Object.fromEntries(CALS.map((cal) => [cal, { first: end(cal, -1), last: end(cal, 1) }])) as typeof ends;
});

/** Whether the core has nothing to show there: no such month, or a month without one day in both calendars. */
function nothing(make: () => Month): boolean {
  let m: Month;
  try { m = make(); } catch { return true; }
  return !daysOf(m).some(hasBoth);
}

describe('the days the app covers', () => {
  it('are those with both calendars', () => {
    expect(hasBoth(NOW)).toBe(true);
    expect(hasBoth(NEVER.before)).toBe(false);
    expect(hasBoth(NEVER.after)).toBe(false);
    // they are one stretch of days, with an end on either side
    expect(firstDay < NOW && NOW < lastDay).toBe(true);
    for (const [day, past] of [[firstDay, -1], [lastDay, 1]] as const) {
      expect(hasBoth(day)).toBe(true);
      expect(hasBoth(plus(day, past))).toBe(false);
      // and at each end both calendars name a real day
      for (const cal of CALS) {
        const { year, month, day: d } = core.ymdOf(day, cal);
        expect(core.fromYmd(cal, year, month, d)).toBe(day);
      }
    }
  });
  it('are no day at all for a text that is not a date', () => {
    for (const s of ['', 'x', '2026-13-40', '10000-01-01', '0000-12-31']) expect(hasBoth(s)).toBe(false);
  });
});

describe('the arrows', () => {
  it('stop at a first and a last month, in both calendars', () => {
    for (const cal of CALS) {
      const { first, last } = ends[cal];
      expect(first.firstDay < last.firstDay).toBe(true);
      const afterFirst = neighbours(first), beforeLast = neighbours(last);
      expect(afterFirst.prev).toBeUndefined();
      expect(beforeLast.next).toBeUndefined();
      // the months next to them are the calendar's own neighbours, and lead back
      expect(afterFirst.next).toEqual(core.nextMonth(first));
      expect(beforeLast.prev).toEqual(core.prevMonth(last));
      expect(neighbours(afterFirst.next!).prev).toEqual(first);
      expect(neighbours(beforeLast.prev!).next).toEqual(last);
    }
  });
  it('stop only where the core has nothing more to show', () => {
    for (const cal of CALS) {
      const { first, last } = ends[cal];
      // past either end: no month, or a month with no day in both calendars
      expect(nothing(() => core.prevMonth(first))).toBe(true);
      expect(nothing(() => core.nextMonth(last))).toBe(true);
      // the two months themselves can be opened and laid out, and have such a day
      for (const m of [first, last]) {
        expect(showable(m)).toBe(true);
        expect(daysOf(m).some(hasBoth)).toBe(true);
        expect(core.monthGrid(m, 'saturday', NOW).days.some((d) => d.inMonth && hasBoth(d.date))).toBe(true);
      }
      // and they are at the ends of the covered days: within two months of the first and the last one
      expect((at(first.firstDay) - at(firstDay)) / DAY).toBeLessThan(62);
      expect((at(lastDay) - at(last.firstDay)) / DAY).toBeLessThan(62);
    }
  });
  it('have both months everywhere in between', () => {
    for (const cal of CALS) {
      const n = neighbours(core.monthOf(cal, NOW));
      expect(n.prev && n.next).toBeTruthy();
      // across a new year, in both directions
      const jan = monthIn(cal, YEAR[cal], 1)!;
      expect(neighbours(jan).prev).toMatchObject({ year: YEAR[cal] - 1, month: 12 });
      expect(neighbours(neighbours(jan).prev!).next).toEqual(jan);
    }
  });
});

describe('the month and year pickers', () => {
  it('open the months the arrows reach, and no other', () => {
    for (const cal of CALS) {
      const { first, last } = ends[cal];
      for (let month = 1; month <= 12; month++) {
        // in the first year, from its first month on; in the last year, up to its last month
        expect(!!monthIn(cal, first.year, month), `${cal} ${first.year}/${month}`).toBe(month >= first.month);
        expect(!!monthIn(cal, last.year, month), `${cal} ${last.year}/${month}`).toBe(month <= last.month);
        expect(monthIn(cal, YEAR[cal], month)).toEqual(core.makeMonth(cal, YEAR[cal], month));
        expect(monthIn(cal, first.year - 1, month)).toBeUndefined();
        expect(monthIn(cal, last.year + 1, month)).toBeUndefined();
      }
      expect(monthIn(cal, first.year, first.month)).toEqual(first);
      expect(monthIn(cal, last.year, last.month)).toEqual(last);
      for (const month of [0, 13]) expect(monthIn(cal, YEAR[cal], month)).toBeUndefined();
    }
  });
  it('keep the month when the year changes', () => {
    for (const cal of CALS) {
      const m = core.monthOf(cal, NOW);
      expect(monthInYear(m, YEAR[cal] - 100)).toMatchObject({ calendar: cal, year: YEAR[cal] - 100, month: m.month });
      expect(monthInYear(m, YEAR[cal])).toEqual(m);
    }
  });
  it('open the nearest month of a year that is only partly covered', () => {
    for (const cal of CALS) {
      const { first, last } = ends[cal];
      for (let month = 1; month <= 12; month++) {
        const from = monthIn(cal, YEAR[cal], month)!;
        expect(monthInYear(from, first.year)).toMatchObject({ year: first.year, month: Math.max(month, first.month) });
        expect(monthInYear(from, last.year)).toMatchObject({ year: last.year, month: Math.min(month, last.month) });
      }
    }
  });
  it('have no month for a year that is not covered', () => {
    for (const cal of CALS) {
      const m = core.monthOf(cal, NOW);
      for (const y of [0, 1, ends[cal].first.year - 1, ends[cal].last.year + 1, 9999, 10000, -5]) expect(monthInYear(m, y), `${cal} ${y}`).toBeUndefined();
    }
  });
  it('go as far as the arrows do', () => {
    for (const cal of CALS) {
      // from a few years inside, the arrows alone reach the month that the years led to
      for (const [to, last] of [[-1, ends[cal].first], [1, ends[cal].last]] as const) {
        let m = monthInYear(last, last.year - 3 * to)!;
        for (let n: Month | undefined; (n = step(m, to)); ) m = n;
        expect(m).toEqual(last);
      }
    }
  });
});

// The selected day when another month is opened, as in the other apps (the core's clamp_day).
describe('the selected day in another month', () => {
  const P = (y: number, m: number, d: number) => core.fromYmd('persian', y, m, d);
  const pm = (y: number, m: number) => monthIn('persian', y, m)!, gm = (y: number, m: number) => monthIn('gregorian', y, m)!;
  it('keeps its number, in the calendar of that month', () => {
    expect(dayIn(pm(1405, 11), P(1405, 10, 5))).toBe(P(1405, 11, 5));
    expect(dayIn(pm(1405, 9), P(1405, 10, 5))).toBe(P(1405, 9, 5));
    expect(dayIn(pm(1300, 10), P(1405, 10, 5))).toBe(P(1300, 10, 5));
    // 18 December 2026 is 27 Azar 1405: the 18th of a Gregorian month, the 27th of a Persian one
    expect(dayIn(gm(2027, 1), NOW)).toBe('2027-01-18');
    expect(dayIn(pm(1405, 10), NOW)).toBe(P(1405, 10, 27));
    // and a day of the month itself stays
    for (const cal of CALS) expect(dayIn(core.monthOf(cal, NOW), NOW)).toBe(NOW);
  });
  it('is the last day of a shorter month', () => {
    // 31 Farvardin, 30 Mehr, then 29 Esfand, or 30 in a leap year (1403)
    expect(dayIn(pm(1405, 7), P(1405, 1, 31))).toBe(P(1405, 7, 30));
    expect(dayIn(pm(1405, 12), P(1405, 7, 30))).toBe(P(1405, 12, 29));
    expect(dayIn(pm(1403, 12), P(1405, 7, 30))).toBe(P(1403, 12, 30));
    expect(dayIn(pm(1405, 12), P(1405, 1, 31))).toBe(P(1405, 12, 29));
    // 31 January, then 28 February, or 29 in a leap year
    expect(dayIn(gm(2027, 2), '2027-01-31')).toBe('2027-02-28');
    expect(dayIn(gm(2028, 2), '2027-01-31')).toBe('2028-02-29');
    expect(dayIn(gm(2027, 4), '2027-01-31')).toBe('2027-04-30');
    // 32 Khordad 1302 (months had 29 to 32 days then): the last day of Tir, and the 31st of today's months
    const tir = pm(1302, 4);
    expect(dayIn(tir, '1923-06-22')).toBe(plus(tir.firstDay, tir.length - 1));
    expect(dayIn(pm(1405, 3), '1923-06-22')).toBe(P(1405, 3, 31));
  });
  it('is a day the app covers, the nearest one, in the first and the last month', () => {
    for (const cal of CALS) {
      for (const m of [ends[cal].first, ends[cal].last]) {
        const covered = daysOf(m).map((d, i) => (hasBoth(d) ? i + 1 : 0)).filter(Boolean);
        for (const from of [...daysOf(monthIn(cal, YEAR[cal], 1)!), firstDay, lastDay]) {
          const want = Math.min(core.ymdOf(from, cal).day, m.length);
          const got = dayIn(m, from)!;
          expect(hasBoth(got), `${cal} ${from} -> ${got}`).toBe(true);
          expect(core.monthOf(cal, got)).toEqual(m);
          const far = Math.abs(core.ymdOf(got, cal).day - want);
          expect(far, `${cal} ${from} -> ${got}`).toBe(Math.min(...covered.map((d) => Math.abs(d - want))));
        }
      }
    }
    // the first and the last day stay where their own month is opened (a core may have no page for that month)
    for (const day of [firstDay, lastDay]) {
      for (const m of CALS.map((cal) => core.monthOf(cal, day))) if (daysOf(m).includes(day)) expect(dayIn(m, day)).toBe(day);
    }
  });
  it('is none for a text that is not a day the core has', () => {
    const m = core.monthOf('persian', NOW);
    for (const s of ['', 'x', '2026-13-40', NEVER.before, NEVER.after]) expect(dayIn(m, s), s).toBeUndefined();
  });
});

describe('saved pinned dates outside the days the app covers', () => {
  it('are left out, the others keep their order', () => {
    const before = plus(firstDay, -1), after = plus(lastDay, 1);
    const raw = JSON.stringify({ v: 2, pins: ['1500-01-01', lastDay, before, firstDay, after, '2026-12-21', NEVER.after] });
    expect(readPins(raw, NOW)).toEqual([lastDay, firstDay, '2026-12-21']);
  });
});
