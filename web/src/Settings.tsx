import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import type { NameSet, Source } from './core';
import { useApp, srcColor, SOURCES } from './ctx';
import { LANGS, type Lang } from './i18n';

interface Props {
  anchor: HTMLElement;
  lang: Lang;
  week: number;
  names: NameSet;
  src: Source[];
  setLang(l: Lang): void;
  setWeek(w: number): void;
  setNames(n: NameSet): void;
  setSrc(s: Source[]): void;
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
        {LANGS.map((l) => <button key={l.code} lang={l.code} aria-pressed={p.lang === l.code} onClick={() => p.setLang(l.code)}>{l.name}</button>)}
      </div>
      <label className="h">{t.week}</label>
      <div className="seg">
        {[6, 1, 0].map((w, i) => <button key={w} aria-pressed={p.week === w} onClick={() => p.setWeek(w)}>{t.wk[i]}</button>)}
      </div>
      <label className="h">{t.names}</label>
      <div className="seg">
        <button aria-pressed={p.names === 'ir'} onClick={() => p.setNames('ir')}>{t.nIr}</button>
        <button aria-pressed={p.names === 'af'} onClick={() => p.setNames('af')}>{t.nAf}</button>
      </div>
      <label className="h">{t.show}</label>
      <div className="clist">
        {SOURCES.map((s) => (
          <label key={s.key}>
            <input
              type="checkbox" checked={p.src.includes(s.key)}
              onChange={(e) => p.setSrc(e.target.checked ? [...new Set([...p.src, s.key])] : p.src.filter((x) => x !== s.key))}
            />
            <span className="sw" style={{ background: srcColor(s.key) }} />
            {f.lang === 'fa' ? s.fa : s.en}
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
