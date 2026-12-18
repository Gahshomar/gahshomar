// Checks that the web layer and the Rust core agree, using the real WebAssembly build.
import { readFileSync } from 'node:fs';
import { beforeAll, describe, expect, it } from 'vitest';
import { core } from '../src/core';
import { makeFmt } from '../src/format';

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
