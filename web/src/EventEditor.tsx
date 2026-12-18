import { useEffect, useRef, useState } from 'react';
import { core, type Kind, type ListKey, type YearlyEvent } from './core';
import { useApp, srcColor, SOURCES } from './ctx';
import { digits } from './format';

interface Props {
  /** The event to edit, or a fresh one for a new event. */
  ev: YearlyEvent;
  isNew: boolean;
  close(): void;
  save(e: YearlyEvent): void;
  remove(id: string): void;
}

const KINDS: Kind[] = ['birthday', 'anniversary', 'memorial', 'other'];
const ALARMS = ['-1', '0', '1', '3', '7'] as const;

// The yearly event editor. Events repeat every year on a Persian date.
export function EventEditor({ ev, isNew, close, save, remove }: Props) {
  const { f, today } = useApp();
  const t = f.t;
  const dlg = useRef<HTMLDialogElement>(null);
  const titleRef = useRef<HTMLInputElement>(null);
  const yearRef = useRef<HTMLInputElement>(null);
  const [title, setTitle] = useState(f.evTitle(ev));
  const [kind, setKind] = useState<Kind>(ev.kind);
  const [m, setM] = useState(ev.m);
  const [d, setD] = useState(ev.d);
  const [yText, setYText] = useState(ev.y ? f.num(ev.y) : '');
  const [list, setList] = useState<ListKey>(ev.list);
  const [alarm, setAlarm] = useState(ev.alarm);
  const [note, setNote] = useState(ev.note || '');
  const [err, setErr] = useState('');

  useEffect(() => {
    dlg.current!.showModal();
    if (isNew) titleRef.current?.focus();
  }, [isNew]);

  const nDays = core.persianMonthDays(m);
  const day = Math.min(d, nDays);
  const yv = digits(yText).replace(/\D/g, '');
  const y = yv ? +yv : '';
  const thisYear = core.parts(today, 'persian').y;
  const badYear = !!y && (y < 1200 || y > thisYear);
  const draft: YearlyEvent = { ...ev, title, kind, m, d: day, y, list, alarm, note };

  let preview: React.ReactNode = null;
  if (badYear) preview = <b>{t.badYear}</b>;
  else {
    const occ = core.occurrences(draft, today, core.addDays(today, 365 * 5)).slice(0, 4);
    if (occ.length) {
      const [first, ...rest] = occ;
      const g = (o: { date: string }) => f.wshort(o.date) + ' ' + f.long(o.date, 'gregorian');
      const age = f.ageText(draft, first.year);
      const n = core.daysBetween(today, first.date);
      const rel = new Intl.RelativeTimeFormat(f.lang, { numeric: 'auto' }).format(n, 'day');
      preview = (
        <>
          <b>{t.next}: {g(first)}{age ? ' · ' + age : ''} ({rel})</b>
          {rest.length > 0 && <small>{t.then}: {rest.map(g).join(' · ')}</small>}
          {m === 12 && day === 30 && <small>{t.clamp}</small>}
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
    const keep = !!ev.sample && !isNew && f.evTitle(ev) === tt;
    const rec: YearlyEvent = { id: ev.id, title: keep ? ev.title : tt, kind, m, d: day, y: y || '', list, alarm, note: note.trim() };
    if (keep) Object.assign(rec, { titleEn: ev.titleEn, sample: 1 });
    save(rec);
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
          {KINDS.map((k) => <button type="button" key={k} aria-pressed={kind === k} onClick={() => setKind(k)}>{t.kinds[k]}</button>)}
        </div>
        <label className="h">{t.dateL}</label>
        <div className="drow">
          <select className="f" aria-label="Day" value={day} onChange={(e) => setD(+e.target.value)}>
            {Array.from({ length: nDays }, (_, i) => <option key={i} value={i + 1}>{f.num(i + 1)}</option>)}
          </select>
          <select className="f" aria-label="Month" value={m} onChange={(e) => setM(+e.target.value)}>
            {Array.from({ length: 12 }, (_, i) => <option key={i} value={i + 1}>{f.pMonth(i + 1)}</option>)}
          </select>
          <input className="f" ref={yearRef} inputMode="numeric" autoComplete="off" aria-label="Year" placeholder={t.yearP} value={yText} onChange={(e) => setYText(e.target.value)} />
        </div>
        <p className="note" style={{ marginTop: 4 }}>{t.yearH}</p>
        <label className="h">{t.list}</label>
        <div className="seg">
          {SOURCES.filter((s) => s.key !== 'OCC').map((s) => (
            <button type="button" key={s.key} aria-pressed={list === s.key} onClick={() => setList(s.key as ListKey)}>
              <span className="sw" style={{ background: srcColor(s.key), marginInlineEnd: 6 }} />
              {f.lang === 'fa' ? s.fa : s.en}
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
