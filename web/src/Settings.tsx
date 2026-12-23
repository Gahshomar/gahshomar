import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import type { Lang, MonthNames } from './core';
import { useApp, OCCASION_COLOR } from './ctx';
import { LANGS } from './i18n';
import type { Prefs } from './storage';

interface Props {
  anchor: HTMLElement;
  prefs: Prefs;
  setLang(l: Lang): void;
  setWeek(w: number): void;
  setNames(n: MonthNames): void;
  setOccasions(on: boolean): void;
  backup(): void;
  restore(file: File): void;
  tour(): void;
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
        {[6, 0, 1].map((w, i) => <button key={w} aria-pressed={p.prefs.week === w} onClick={() => p.setWeek(w)}>{t.wk[i]}</button>)}
      </div>
      <label className="h">{t.names}</label>
      <div className="seg">
        <button aria-pressed={p.prefs.names === 'iranian'} onClick={() => p.setNames('iranian')}>{t.nIr}</button>
        <button aria-pressed={p.prefs.names === 'afghan'} onClick={() => p.setNames('afghan')}>{t.nAf}</button>
      </div>
      <label className="h">{t.show}</label>
      <div className="clist">
        <label>
          <input type="checkbox" checked={p.prefs.occasions} onChange={(e) => p.setOccasions(e.target.checked)} />
          <span className="sw" style={{ background: OCCASION_COLOR }} />
          {t.occasions}
        </label>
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
      <label className="h">{t.help}</label>
      <div className="row">
        <button className="pill" id="tourBtn" onClick={p.tour}>{t.tourAgain}</button>
      </div>
      {/* the icon's licence asks for this credit (data/icons/LICENSE) */}
      <p className="note" id="iconBy" style={{ marginTop: 14 }}>
        {t.iconBy[0]} <a href="https://snwh.org/moka" target="_blank" rel="noopener">Moka Icons</a> {t.iconBy[1]} <a href="https://creativecommons.org/licenses/by-sa/4.0/" target="_blank" rel="noopener">CC BY-SA 4.0</a>
      </p>
    </div>
  );
}
