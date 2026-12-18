import { createContext, useContext } from 'react';
import type { Fmt } from './format';
import type { Cal, Source } from './core';

export const SOURCES: { key: Source; en: string; fa: string; color: string }[] = [
  { key: 'ME', en: 'Personal', fa: 'شخصی', color: '#3584e4' },
  { key: 'FAM', en: 'Family', fa: 'خانواده', color: '#e66100' },
  { key: 'OCC', en: 'Cultural occasions', fa: 'مناسبت‌های فرهنگی', color: '#9141ac' },
];
export const srcColor = (k: Source) => SOURCES.find((s) => s.key === k)!.color;

export interface AppCtx {
  f: Fmt;
  cal: Cal;
  today: string;
  rtl: boolean;
  toast(msg: string): void;
}
export const Ctx = createContext<AppCtx>(null as unknown as AppCtx);
export const useApp = () => useContext(Ctx);
