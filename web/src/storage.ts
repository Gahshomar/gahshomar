// Prefs and events live in this browser's localStorage only; pins are per visit.
// The record keeps the prototype's shape ({ v: 2, events, prefs }), which the core reads back.
import { core, type Cal, type EventBook, type ListId, type MonthNames } from './core';
import { LANGS } from './i18n';
import type { Lang } from './core';

export interface Prefs { lang: Lang; cal: Cal; lists: ListId[]; week: number; names: MonthNames }

const KEY = 'gahshomar.webapp.v1';
const DEFAULTS: Prefs = { lang: 'fa', cal: 'persian', lists: ['ME', 'FAM', 'OCC'], week: 6, names: 'iranian' };

export function loadSaved(): { prefs: Prefs; book: EventBook } {
  let raw: string | null = null;
  try { raw = localStorage.getItem(KEY); } catch { raw = null; }
  let book: EventBook;
  let hasEvents = false;
  try { hasEvents = !!raw && 'events' in JSON.parse(raw); } catch { hasEvents = true; /* unreadable: handled below */ }
  // Samples only for a first visit (or settings saved without events); never in place of real events.
  if (!raw || !hasEvents) book = core.EventBook.withSamples();
  else {
    try {
      book = core.EventBook.fromJson(raw);
    } catch {
      // Never lose what we could not read: keep a copy before the app saves over it.
      try { localStorage.setItem(KEY + '.unreadable.' + Date.now(), raw); } catch { /* full */ }
      book = new core.EventBook();
    }
  }
  const prefs: Prefs = { ...DEFAULTS, lists: [...DEFAULTS.lists] };
  try {
    const sp = (raw && JSON.parse(raw).prefs) || {};
    if (LANGS.some((l) => l.code === sp.lang)) prefs.lang = sp.lang;
    if (sp.cal === 'persian' || sp.cal === 'gregorian') prefs.cal = sp.cal;
    if ([0, 1, 6].includes(sp.week)) prefs.week = sp.week;
    // The prototype stored 'ir' and 'af'.
    if (sp.names === 'afghan' || sp.names === 'af') prefs.names = 'afghan';
    const l = Array.isArray(sp.lists) ? sp.lists : Array.isArray(sp.src) ? sp.src : null;
    if (l) prefs.lists = l.filter((k: unknown): k is ListId => k === 'ME' || k === 'FAM' || k === 'OCC');
  } catch { /* keep defaults */ }
  return { prefs, book };
}

export function saveState(prefs: Prefs, book: EventBook) {
  try { localStorage.setItem(KEY, JSON.stringify({ v: 2, events: JSON.parse(book.toJson()), prefs })); } catch { /* storage full or blocked */ }
}
