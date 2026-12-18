import { useEffect, useRef, useState } from 'react';
import { core, type EventKind, type EventProblem, type ListId, type YearlyEvent } from './core';
import { useApp, listColor } from './ctx';

interface Props {
  /** The event to edit, or a fresh one for a new event. */
  ev: YearlyEvent;
  isNew: boolean;
  close(): void;
  /** Store the event; returns the core's objection if it refused it. */
  save(e: YearlyEvent): EventProblem | undefined;
  remove(id: string): void;
}

const KINDS: EventKind[] = ['birthday', 'anniversary', 'memorial', 'other'];
const ALARMS = ['-1', '0', '1', '3', '7'] as const;
const OWN_LISTS: ListId[] = ['ME', 'FAM'];

// The yearly event editor. Events repeat every year on a Persian date.
export function EventEditor({ ev, isNew, close, save, remove }: Props) {
  const { f, today } = useApp();
  const t = f.t;
  const dlg = useRef<HTMLDialogElement>(null);
  const titleRef = useRef<HTMLInputElement>(null);
  const yearRef = useRef<HTMLInputElement>(null);
  const [title, setTitle] = useState(isNew ? '' : f.title(ev));
  const [kind, setKind] = useState<EventKind>(ev.kind);
  const [m, setM] = useState(ev.m);
  const [d, setD] = useState(ev.d);
  const [yText, setYText] = useState(ev.y ? f.num(ev.y) : '');
  const [list, setList] = useState<ListId>(ev.list);
  const [alarm, setAlarm] = useState(ev.alarm);
  const [note, setNote] = useState(ev.note || '');
  const [err, setErr] = useState('');

  useEffect(() => {
    dlg.current!.showModal();
    if (isNew) titleRef.current?.focus();
  }, [isNew]);

  // New events are on Persian dates; one restored from a backup may be on a Gregorian date.
  const evCal = ev.cal ?? 'persian';
  // The day list offers 30 Esfand (and 29 February); the core moves it back a day in common years.
  const nDays = core.maxMonthLength(evCal, m);
  const day = Math.min(d, nDays);
  const yv = core.normalizeDigits(yText).replace(/\D/g, '');
  // Leave optional fields out rather than set them to undefined: the core reads absent, not undefined.
  const { titleEn: _en, sample: _s, y: _y, ...base } = ev;
  const draft: YearlyEvent = { ...base, title: title.trim() || '-', kind, m, d: day, list, alarm, note: note.trim(), ...(yv ? { y: +yv } : {}) };
  // The year field takes at most four digits, but the core gets the last word on what is valid.
  let problem: string | undefined;
  try { problem = core.validateEvent(draft, today); } catch { problem = 'badYear'; }
  const badYear = problem === 'badYear';

  let preview: React.ReactNode = null;
  if (badYear) preview = <b>{t.badYear}</b>;
  else if (!problem || problem === 'emptyTitle') {
    const occ = core.occurrences(draft, today, core.addDays(today, 365 * 5)).slice(0, 4);
    if (occ.length) {
      const [first, ...rest] = occ;
      const g = (o: { date: string }) => f.wshort(o.date) + ' ' + f.long(o.date, 'gregorian');
      const age = f.ordinal(kind, first.ordinal);
      const rel = new Intl.RelativeTimeFormat(f.lang, { numeric: 'auto' }).format(core.daysBetween(today, first.date), 'day');
      preview = (
        <>
          <b>{t.next}: {g(first)}{age ? ' · ' + age : ''} ({rel})</b>
          {rest.length > 0 && <small>{t.then}: {rest.map(g).join(' · ')}</small>}
          {evCal === 'persian' && m === 12 && day === 30 && <small>{t.clamp}</small>}
        </>
      );
    }
  }

  const submit = (e: React.FormEvent) => {
    e.preventDefault();
    const tt = title.trim();
    if (!tt) { setErr(t.needTitle); titleRef.current?.focus(); return; }
    if (badYear) { yearRef.current?.focus(); return; }
    // A sample keeps its two-language title while the user leaves the title alone.
    const keep = !!ev.sample && !isNew && f.title(ev) === tt;
    const rec: YearlyEvent = { ...draft, title: keep ? ev.title : tt, ...(keep ? { titleEn: ev.titleEn, sample: true } : {}) };
    let problem: string | undefined;
    try { problem = save(rec); } catch { problem = 'badEvent'; }
    if (problem === 'emptyTitle') setErr(t.needTitle);
    else if (problem === 'badYear') yearRef.current?.focus();
    else if (problem) setErr(t.badEvent);
  };

  return (
    <dialog ref={dlg} aria-labelledby="edH" onClose={close} onCancel={close}>
      <form noValidate onSubmit={submit}>
        <h3 id="edH">{isNew ? t.edNew : t.edEdit}</h3>
        <label className="h" htmlFor="eT">{t.title}</label>
        <input className="f" id="eT" ref={titleRef} maxLength={80} autoComplete="off" placeholder={t.titleP} value={title} onChange={(e) => { setTitle(e.target.value); setErr(''); }} />
        <div className="err">{err}</div>
        <label className="h">{t.kind}</label>
        <div className="seg">
          {KINDS.map((k) => <button type="button" key={k} aria-pressed={kind === k} onClick={() => setKind(k)}>{f.kindName(k)}</button>)}
        </div>
        <label className="h">{t.dateL}</label>
        <div className="drow">
          <select className="f" aria-label="Day" value={day} onChange={(e) => setD(+e.target.value)}>
            {Array.from({ length: nDays }, (_, i) => <option key={i} value={i + 1}>{f.num(i + 1)}</option>)}
          </select>
          <select className="f" aria-label="Month" value={m} onChange={(e) => setM(+e.target.value)}>
            {Array.from({ length: 12 }, (_, i) => <option key={i} value={i + 1}>{f.monthName(evCal, i + 1)}</option>)}
          </select>
          <input className="f" ref={yearRef} inputMode="numeric" maxLength={4} autoComplete="off" aria-label="Year" placeholder={t.yearP} value={yText} onChange={(e) => setYText(e.target.value)} />
        </div>
        <p className="note" style={{ marginTop: 4 }}>{t.yearH}</p>
        <label className="h">{t.list}</label>
        <div className="seg">
          {OWN_LISTS.map((k) => (
            <button type="button" key={k} aria-pressed={list === k} onClick={() => setList(k)}>
              <span className="sw" style={{ background: listColor(k), marginInlineEnd: 6 }} />
              {core.listName(k, f.lang)}
            </button>
          ))}
        </div>
        <label className="h" htmlFor="eA">{t.remind}</label>
        <select className="f" id="eA" value={String(alarm)} onChange={(e) => setAlarm(+e.target.value)}>
          {ALARMS.map((v) => <option key={v} value={v}>{t.rem[v]}</option>)}
        </select>
        <label className="h" htmlFor="eN">{t.noteL}</label>
        <textarea className="f" id="eN" rows={2} maxLength={400} value={note} onChange={(e) => setNote(e.target.value)} />
        <div className="prev">{preview}</div>
        <div className="foot">
          {!isNew && <button type="button" className="pill danger" onClick={() => remove(ev.id)}>{t.del}</button>}
          <span className="sp" />
          <button type="button" className="pill" onClick={() => dlg.current!.close()}>{t.cancel}</button>
          <button className="pill sugg">{t.saveB}</button>
        </div>
      </form>
    </dialog>
  );
}
