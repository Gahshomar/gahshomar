import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { core, type Cal, type Filter, type Month, type MonthNames, type YearlyEvent } from './core';
import { Ctx, filterFor, type AppCtx } from './ctx';
import { DayPanel } from './DayPanel';
import { saveFile } from './download';
import { EventEditor } from './EventEditor';
import { ExportDialog } from './ExportDialog';
import { makeFmt } from './format';
import { LANGS } from './i18n';
import { IMenu } from './icons';
import { MonthPicker } from './MonthPicker';
import { Pins } from './Pins';
import { Settings } from './Settings';
import { loadSaved, saveState, type Prefs } from './storage';
import { startTour, tourSeen } from './tour';

export function App() {
  const [boot] = useState(() => {
    const today = core.todayLocal();
    const saved = loadSaved(today);
    // Start with today and next Nowruz pinned, to show what the table is for.
    const nowruz = core.fromYmd('persian', core.ymdOf(today, 'persian').year + 1, 1, 1);
    return { today, ...saved, pins: [today, nowruz] };
  });
  // The event store lives in the core; `rev` re-renders after each change to it.
  const book = boot.book;
  const [rev, setRev] = useState(0);
  const [today, setToday] = useState(boot.today);
  const [prefs, setPrefs] = useState<Prefs>(boot.prefs);
  const [sel, setSel] = useState(today);
  const [view, setView] = useState<Month>(() => core.monthOf(boot.prefs.cal, today));
  const [pins, setPins] = useState<string[]>(boot.pins);
  const [editing, setEditing] = useState<{ ev: YearlyEvent; isNew: boolean } | null>(null);
  const [exporting, setExporting] = useState(false);
  const [menu, setMenu] = useState<HTMLElement | null>(null);
  const [toastMsg, setToastMsg] = useState({ m: '', on: false });
  const toastTimer = useRef(0);

  const { lang, cal, occasions, week, names } = prefs;
  const lg = LANGS.find((l) => l.code === lang) || LANGS[1];
  const f = useMemo(() => makeFmt(lang, names), [lang, names]);
  const filter: Filter = useMemo(() => ({ lists: filterFor(occasions) }), [occasions]);
  const changed = () => setRev((r) => r + 1);

  useEffect(() => saveState(prefs, book), [prefs, book, rev]);
  useEffect(() => {
    document.documentElement.lang = lang;
    document.documentElement.dir = lg.dir;
    document.title = f.t.app;
  }, [lang, lg.dir, f]);

  // The date changes at midnight without a reload.
  useEffect(() => {
    const h = setInterval(() => {
      const n = core.todayLocal();
      if (n === today) return;
      if (sel === today) { setSel(n); setView(core.monthOf(cal, n)); }
      setToday(n);
    }, 30000);
    return () => clearInterval(h);
  }, [today, sel, cal]);

  // A first visit opens the guided tour once (after the first paint, so its targets exist).
  useEffect(() => {
    if (!boot.first || tourSeen()) return;
    startTour(f.t, f.num);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const toast = useCallback((m: string) => {
    setToastMsg({ m, on: true });
    clearTimeout(toastTimer.current);
    toastTimer.current = window.setTimeout(() => setToastMsg((x) => ({ ...x, on: false })), 2200);
  }, []);

  const weekStart = week === 6 ? 'saturday' : week === 1 ? 'monday' : 'sunday';
  // `rev` is in these lists because the book changes in place.
  const grid = useMemo(() => book.monthGrid(view, weekStart, today, filter), [book, rev, view, weekStart, today, filter]);
  // The year from the selected day, each event or occasion once (a 365-day window can also
  // hold the same date a year later).
  const upcoming = useMemo(() => {
    const seen = new Set<string>();
    return book.upcoming(sel, 365, filter).filter((it) => {
      const k = it.kind + ':' + it.id;
      if (seen.has(k)) return false;
      seen.add(k);
      return true;
    });
  }, [book, rev, sel, filter]);
  const itemsOn = useCallback((iso: string) => book.itemsOn(iso, filter), [book, rev, filter]);

  const select = (iso: string) => { setSel(iso); setView(core.monthOf(cal, iso)); };
  const setCal = (c: Cal) => { setPrefs({ ...prefs, cal: c }); setView(core.monthOf(c, sel)); };
  const newEvent = () => {
    const p = core.ymdOf(sel, 'persian');
    setEditing({ isNew: true, ev: { id: 'e' + Date.now().toString(36), title: '', cal: 'persian', m: p.month, d: p.day, list: 'ME', alarm: 1, note: '' } });
  };

  const ctx: AppCtx = { f, cal, today, rtl: lg.dir === 'rtl', book, toast };
  return (
    <Ctx.Provider value={ctx}>
      <header>
        <span style={{ width: 36 }} />
        <h1>{f.t.app}</h1>
        <button className="ib" id="menuBtn" aria-label="Settings" aria-expanded={!!menu} onClick={(e) => setMenu(menu ? null : e.currentTarget)}><IMenu /></button>
      </header>
      <main>
        <MonthPicker view={view} sel={sel} grid={grid} setCal={setCal} setView={setView} select={select} />
        <DayPanel
          sel={sel} pinned={pins.includes(sel)} list={upcoming} hasSamples={book.hasSamples()}
          togglePin={() => setPins(pins.includes(sel) ? pins.filter((p) => p !== sel) : [...pins, sel])}
          setCal={setCal}
          edit={(ev) => setEditing({ ev, isNew: false })}
          newEvent={newEvent}
          exportIcs={() => setExporting(true)}
          removeSamples={() => { book.removeSamples(); changed(); }}
        />
      </main>
      <Pins pins={pins} setPins={setPins} itemsOn={itemsOn} select={select} />

      {menu && (
        <Settings
          anchor={menu} prefs={prefs}
          setLang={(l) => setPrefs({ ...prefs, lang: l, week: LANGS.find((x) => x.code === l)!.week })}
          setWeek={(w) => setPrefs({ ...prefs, week: w })}
          setNames={(n: MonthNames) => setPrefs({ ...prefs, names: n })}
          setOccasions={(o: boolean) => setPrefs({ ...prefs, occasions: o })}
          backup={async () => { if (await saveFile('gahshomar-backup.json', book.toBackupJson())) toast(f.t.xSaved); }}
          restore={async (file) => {
            try {
              const n = book.mergeBackup(await file.text());
              changed();
              toast(f.t.bkDone(n));
            } catch {
              toast(f.t.bkBad);
            }
          }}
          tour={() => { setMenu(null); startTour(f.t, f.num); }}
          close={() => setMenu(null)}
        />
      )}
      {editing && (
        <EventEditor
          key={editing.ev.id} ev={editing.ev} isNew={editing.isNew}
          close={() => setEditing(null)}
          save={(rec) => {
            const problem = book.upsert(rec, today);
            if (problem) return problem;
            if (rec.id !== editing.ev.id) book.remove(editing.ev.id); // a sample made your own
            changed();
            setEditing(null);
            toast(f.t.saved);
          }}
          remove={(id) => { book.remove(id); changed(); setEditing(null); toast(f.t.deleted); }}
        />
      )}
      {exporting && <ExportDialog close={() => setExporting(false)} />}
      <div id="toast" role="status" className={toastMsg.on ? 'on' : ''}>{toastMsg.m}</div>
    </Ctx.Provider>
  );
}
