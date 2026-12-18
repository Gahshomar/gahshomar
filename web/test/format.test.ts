// Checks that the web layer and the Rust core agree, using the real WebAssembly build.
import { readFileSync } from 'node:fs';
import { beforeAll, describe, expect, it } from 'vitest';
import { core } from '../src/core';
import { makeFmt } from '../src/format';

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
    const book = core.EventBook.withSamples();
    const [first, second] = book.upcoming('2026-12-18', 365, { lists: ['ME', 'FAM', 'OCC'] });
    expect(f.itemTitle(first, book.get(first.id))).toBe("Sara's birthday");
    expect(f.ordinal('birthday', first.ordinal)).toBe('turns 34');
    expect(f.itemTitle(second, undefined)).toBe('Yalda night');
  });
});

describe('event book', () => {
  it('reads back what the app stores, including the prototype record', () => {
    const book = core.EventBook.withSamples();
    const record = JSON.stringify({ v: 2, events: JSON.parse(book.toJson()), prefs: { lang: 'en' } });
    expect(core.EventBook.fromJson(record).events()).toHaveLength(book.events().length);
  });
  it('accepts a new event without optional fields', () => {
    const book = new core.EventBook();
    expect(book.upsert({ id: 'x', title: 'Mine', kind: 'other', m: 12, d: 30, list: 'ME', alarm: 0, note: '' }, '2026-12-18')).toBeUndefined();
  });
});
