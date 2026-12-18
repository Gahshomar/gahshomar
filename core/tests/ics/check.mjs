// Independent check of Gahshomar's .ics exports, written without the core:
// - the raw bytes: valid UTF-8, CRLF line ends, no line over 75 octets (RFC 5545 3.1);
// - ical.js (Mozilla's parser, the one Thunderbird uses) parses every file;
// - every event's dates are recomputed from scratch with the ICU calendar built
//   into Node (ICU4C, not the ICU4X the core uses): for each day in the export
//   range, does its Persian (or Gregorian) date match the event's rule?
//   The export must hold exactly those days, no more, no fewer;
// - all-day DTSTART/DTEND, unique and stable UIDs, titles, and that each
//   reminder fires at 9:00 local time on the right day.
//
//   node check.mjs <fixtures-dir>     (fixtures from `cargo run --example ics_fixtures`)

import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import assert from 'node:assert/strict';
import ICAL from 'ical.js';

const dir = process.argv[2];
if (!dir) throw new Error('usage: node check.mjs <fixtures-dir>');
const manifest = JSON.parse(readFileSync(join(dir, 'manifest.json'), 'utf8'));

const DAY = 864e5;
const persianFmt = new Intl.DateTimeFormat('en-u-ca-persian-nu-latn', { timeZone: 'UTC', year: 'numeric', month: 'numeric', day: 'numeric' });
const fromIso = (s) => new Date(s + 'T12:00:00Z');
const iso = (d) => d.toISOString().slice(0, 10);
const ymd = (d, cal) => {
  if (cal === 'gregorian') return { y: d.getUTCFullYear(), m: d.getUTCMonth() + 1, d: d.getUTCDate() };
  const p = persianFmt.formatToParts(d), g = (t) => +p.find((x) => x.type === t).value;
  return { y: g('year'), m: g('month'), d: g('day') };
};

// Does day `d` carry event `e`? Built only from the calendar's own day numbers:
// the event's day, or the last day of the month when the month is shorter.
function matches(e, d) {
  const cal = e.cal || 'persian', p = ymd(d, cal);
  if (p.m !== e.m) return null;
  if (e.y && p.y < e.y) return null;
  const isLast = ymd(new Date(d.getTime() + DAY), cal).m !== p.m;
  if (p.d === e.d || (isLast && p.d < e.d)) return p;
  return null;
}

const persianDigits = (s) => s.replace(/[0-9]/g, (c) => '۰۱۲۳۴۵۶۷۸۹'[c]);
let totalEvents = 0;

for (const f of manifest.files) {
  const bytes = readFileSync(join(dir, f.file));
  const text = new TextDecoder('utf-8', { fatal: true }).decode(bytes); // throws on bad UTF-8

  // Raw format.
  assert.ok(text.endsWith('\r\n'), `${f.file}: ends with CRLF`);
  assert.ok(!/[^\r]\n/.test(text) && !/\r[^\n]/.test(text), `${f.file}: only CRLF line ends`);
  for (const line of text.split('\r\n')) {
    assert.ok(Buffer.byteLength(line, 'utf8') <= 75, `${f.file}: line over 75 octets: ${line}`);
  }

  // Parse.
  const cal = new ICAL.Component(ICAL.parse(text));
  assert.equal(cal.name, 'vcalendar');
  assert.equal(cal.getFirstPropertyValue('version'), '2.0');
  assert.ok(cal.getFirstPropertyValue('prodid'));
  const vevents = cal.getAllSubcomponents('vevent');
  assert.equal(vevents.length, f.dates, `${f.file}: VEVENT count`);
  totalEvents += vevents.length;

  const uids = new Set();
  const got = new Map(); // event id -> [iso]
  for (const ve of vevents) {
    const ev = new ICAL.Event(ve);
    const uid = ev.uid;
    assert.ok(!uids.has(uid), `${f.file}: duplicate UID ${uid}`);
    uids.add(uid);
    assert.ok(ve.getFirstPropertyValue('dtstamp'), `${uid}: DTSTAMP`);
    const start = ev.startDate, end = ev.endDate;
    assert.ok(start.isDate && end.isDate, `${uid}: all-day (VALUE=DATE)`);
    const s = new Date(Date.UTC(start.year, start.month - 1, start.day, 12));
    const e2 = new Date(Date.UTC(end.year, end.month - 1, end.day, 12));
    assert.equal(e2 - s, DAY, `${uid}: lasts one day`);
    const id = manifest.events.find((e) => uid === `${e.id}-${iso(s).replace(/-/g, '')}@gahshomar.org`)?.id;
    assert.ok(id, `${uid}: UID is <event id>-<YYYYMMDD>@gahshomar.org`);
    const e = manifest.events.find((x) => x.id === id);
    if (!got.has(id)) got.set(id, []);
    got.get(id).push(iso(s));

    // Title: the event's title, then the yearly count when it has a start year.
    assert.ok(ev.summary.startsWith(e.title), `${uid}: SUMMARY starts with the title`);
    const p = matches(e, s);
    assert.ok(p, `${uid}: ${iso(s)} is not on ${e.cal || 'persian'} ${e.m}/${e.d}`);
    if (e.y) {
      const n = p.y - e.y, shown = f.lang === 'fa' ? persianDigits(String(n)) : String(n);
      if (n > 0) assert.ok(ev.summary.includes(shown), `${uid}: SUMMARY shows the count ${n}: ${ev.summary}`);
    }
    assert.equal(ev.description.includes(e.note.split('\n')[0]), true, `${uid}: note in DESCRIPTION`);

    // Reminders: 9:00 local on the day, or N days before.
    const alarms = ve.getAllSubcomponents('valarm');
    if (f.includeReminders && e.alarm >= 0) {
      assert.equal(alarms.length, 1, `${uid}: one VALARM`);
      const a = alarms[0];
      assert.equal(a.getFirstPropertyValue('action'), 'DISPLAY');
      assert.ok(a.getFirstPropertyValue('description'), `${uid}: VALARM DESCRIPTION (required for DISPLAY)`);
      const trig = a.getFirstPropertyValue('trigger');
      assert.ok(trig instanceof ICAL.Duration, `${uid}: TRIGGER is a duration relative to the start`);
      const fire = start.clone();
      fire.isDate = false; // midnight at the start of the all-day event, local time
      fire.addDuration(trig);
      const want = new Date(s.getTime() - e.alarm * DAY);
      assert.deepEqual([fire.year, fire.month, fire.day, fire.hour, fire.minute], [want.getUTCFullYear(), want.getUTCMonth() + 1, want.getUTCDate(), 9, 0], `${uid}: reminder ${e.alarm} days before at 9:00`);
    } else {
      assert.equal(alarms.length, 0, `${uid}: no VALARM`);
    }
  }

  // Every day in the range that carries an event must be exported, and nothing else.
  for (const e of manifest.events) {
    const want = [];
    for (let d = fromIso(f.from); d <= fromIso(f.until); d = new Date(d.getTime() + DAY)) if (matches(e, d)) want.push(iso(d));
    assert.deepEqual(got.get(e.id) || [], want, `${f.file}: dates of ${e.id}`);
    assert.ok(want.length >= f.years - 1, `${f.file}: ${e.id} has about one date a year`);
  }
}

// The edge cases really were exercised.
const all = readFileSync(join(dir, manifest.files[0].file), 'utf8');
assert.ok(all.includes('UID:leapday-20280229@'), 'a real 29 February');
assert.ok(all.includes('UID:leapday-20270228@'), '29 February moved to 28 February in a common year');
const afghan = readFileSync(join(dir, 'fa-afghan-20y.ics'), 'utf8');
assert.ok(afghan.includes('UID:esfand30-20250320@'), '30 Esfand 1403 (leap year), on the first exported day');
assert.ok(afghan.includes('UID:esfand30-20260320@'), '30 Esfand moved to 29 Esfand in 1404');
assert.ok(afghan.replace(/\r\n /g, '').includes('حوت'), 'Afghan month names');

console.log(`ical.js + ICU: ${manifest.files.length} files, ${totalEvents} events: ok`);
