// How far the app goes (src/range.ts), against the real WebAssembly build. The app covers the days
// that the core has in both calendars: 1 Farvardin 1178 (21 March 1799) to the last day of Esfand
// 3000 (20 March 3622). These tests hold whether the core itself answers with a wrong Persian date
// outside those years or refuses to, because range.ts asks for the month, which it always refused.
import { readFileSync } from 'node:fs';
import { beforeAll, describe, expect, it } from 'vitest';
import { core } from '../src/core';
import { hasBoth, monthIn, monthInYear, neighbours, showable } from '../src/range';
import { readPins } from '../src/storage';

beforeAll(() => {
  core.initSync({ module: readFileSync(new URL('../node_modules/gahshomar-wasm/gahshomar_wasm_bg.wasm', import.meta.url)) });
});

const FIRST = '1799-03-21', LAST = '3622-03-20';

describe('the days the app covers', () => {
  it('are those with both calendars', () => {
    expect(hasBoth(FIRST)).toBe(true);
    expect(hasBoth(LAST)).toBe(true);
    expect(hasBoth('2026-12-18')).toBe(true);
    expect(hasBoth('1799-03-20')).toBe(false);
    expect(hasBoth('3622-03-21')).toBe(false);
    expect(hasBoth('0001-01-01')).toBe(false);
    expect(hasBoth('9999-12-31')).toBe(false);
  });
  it('are no day at all for a text that is not a date', () => {
    for (const s of ['', 'x', '2026-13-40', '10000-01-01', '0000-12-31']) expect(hasBoth(s)).toBe(false);
  });
});

describe('the arrows', () => {
  it('have no month before the first Persian month, nor after the last', () => {
    const first = core.monthOf('persian', FIRST), last = core.monthOf('persian', LAST);
    expect(neighbours(first).prev).toBeUndefined();
    expect(neighbours(first).next).toMatchObject({ year: first.year, month: 2 });
    expect(neighbours(last).next).toBeUndefined();
    expect(neighbours(last).prev).toMatchObject({ year: last.year, month: 11 });
  });
  it('stop the Gregorian months where the Persian ones stop', () => {
    const first = core.monthOf('gregorian', FIRST), last = core.monthOf('gregorian', LAST);
    expect(first).toMatchObject({ year: 1799, month: 3 });
    expect(neighbours(first).prev).toBeUndefined();
    expect(neighbours(first).next).toMatchObject({ year: 1799, month: 4 });
    expect(neighbours(last).next).toBeUndefined();
    expect(neighbours(last).prev).toMatchObject({ year: 3622, month: 2 });
  });
  it('have both months everywhere in between', () => {
    for (const cal of ['persian', 'gregorian'] as const) {
      const n = neighbours(core.monthOf(cal, '2026-12-18'));
      expect(n.prev && n.next).toBeTruthy();
      // across a new year, in both directions
      const jan = monthIn(cal, cal === 'persian' ? 1405 : 2026, 1)!;
      expect(neighbours(jan).prev).toMatchObject({ month: 12 });
      expect(neighbours(neighbours(jan).prev!).next).toEqual(jan);
    }
  });
  it('walk from the first month to its neighbour and back', () => {
    for (const cal of ['persian', 'gregorian'] as const) {
      const first = core.monthOf(cal, FIRST);
      expect(neighbours(neighbours(first).next!).prev).toEqual(first);
    }
  });
});

describe('the month and year pickers', () => {
  it('open only months that have a covered day', () => {
    expect(monthIn('gregorian', 1799, 2)).toBeUndefined();
    expect(monthIn('gregorian', 1799, 3)).toBeDefined();
    expect(monthIn('gregorian', 3622, 3)).toBeDefined();
    expect(monthIn('gregorian', 3622, 4)).toBeUndefined();
    expect(monthIn('persian', core.monthOf('persian', FIRST).year - 1, 12)).toBeUndefined();
    expect(monthIn('persian', core.monthOf('persian', LAST).year + 1, 1)).toBeUndefined();
    expect(monthIn('persian', 1405, 13)).toBeUndefined();
    expect(showable(core.monthOf('gregorian', FIRST))).toBe(true);
  });
  it('keep the month when the year changes', () => {
    const azar = core.monthOf('persian', '2026-12-18');
    expect(monthInYear(azar, 1300)).toMatchObject({ year: 1300, month: 9 });
    expect(monthInYear(azar, core.monthOf('persian', FIRST).year)).toMatchObject({ month: 9 });
  });
  it('open the nearest month of a year that is only partly covered', () => {
    expect(monthInYear(core.makeMonth('gregorian', 2026, 1), 1799)).toMatchObject({ year: 1799, month: 3 });
    expect(monthInYear(core.makeMonth('gregorian', 2026, 12), 3622)).toMatchObject({ year: 3622, month: 3 });
    expect(monthInYear(core.makeMonth('gregorian', 2026, 6), 1799)).toMatchObject({ year: 1799, month: 6 });
  });
  it('have no month for a year that is not covered', () => {
    const azar = core.monthOf('persian', '2026-12-18');
    for (const y of [0, 1, 1000, core.monthOf('persian', FIRST).year - 1, core.monthOf('persian', LAST).year + 1, 9999]) expect(monthInYear(azar, y)).toBeUndefined();
    const dec = core.makeMonth('gregorian', 2026, 12);
    for (const y of [0, 1, 1798, 3623, 9999, 10000]) expect(monthInYear(dec, y)).toBeUndefined();
  });
});

describe('saved pinned dates outside the days the app covers', () => {
  it('are left out, the others keep their order', () => {
    const raw = JSON.stringify({ v: 2, pins: ['1500-01-01', LAST, '1799-03-20', FIRST, '3622-03-21', '2026-12-21'] });
    expect(readPins(raw, '2026-12-18')).toEqual([LAST, FIRST, '2026-12-21']);
  });
});
