import { createContext, useContext } from 'react';
import type { Fmt } from './format';
import type { Cal, EventBook, ItemKind } from './core';

// There is one calendar of the user's own events, plus the cultural occasions.
export const EVENT_COLOR = '#3584e4';
export const OCCASION_COLOR = '#9141ac';
export const itemColor = (k: ItemKind) => (k === 'occasion' ? OCCASION_COLOR : EVENT_COLOR);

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
