import { useEffect, useMemo, useRef, useState } from 'react';
import { useApp, listColor } from './ctx';
import { saveFile } from './download';

interface Props {
  close(): void;
}

const YEARS = [5, 10, 20, 30, 50];

// "Add to my calendar": one .ics file with each year's date as its own all-day event.
export function ExportDialog({ close }: Props) {
  const { f, today, toast, book } = useApp();
  const [events] = useState(() => book.events());
  const t = f.t;
  const dlg = useRef<HTMLDialogElement>(null);
  const [picked, setPicked] = useState(() => new Set(events.map((e) => e.id)));
  const [years, setYears] = useState(20);
  const [alarms, setAlarms] = useState(true);
  useEffect(() => dlg.current!.showModal(), []);

  // The core writes the whole file: one all-day event per year, worded in the UI language.
  const r = useMemo(() => {
    const ids = events.filter((e) => picked.has(e.id)).map((e) => e.id);
    if (!ids.length) return null;
    const stamp = new Date().toISOString().replace(/[-:]/g, '').replace(/\.\d+/, '');
    return book.exportIcs(ids, { from: today, years, includeReminders: alarms, lang: f.lang, monthNames: f.names, stamp });
  }, [book, events, picked, years, alarms, today, f.lang, f.names]);

  return (
    <dialog ref={dlg} aria-labelledby="xH" onClose={close} onCancel={close}>
      <div>
        <h3 id="xH">{t.xH}</h3>
        <p className="note">{t.xIntro}</p>
        <label className="h">{t.xEv}</label>
        <div className="elist clist">
          {events.map((e) => (
            <label key={e.id}>
              <input
                type="checkbox" checked={picked.has(e.id)}
                onChange={(x) => {
                  const s = new Set(picked);
                  if (x.target.checked) s.add(e.id); else s.delete(e.id);
                  setPicked(s);
                }}
              />
              <span className="sw" style={{ background: listColor(e.list) }} />
              <span>{f.title(e)} <small className="note">{f.every(e)}</small></span>
            </label>
          ))}
        </div>
        <div className="row" style={{ marginTop: 10 }}>
          <label className="h" htmlFor="xYears" style={{ margin: 0, flex: 1 }}>{t.xYears}</label>
          <select className="f" id="xYears" style={{ width: 120 }} value={years} onChange={(e) => setYears(+e.target.value)}>
            {YEARS.map((n) => <option key={n} value={n}>{t.xYearsN(n)}</option>)}
          </select>
        </div>
        <div className="clist">
          <label><input type="checkbox" checked={alarms} onChange={(e) => setAlarms(e.target.checked)} /><span>{t.xAl}</span></label>
        </div>
        <div className="prev">
          <b>
            {r
              ? t.xSum(f.num(r.events), f.num(r.dates), f.long(r.until, 'persian') + ' (' + f.long(r.until, 'gregorian') + ')')
              : t.xNone}
          </b>
        </div>
        <ol className="steps">
          {t.xSteps.map((s, i) => <li key={i} dangerouslySetInnerHTML={{ __html: s }} />)}
        </ol>
        <div className="foot">
          <button type="button" className="pill" onClick={() => dlg.current!.close()}>{t.xClose}</button>
          <span className="sp" />
          <button
            type="button" className="pill sugg" disabled={!r}
            onClick={async () => { if (!r) return; toast((await saveFile('gahshomar.ics', r.text)) ? t.xSaved : t.xFail); }}
          >
            {t.xSave}
          </button>
        </div>
      </div>
    </dialog>
  );
}
