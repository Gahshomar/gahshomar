// Layout helpers: which layout fits the window, and the handle that resizes the side column.
import { useEffect, useRef, useState } from 'react';
import { SIDE } from './storage';

/** Phones and narrow windows: one column, with Calendar and Pinned as two views. */
export const NARROW = '(max-width: 759px)';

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

/** The month column keeps at least 460px. The widest the side column may be in a window this wide (the month needs room too). */
export const sideMax = () => Math.max(SIDE.min, Math.min(SIDE.max, window.innerWidth - 460));

/**
 * The line between the month and the side column. Drag it (mouse, pen or touch), or focus it and use
 * the arrow keys (Home and End for the narrowest and widest); double-click goes back to the default.
 */
export function SideHandle({ width: saved, setWidth: save, label }: { width: number; setWidth(w: number): void; label: string }) {
  const ref = useRef<HTMLDivElement>(null);
  const [max, setMax] = useState(sideMax);
  // While dragging, only the page's CSS variable changes; the width is saved once, at the end.
  const [live, setLive] = useState<number | null>(null);
  useEffect(() => {
    const on = () => setMax(sideMax());
    addEventListener('resize', on);
    return () => removeEventListener('resize', on);
  }, []);
  const clamp = (w: number) => Math.round(Math.max(SIDE.min, Math.min(max, w)));
  const width = live ?? clamp(saved);
  const rtl = () => document.documentElement.dir === 'rtl';
  const onDown = (e: React.PointerEvent) => {
    if (e.button > 0) return;
    e.preventDefault();
    const el = ref.current!, main = el.parentElement as HTMLElement;
    el.setPointerCapture(e.pointerId);
    // The side column ends at the window's edge, on the right (or the left in Persian).
    const edge = main.getBoundingClientRect();
    let w = width;
    const move = (ev: PointerEvent) => {
      w = clamp(rtl() ? ev.clientX - edge.left : edge.right - ev.clientX);
      main.style.setProperty('--side-w', w + 'px');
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
    // The arrow points where the line moves: towards the side column makes it narrower.
    const wider = rtl() ? 'ArrowRight' : 'ArrowLeft', narrower = rtl() ? 'ArrowLeft' : 'ArrowRight';
    const step = e.shiftKey ? 64 : 16;
    const w = e.key === wider ? width + step : e.key === narrower ? width - step : e.key === 'Home' ? SIDE.min : e.key === 'End' ? max : null;
    if (w === null) return;
    e.preventDefault();
    save(clamp(w));
  };
  return (
    <div
      ref={ref} id="sideHandle" role="separator" tabIndex={0} aria-orientation="vertical" aria-label={label}
      aria-valuemin={SIDE.min} aria-valuemax={max} aria-valuenow={width}
      onPointerDown={onDown} onKeyDown={onKey} onDoubleClick={() => save(clamp(SIDE.def))}
    />
  );
}
