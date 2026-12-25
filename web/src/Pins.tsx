import { useEffect, useLayoutEffect, useRef, useState } from 'react';
import { core, type Item } from './core';
import { useApp, itemColor } from './ctx';
import { other } from './format';
import { ILines, IMinus } from './icons';

interface Props {
  pins: string[];
  setPins(p: string[]): void;
  itemsOn(iso: string): Item[];
  select(iso: string): void;
  /** Phone layout: the table is drawn as a list on its own view. */
  narrow: boolean;
  /** Three panes: the pinned dates are a pane of their own, with a large title. */
  pane?: boolean;
}

interface Drag {
  tr: HTMLTableRowElement; y0: number; y: number; x0: number; on: boolean; id: number; touch: boolean;
  hold?: number; rows: HTMLTableRowElement[]; i: number; t: number;
  /** Every row's height: a long event name wraps and makes its row taller. */
  hs: number[];
}

/** How far the dragged row moves from its own place to land at row `t`. */
const slot = (d: Drag, t: number) => {
  const sum = (a: number, b: number) => d.hs.slice(a, b).reduce((x, h) => x + h, 0);
  return t > d.i ? sum(d.i + 1, t + 1) : -sum(t, d.i);
};

// Pinned dates in the user's own order, with the days from the row before.
// Reorder by dragging a row (mouse: anywhere on it; touch: the grip, or press and hold), or Alt+Up/Down.
export function Pins({ pins, setPins, itemsOn, select, narrow, pane }: Props) {
  const { f, cal, book } = useApp();
  const t = f.t, oc = other(cal);
  const box = useRef<HTMLDivElement>(null);
  const justEnded = useRef(false);
  const pinsRef = useRef(pins);
  pinsRef.current = pins;

  useEffect(() => {
    const el = box.current!;
    let drag: Drag | null = null;
    const lift = () => {
      const d = drag!;
      d.on = true;
      d.rows = [...(d.tr.parentNode!.children as unknown as HTMLTableRowElement[])];
      d.i = d.rows.indexOf(d.tr); d.t = d.i;
      d.hs = d.rows.map((r) => r.getBoundingClientRect().height);
      d.tr.classList.add('lift'); document.body.classList.add('dragging');
      d.rows.forEach((r) => { if (r !== d.tr) r.classList.add('shift'); });
      navigator.vibrate?.(8);
      move(d.y);
    };
    const move = (y: number) => {
      const d = drag!, n = d.rows.length, h = d.hs[d.i];
      const dy = Math.max(slot(d, 0) - 8, Math.min(slot(d, n - 1) + 8, y - d.y0));
      d.tr.style.transform = `translateY(${dy}px) scale(1.01)`;
      // the row takes a neighbour's place once it is past the middle of it
      d.t = d.i;
      while (d.t < n - 1 && d.t >= d.i && dy >= slot(d, d.t) + d.hs[d.t + 1] / 2) d.t++;
      while (d.t > 0 && d.t <= d.i && dy <= slot(d, d.t) - d.hs[d.t - 1] / 2) d.t--;
      d.rows.forEach((r, k) => {
        if (r === d.tr) return;
        const off = k > d.i && k <= d.t ? -h : k < d.i && k >= d.t ? h : 0;
        r.style.transform = off ? `translateY(${off}px)` : '';
      });
    };
    const down = (e: PointerEvent) => {
      const tg = e.target as Element, tr = tg.closest<HTMLTableRowElement>('tr[data-go]');
      if (!tr || e.button > 0 || tg.closest('[data-rm]') || drag) return;
      drag = { tr, y0: e.clientY, y: e.clientY, x0: e.clientX, on: false, id: e.pointerId, touch: e.pointerType !== 'mouse', rows: [], i: 0, t: 0, hs: [] };
      if (drag.touch) {
        if (tg.closest('td.g')) { e.preventDefault(); lift(); }
        else drag.hold = window.setTimeout(() => { if (drag && !drag.on) lift(); }, 350);
      }
    };
    const pmove = (e: PointerEvent) => {
      if (!drag || e.pointerId !== drag.id) return;
      drag.y = e.clientY;
      if (!drag.on) {
        if (drag.touch) { if (Math.hypot(e.clientX - drag.x0, e.clientY - drag.y0) > 8) { clearTimeout(drag.hold); drag = null; } return; }
        if (Math.abs(e.clientY - drag.y0) < 5) return;
        lift();
      }
      e.preventDefault(); move(e.clientY);
    };
    const tmove = (e: TouchEvent) => { if (drag?.on) e.preventDefault(); };
    const end = (e: PointerEvent) => {
      if (!drag || e.pointerId !== drag.id) return;
      clearTimeout(drag.hold);
      if (!drag.on) { drag = null; return; }
      const d = drag; drag = null;
      justEnded.current = true; setTimeout(() => (justEnded.current = false), 0);
      d.tr.classList.add('settle');
      d.tr.style.transform = `translateY(${slot(d, d.t)}px)`;
      setTimeout(() => {
        document.body.classList.remove('dragging');
        d.rows.forEach((r) => { r.style.transform = ''; r.classList.remove('shift', 'lift', 'settle'); });
        const order = d.rows.map((r) => r.dataset.go!);
        const [m] = order.splice(d.i, 1);
        order.splice(d.t, 0, m);
        setPins(order);
        requestAnimationFrame(() => el.querySelector<HTMLElement>(`tr[data-go="${m}"]`)?.focus({ preventScroll: true }));
      }, 170);
    };
    // a long press on a row picks it up; it opens no menu
    const menu = (e: Event) => { if ((e.target as Element).closest('tr[data-go]')) e.preventDefault(); };
    el.addEventListener('contextmenu', menu);
    el.addEventListener('pointerdown', down);
    addEventListener('pointermove', pmove, { passive: false });
    addEventListener('touchmove', tmove, { passive: false });
    addEventListener('pointerup', end);
    addEventListener('pointercancel', end);
    return () => {
      el.removeEventListener('contextmenu', menu);
      el.removeEventListener('pointerdown', down);
      removeEventListener('pointermove', pmove);
      removeEventListener('touchmove', tmove);
      removeEventListener('pointerup', end);
      removeEventListener('pointercancel', end);
    };
  }, [setPins]);

  const onKey = (e: React.KeyboardEvent) => {
    const tr = (e.target as Element).closest<HTMLElement>('tr[data-go]');
    if (!tr) return;
    const p = tr.dataset.go!;
    if (e.key === 'Enter') { select(p); return; }
    if (!e.altKey || (e.key !== 'ArrowUp' && e.key !== 'ArrowDown')) return;
    e.preventDefault();
    const i = pins.indexOf(p), j = i + (e.key === 'ArrowUp' ? -1 : 1);
    if (j < 0 || j >= pins.length) return;
    const next = [...pins];
    [next[i], next[j]] = [next[j], next[i]];
    setPins(next);
    requestAnimationFrame(() => box.current?.querySelector<HTMLElement>(`tr[data-go="${p}"]`)?.focus());
  };

  const rows = core.pinRows(pins);

  // Beside the side column the month column can be too narrow for the table (a tablet held upright):
  // then the pinned dates use the phone's list rows instead of scrolling sideways. `need` is the
  // width the table took the last time it was shown, so the table comes back once it fits again.
  const [need, setNeed] = useState(0);
  const [roomy, setRoomy] = useState(true);
  useLayoutEffect(() => {
    const card = box.current;
    if (!card || narrow) return;
    const check = () => {
      const table = card.querySelector('table');
      if (!card.classList.contains('asList') && table) {
        if (table.scrollWidth > card.clientWidth + 1) { setNeed(table.scrollWidth); setRoomy(false); }
      } else setRoomy(card.clientWidth >= need);
    };
    check();
    const ro = new ResizeObserver(check);
    ro.observe(card);
    return () => ro.disconnect();
  }, [narrow, need, pins, cal]);
  const list = narrow || !roomy;

  return (
    <section id="pins" className={[list && 'plist', pane && 'pane'].filter(Boolean).join(' ')}>
      {pane && (
        <div className="ph">
          <span style={{ flex: 1 }} />
          {pins.length > 0 && <button className="link" id="clrPins" onClick={() => setPins([])}>{t.clear}</button>}
        </div>
      )}
      {pane && <h2 className="big">{t.pins}</h2>}
      {!narrow && !pane && (
        <div className="ph">
          <h2>{t.pins}</h2>
          <span style={{ flex: 1 }} />
          {pins.length > 0 && <button className="link" id="clrPins" onClick={() => setPins([])}>{t.clear}</button>}
        </div>
      )}
      <div className={'card scroll' + (list && !narrow ? ' asList' : '')} ref={box} onKeyDown={onKey}>
        {pins.length ? (
          <table>
            <thead>
              <tr><th></th><th className="w">{t.wdCol}</th><th className="f">{f.calName(cal)}<span className="both">{f.sep}{f.calName(oc)}</span></th><th className="o">{f.calName(oc)}</th><th className="d">{t.evCol}</th><th className="p">{t.gap}</th><th></th></tr>
            </thead>
            <tbody>
              {pins.map((p, i) => {
                const l = itemsOn(p);
                const gap = rows[i]?.fromPrevious ?? null;
                const first = l[0];
                return (
                  <tr
                    key={p} data-go={p} tabIndex={0} aria-description={t.reorder}
                    onClick={() => { if (!justEnded.current) select(p); }}
                  >
                    <td className="g"><ILines /></td>
                    <td className="w">{f.wday(p)}</td>
                    <td className="f">{f.long(p, cal)}</td>
                    <td className="o">{f.long(p, oc)}</td>
                    <td className="d">
                      {first && (
                        <>
                          <span className="sw" style={{ width: 8, height: 8, marginInlineEnd: 6, background: itemColor(first.kind) }} />
                          {f.itemTitle(first, first.kind === 'event' ? book.get(first.id) : undefined)}
                          {l.length > 1 && <> <span className="count">+{f.num(l.length - 1)}</span></>}
                        </>
                      )}
                    </td>
                    <td className="p">{gap === null ? '' : gap < 0 ? t.earlier(f.days(-gap)) : f.days(gap)}</td>
                    <td className="a">
                      <button
                        className="ib" data-rm={p} aria-label={t.remove}
                        onClick={(e) => { e.stopPropagation(); setPins(pinsRef.current.filter((x) => x !== p)); }}
                      >
                        <IMinus />
                      </button>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        ) : (
          <div className="empty">{narrow ? t.tapPin : t.none}</div>
        )}
        {pins.length === 1 && <div className="one">{t.one}</div>}
      </div>
      {narrow && pins.length > 0 && (
        <div className="card acts"><button className="rowBtn clr" id="clrPins" onClick={() => setPins([])}>{t.clear}</button></div>
      )}
    </section>
  );
}
