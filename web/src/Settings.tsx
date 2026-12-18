import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { core, type Lang, type ListId, type MonthNames } from './core';
import { useApp, listColor, LISTS } from './ctx';
import { LANGS } from './i18n';
import type { Prefs } from './storage';

interface Props {
  anchor: HTMLElement;
  prefs: Prefs;
  setLang(l: Lang): void;
  setWeek(w: number): void;
  setNames(n: MonthNames): void;
  setLists(s: ListId[]): void;
  backup(): void;
  restore(file: File): void;
  close(): void;
}

// The settings popover under the menu button.
export function Settings(p: Props) {
  const { f } = useApp();
  const t = f.t;
  const pop = useRef<HTMLDivElement>(null);
  const file = useRef<HTMLInputElement>(null);
  const [pos, setPos] = useState({ top: 0, left: 0 });
  useLayoutEffect(() => {
    const r = p.anchor.getBoundingClientRect(), w = Math.min(340, innerWidth - 16);
    setPos({ top: r.bottom + 6, left: Math.max(8, Math.min(innerWidth - w - 8, r.left + r.width / 2 - w / 2)) });
  }, [p.anchor]);
  useEffect(() => {
    const click = (e: MouseEvent) => { if (!(e.target as Element).closest('.pop,#menuBtn')) p.close(); };
    const key = (e: KeyboardEvent) => { if (e.key === 'Escape') p.close(); };
    document.addEventListener('click', click);
    document.addEventListener('keydown', key);
    return () => { document.removeEventListener('click', click); document.removeEventListener('keydown', key); };
  }, [p]);

  return (
    <div className="pop open" ref={pop} role="dialog" aria-label="Settings" style={pos}>
      <label className="h">{t.lang}</label>
      <div className="seg">
        {LANGS.map((l) => <button key={l.code} lang={l.code} aria-pressed={p.prefs.lang === l.code} onClick={() => p.setLang(l.code)}>{l.name}</button>)}
      </div>
      <label className="h">{t.week}</label>
      <div className="seg">
        {[6, 1, 0].map((w, i) => <button key={w} aria-pressed={p.prefs.week === w} onClick={() => p.setWeek(w)}>{t.wk[i]}</button>)}
      </div>
      <label className="h">{t.names}</label>
      <div className="seg">
        <button aria-pressed={p.prefs.names === 'iranian'} onClick={() => p.setNames('iranian')}>{t.nIr}</button>
        <button aria-pressed={p.prefs.names === 'afghan'} onClick={() => p.setNames('afghan')}>{t.nAf}</button>
      </div>
      <label className="h">{t.show}</label>
      <div className="clist">
        {LISTS.map(({ key }) => (
          <label key={key}>
            <input
              type="checkbox" checked={p.prefs.lists.includes(key)}
              onChange={(e) => p.setLists(e.target.checked ? [...new Set([...p.prefs.lists, key])] : p.prefs.lists.filter((x) => x !== key))}
            />
            <span className="sw" style={{ background: listColor(key) }} />
            {core.listName(key, f.lang)}
          </label>
        ))}
      </div>
      <label className="h">{t.bk}</label>
      <div className="row">
        <button className="pill" onClick={p.backup}>{t.bkSave}</button>
        <button className="pill" onClick={() => file.current!.click()}>{t.bkLoad}</button>
        <input
          type="file" ref={file} accept=".json,application/json" hidden
          onChange={(e) => { const x = e.target.files?.[0]; e.target.value = ''; if (x) p.restore(x); }}
        />
      </div>
      <p className="note" style={{ marginTop: 6 }}>{t.bkNote}</p>
    </div>
  );
}
