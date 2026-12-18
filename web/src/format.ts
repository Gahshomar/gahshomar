// Display formatting. All date arithmetic comes from the core; this file only turns
// core results into text. Gregorian names come from the browser's Intl data,
// Persian month names from the core (Iranian or Afghan set).
import { core, type Cal, type NameSet, type YearlyEvent } from './core';
import { strings, type Lang } from './i18n';

export interface Fmt {
  lang: Lang;
  names: NameSet;
  t: ReturnType<typeof strings>;
  num(n: number): string;
  pMonth(m: number): string;
  mname(iso: string, cal: Cal): string;
  long(iso: string, cal: Cal): string;
  dm(iso: string, cal: Cal): string;
  wday(iso: string): string;
  wshort(iso: string): string;
  calName(cal: Cal): string;
  everyText(e: YearlyEvent): string;
  ageText(e: YearlyEvent, year: number): string;
  evTitle(e: YearlyEvent): string;
}

const cache = new Map<string, Intl.DateTimeFormat>();
const dtf = (locale: string, o: Intl.DateTimeFormatOptions) => {
  const k = locale + JSON.stringify(o);
  let f = cache.get(k);
  if (!f) cache.set(k, (f = new Intl.DateTimeFormat(locale, { timeZone: 'UTC', ...o })));
  return f;
};
// An ISO day as a JS Date at noon UTC, only for handing to Intl.
const asDate = (iso: string) => new Date(iso + 'T12:00:00Z');

export function makeFmt(lang: Lang, names: NameSet): Fmt {
  const t = strings(lang);
  const g = (o: Intl.DateTimeFormatOptions) => dtf(lang + '-u-ca-gregory', o);
  const num = (n: number) => Number(n).toLocaleString(lang, { useGrouping: false });
  const pMonth = (m: number) => core.monthName(m, names, lang);
  const f: Fmt = {
    lang, names, t, num, pMonth,
    mname: (iso, cal) => (cal === 'persian' ? pMonth(core.parts(iso, cal).m) : g({ month: 'long' }).format(asDate(iso))),
    long: (iso, cal) => {
      if (cal === 'gregorian') return g({ year: 'numeric', month: 'long', day: 'numeric' }).format(asDate(iso));
      const p = core.parts(iso, cal);
      return num(p.d) + ' ' + pMonth(p.m) + ' ' + num(p.y);
    },
    dm: (iso, cal) => {
      if (cal === 'gregorian') return g({ day: 'numeric', month: 'long' }).format(asDate(iso));
      const p = core.parts(iso, cal);
      return num(p.d) + ' ' + pMonth(p.m);
    },
    wday: (iso) => g({ weekday: 'long' }).format(asDate(iso)),
    wshort: (iso) => g({ weekday: 'short' }).format(asDate(iso)),
    calName: (cal) => t[cal],
    everyText: (e) => t.every(num(e.d) + ' ' + pMonth(e.m)),
    ageText: (e, year) => {
      const n = e.y ? year - e.y : 0;
      return n > 0 ? t.age[e.kind](n) : '';
    },
    evTitle: (e) => (e.sample && lang !== 'fa' && e.titleEn ? e.titleEn : e.title),
  };
  return f;
}

export const other = (c: Cal): Cal => (c === 'persian' ? 'gregorian' : 'persian');
// Persian and Arabic-Indic digits typed by the user, read as ASCII digits.
export const digits = (s: string) =>
  String(s)
    .replace(/[۰-۹]/g, (x) => String('۰۱۲۳۴۵۶۷۸۹'.indexOf(x)))
    .replace(/[٠-٩]/g, (x) => String('٠١٢٣٤٥٦٧٨٩'.indexOf(x)));
