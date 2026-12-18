import { createContext, useContext } from 'react';
import type { Fmt } from './format';
import type { Cal, EventBook, ListId } from './core';

// There is one calendar of the user's own events, plus the cultural occasions.
// ('FAM' is still read from old backups and shown like any personal event.)
export const listColor = (k: ListId) => (k === 'OCC' ? '#9141ac' : '#3584e4');
/** What the core should show: all of the user's events, and the occasions if wanted. */
export const filterFor = (occasions: boolean): ListId[] => (occasions ? ['ME', 'FAM', 'OCC'] : ['ME', 'FAM']);

export interface AppCtx {
  f: Fmt;
  cal: Cal;
  today: string;
  rtl: boolean;
  book: EventBook;
  toast(msg: string): void;
}
export const Ctx = createContext<AppCtx>(null as unknown as AppCtx);
export const useApp = () => useContext(Ctx);
