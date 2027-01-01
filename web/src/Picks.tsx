// The quick month and year pickers: a button that opens a small popover with a 3×4 grid
// (twelve months, or twelve years with arrows for earlier and later ones). Never a long list.
import { useCallback, useEffect, useLayoutEffect, useRef, useState, type ReactNode } from 'react';
import { core } from './core';
import { useApp } from './ctx';
import { IChevDown, INext, IPrev } from './icons';

// A button with a popover under it; closes on an outside click, Escape, or a pick.
function Drop({ id, label, aria, children, open, setOpen, className = '' }: {
  id: string; label: string; aria: string; children: ReactNode; open: boolean; setOpen(o: boolean): void; className?: string;
}) {
  const box = useRef<HTMLSpanElement>(null);
  const btn = useRef<HTMLButtonElement>(null);
  const pop = useRef<HTMLDivElement>(null);
  // Keep the popover inside the column that holds it: a column scrolls, so it would clip a
  // popover that sticks out (the year popover in Persian on a tablet, under the side column).
  useLayoutEffect(() => {
    const el = pop.current;
    if (!open || !el) return;
    const fit = () => {
      el.style.transform = '';
      const col = el.parentElement?.closest<HTMLElement>('#left, #mid, #conv');
      const c = col ? col.getBoundingClientRect() : { left: 0, right: window.innerWidth };
      const r = el.getBoundingClientRect();
      const lo = c.left + 8, hi = c.right - 8;
      const dx = r.left < lo ? lo - r.left : r.right > hi ? Math.max(hi - r.right, lo - r.left) : 0;
      if (dx) el.style.transform = `translateX(${dx}px)`;
    };
    fit();
    window.addEventListener('resize', fit);
    return () => window.removeEventListener('resize', fit);
  }, [open]);
  useEffect(() => {
    if (!open) return;
    box.current?.querySelector<HTMLElement>('[aria-selected=true]')?.focus();
    const click = (e: MouseEvent) => { if (!box.current?.contains(e.target as Node)) setOpen(false); };
    const key = (e: KeyboardEvent) => { if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); setOpen(false); btn.current?.focus(); } };
    document.addEventListener('click', click);
    document.addEventListener('keydown', key, true);
    return () => { document.removeEventListener('click', click); document.removeEventListener('keydown', key, true); };
  }, [open, setOpen]);
  return (
    <span className={'drop ' + className} ref={box}>
      <button type="button" id={id} ref={btn} className="dbtn" aria-label={aria + ': ' + label} aria-haspopup="listbox" aria-expanded={open} onClick={() => setOpen(!open)}>
        <span>{label}</span>
        <IChevDown />
      </button>
      {open && <div className="dpop" ref={pop} role="dialog" aria-label={aria}>{children}</div>}
    </span>
  );
}

// Arrow keys move between the twelve cells of a 3×4 grid.
function gridKeys(e: React.KeyboardEvent, rtl: boolean) {
  const step = ({ ArrowLeft: rtl ? 1 : -1, ArrowRight: rtl ? -1 : 1, ArrowUp: -3, ArrowDown: 3 } as Record<string, number>)[e.key];
  if (!step) return;
  const cells = [...(e.currentTarget as HTMLElement).querySelectorAll<HTMLElement>('[role=option]')];
  const i = cells.indexOf(document.activeElement as HTMLElement);
  const j = i + step;
  if (i < 0 || j < 0 || j >= cells.length) return;
  e.preventDefault();
  cells[j].focus();
}

/**
 * The month button: one tap opens the twelve months of the calendar `cal`. `can` says which of them
 * can be opened (all, when it is left out): in the first and the last year the app covers, some cannot.
 */
export function MonthDrop({ id, cal, month, pick, can, className }: {
  id: string; cal: 'persian' | 'gregorian'; month: number; pick(m: number): void; can?(m: number): boolean; className?: string;
}) {
  const { f, rtl } = useApp();
  const t = f.t;
  const [open, setOpen] = useState(false);
  return (
    <Drop id={id} label={f.monthName(cal, month)} aria={t.month} open={open} setOpen={setOpen} className={className}>
      <div className="g34" role="listbox" aria-label={t.month} onKeyDown={(e) => gridKeys(e, rtl)}>
        {Array.from({ length: 12 }, (_, i) => (
          <button type="button" key={i} role="option" aria-selected={i + 1 === month} tabIndex={i + 1 === month ? 0 : -1}
            disabled={open && can ? !can(i + 1) : false}
            onClick={() => { pick(i + 1); setOpen(false); document.getElementById(id)?.focus(); }}>
            {f.monthName(cal, i + 1)}
          </button>
        ))}
      </div>
    </Drop>
  );
}

// The year in a typed text (Persian or Latin digits), or 0 when it is not one.
function typedYear(text: string): number {
  const t = core.normalizeDigits(text).trim();
  if (!/^[0-9]{1,4}$/.test(t)) return 0;
  return parseInt(t, 10);
}

/**
 * The year button: twelve years at a time, arrows for earlier and later ones, and a field to type any year.
 * `can` says whether a year can be opened; the others, and an arrow that leads only to such years, are disabled.
 */
export function YearDrop({ id, year, pick, can }: { id: string; year: number; pick(y: number): boolean; can(y: number): boolean }) {
  const { f, rtl } = useApp();
  const t = f.t;
  const [open, setOpen] = useState(false);
  const [start, setStart] = useState(year - 4);
  const [text, setText] = useState<string | null>(null);
  const [bad, setBad] = useState(false);
  // Opening starts afresh at once (an effect would run after the first keys typed and clear them).
  const toggle = useCallback((o: boolean) => { if (o) { setStart(year - 4); setText(null); setBad(false); } setOpen(o); }, [year]);
  // A year the calendar does not cover keeps the popover open, with the field marked.
  const done = (y: number) => {
    if (!pick(y)) return false;
    setOpen(false); document.getElementById(id)?.focus();
    return true;
  };

  const page = (from: number) => Array.from({ length: 12 }, (_, i) => from + i).filter((y) => y > 0 && y < 10000);
  const years = page(start);
  // Asked only while the popover is open: each answer is a few calls into the core.
  const ok = new Set(open ? years.filter(can) : years);
  const earlier = open && page(start - 12).some(can), later = open && page(start + 12).some(can);
  return (
    <Drop id={id} label={f.num(year)} aria={t.yearP} open={open} setOpen={toggle}>
      <div className="ypick">
        <button type="button" className="ib" aria-label={t.yEarlier} disabled={!earlier} onClick={() => setStart(start - 12)}><IPrev /></button>
        <input
          type="text" inputMode="numeric" aria-label={t.yType} placeholder={f.num(year)}
          maxLength={4} autoComplete="off" value={text ?? ''} aria-invalid={bad || undefined}
          onChange={(e) => {
            // The iPhone number pad has no Enter key, so a full four-digit year goes there at once.
            setText(e.target.value);
            setBad(false);
            const y = typedYear(e.target.value);
            if (y >= 1000) setBad(!done(y));
          }}
          onKeyDown={(e) => {
            if (e.key !== 'Enter') return;
            e.preventDefault();
            const y = typedYear(text || '');
            setBad(!(y > 0 && done(y)));
          }}
        />
        <button type="button" className="ib" aria-label={t.yLater} disabled={!later} onClick={() => setStart(start + 12)}><INext /></button>
      </div>
      <div className="g34" role="listbox" aria-label={t.yearP} onKeyDown={(e) => gridKeys(e, rtl)}>
        {years.map((y, i) => (
          // The year shown is the one to tab to; on a page without it, the first year is.
          <button type="button" key={y} role="option" aria-selected={y === year} tabIndex={y === year || (!years.includes(year) && i === 0) ? 0 : -1} disabled={!ok.has(y)} onClick={() => done(y)}>
            {f.num(y)}
          </button>
        ))}
      </div>
    </Drop>
  );
}
