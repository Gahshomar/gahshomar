// What the front page of gahshomar.org (site/index.html) shows of the calendar: today's date, the
// next occasion with its countdown, and the names of the occasions. That page is plain HTML with a
// small script and has no date rules of its own. After its first paint it loads this file, which
// the web app's build writes to a fixed address (app/site-core.js, see vite.config.ts), and with it
// the same WebAssembly core the app runs on. So the page says what every app says, and an occasion
// that is added or moved in the core needs no change to the page.
import { core, initCore, type Lang } from './core';

/** Loads the core. The page calls this once, before anything else here. */
export const init = initCore;
// The core itself, for the page's test, which works out what the page should say.
export { core };

export interface SiteToday {
  /** The day, as "2026-12-18". The page keeps it to see when the date has changed. */
  iso: string;
  /** "Friday" */
  weekday: string;
  /** "27 Azar 1405" */
  persian: string;
  /** "December 18, 2026" */
  gregorian: string;
  /** The next occasion, one that is today included; none if the core has no occasion in the year ahead. */
  next?: { name: string; days: number; /** `days` in the language's digits */ count: string };
}

/** How far ahead the next occasion is looked for: every occasion comes once a year. */
const YEAR_AHEAD = 366;

/** Today (or the day `iso`) in both calendars, and the occasion that comes next. */
export function today(lang: Lang, iso: string = core.todayLocal()): SiteToday {
  const next = core.occasionsBetween(iso, core.addDays(iso, YEAR_AHEAD))[0];
  const name = next && core.occasionName(next.key, lang);
  const days = next ? core.daysBetween(iso, next.date) : 0;
  return {
    iso,
    weekday: core.weekdayName(core.weekdayOf(iso), lang, false),
    persian: core.formatDate(iso, 'persian', 'long', lang, 'iranian'),
    gregorian: core.formatDate(iso, 'gregorian', 'long', lang, 'iranian'),
    ...(name ? { next: { name, days, count: core.formatNumber(days, lang) } } : {}),
  };
}

/** The names of all the occasions the apps show, in the core's own order. */
export function occasions(lang: Lang, iso: string = core.todayLocal()): string[] {
  const keys = new Set(core.occasionsInYear(core.ymdOf(iso, 'persian').year).map((o) => o.key));
  return [...keys].map((k) => core.occasionName(k, lang)).filter((n): n is string => !!n);
}
