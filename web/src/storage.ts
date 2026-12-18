// Prefs and events live in this browser's localStorage only. Pins are per visit.
import { core, type Cal, type NameSet, type Source, type YearlyEvent } from './core';
import { LANGS, S, type Lang } from './i18n';

export interface Prefs { lang: Lang; cal: Cal; src: Source[]; week: number; names: NameSet }

const KEY = 'gahshomar.webapp.v1';
const DEFAULTS: Prefs = { lang: 'fa', cal: 'persian', src: ['ME', 'FAM', 'OCC'], week: 6, names: 'ir' };

export function loadSaved(): { prefs: Prefs; events: YearlyEvent[] } {
  let saved: { events?: unknown; prefs?: Partial<Prefs> } | null = null;
  try { saved = JSON.parse(localStorage.getItem(KEY) || 'null'); } catch { saved = null; }
  const prefs: Prefs = { ...DEFAULTS };
  const sp = saved?.prefs || {};
  if (typeof sp.lang === 'string' && S[sp.lang] && LANGS.some((l) => l.code === sp.lang)) prefs.lang = sp.lang;
  if (sp.cal === 'persian' || sp.cal === 'gregorian') prefs.cal = sp.cal;
  if ([0, 1, 6].includes(sp.week as number)) prefs.week = sp.week as number;
  if (sp.names === 'ir' || sp.names === 'af') prefs.names = sp.names;
  if (Array.isArray(sp.src)) prefs.src = sp.src.filter((k): k is Source => k === 'ME' || k === 'FAM' || k === 'OCC');
  if (!prefs.src.includes('OCC')) prefs.src.push('OCC');
  const events = saved && Array.isArray(saved.events) ? core.cleanEvents(saved.events) : core.samples();
  return { prefs, events };
}

export function saveState(prefs: Prefs, events: YearlyEvent[]) {
  try { localStorage.setItem(KEY, JSON.stringify({ v: 2, events, prefs })); } catch { /* storage full or blocked */ }
}
