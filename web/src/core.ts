// The one place the app talks to the Rust core (gahshomar-core, compiled to WebAssembly).
// Every date calculation goes through here. Dates cross the boundary as ISO strings "YYYY-MM-DD".
// The adapter only reshapes the generated bindings into what the React components want.
export type Cal = 'persian' | 'gregorian';
export type NameSet = 'ir' | 'af';
export type Kind = 'birthday' | 'anniversary' | 'memorial' | 'other';
export type ListKey = 'ME' | 'FAM';
export type Source = ListKey | 'OCC';

export interface DateParts { y: number; m: number; d: number }

export interface YearlyEvent {
  id: string;
  title: string;
  titleEn?: string;
  kind: Kind;
  m: number;
  d: number;
  y?: number | '';
  list: ListKey;
  alarm: number;
  note: string;
  sample?: number;
}

export interface DayItem {
  date: string;
  source: Source;
  event?: YearlyEvent;
  occasion?: { key: string; en: string; fa: string };
  /** Persian year of this occurrence, for ages and counts. */
  year: number;
}

export interface Occurrence { date: string; year: number }

export interface IcsResult { text: string; count: number; end: string }

export interface Core {
  parts(iso: string, cal: Cal): DateParts;
  /** 0 = Sunday … 6 = Saturday */
  weekday(iso: string): number;
  addDays(iso: string, n: number): string;
  daysBetween(from: string, to: string): number;
  monthStart(iso: string, cal: Cal): string;
  monthLength(iso: string, cal: Cal): number;
  stepMonth(monthStartIso: string, cal: Cal, n: number): string;
  monthStarts(year: number, cal: Cal): string[];
  jumpYear(viewIso: string, cal: Cal, year: number): string;
  fromPersian(y: number, m: number, d: number): string | null;
  monthName(m: number, names: NameSet, lang: string): string;
  /** Days in Persian month m of a year that has 30 Esfand (the editor offers 30 Esfand always; the core clamps). */
  persianMonthDays(m: number): number;
  samples(): YearlyEvent[];
  /** Validate and clean events read from storage. Bad ones are dropped. */
  cleanEvents(raw: unknown): YearlyEvent[];
  /** Events from a backup file that are valid and not already in `have`. Throws if the file is not a backup. */
  backupEvents(text: string, have: YearlyEvent[]): YearlyEvent[];
  backupJson(events: YearlyEvent[]): string;
  itemsBetween(events: YearlyEvent[], sources: Source[], from: string, to: string): Map<string, DayItem[]>;
  occurrences(e: YearlyEvent, from: string, to: string): Occurrence[];
  ics(events: YearlyEvent[], today: string, years: number, alarms: boolean, lang: string, names: NameSet): IcsResult;
}

export let core: Core;

export async function initCore(): Promise<void> {
  const { createCore } = await import('./core-wasm');
  core = await createCore();
}
