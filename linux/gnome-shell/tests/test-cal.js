// The extension's date logic against the core: gjs -m linux/gnome-shell/tests/test-cal.js
// Every golden value in tables.js (Persian dates across 200 years, occasions,
// panel texts in both languages and month-name sets) must match exactly.

import * as C from '../gahshomar@gahshomar.org/cal.js';
import {GOLDEN} from '../gahshomar@gahshomar.org/tables.js';
import System from 'system';

let fails = 0;
const check = (ok, what) => {
    if (!ok) {
        fails++;
        print(`FAIL ${what}`);
    }
};

for (const [u, y, m, d] of GOLDEN.days) {
    const p = C.persian(u);
    check(p.y === y && p.m === m && p.d === d, `persian(${u}) = ${JSON.stringify(p)}, want ${y}-${m}-${d}`);
    check(C.fromPersian(y, m, d) === u, `fromPersian(${y}, ${m}, ${d}) = ${C.fromPersian(y, m, d)}, want ${u}`);
}

const occ = {};
for (const y of [1300, 1303, 1404, 1405, 1406, 1420]) {
    for (const o of C.occasionsInYear(y))
        occ[`${o.key}@${o.u}`] = true;
}
for (const [key, u] of GOLDEN.occasions)
    check(occ[`${key}@${u}`], `occasion ${key} on ${u}`);

for (const [u, lang, afghan, style, text] of GOLDEN.texts) {
    const names = afghan ? 'afghan' : 'iranian';
    const got = style === 'gregorian' ? C.longDate(u, C.GREGORIAN, lang, names) : C.panelText(u, style, lang, names);
    check(got === text, `${style} ${lang} ${names} ${u}: "${got}", want "${text}"`);
}

// The sentence under a date of 1300 to 1303 is the core's, and no other date has one.
for (const [u, lang, text] of GOLDEN.notes)
    check(C.dateNote(u, lang) === text, `dateNote(${u}, ${lang}) = "${C.dateNote(u, lang)}", want "${text}"`);
check(GOLDEN.notes.some(n => n[2].includes('may differ by a day')) && GOLDEN.notes.some(n => n[2] === ''), 'notes of both kinds are tested');

// Grids: every month of a few years has its days in order, starting on the week's first day.
for (const cal of [C.PERSIAN, C.GREGORIAN]) {
    for (const ws of ['saturday', 'sunday', 'monday']) {
        // 1302 is one of the years whose months had 29 to 32 days.
        for (const y of cal === C.PERSIAN ? [1405, 1302] : [2026, 1923]) {
            for (let m = 1; m <= 12; m++) {
                const cells = C.monthGrid(cal, y, m, ws, 'en');
                const days = cells.filter(c => c.inMonth);
                check(days.length === C.monthLength(cal, y, m), `${cal} ${y}-${m} has ${days.length} days`);
                check(days[0].label === '1', `${cal} ${y}-${m} starts on ${days[0].label}`);
                check(days[days.length - 1].label === String(days.length), `${cal} ${y}-${m} ends on ${days[days.length - 1].label}`);
                check(cells.length % 7 === 0 && cells.length <= 42, `${cal} ${y}-${m} whole weeks, six at most`);
                check(C.weekday(cells[0].u) === {sunday: 0, monday: 1, saturday: 6}[ws], `${cal} ${y}-${m} ${ws} first column`);
            }
        }
    }
}
check(C.monthLength(C.PERSIAN, 1302, 3) === 32, 'Khordad 1302 has 32 days');
check(C.fromPersian(1302, 3, 32) === C.fromGregorian(1923, 6, 22), '32 Khordad 1302 is 1923-06-22');
check(C.fromPersian(1303, 12, 30) === C.fromGregorian(1925, 3, 20), '30 Esfand 1303 is 1925-03-20');
check(JSON.stringify(C.persian(C.fromGregorian(1925, 3, 21))) === '{"y":1304,"m":1,"d":1}', 'Nowruz 1304');
check(C.countdown(3, 'en') === 'in 3 days', `countdown en: ${C.countdown(3, 'en')}`);
check(C.countdown(1, 'fa') === 'فردا', `countdown fa 1: ${C.countdown(1, 'fa')}`);
check(C.countdown(36, 'fa') === '۳۶ روز دیگر', `countdown fa: ${C.countdown(36, 'fa')}`);
check(C.today(new Date(2026, 11, 18, 23, 59)) === C.fromGregorian(2026, 12, 18), 'today() uses the local date');

print(`${GOLDEN.days.length} dates, ${GOLDEN.occasions.length} occasions, ${GOLDEN.texts.length} texts, ${GOLDEN.notes.length} notes; ${fails} problem(s)`);
System.exit(fails ? 1 : 0);
