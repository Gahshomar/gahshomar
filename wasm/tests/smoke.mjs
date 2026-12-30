// Smoke test of the built package (wasm-pack build --target web), run with Node:
//   node wasm/tests/smoke.mjs
import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import * as g from '../pkg/gahshomar_wasm.js';

g.initSync({ module: readFileSync(new URL('../pkg/gahshomar_wasm_bg.wasm', import.meta.url)) });

const today = '2026-12-18';
assert.deepEqual(g.ymdOf(today, 'persian'), { year: 1405, month: 9, day: 27 });
assert.equal(g.fromYmd('persian', 1405, 1, 1), '2026-03-21');
assert.throws(() => g.fromYmd('persian', 1404, 12, 30), /invalidDate/);
assert.throws(() => g.addDays('2026-02-30', 1), /badIsoDate/);
assert.equal(g.weekdayOf(today), 'friday');
assert.equal(g.daysBetween('2026-12-18', '2027-03-21'), 93);

// 1290 to 1303: the months of the time (29 to 32 days), and the note for a date before 1304.
assert.equal(g.fromYmd('persian', 1299, 12, 3), '1921-02-21');
assert.deepEqual(g.ymdOf('1923-06-22', 'persian'), { year: 1302, month: 3, day: 32 });
assert.equal(g.monthLength('persian', 1302, 3), 32);
assert.equal(g.monthLength('persian', 1405, 13), undefined);
assert.equal(g.isLeapYear('persian', 1300), true);
assert.equal(g.isLeapYear('persian', 1303), false);
assert.equal(g.monthLength('persian', 1303, 12), 30);
assert.match(g.dateNote('1921-02-21', 'en'), /1290 to 1303.*may differ by a day/);
assert.equal(g.dateNote(today, 'en'), undefined);

const m = g.monthOf('persian', today);
assert.deepEqual(m, { calendar: 'persian', year: 1405, month: 9, firstDay: '2026-11-22', length: 30 });
assert.equal(g.nextMonth(m).firstDay, '2026-12-22');
assert.equal(g.monthsOfYear('persian', 1405).length, 12);
assert.equal(g.monthWithYear(m, 1404).year, 1404);

// The ends of the core's range: 1 Farvardin 1178 to the last day of 3000. Nothing is
// given outside it, by any function, and nothing breaks the page: an error to catch.
const [first, last] = ['1799-03-21', '3622-03-20'];
assert.equal(g.fromYmd('persian', 1178, 1, 1), first);
assert.equal(g.fromYmd('persian', 3000, 12, 30), last);
assert.equal(g.daysBetween(first, last), 665836);
assert.equal(g.addDays(first, 665836), last);
for (const out of [
  () => g.fromYmd('persian', 1177, 12, 29), () => g.fromYmd('persian', 3001, 1, 1),
  () => g.fromYmd('gregorian', 1799, 3, 20), () => g.fromYmd('gregorian', 3622, 3, 21),
  () => g.ymdOf('1799-03-20', 'persian'), () => g.weekdayOf('3622-03-21'), () => g.ymdOf('1700-01-01', 'gregorian'),
  () => g.addDays(first, -1), () => g.addDays(last, 1), () => g.addDays(today, 2147483647), () => g.addDays(today, -2147483648),
  () => g.makeMonth('persian', 1178, 1), () => g.makeMonth('persian', 3000, 12),
  () => g.makeMonth('gregorian', 1799, 3), () => g.makeMonth('gregorian', 3622, 3),
  () => g.prevMonth(g.makeMonth('persian', 1178, 2)), () => g.nextMonth(g.makeMonth('persian', 3000, 11)),
]) assert.throws(out, /outOfRange/);
// The first and the last month page, in every week: whole weeks of days that all convert.
for (const [cal, y, mo] of [['persian', 1178, 2], ['persian', 3000, 11], ['gregorian', 1799, 4], ['gregorian', 3622, 2]]) {
  for (const ws of ['saturday', 'sunday', 'monday']) {
    const days = new g.EventBook().monthGrid(g.makeMonth(cal, y, mo), ws, today, { occasions: true }).days;
    assert.equal(days.length % 7, 0);
    assert.ok(days.every((d) => d.date >= first && d.date <= last && g.ymdOf(d.date, 'persian').year >= 1178));
  }
}
// A day in a month that has no page opens the page next to it, in both calendars.
assert.deepEqual([g.monthOf('persian', first).month, g.monthOf('gregorian', first).month], [2, 4]);
assert.deepEqual([g.monthOf('persian', last).month, g.monthOf('gregorian', last).month], [11, 2]);

// An occasion belongs to the Persian year it falls in; Mehregan is on 10 Mehr.
const y1405 = g.occasionsInYear(1405);
assert.deepEqual([y1405[0].key, y1405[0].date], ['nowruz', '2026-03-21']);
assert.deepEqual([y1405.at(-1).key, y1405.at(-1).date, y1405.at(-1).persianYear], ['chaharshanbe-suri', '2027-03-16', 1405]);
assert.equal(y1405.find((o) => o.key === 'mehregan').date, g.fromYmd('persian', 1405, 7, 10));
assert.deepEqual(g.occasionsBetween('2027-03-01', '2027-03-21').map((o) => o.persianYear), [1405, 1406]);

const welcome = g.EventBook.withWelcome(today);
assert.equal(welcome.events().length, 1);
assert.equal(welcome.itemsOn(today, { occasions: false }).length, 1);

// Sara's birthday (28 Azar, born 1371), from stored JSON; unknown fields are ignored.
const book = g.EventBook.fromJson(JSON.stringify({ v: 3, events: [
  { id: 's1', title: 'تولد سارا', titleEn: "Sara's birthday", m: 9, d: 28, y: 1371, alarm: 1, note: '', sample: true, unknown: 'x' },
] }));
const all = { occasions: true };
const grid = book.monthGrid(m, 'saturday', today, all);
assert.equal(grid.weekdays[0], 'saturday');
assert.equal(grid.days.filter((d) => d.isToday).length, 1);
const sara = grid.days.find((d) => d.date === '2026-12-19');
assert.equal(sara.hasEvents, true);
assert.equal(sara.hasOccasions, false);
assert.equal(grid.days.find((d) => d.date === '2026-12-21').hasOccasions, true);
assert.equal(book.monthGrid(m, 'saturday', today, { occasions: false }).days.find((d) => d.date === '2026-12-21').hasOccasions, false);

const up = book.upcoming(today, 365, all);
assert.equal(up[0].id, 's1');
assert.equal(up[0].ordinal, 34);
assert.equal(up[0].kind, 'event');
assert.equal(up[1].kind, 'occasion');
assert.equal(g.occasionName('yalda', 'fa'), 'شب یلدا');

assert.equal(book.upsert({ id: 'x', title: '', m: 1, d: 1, alarm: -1, note: '' }, today), 'emptyTitle');
assert.equal(book.upsert({ id: 'x', title: 'Mine', m: 12, d: 30, alarm: 0, note: '' }, today), undefined);
assert.equal(book.get('x').title, 'Mine');
const copy = g.EventBook.fromJson(book.toJson());
assert.equal(copy.events().length, 2);
const empty = new g.EventBook();
assert.equal(empty.mergeBackup(book.toBackupJson()), 2);
assert.equal(g.yearsText(34, 'fa'), '۳۴ سال');
assert.throws(() => empty.mergeBackup('{}'), /notABackup/);

const ics = book.exportIcs(['s1'], { from: today, years: 20, includeReminders: true, lang: 'en', monthNames: 'iranian', stamp: '20261218T120000Z' });
assert.equal(ics.events, 1);
assert.ok(ics.text.includes('SUMMARY:Sara\'s birthday (34 years)\r\n'));

assert.deepEqual(g.pinRows(['2026-12-18', '2026-01-01']).map((r) => r.fromPrevious), [undefined, -351]);
assert.equal(g.formatDate(today, 'persian', 'long', 'fa', 'afghan'), '۲۷ قوس ۱۴۰۵');
assert.equal(g.monthName('gregorian', 12, 'fa', 'iranian'), 'دسامبر');
assert.equal(g.normalizeDigits('۱۴۰۵'), '1405');
assert.equal(g.validateEvent({ id: 'a', title: 'a', m: 7, d: 31, alarm: 1, note: '' }, today), 'badDay');
assert.match(g.todayLocal(), /^\d{4}-\d{2}-\d{2}$/);
// Optional fields present but undefined, as TypeScript spreads leave them.
assert.equal(g.validateEvent({ id: 'u', title: 'u', cal: undefined, m: 1, d: 1, y: undefined, titleEn: undefined, sample: undefined, note: undefined, alarm: -1 }, today), undefined);
assert.equal(book.upsert({ id: 'u', title: 'u', m: 1, d: 1, y: undefined, sample: undefined, note: undefined, alarm: -1 }, today), undefined);
console.log('wasm smoke test: ok');
