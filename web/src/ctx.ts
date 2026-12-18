import { createContext, useContext } from 'react';
import type { Fmt } from './format';
import type { Cal, EventBook, ListId } from './core';

// Event lists, each with its own colour. Their names come from the core (listName).
export const LISTS: { key: ListId; color: string }[] = [
  { key: 'ME', color: '#3584e4' },
  { key: 'FAM', color: '#e66100' },
  { key: 'OCC', color: '#9141ac' },
];
export const listColor = (k: ListId) => LISTS.find((s) => s.key === k)!.color;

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
