import { useEffect, useLayoutEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { core, type Cal, type Month, type MonthGrid } from './core';
import { useApp, EVENT_COLOR, OCCASION_COLOR } from './ctx';
import { INext, IPrev } from './icons';
import { MonthDrop, YearDrop } from './Picks';
import { hasBoth, monthIn, monthInYear, neighbours } from './range';

interface Props {
  view: Month;
  sel: string;
  grid: MonthGrid;
  setCal(c: Cal): void;
  /** Opens another month; the selected day moves to the same day of it (range.ts, dayIn). Pins nothing. */
  setView(m: Month): void;
  /** Selects a day and opens its month; false for a day the app does not cover. */
  select(iso: string): boolean;
  /** Phone layout: the calendar switch shares its row with `top` (Today, new event, settings). */
  narrow: boolean;
  top?: ReactNode;
  /** Wide layout: the titles shown inside each day box. */
  labels?(iso: string): { title: string; color: string }[];
  /** The Pinned view on a phone: tapping a day also pins or unpins it. The month looks as in the Calendar view. */
  pins?: { list: string[]; toggle(iso: string): void };
}

/** With this many pins or more, the Pinned view shows one week of the month until it is pulled open. */
export const COLLAPSE_AT = 5;

// The quick controls (Persian | Gregorian, month, year, previous and next month, Today) and the month grid.
export function MonthPicker({ view, sel, grid: mg, setCal, setView, select, narrow, top, labels, pins }: Props) {
  const { f, cal, today, rtl } = useApp();
  const t = f.t;
  const grid = useRef<HTMLDivElement>(null);
  // After an arrow key, focus follows the selected day as soon as it is drawn, so the
  // next key press already lands on it.
  const kbd = useRef(false);
  useLayoutEffect(() => {
    if (!kbd.current) return;
    kbd.current = false;
    grid.current?.querySelector<HTMLElement>('[data-d][tabindex="0"]')?.focus();
  }, [sel]);
  const swiped = useRef(false);
  const [open, setOpen] = useState(false);
  const collapsible = !!pins && pins.list.length >= COLLAPSE_AT;
  const collapsed = collapsible && !open;

  // The months on either side, undefined at the first and the last month the app covers (see range.ts):
  // there the arrow is disabled, and a swipe or a trackpad's sideways scroll stays on the month.
  const { prev, next } = useMemo(() => neighbours(view), [view]);
  const stepMonth = (n: number) => { const m = n < 0 ? prev : next; if (m) setView(m); };
  const jumpYear = (y: number) => { const m = monthInYear(view, y); if (m) setView(m); return !!m; };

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

  const cells = mg.weekdays.map((w) => {
    const short = core.weekdayName(w, f.lang, true);
    // Phones show one letter, as a phone calendar does; the full name is still read out.
    const shown = narrow ? Array.from(core.weekdayName(w, f.lang, false))[0] : short;
    return <div key={w} className="wd" role="columnheader" title={short} aria-label={core.weekdayName(w, f.lang, false)}>{shown}</div>;
  });
  // In the Pinned view, one week when collapsed: the one with the selected day, else the last pinned day, else today,
  // else the first week of the month that has a day to show.
  let days = mg.days;
  // In the first and the last month, the days past the edge have one calendar only: their boxes stay empty.
  const atEdge = useMemo(() => !hasBoth(mg.days[0].date) || !hasBoth(mg.days[mg.days.length - 1].date), [mg]);
  const drawn = (d: { date: string }) => !atEdge || hasBoth(d.date);
  if (collapsed) {
    const at = (iso: string) => days.findIndex((d) => d.date === iso && d.inMonth);
    const pinIn = [...pins!.list].reverse().map(at).find((i) => i >= 0);
    const i = [at(sel), pinIn ?? -1, at(today), days.findIndex((d) => d.inMonth && drawn(d))].find((x) => x >= 0)!;
    days = days.slice(i - (i % 7), i - (i % 7) + 7);
  }
  // The day Tab goes to: the selected one, else the first day of the month. It has to be a day
  // that is drawn, or the grid could not be reached with the keyboard: where the month starts
  // before the first day the app covers, it is the first one that has a box.
  const focusDay = days.some((d) => d.date === sel && drawn(d)) ? sel : days.find((d) => d.inMonth && drawn(d))?.date;
  for (const day of days) {
    if (!drawn(day)) {
      cells.push(<span key={day.date} className="day none" aria-hidden="true" />);
      continue;
    }
    const isSel = day.date === sel;
    const cls = ['day', !day.inMonth && 'out', day.isToday && 'today', isSel && 'sel'].filter(Boolean).join(' ');
    const labs = labels && (day.hasEvents || day.hasOccasions) ? labels(day.date) : [];
    cells.push(
      <button
        key={day.date} className={cls} data-d={day.date} role="gridcell" tabIndex={day.date === focusDay ? 0 : -1}
        aria-selected={isSel} aria-label={f.long(day.date, cal)}
      >
        <span className="n">{f.num(day.dayOfMonth)}</span>
        {labels ? (
          labs.length > 0 && (
            <span className="labs">
              {labs.slice(0, labs.length > 2 ? 1 : 2).map((l, i) => <span className="lab" key={i} title={l.title}><i style={{ background: l.color }} />{l.title}</span>)}
              {labs.length > 2 && <span className="lab more">+{f.num(labs.length - 1)}</span>}
            </span>
          )
        ) : (day.hasEvents || day.hasOccasions) && (
          <span className="dots">
            {day.hasEvents && <i style={{ background: EVENT_COLOR }} />}
            {day.hasOccasions && <i style={{ background: OCCASION_COLOR }} />}
          </span>
        )}
      </button>,
    );
  }

  const calSeg = (
    <div id="calSeg" role="group" aria-label={t.tabCal}>
      {(['persian', 'gregorian'] as Cal[]).map((k) => (
        <button key={k} aria-pressed={cal === k} onClick={() => setCal(k)}>{f.calName(k)}</button>
      ))}
    </div>
  );
  const mNav = (
    <div id="mNav">
      <MonthDrop
        id="mBtn" cal={cal} month={view.month} can={(m) => !!monthIn(cal, view.year, m)}
        pick={(m) => { const to = monthIn(cal, view.year, m); if (to) setView(to); }}
      />
      <YearDrop id="yBtn" year={view.year} pick={jumpYear} can={(y) => !!monthInYear(view, y)} />
    </div>
  );
  // Wide windows put Today between the arrows, as a tablet's calendar does.
  const arrows = (
    <div id="arrows">
      <button className="rb" id="prevBtn" aria-label={t.prevMonth} disabled={!prev} onClick={() => stepMonth(-1)}><IPrev /></button>
      {!narrow && <button className="tint" id="todayBtn" onClick={() => select(today)}>{t.today}</button>}
      <button className="rb" id="nextBtn" aria-label={t.nextMonth} disabled={!next} onClick={() => stepMonth(1)}><INext /></button>
    </div>
  );

  // The grabber under a collapsed (or collapsible) month: tap it, or pull it down or up.
  const grab = useRef<{ y: number; id: number } | null>(null);
  return (
    <section id="pick" className={pins ? 'pinMode' : ''}>
      {narrow ? (
        <div className="ctrl">
          <div className="topRow">{calSeg}<span className="sp" />{top}</div>
          <div className="navRow">{mNav}<span className="sp" />{arrows}</div>
        </div>
      ) : (
        <div className="ctrl">
          {calSeg}
          {mNav}
          <div className="navEnd">{arrows}</div>
        </div>
      )}
      <div
        id="grid" ref={grid} role="grid" className={collapsed ? 'week' : ''}
        onClick={(e) => {
          if (swiped.current) return;
          const b = (e.target as Element).closest<HTMLElement>('[data-d]');
          if (!b) return;
          if (pins) { pins.toggle(b.dataset.d!); select(b.dataset.d!); } else select(b.dataset.d!);
        }}
        onKeyDown={(e) => {
          const m = ({ ArrowLeft: rtl ? 1 : -1, ArrowRight: rtl ? -1 : 1, ArrowUp: -7, ArrowDown: 7 } as Record<string, number>)[e.key];
          if (!m) return;
          e.preventDefault();
          // from the day that has the focus (the selected day, or the first day of the month on screen)
          const from = (e.target as Element).closest<HTMLElement>('[data-d]')?.dataset.d ?? sel;
          // At the first and the last day the app covers, the key does nothing.
          let to: string | undefined;
          try { to = core.addDays(from, m); } catch { /* not a day the core can count from */ }
          if (to && select(to)) kbd.current = true;
        }}
      >
        {cells}
      </div>
      {collapsible && (
        <button
          className="grab" aria-label={t.grab} aria-expanded={open}
          onPointerDown={(e) => { grab.current = { y: e.clientY, id: e.pointerId }; e.currentTarget.setPointerCapture(e.pointerId); }}
          onPointerUp={(e) => {
            const g = grab.current; grab.current = null;
            if (!g || g.id !== e.pointerId) return;
            const dy = e.clientY - g.y;
            if (Math.abs(dy) > 20) { setOpen(dy > 0); e.preventDefault(); swiped.current = true; setTimeout(() => (swiped.current = false), 0); }
          }}
          onClick={() => { if (!swiped.current) setOpen(!open); }}
        ><span /></button>
      )}
    </section>
  );
}
