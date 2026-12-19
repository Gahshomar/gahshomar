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
for (const y of [1404, 1405, 1406, 1420]) {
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

// Grids: every month of a few years has its days in order, starting on the week's first day.
for (const cal of [C.PERSIAN, C.GREGORIAN]) {
    for (const ws of ['saturday', 'monday', 'sunday']) {
        for (let m = 1; m <= 12; m++) {
            const y = cal === C.PERSIAN ? 1405 : 2026;
            const cells = C.monthGrid(cal, y, m, ws, 'en');
            const days = cells.filter(c => c.inMonth);
            check(days.length === C.monthLength(cal, y, m), `${cal} ${y}-${m} has ${days.length} days`);
            check(days[0].label === '1', `${cal} ${y}-${m} starts on ${days[0].label}`);
            check(cells.length % 7 === 0, `${cal} ${y}-${m} whole weeks`);
            check(C.weekday(cells[0].u) === {sunday: 0, monday: 1, saturday: 6}[ws], `${cal} ${y}-${m} ${ws} first column`);
        }
    }
}
check(C.countdown(3, 'en') === 'in 3 days', `countdown en: ${C.countdown(3, 'en')}`);
check(C.countdown(1, 'fa') === 'فردا', `countdown fa 1: ${C.countdown(1, 'fa')}`);
check(C.countdown(36, 'fa') === '۳۶ روز دیگر', `countdown fa: ${C.countdown(36, 'fa')}`);
check(C.today(new Date(2026, 11, 18, 23, 59)) === C.fromGregorian(2026, 12, 18), 'today() uses the local date');

print(`${GOLDEN.days.length} dates, ${GOLDEN.occasions.length} occasions, ${GOLDEN.texts.length} texts; ${fails} problem(s)`);
System.exit(fails ? 1 : 0);
