// Layout helpers: which layout fits the window, and the handle that resizes the side column.
import { useEffect, useRef, useState } from 'react';
import { SIDE } from './storage';

/** Phones and narrow windows: one column (at most 640px wide, centred), with Calendar and Pinned as two views. */
export const NARROW = '(max-width: 719px)';

export function useNarrow(): boolean {
  const [n, setN] = useState(() => matchMedia(NARROW).matches);
  useEffect(() => {
    const m = matchMedia(NARROW);
    const on = () => setN(m.matches);
    m.addEventListener('change', on);
    return () => m.removeEventListener('change', on);
  }, []);
  return n;
}

/** Windows this wide get three panes: month | pinned dates | the selected day. */
export const THREE = '(min-width: 1360px)';

export function useMedia(q: string): boolean {
  const [n, setN] = useState(() => matchMedia(q).matches);
  useEffect(() => {
    const m = matchMedia(q);
    const on = () => setN(m.matches);
    m.addEventListener('change', on);
    return () => m.removeEventListener('change', on);
  }, [q]);
  return n;
}

export function useWinWidth(): number {
  const [w, setW] = useState(() => window.innerWidth);
  useEffect(() => {
    const on = () => setW(window.innerWidth);
    addEventListener('resize', on);
    return () => removeEventListener('resize', on);
  }, []);
  return w;
}

/** Narrowest widths of the three panes: month, pinned dates, the selected day. */
export const PANE = { cal: 420, pins: 560, side: SIDE.min };
/** The month column keeps at least 460px beside the side column (two panes), or what the narrowest side column leaves. */
export const sideMax = (w = window.innerWidth) => Math.max(SIDE.min, Math.min(SIDE.max, w - 460));

/** Three panes: the widths actually used for the month and the side column, so the pinned dates keep their room. */
export function threeWidths(win: number, calPref: number, sidePref: number) {
  const cal = Math.round(Math.max(PANE.cal, Math.min(calPref, win - PANE.pins - PANE.side)));
  const side = Math.round(Math.max(PANE.side, Math.min(sidePref, SIDE.max, win - cal - PANE.pins)));
  return { cal, side, calMax: Math.max(PANE.cal, win - side - PANE.pins), sideMax: Math.max(PANE.side, Math.min(SIDE.max, win - cal - PANE.pins)) };
}

/**
 * The line between the month and the side column. Drag it (mouse, pen or touch), or focus it and use
 * the arrow keys (Home and End for the narrowest and widest); double-click goes back to the default.
 */
export function SideHandle({ width: saved, setWidth: save, label, id = 'sideHandle', from = 'end', min = SIDE.min, max: maxIn, def = SIDE.def, cssVar = '--side-w' }: {
  width: number; setWidth(w: number): void; label: string;
  /** Which pane this line sizes: the one at the window's end (the side column) or at its start (the month, three panes). */
  id?: string; from?: 'start' | 'end'; min?: number; max?: number; def?: number; cssVar?: string;
}) {
  const ref = useRef<HTMLDivElement>(null);
  const [winMax, setMax] = useState(sideMax);
  // While dragging, only the page's CSS variable changes; the width is saved once, at the end.
  const [live, setLive] = useState<number | null>(null);
  useEffect(() => {
    const on = () => setMax(sideMax());
    addEventListener('resize', on);
    return () => removeEventListener('resize', on);
  }, []);
  const max = maxIn ?? winMax;
  const clamp = (w: number) => Math.round(Math.max(min, Math.min(max, w)));
  const width = live ?? clamp(saved);
  const rtl = () => document.documentElement.dir === 'rtl';
  const onDown = (e: React.PointerEvent) => {
    if (e.button > 0) return;
    e.preventDefault();
    const el = ref.current!, main = el.parentElement as HTMLElement;
    el.setPointerCapture(e.pointerId);
    // The side column ends at the window's edge, on the right (or the left in Persian); the month starts at the other one.
    const edge = main.getBoundingClientRect();
    let w = width;
    const move = (ev: PointerEvent) => {
      const atEnd = (from === 'end') !== rtl();
      w = clamp(atEnd ? edge.right - ev.clientX : ev.clientX - edge.left);
      main.style.setProperty(cssVar, w + 'px');
      setLive(w);
    };
    const up = () => {
      el.removeEventListener('pointermove', move); el.removeEventListener('pointerup', up); el.removeEventListener('pointercancel', up);
      document.body.classList.remove('resizing');
      setLive(null);
      save(w);
    };
    document.body.classList.add('resizing');
    el.addEventListener('pointermove', move);
    el.addEventListener('pointerup', up);
    el.addEventListener('pointercancel', up);
  };
  const onKey = (e: React.KeyboardEvent) => {
    // The arrow points where the line moves: towards the pane makes it narrower.
    const left = (from === 'end') !== rtl();
    const wider = left ? 'ArrowLeft' : 'ArrowRight', narrower = left ? 'ArrowRight' : 'ArrowLeft';
    const step = e.shiftKey ? 64 : 16;
    const w = e.key === wider ? width + step : e.key === narrower ? width - step : e.key === 'Home' ? min : e.key === 'End' ? max : null;
    if (w === null) return;
    e.preventDefault();
    save(clamp(w));
  };
  // No room to give (two panes in the narrowest windows): only the line, so that the saved width stays.
  if (max <= min) return <div className="handle still" id={id} />;
  return (
    <div
      ref={ref} id={id} className="handle" role="separator" tabIndex={0} aria-orientation="vertical" aria-label={label}
      aria-valuemin={min} aria-valuemax={max} aria-valuenow={width}
      onPointerDown={onDown} onKeyDown={onKey} onDoubleClick={() => save(clamp(def))}
    />
  );
}
