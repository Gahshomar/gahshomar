// Prefs and events live in this browser's localStorage only; pins are per visit.
// The record is { v: 2, events, prefs }; the core reads the events back.
import { core, type Cal, type EventBook, type MonthNames } from './core';
import { detectLang, LANGS } from './i18n';
import type { Lang } from './core';

// `side`: the width of the side column on wide screens, in CSS pixels (the user can drag it).
export interface Prefs { lang: Lang; cal: Cal; occasions: boolean; week: number; names: MonthNames; side: number }
export const SIDE = { min: 300, max: 720, def: 420 };

const KEY = 'gahshomar.webapp.v1';

// What a first visit starts with: the browser's language, that language's main calendar and first
// day of the week.
export function defaultPrefs(tags: readonly string[]): Prefs {
  const { lang, afghan } = detectLang(tags);
  const l = LANGS.find((x) => x.code === lang)!;
  return { lang, cal: l.main, occasions: true, week: l.week, names: afghan ? 'afghan' : 'iranian', side: SIDE.def };
}

function browserLangs(): readonly string[] {
  try { return navigator.languages?.length ? navigator.languages : [navigator.language]; } catch { return []; }
}

export function loadSaved(today: string): { prefs: Prefs; book: EventBook; first: boolean } {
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
      // Never lose what we could not read: keep a copy before the app saves over it.
      try { localStorage.setItem(KEY + '.unreadable.' + Date.now(), raw); } catch { /* full */ }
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
  } catch { /* keep defaults */ }
  return { prefs, book, first: !raw };
}

export function saveState(prefs: Prefs, book: EventBook) {
  try { localStorage.setItem(KEY, JSON.stringify({ v: 2, events: JSON.parse(book.toJson()), prefs })); } catch { /* storage full or blocked */ }
}
