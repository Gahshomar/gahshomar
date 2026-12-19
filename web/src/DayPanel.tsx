import { useEffect, useRef } from 'react';
import { core, type Cal, type Item, type YearlyEvent } from './core';
import { useApp, itemColor } from './ctx';
import { other } from './format';
import { IPin } from './icons';

interface Props {
  sel: string;
  pinned: boolean;
  /** The selected day's items, then everything in the year after it, in date order. */
  list: Item[];
  hasSamples: boolean;
  togglePin(): void;
  setCal(c: Cal): void;
  edit(e: YearlyEvent): void;
  newEvent(): void;
  exportIcs(): void;
  removeSamples(): void;
  /** Phone layout: the two actions come right under the date. */
  narrow: boolean;
}

function Countdown({ n, relative }: { n: number; relative: boolean }) {
  const { f } = useApp();
  const t = f.t;
  if (n === 0) return <span className="cd now"><b>{relative ? t.todayW : t.thisDay}</b></span>;
  if (n === 1 && relative) return <span className="cd now"><b>{t.tomorrow}</b></span>;
  return <span className="cd"><b>{f.num(n)}</b><small>{t.days(n)}</small></span>;
}

// The selected day in both calendars, with one list of its events and what follows it.
export function DayPanel({ sel, pinned, list, hasSamples, togglePin, setCal, edit, newEvent, exportIcs, removeSamples, narrow }: Props) {
  const { f, cal, today, book } = useApp();
  const t = f.t, oc = other(cal);
  const box = useRef<HTMLDivElement>(null);
  useEffect(() => { if (box.current) box.current.scrollTop = 0; }, [sel]);
  const actions = (
      <div className="row acts">
        <button className="pill sugg" id="newBtn" onClick={newEvent}>{t.newEv}</button>
        <button className="pill" id="expBtn" onClick={exportIcs}>{t.exp}</button>
      </div>
  );
  return (
    <section id="conv">
      <div className="lead">
        <div id="big"><span className="w">{f.wday(sel)}</span> <b>{f.long(sel, cal)}</b></div>
        <button className="pill" id="pinBtn" onClick={togglePin}><IPin />{pinned ? t.unpin : t.pin}</button>
      </div>
      {narrow && actions}
      <div className="card">
        <button className="alt" id="altDate" onClick={() => setCal(oc)}><small>{f.calName(oc)}</small><b>{f.long(sel, oc)}</b></button>
        <div id="evList" ref={box}>
          {!list.length ? (
            <div className="evnone">{t.noUp}</div>
          ) : (
            list.map((it, i) => {
              const n = core.daysBetween(sel, it.date);
              const ev = it.kind === 'event' ? book.get(it.id) : undefined;
              const title = f.itemTitle(it, ev);
              const sub = [n ? f.dm(it.date, cal) + f.sep + f.wshort(it.date) + ' ' + f.dm(it.date, oc) : '', ev ? f.years(it.ordinal) : t.occn]
                .filter(Boolean).join(f.sep);
              const body = (
                <>
                  <Countdown n={n} relative={sel === today} />
                  <span className="bar" style={{ background: itemColor(it.kind) }} />
                  <span className="ut"><b>{title}</b><small>{sub}</small></span>
                </>
              );
              const key = it.date + it.id + i;
              return ev ? (
                <button key={key} className="ur" onClick={() => edit(ev)}>{body}</button>
              ) : (
                <div key={key} className="ur">{body}</div>
              );
            })
          )}
        </div>
      </div>
      {!narrow && actions}
      {hasSamples && (
        <p className="note">
          {t.sample} <button className="link" style={{ padding: 4 }} onClick={removeSamples}>{t.rmSample}</button>
        </p>
      )}
    </section>
  );
}
