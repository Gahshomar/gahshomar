// Text for the screen. Every date, name and count is worded by the core; this file only
// binds the current language and month-name set so components can call f.long(day, cal).
import { core, type Cal, type Item, type Lang, type Month, type MonthNames, type YearlyEvent } from './core';
import { strings } from './i18n';

export function makeFmt(lang: Lang, names: MonthNames) {
  const t = strings(lang);
  return {
    lang, names, t,
    /** Between parts of one line. Persian uses "، ": a middle dot reads like the Persian zero (۰). */
    sep: lang === 'fa' ? '، ' : ' · ',
    num: (n: number) => core.formatNumber(n, lang),
    long: (iso: string, cal: Cal) => core.formatDate(iso, cal, 'long', lang, names),
    dm: (iso: string, cal: Cal) => core.formatDate(iso, cal, 'dayMonth', lang, names),
    monthTitle: (m: Month) => core.formatDate(m.firstDay, m.calendar, 'monthYear', lang, names),
    monthName: (cal: Cal, m: number) => core.monthName(cal, m, lang, names),
    /** What to say with a date before 1304: a document of the time may differ by a day. */
    note: (iso: string) => core.dateNote(iso, lang),
    wday: (iso: string) => core.weekdayName(core.weekdayOf(iso), lang, false),
    wshort: (iso: string) => core.weekdayName(core.weekdayOf(iso), lang, true),
    calName: (cal: Cal) => core.calendarName(cal, lang),
    days: (n: number) => core.daysText(n, lang),
    every: (e: YearlyEvent) => core.everyText(e, lang, names),
    /** "34 years" on an event's 34th return; empty without a start year. */
    years: (n: number | undefined) => (n && n > 0 ? core.yearsText(n, lang) : ''),
    title: (e: YearlyEvent) => core.displayTitle(e, lang),
    /** Title of a day item: the user's event, or a cultural occasion. */
    itemTitle: (it: Item, ev: YearlyEvent | undefined) =>
      it.kind === 'event' ? (ev ? core.displayTitle(ev, lang) : '') : core.occasionName(it.id, lang) ?? it.id,
  };
}
export type Fmt = ReturnType<typeof makeFmt>;

export const other = (c: Cal): Cal => (c === 'persian' ? 'gregorian' : 'persian');
