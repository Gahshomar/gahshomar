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

const m = g.monthOf('persian', today);
assert.deepEqual(m, { calendar: 'persian', year: 1405, month: 9, firstDay: '2026-11-22', length: 30 });
assert.equal(g.nextMonth(m).firstDay, '2026-12-22');
assert.equal(g.monthsOfYear('persian', 1405).length, 12);
assert.equal(g.monthWithYear(m, 1404).year, 1404);

const welcome = g.EventBook.withWelcome(today);
assert.equal(welcome.events().length, 1);
assert.equal(welcome.itemsOn(today, { lists: ['ME'] }).length, 1);

const book = g.EventBook.withSamples();
const all = { lists: ['ME', 'FAM', 'OCC'] };
const grid = book.monthGrid(m, 'saturday', today, all);
assert.equal(grid.weekdays[0], 'saturday');
assert.equal(grid.days.filter((d) => d.isToday).length, 1);
const sara = grid.days.find((d) => d.date === '2026-12-19');
assert.deepEqual(sara.lists, ['FAM']);
assert.deepEqual(grid.days.find((d) => d.date === '2026-12-21').lists, ['OCC']);

const up = book.upcoming(today, 365, all);
assert.equal(up[0].id, 's1');
assert.equal(up[0].ordinal, 34);
assert.equal(g.occasionName('yalda', 'fa'), 'شب یلدا');

assert.equal(book.upsert({ id: 'x', title: '', kind: 'other', m: 1, d: 1, list: 'ME', alarm: -1, note: '' }, today), 'emptyTitle');
assert.equal(book.upsert({ id: 'x', title: 'Mine', kind: 'other', m: 12, d: 30, list: 'ME', alarm: 0 }, today), undefined);
// events no longer need a type; old records with one still load
assert.equal(book.get('x').title, 'Mine');
const copy = g.EventBook.fromJson(book.toJson());
assert.equal(copy.events().length, 6);
const empty = new g.EventBook();
assert.equal(empty.mergeBackup(book.toBackupJson()), 6);
// events no longer need a type; old records with one still load
assert.equal(empty.upsert({ id: 'nk', title: 'No type', m: 2, d: 2, list: 'ME', alarm: -1 }, today), undefined);
assert.equal(empty.get('nk').title, 'No type');
assert.equal(g.yearsText(34, 'fa'), '۳۴ سال');
assert.throws(() => empty.mergeBackup('{}'), /notABackup/);

const ics = book.exportIcs(['s1'], { from: today, years: 20, includeReminders: true, lang: 'en', monthNames: 'iranian', stamp: '20261218T120000Z' });
assert.equal(ics.events, 1);
assert.ok(ics.text.includes('SUMMARY:Sara\'s birthday (34 years)\r\n'));

assert.deepEqual(g.pinRows(['2026-12-18', '2026-01-01']).map((r) => r.fromPrevious), [undefined, -351]);
assert.equal(g.pinSpan(['2026-12-18']), undefined);
assert.equal(g.formatDate(today, 'persian', 'long', 'fa', 'afghan'), '۲۷ قوس ۱۴۰۵');
assert.equal(g.monthName('gregorian', 12, 'fa', 'iranian'), 'دسامبر');
assert.equal(g.normalizeDigits('۱۴۰۵'), '1405');
assert.equal(g.validateEvent({ id: 'a', title: 'a', kind: 'birthday', m: 7, d: 31, list: 'ME', alarm: 1 }, today), 'badDay');
assert.match(g.todayLocal(), /^\d{4}-\d{2}-\d{2}$/);
// Optional fields present but undefined, as TypeScript spreads leave them.
assert.equal(g.validateEvent({ id: 'u', title: 'u', kind: 'other', cal: undefined, m: 1, d: 1, y: undefined, titleEn: undefined, sample: undefined, note: undefined, list: 'ME', alarm: -1 }, today), undefined);
assert.equal(book.upsert({ id: 'u', title: 'u', kind: 'other', m: 1, d: 1, y: undefined, sample: undefined, list: 'ME', alarm: -1 }, today), undefined);
console.log('wasm smoke test: ok');
