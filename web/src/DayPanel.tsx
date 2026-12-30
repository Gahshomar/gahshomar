import { useEffect, useRef } from 'react';
import { core, type Cal, type Item, type YearlyEvent } from './core';
import { useApp, itemColor } from './ctx';
import { other } from './format';
import { IAddCal, IPin, IPlusSm } from './icons';
import type { ReactNode } from 'react';

interface Props {
  sel: string;
  pinned: boolean;
  /** The selected day's items, then everything in the 60 days after it, in date order. */
  list: Item[];
  hasSamples: boolean;
  togglePin(): void;
  setCal(c: Cal): void;
  edit(e: YearlyEvent): void;
  newEvent(): void;
  exportIcs(): void;
  removeSamples(): void;
  /** Phone layout: a short header for the day, and new events come from the + at the top. */
  narrow: boolean;
  /** Wide layout: the buttons at the top of the side column (new event, settings). */
  top?: ReactNode;
}

function Countdown({ n, relative }: { n: number; relative: boolean }) {
  const { f } = useApp();
  const t = f.t;
  if (n === 0) return <span className="cd now">{relative ? t.todayW : t.thisDay}</span>;
  if (n === 1 && relative) return <span className="cd now">{t.tomorrow}</span>;
  return <span className="cd">{t.inN(f.days(n))}</span>;
}

// The selected day in both calendars, with one list of its events and what follows it.
export function DayPanel({ sel, pinned, list, hasSamples, togglePin, setCal, edit, newEvent, exportIcs, removeSamples, narrow, top }: Props) {
  const { f, cal, today, book } = useApp();
  const t = f.t, oc = other(cal);
  const box = useRef<HTMLDivElement>(null);
  useEffect(() => { if (box.current) box.current.scrollTop = 0; }, [sel]);
  const pin = (
    <button className={narrow ? 'tint pill' : 'rowBtn'} id="pinBtn" onClick={togglePin}><IPin />{pinned ? t.unpin : t.pin}</button>
  );
  const alt = <button className="alt" id="altDate" aria-label={f.calName(oc) + f.sep + f.long(sel, oc)} onClick={() => setCal(oc)}><b>{f.long(sel, oc)}</b></button>;
  const events = (
    <div className="card">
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
                <span className="dot" style={{ background: itemColor(it.kind) }} />
                <span className="ut"><b>{title}</b><small>{sub}</small></span>
                <Countdown n={n} relative={sel === today} />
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
  );
  // Before 1304 a document of the time may differ by a day: the core says so, under the date.
  const dateNote = f.note(sel);
  const old = dateNote && <p className="note" id="dateNote">{dateNote}</p>;
  const sample = hasSamples && (
    <p className="note">
      {t.sample} <button className="link" style={{ padding: 4 }} onClick={removeSamples}>{t.rmSample}</button>
    </p>
  );
  if (narrow) {
    // Under the month: the weekday and date, the other calendar's date below it, and Pin.
    return (
      <section id="conv">
        <div className="lead">
          <span className="line">
            <span id="big">{f.wday(sel)}{f.lang === 'fa' ? '، ' : ', '}{f.long(sel, cal)}</span>
            {alt}
          </span>
          {pin}
        </div>
        {old}
        {events}
        <div className="card acts">
          <button className="rowBtn" id="expBtn" onClick={exportIcs}><IAddCal />{t.exp}</button>
        </div>
        {sample}
      </section>
    );
  }
  return (
    <section id="conv">
      <div className="sideTop">{top}</div>
      <div className="lbl">{f.wday(sel)}</div>
      <div className="card dayc">
        <div id="big"><b>{f.long(sel, cal)}</b></div>
        {alt}
        {pin}
      </div>
      {old}
      <div className="lbl">{t.coming}</div>
      {events}
      <span className="grow" />
      <div className="card acts">
        <button className="rowBtn" id="newBtn" onClick={newEvent}><IPlusSm />{t.newEv}</button>
        <button className="rowBtn" id="expBtn" onClick={exportIcs}><IAddCal />{t.exp}</button>
      </div>
      {sample}
    </section>
  );
}
