import { useEffect, useLayoutEffect, useRef } from 'react';
import { core, type Cal, type Month, type MonthGrid } from './core';
import { useApp, EVENT_COLOR, OCCASION_COLOR } from './ctx';
import { INext, IPrev } from './icons';
import { MonthDrop, YearDrop } from './Picks';

interface Props {
  view: Month;
  sel: string;
  grid: MonthGrid;
  setCal(c: Cal): void;
  setView(m: Month): void;
  select(iso: string): void;
  /** Phone layout: Today sits in the header, the calendar switch spans the width. */
  narrow: boolean;
}

// The quick controls (Persian | Gregorian, month, year, previous and next month, Today) and the month grid.
export function MonthPicker({ view, sel, grid: mg, setCal, setView, select, narrow }: Props) {
  const { f, cal, today, rtl } = useApp();
  const t = f.t;
  const grid = useRef<HTMLDivElement>(null);
  // After an arrow key, focus follows the selected day as soon as it is drawn, so the
  // next key press already lands on it.
  const kbd = useRef(false);
  useLayoutEffect(() => {
    if (!kbd.current) return;
    kbd.current = false;
    grid.current?.querySelector<HTMLElement>('.sel')?.focus();
  }, [sel]);
  const swiped = useRef(false);

  const stepMonth = (n: number) => setView(n < 0 ? core.prevMonth(view) : core.nextMonth(view));
  const jumpYear = (y: number) => { try { setView(core.monthWithYear(view, y)); } catch { /* outside the supported range */ } };

  // Swipe the grid sideways to change month (towards the reading direction = next month),
  // and a horizontal two-finger swipe on a trackpad does the same.
  const step = useRef(stepMonth);
  step.current = stepMonth;
  useEffect(() => {
    const g = grid.current!;
    let sw: { x: number; y: number; id: number; h: boolean } | null = null;
    const down = (e: PointerEvent) => { if (e.pointerType !== 'mouse') sw = { x: e.clientX, y: e.clientY, id: e.pointerId, h: false }; };
    const move = (e: PointerEvent) => {
      if (!sw || e.pointerId !== sw.id) return;
      const dx = e.clientX - sw.x, dy = e.clientY - sw.y;
      if (!sw.h && Math.abs(dx) > 10 && Math.abs(dx) > Math.abs(dy) * 1.5) sw.h = true;
      if (sw.h) { g.style.transition = 'none'; g.style.transform = `translateX(${dx}px)`; g.style.opacity = String(Math.max(0.35, 1 - Math.abs(dx) / 400)); }
    };
    const up = (e: PointerEvent) => {
      if (!sw || e.pointerId !== sw.id) return;
      const dx = e.clientX - sw.x, h = sw.h;
      sw = null;
      g.style.transition = 'transform .18s ease, opacity .18s ease'; g.style.transform = ''; g.style.opacity = '';
      if (!h || Math.abs(dx) < 50) return;
      const isRtl = document.documentElement.dir === 'rtl';
      step.current((dx < 0) !== isRtl ? 1 : -1);
      swiped.current = true;
      setTimeout(() => (swiped.current = false), 0);
    };
    const cancel = (e: PointerEvent) => { if (sw && e.pointerId === sw.id) { sw = null; g.style.transform = ''; g.style.opacity = ''; } };
    let acc = 0, lock = 0;
    const wheel = (e: WheelEvent) => {
      if (Math.abs(e.deltaX) <= Math.abs(e.deltaY)) return;
      e.preventDefault();
      if (Date.now() < lock) return;
      acc += e.deltaX;
      if (Math.abs(acc) > 80) { step.current((acc > 0) !== (document.documentElement.dir === 'rtl') ? 1 : -1); acc = 0; lock = Date.now() + 450; }
    };
    g.addEventListener('pointerdown', down);
    g.addEventListener('pointermove', move);
    g.addEventListener('pointerup', up);
    g.addEventListener('pointercancel', cancel);
    g.addEventListener('wheel', wheel, { passive: false });
    return () => {
      g.removeEventListener('pointerdown', down);
      g.removeEventListener('pointermove', move);
      g.removeEventListener('pointerup', up);
      g.removeEventListener('pointercancel', cancel);
      g.removeEventListener('wheel', wheel);
    };
  }, []);

  const cells = mg.weekdays.map((w) => (
    <div key={w} className="wd" role="columnheader">{core.weekdayName(w, f.lang, true)}</div>
  ));
  for (const day of mg.days) {
    const isSel = day.date === sel;
    const cls = ['day', !day.inMonth && 'out', day.isToday && 'today', isSel && 'sel'].filter(Boolean).join(' ');
    cells.push(
      <button key={day.date} className={cls} data-d={day.date} role="gridcell" tabIndex={isSel ? 0 : -1} aria-selected={isSel} aria-label={f.long(day.date, cal)}>
        {f.num(day.dayOfMonth)}
        {(day.hasEvents || day.hasOccasions) && (
          <span className="dots">
            {day.hasEvents && <i style={{ background: isSel ? '#fff' : EVENT_COLOR }} />}
            {day.hasOccasions && <i style={{ background: isSel ? '#fff' : OCCASION_COLOR }} />}
          </span>
        )}
      </button>,
    );
  }

  return (
    <section id="pick">
      <div className="ctrl">
        <div id="calSeg" role="group" aria-label="Calendar">
          {(['persian', 'gregorian'] as Cal[]).map((k) => (
            <button key={k} aria-pressed={cal === k} onClick={() => setCal(k)}>{f.calName(k)}</button>
          ))}
        </div>
        {/* month, year and the arrows, then Today: one group that moves to its own row as a whole, the same way in both languages */}
        <div className="navRow">
          <div id="monthNav">
            <MonthDrop id="mBtn" cal={cal} month={view.month} pick={(m) => setView(core.monthsOfYear(cal, view.year)[m - 1])} />
            <YearDrop id="yBtn" year={view.year} pick={jumpYear} />
            <span className="sp" />
            <button className="ib rb" aria-label="Previous month" onClick={() => stepMonth(-1)}><IPrev /></button>
            <button className="ib rb" aria-label="Next month" onClick={() => stepMonth(1)}><INext /></button>
          </div>
          {!narrow && <button className="pill" id="todayBtn" onClick={() => select(today)}>{t.today}</button>}
        </div>
      </div>
      <div
        id="grid" ref={grid} role="grid"
        onClick={(e) => {
          if (swiped.current) return;
          const b = (e.target as Element).closest<HTMLElement>('[data-d]');
          if (b) select(b.dataset.d!);
        }}
        onKeyDown={(e) => {
          const m = ({ ArrowLeft: rtl ? 1 : -1, ArrowRight: rtl ? -1 : 1, ArrowUp: -7, ArrowDown: 7 } as Record<string, number>)[e.key];
          if (!m) return;
          e.preventDefault();
          kbd.current = true;
          select(core.addDays(sel, m));
        }}
      >
        {cells}
      </div>
    </section>
  );
}
