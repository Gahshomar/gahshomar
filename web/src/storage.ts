// Prefs and events live in this browser's localStorage only; pins are per visit.
// The record is { v: 2, events, prefs }; the core reads the events back.
import { core, type Cal, type EventBook, type MonthNames } from './core';
import { LANGS } from './i18n';
import type { Lang } from './core';

export interface Prefs { lang: Lang; cal: Cal; occasions: boolean; week: number; names: MonthNames }

const KEY = 'gahshomar.webapp.v1';
const DEFAULTS: Prefs = { lang: 'fa', cal: 'persian', occasions: true, week: 6, names: 'iranian' };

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
  const prefs: Prefs = { ...DEFAULTS };
  try {
    const sp = (raw && JSON.parse(raw).prefs) || {};
    if (LANGS.some((l) => l.code === sp.lang)) prefs.lang = sp.lang;
    if (sp.cal === 'persian' || sp.cal === 'gregorian') prefs.cal = sp.cal;
    if ([0, 1, 6].includes(sp.week)) prefs.week = sp.week;
    if (sp.names === 'afghan') prefs.names = 'afghan';
    if (typeof sp.occasions === 'boolean') prefs.occasions = sp.occasions;
  } catch { /* keep defaults */ }
  return { prefs, book, first: !raw };
}

export function saveState(prefs: Prefs, book: EventBook) {
  try { localStorage.setItem(KEY, JSON.stringify({ v: 2, events: JSON.parse(book.toJson()), prefs })); } catch { /* storage full or blocked */ }
}
