// Settings, events and pinned dates live in this browser's localStorage only.
// The record is { v: 2, events, prefs, pins }; the core reads the events back.
import { core, type Cal, type EventBook, type MonthNames } from './core';
import { detectLang, LANGS } from './i18n';
import type { Lang } from './core';
import { hasBoth } from './range';

// `side`: the width of the side column on wide screens, in CSS pixels (the user can drag it).
// `month`, `side3`: the widths of the month and the side column when the window is wide enough for three panes.
export interface Prefs { lang: Lang; cal: Cal; occasions: boolean; week: number; names: MonthNames; side: number; month: number; side3: number }
export const SIDE = { min: 300, max: 720, def: 420 };
export const MONTH3 = { min: 420, max: 900, def: 500 };
export const SIDE3 = { min: 300, max: 720, def: 340 };

const KEY = 'gahshomar.webapp.v1';

// What a first visit starts with: the browser's language, that language's main calendar and first
// day of the week.
export function defaultPrefs(tags: readonly string[]): Prefs {
  const { lang, afghan } = detectLang(tags);
  const l = LANGS.find((x) => x.code === lang)!;
  return { lang, cal: l.main, occasions: true, week: l.week, names: afghan ? 'afghan' : 'iranian', side: SIDE.def, month: MONTH3.def, side3: SIDE3.def };
}

function browserLangs(): readonly string[] {
  try { return navigator.languages?.length ? navigator.languages : [navigator.language]; } catch { return []; }
}

// The pinned dates in a saved record, in the user's order (none is a choice too). Without a list,
// only today is pinned. A pinned date is shown in both calendars, so one that the core does not
// have in both (range.ts) is left out: the table could not draw its row.
export function readPins(raw: string | null, today: string): string[] {
  try {
    const saved: unknown = raw && JSON.parse(raw).pins;
    if (Array.isArray(saved)) return [...new Set(saved.filter(isDate))];
  } catch { /* unreadable: start again */ }
  return [today];
}

function isDate(iso: unknown): iso is string {
  return typeof iso === 'string' && hasBoth(iso);
}

// Whether the saved record pins a date that readPins leaves out: one pinned before the app stopped
// at the days it has in both calendars. Anything written like a date counts, so the answer does
// not hang on what the core makes of a day it does not cover.
function pinsLeftOut(raw: string): boolean {
  try {
    const saved: unknown = JSON.parse(raw).pins;
    return Array.isArray(saved) && saved.some((p) => typeof p === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(p) && !hasBoth(p));
  } catch {
    return false;
  }
}

// Never lose what the app could not read or can no longer show: keep a copy before it saves over it.
function keepCopy(raw: string) {
  try { localStorage.setItem(KEY + '.unreadable.' + Date.now(), raw); } catch { /* full */ }
}

export function loadSaved(today: string): { prefs: Prefs; book: EventBook; pins: string[]; first: boolean } {
  let raw: string | null = null;
  try { raw = localStorage.getItem(KEY); } catch { raw = null; }
  let book: EventBook;
  let hasEvents = false;
  try { hasEvents = !!raw && 'events' in JSON.parse(raw); } catch { hasEvents = true; /* unreadable: handled below */ }
  // A first visit (or settings saved without events) starts with one example event today;
  // never in place of real events.
  if (!raw || !hasEvents) book = core.EventBook.withWelcome(today);
  else {
    try {
      book = core.EventBook.fromJson(raw);
    } catch {
      keepCopy(raw);
      book = new core.EventBook();
    }
  }
  let prefs: Prefs = defaultPrefs(browserLangs());
  try {
    const sp = (raw && JSON.parse(raw).prefs) || {};
    // A language picked before wins; the other settings default to that language's.
    if (LANGS.some((l) => l.code === sp.lang)) prefs = defaultPrefs([sp.lang]);
    if (sp.cal === 'persian' || sp.cal === 'gregorian') prefs.cal = sp.cal;
    if ([0, 1, 6].includes(sp.week)) prefs.week = sp.week;
    if (sp.names === 'afghan' || sp.names === 'iranian') prefs.names = sp.names;
    if (typeof sp.occasions === 'boolean') prefs.occasions = sp.occasions;
    if (typeof sp.side === 'number' && sp.side >= SIDE.min && sp.side <= SIDE.max) prefs.side = Math.round(sp.side);
    if (typeof sp.side3 === 'number' && sp.side3 >= SIDE3.min && sp.side3 <= SIDE3.max) prefs.side3 = Math.round(sp.side3);
    if (typeof sp.month === 'number' && sp.month >= MONTH3.min && sp.month <= MONTH3.max) prefs.month = Math.round(sp.month);
  } catch { /* keep defaults */ }
  if (raw && pinsLeftOut(raw)) keepCopy(raw);
  return { prefs, book, pins: readPins(raw, today), first: !raw };
}

export function saveState(prefs: Prefs, book: EventBook, pins: string[]) {
  try { localStorage.setItem(KEY, JSON.stringify({ v: 2, events: JSON.parse(book.toJson()), prefs, pins })); } catch { /* storage full or blocked */ }
}
