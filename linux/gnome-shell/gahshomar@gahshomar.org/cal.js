// Persian and Gregorian dates for the top-bar extension, from the core's
// tables (tables.js, generated from gahshomar-core). No GNOME imports here, so
// the tests run it with plain gjs. Days are counted from 1970-01-01 ("u").

import {TABLES as T} from './tables.js';

const DAY_MS = 86400000;
export const PERSIAN = 'persian';
export const GREGORIAN = 'gregorian';

/// Today in the local time zone, as a day number.
export function today(now = new Date()) {
    return Math.floor(Date.UTC(now.getFullYear(), now.getMonth(), now.getDate()) / DAY_MS);
}

// Day number of 1 Farvardin of every year in the table, and one past the last.
const STARTS = (() => {
    const s = [T.firstNowruz];
    for (let i = 0; i < T.leaps.length; i++)
        s.push(s[i] + (T.leaps[i] === '1' ? 366 : 365));
    return s;
})();

export const FIRST_DAY = STARTS[0];
export const LAST_DAY = STARTS[STARTS.length - 1] - 1;

export function inRange(u) {
    return u >= FIRST_DAY && u <= LAST_DAY;
}

function yearIndex(u) {
    let lo = 0, hi = STARTS.length - 2;
    while (lo < hi) {
        const mid = (lo + hi + 1) >> 1;
        if (STARTS[mid] <= u)
            lo = mid;
        else
            hi = mid - 1;
    }
    return lo;
}

/// Whether the year has 366 days.
export function isLeap(y) {
    return T.leaps[y - T.firstYear] === '1';
}

// The months of 1290 to 1303 had 29 to 32 days (a month began as the sun entered its
// sign): the core's table has a character a month, '0' for 29 days to '3' for 32. Every
// other year has today's months.
function oldMonths(y) {
    if (y < T.oldFirstYear || y > T.oldLastYear)
        return null;
    const at = (y - T.oldFirstYear) * 12;
    return Array.from(T.oldMonths.slice(at, at + 12), c => Number(c) + 29);
}

export function monthLength(cal, y, m) {
    if (cal === PERSIAN)
        return oldMonths(y)?.[m - 1] ?? (m <= 6 ? 31 : m < 12 ? 30 : isLeap(y) ? 30 : 29);
    return new Date(Date.UTC(y, m, 0)).getUTCDate();
}

/// {y, m, d} of day u in the Persian calendar.
export function persian(u) {
    const i = yearIndex(u);
    const y = T.firstYear + i;
    let doy = u - STARTS[i];
    const old = oldMonths(y);
    if (old) {
        let m = 0;
        while (m < 11 && doy >= old[m])
            doy -= old[m++];
        return {y, m: m + 1, d: doy + 1};
    }
    const m = doy < 186 ? Math.floor(doy / 31) + 1 : Math.floor((doy - 186) / 30) + 7;
    const d = doy < 186 ? doy % 31 + 1 : (doy - 186) % 30 + 1;
    return {y, m, d};
}

export function fromPersian(y, m, d) {
    const old = oldMonths(y);
    const before = old
        ? old.slice(0, m - 1).reduce((a, b) => a + b, 0)
        : m <= 7 ? (m - 1) * 31 : 186 + (m - 7) * 30;
    return STARTS[y - T.firstYear] + before + d - 1;
}

export function gregorian(u) {
    const t = new Date(u * DAY_MS);
    return {y: t.getUTCFullYear(), m: t.getUTCMonth() + 1, d: t.getUTCDate()};
}

export function fromGregorian(y, m, d) {
    return Math.floor(Date.UTC(y, m - 1, d) / DAY_MS);
}

export function ymd(u, cal) {
    return cal === PERSIAN ? persian(u) : gregorian(u);
}

export function fromYmd(cal, y, m, d) {
    return cal === PERSIAN ? fromPersian(y, m, d) : fromGregorian(y, m, d);
}

/// 0 = Sunday ... 6 = Saturday. 1970-01-01 was a Thursday.
export function weekday(u) {
    return ((u + 4) % 7 + 7) % 7;
}

const WEEK_STARTS = {sunday: 0, monday: 1, saturday: 6};

// ---- words ----

export function digits(s, lang) {
    s = String(s);
    return lang === 'fa' ? s.replace(/[0-9]/g, c => String.fromCharCode(0x06f0 + Number(c))) : s;
}

function L(lang) {
    return T[lang === 'fa' ? 'fa' : 'en'];
}

export function monthName(cal, m, lang, names) {
    const t = L(lang);
    return cal === PERSIAN ? t.months[names === 'afghan' ? 'afghan' : 'iranian'][m - 1] : t.gmonths[m - 1];
}

export function weekdayName(u, lang) {
    return L(lang).weekdays[weekday(u)];
}

export function calendarName(cal, lang) {
    return L(lang).calendars[cal === PERSIAN ? 0 : 1];
}

export function str(lang, key) {
    return L(lang).s[key];
}

/// The core's sentence for a day of 1300 to 1303, that a document of the time may differ by a
/// day; '' from 1304 on. (The tables start at 1300.)
export function dateNote(u, lang) {
    return inRange(u) && persian(u).y <= T.oldLastYear ? L(lang).oldDate : '';
}

/// "27 Azar 1405", "December 18, 2026", "۲۷ آذر ۱۴۰۵".
export function longDate(u, cal, lang, names) {
    const p = ymd(u, cal);
    const m = monthName(cal, p.m, lang, names);
    if (cal === GREGORIAN && lang !== 'fa')
        return `${m} ${p.d}, ${p.y}`;
    return `${digits(p.d, lang)} ${m} ${digits(p.y, lang)}`;
}

export function dayMonth(u, cal, lang, names) {
    const p = ymd(u, cal);
    const m = monthName(cal, p.m, lang, names);
    if (cal === GREGORIAN && lang !== 'fa')
        return `${m} ${p.d}`;
    return `${digits(p.d, lang)} ${m}`;
}

export const PANEL_STYLES = ['date', 'weekday', 'short', 'numeric'];

/// The top-bar text: the Persian date only, in one of the fixed styles.
export function panelText(u, style, lang, names) {
    const p = persian(u);
    switch (style) {
    case 'weekday':
        return `${weekdayName(u, lang)} ${longDate(u, PERSIAN, lang, names)}`;
    case 'short':
        return dayMonth(u, PERSIAN, lang, names);
    case 'numeric':
        return digits(`${p.y}/${String(p.m).padStart(2, '0')}/${String(p.d).padStart(2, '0')}`, lang);
    default:
        return longDate(u, PERSIAN, lang, names);
    }
}

/// "Today", "Tomorrow", "in 3 days".
export function countdown(n, lang) {
    if (n === 0)
        return str(lang, 'todayWord');
    if (n === 1)
        return str(lang, 'tomorrow');
    const days = str(lang, n === 1 ? 'day' : 'days').replace('{}', digits(n, lang));
    return str(lang, 'inN').replace('{}', days);
}

// ---- occasions ----

/// The occasions that fall in Persian year y, as the core lists them: [{key, u}].
export function occasionsInYear(y) {
    if (y < T.firstYear || y > T.lastYear)
        return [];
    return T.occasions.map(o => {
        // A day the year's month lacks (Azar had 29 days in some of 1290 to 1303) is the
        // month's last day, as in the core.
        if (o.m)
            return {key: o.key, u: fromPersian(y, o.m, Math.min(o.d, monthLength(PERSIAN, y, o.m)))};
        // The evening (Tuesday) before the last Wednesday of the year: it is in the
        // year's own last week, before the Nowruz of the next year.
        const nowruz = STARTS[y - T.firstYear + 1];
        const back = (weekday(nowruz) - 3 + 7) % 7;
        return {key: o.key, u: nowruz - (back === 0 ? 7 : back) - 1};
    });
}

export function occasionsBetween(from, to) {
    const out = [];
    for (let y = persian(from).y; y <= persian(to).y; y++) {
        for (const o of occasionsInYear(y)) {
            if (o.u >= from && o.u <= to)
                out.push(o);
        }
    }
    return out.sort((a, b) => a.u - b.u);
}

export function occasionName(key, lang) {
    const i = T.occasions.findIndex(o => o.key === key);
    return i < 0 ? key : L(lang).occasions[i];
}

// ---- the month grid ----

/// Six weeks (or as many as the month needs) of cells: {u, label, inMonth}.
export function monthGrid(cal, y, m, weekStart, lang) {
    const first = fromYmd(cal, y, m, 1);
    const n = monthLength(cal, y, m);
    const ws = WEEK_STARTS[weekStart] ?? 6;
    const lead = (weekday(first) - ws + 7) % 7;
    const weeks = Math.ceil((lead + n) / 7);
    const cells = [];
    for (let i = 0; i < weeks * 7; i++) {
        const u = first - lead + i;
        cells.push({u, label: digits(ymd(u, cal).d, lang), inMonth: i >= lead && i < lead + n});
    }
    return cells;
}

/// Column headings of the grid, from the first day of the week.
export function weekdayHeads(weekStart, lang) {
    const ws = WEEK_STARTS[weekStart] ?? 6;
    return [0, 1, 2, 3, 4, 5, 6].map(i => L(lang).narrow[(ws + i) % 7]);
}

/// The month after (delta 1) or before (delta -1).
export function stepMonth(y, m, delta) {
    const k = y * 12 + (m - 1) + delta;
    return {y: Math.floor(k / 12), m: k % 12 + 1};
}

export const COLORS = {event: T.eventColor, occasion: T.occasionColor};
