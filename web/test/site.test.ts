// What the website's front page takes from the core (src/site.ts), against the real WebAssembly
// build. No occasion's date is written down here: the core is asked, so an occasion that is added
// or moved there changes both sides of each comparison.
import { readFileSync } from 'node:fs';
import { beforeAll, describe, expect, it } from 'vitest';
import { core } from '../src/core';
import { occasions, today } from '../src/site';

beforeAll(() => {
  core.initSync({ module: readFileSync(new URL('../node_modules/gahshomar-wasm/gahshomar_wasm_bg.wasm', import.meta.url)) });
});

const DAY = '2026-12-30';
const all = { occasions: true };

describe('today on the front page', () => {
  it('is the day in both calendars, in the words of the core', () => {
    expect(today('en', DAY)).toMatchObject({ iso: DAY, weekday: 'Wednesday', persian: '9 Dey 1405', gregorian: 'December 30, 2026' });
    expect(today('fa', DAY)).toMatchObject({ iso: DAY, weekday: 'چهارشنبه', persian: '۹ دی ۱۴۰۵', gregorian: '۳۰ دسامبر ۲۰۲۶' });
  });
  it('counts to the occasion that the apps list first in Coming up', () => {
    // every day of two years: the same next occasion as the app's own list, and the same days
    const book = new core.EventBook();
    for (let i = 0; i < 731; i++) {
      const iso = core.addDays('2026-03-01', i);
      const first = book.upcoming(iso, 366, all)[0];
      const next = today('en', iso).next!;
      expect(next.name, iso).toBe(core.occasionName(first.id, 'en'));
      expect(next.days, iso).toBe(core.daysBetween(iso, first.date));
      expect(next.days).toBeGreaterThanOrEqual(0);
    }
  });
  it('says zero days on the day of an occasion, and one on the day before', () => {
    const next = core.occasionsBetween(DAY, core.addDays(DAY, 366))[0];
    expect(today('en', next.date).next).toEqual({ name: core.occasionName(next.key, 'en'), days: 0, count: '0' });
    expect(today('fa', core.addDays(next.date, -1)).next).toEqual({ name: core.occasionName(next.key, 'fa'), days: 1, count: '۱' });
  });
  it('writes the count in the digits of the language', () => {
    const fa = today('fa', DAY).next!, en = today('en', DAY).next!;
    expect(fa.days).toBe(en.days);
    expect(en.count).toBe(String(en.days));
    expect(fa.count).toBe(core.formatNumber(en.days, 'fa'));
    expect(fa.count).toMatch(/^[۰-۹]+$/);
  });
});

describe('the occasions on the front page', () => {
  it('are all the occasions of the core, each once, by its name', () => {
    const keys = [...new Set(core.occasionsBetween(DAY, core.addDays(DAY, 365)).map((o) => o.key))];
    for (const lang of ['en', 'fa'] as const) {
      const names = occasions(lang, DAY);
      expect(names).toHaveLength(keys.length);
      expect(new Set(names).size).toBe(names.length);
      expect([...names].sort()).toEqual(keys.map((k) => core.occasionName(k, lang)!).sort());
    }
  });
  it('are the same list on every day of the year', () => {
    const names = occasions('en', DAY);
    for (const iso of ['2026-03-20', '2026-03-21', '2027-03-20', '2027-03-21', '2027-07-01']) expect(occasions('en', iso)).toEqual(names);
  });
});
