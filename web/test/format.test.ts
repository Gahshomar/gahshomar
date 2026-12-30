// Checks that the web layer and the Rust core agree, using the real WebAssembly build.
import { readFileSync } from 'node:fs';
import { beforeAll, describe, expect, it } from 'vitest';
import { core } from '../src/core';
import { makeFmt } from '../src/format';
import { detectLang, S } from '../src/i18n';
import { TOUR } from '../src/tourSpec';
import { defaultPrefs, readPins } from '../src/storage';

// Sara's birthday, 28 Azar, born 1371 (an example event as the app stores it).
const SARA = JSON.stringify([{ id: 's1', title: 'تولد سارا', titleEn: "Sara's birthday", m: 9, d: 28, y: 1371, alarm: 1, note: '', sample: true }]);

beforeAll(() => {
  core.initSync({ module: readFileSync(new URL('../node_modules/gahshomar-wasm/gahshomar_wasm_bg.wasm', import.meta.url)) });
});

describe('format', () => {
  it('words dates in Persian with Persian digits', () => {
    const f = makeFmt('fa', 'iranian');
    expect(f.long('2026-12-18', 'persian')).toBe('۲۷ آذر ۱۴۰۵');
    expect(f.wday('2026-12-18')).toBe('جمعه');
    expect(f.num(1405)).toBe('۱۴۰۵');
  });
  it('uses Afghan month names when asked', () => {
    expect(makeFmt('fa', 'afghan').long('2026-12-18', 'persian')).toBe('۲۷ قوس ۱۴۰۵');
  });
  it('titles occasions and sample events in English', () => {
    const f = makeFmt('en', 'iranian');
    const book = core.EventBook.fromJson(SARA);
    const [first, second] = book.upcoming('2026-12-18', 365, { occasions: true });
    expect(f.itemTitle(first, book.get(first.id))).toBe("Sara's birthday");
    expect(f.years(first.ordinal)).toBe('34 years');
    expect(f.itemTitle(second, undefined)).toBe('Yalda night');
  });
});

// 1290 to 1303: the months of the time, which had 29 to 32 days (core/README.md).
describe('dates before 1304', () => {
  it('gives the day as written at the time', () => {
    expect(core.fromYmd('persian', 1299, 12, 3)).toBe('1921-02-21');
    expect(core.weekdayOf('1921-02-21')).toBe('monday');
    expect(core.ymdOf('1923-06-22', 'persian')).toEqual({ year: 1302, month: 3, day: 32 });
    expect(core.fromYmd('persian', 1303, 12, 30)).toBe('1925-03-20');
    expect(core.fromYmd('persian', 1304, 1, 11)).toBe('1925-03-31');
    expect(() => core.fromYmd('persian', 1290, 1, 31)).toThrow(/invalidDate/);
  });
  it('draws a month of 32 days', () => {
    const m = core.makeMonth('persian', 1302, 3);
    expect(m.length).toBe(32);
    expect(core.monthLength('persian', 1302, 3)).toBe(32);
    const grid = new core.EventBook().monthGrid(m, 'saturday', '2026-12-18', { occasions: true });
    const inMonth = grid.days.filter((d) => d.inMonth);
    expect(inMonth.map((d) => d.dayOfMonth)).toEqual(Array.from({ length: 32 }, (_, i) => i + 1));
    expect(grid.days.length % 7).toBe(0);
    expect(grid.days.length).toBeLessThanOrEqual(42);
    // a yearly event's day list stays today's: 31 days in Khordad
    expect(core.maxMonthLength('persian', 3)).toBe(31);
  });
  it('says that a document of the time may differ by a day, and nothing from 1304 on', () => {
    const en = makeFmt('en', 'iranian'), fa = makeFmt('fa', 'iranian');
    expect(en.long('1921-02-21', 'persian')).toBe('3 Esfand 1299');
    expect(makeFmt('en', 'afghan').long('1921-02-21', 'persian')).toBe('3 Hut 1299');
    expect(en.note('1921-02-21')).toContain('1290 to 1303');
    expect(en.note('1921-02-21')).toContain('may differ by a day');
    expect(fa.note('1921-02-21')).toContain('۱۲۹۰');
    expect(en.note('1906-08-05')).toContain('counted back');
    expect(en.note('1925-03-21')).toBeUndefined();
    expect(fa.note('2026-12-18')).toBeUndefined();
  });
});

describe('event book', () => {
  it('reads back what the app stores', () => {
    const book = core.EventBook.fromJson(SARA);
    const record = JSON.stringify({ v: 2, events: JSON.parse(book.toJson()), prefs: { lang: 'en' } });
    expect(core.EventBook.fromJson(record).events()).toHaveLength(book.events().length);
  });
  it('accepts a new event without optional fields', () => {
    const book = new core.EventBook();
    expect(book.upsert({ id: 'x', title: 'Mine', m: 12, d: 30, alarm: 0, note: '' }, '2026-12-18')).toBeUndefined();
  });
});

describe('first visit language', () => {
  it('follows the first browser language the app has', () => {
    expect(detectLang(['fa-IR', 'en'])).toEqual({ lang: 'fa', afghan: false });
    expect(detectLang(['fa'])).toEqual({ lang: 'fa', afghan: false });
    expect(detectLang(['fa-AF'])).toEqual({ lang: 'fa', afghan: true });
    expect(detectLang(['fa-Arab-AF'])).toEqual({ lang: 'fa', afghan: true });
    expect(detectLang(['prs'])).toEqual({ lang: 'fa', afghan: true });
    expect(detectLang(['prs-AF', 'en'])).toEqual({ lang: 'fa', afghan: true });
    expect(detectLang(['en-US', 'fa'])).toEqual({ lang: 'en', afghan: false });
    expect(detectLang(['de-CH', 'fa-IR'])).toEqual({ lang: 'fa', afghan: false });
    expect(detectLang(['de-CH', 'fr'])).toEqual({ lang: 'en', afghan: false });
    expect(detectLang([])).toEqual({ lang: 'en', afghan: false });
  });
  it("starts with that language's calendar and week", () => {
    expect(defaultPrefs(['fa-IR'])).toEqual({ lang: 'fa', cal: 'persian', occasions: true, week: 6, names: 'iranian', side: 420, month: 500, side3: 340 });
    expect(defaultPrefs(['prs-AF'])).toMatchObject({ lang: 'fa', names: 'afghan' });
    expect(defaultPrefs(['en-GB'])).toEqual({ lang: 'en', cal: 'gregorian', occasions: true, week: 1, names: 'iranian', side: 420, month: 500, side3: 340 });
  });
});

describe('tour', () => {
  it('every step has its text in both languages', () => {
    for (const lang of ['fa', 'en'] as const) for (const { id } of TOUR) expect(S[lang]?.tour?.[id]?.[0], `${lang} ${id}`).toBeTruthy();
  });
});

describe('saved pinned dates', () => {
  const read = (pins: unknown) => readPins(JSON.stringify({ v: 2, pins }), '2026-12-18');
  it('keeps the order, and an empty list', () => {
    expect(read(['2027-03-21', '2026-12-21'])).toEqual(['2027-03-21', '2026-12-21']);
    expect(read([])).toEqual([]);
  });
  it('starts with only today when none were saved', () => {
    for (const raw of [null, '{"v":2}', 'not json']) expect(readPins(raw, '2026-12-18')).toEqual(['2026-12-18']);
  });
  it('drops only what is not a date, and repeats', () => {
    expect(read(['2026-12-21', 'x', null, 5, '2026-13-40', '2026-12-21'])).toEqual(['2026-12-21']);
  });
  it('drops a date the calendar does not have (before 1 Farvardin 1178 or after 3000)', () => {
    expect(read(['1789-07-14', '1799-03-20', '1799-03-21', '3622-03-20', '3622-03-21'])).toEqual(['1799-03-21', '3622-03-20']);
  });
});

describe('the ends of the calendar', () => {
  it('has a month page for every day, in both calendars', () => {
    for (const iso of ['1799-03-21', '1799-04-02', '2026-12-18', '3622-03-20']) {
      for (const cal of ['persian', 'gregorian'] as const) {
        const m = core.monthOf(cal, iso);
        const days = new core.EventBook().monthGrid(m, 'saturday', iso, { occasions: true }).days;
        expect(days.every((d) => d.date >= '1799-03-21' && d.date <= '3622-03-20')).toBe(true);
      }
    }
  });
});
