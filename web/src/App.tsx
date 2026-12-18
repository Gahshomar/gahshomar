import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { core, type Cal, type DayItem, type NameSet, type Source, type YearlyEvent } from './core';
import { Ctx, type AppCtx } from './ctx';
import { DayPanel } from './DayPanel';
import { saveFile } from './download';
import { EventEditor } from './EventEditor';
import { ExportDialog } from './ExportDialog';
import { makeFmt } from './format';
import { LANGS, type Lang } from './i18n';
import { IMenu } from './icons';
import { MonthPicker } from './MonthPicker';
import { Pins } from './Pins';
import { Settings } from './Settings';
import { loadSaved, saveState, type Prefs } from './storage';

const localToday = () => {
  const n = new Date();
  return `${n.getFullYear()}-${String(n.getMonth() + 1).padStart(2, '0')}-${String(n.getDate()).padStart(2, '0')}`;
};

export function App() {
  const [boot] = useState(() => {
    const today = localToday();
    const saved = loadSaved();
    const ny = core.fromPersian(core.parts(today, 'persian').y + 1, 1, 1);
    return { today, ...saved, pins: [today, ny].filter(Boolean) as string[] };
  });
  const [today, setToday] = useState(boot.today);
  const [prefs, setPrefs] = useState<Prefs>(boot.prefs);
  const [events, setEvents] = useState<YearlyEvent[]>(boot.events);
  const [sel, setSel] = useState(today);
  const [view, setView] = useState(() => core.monthStart(today, boot.prefs.cal));
  const [pins, setPins] = useState<string[]>(boot.pins);
  const [editing, setEditing] = useState<{ ev: YearlyEvent; isNew: boolean } | null>(null);
  const [exporting, setExporting] = useState(false);
  const [menu, setMenu] = useState<HTMLElement | null>(null);
  const [toastMsg, setToastMsg] = useState<{ m: string; on: boolean }>({ m: '', on: false });
  const toastTimer = useRef(0);

  const { lang, cal, src, week, names } = prefs;
  const lg = LANGS.find((l) => l.code === lang) || LANGS[1];
  const f = useMemo(() => makeFmt(lang, names), [lang, names]);

  useEffect(() => saveState(prefs, events), [prefs, events]);
  useEffect(() => {
    document.documentElement.lang = lang;
    document.documentElement.dir = lg.dir;
    document.title = f.t.app;
  }, [lang, lg.dir, f]);

  // The date changes at midnight without a reload.
  useEffect(() => {
    const h = setInterval(() => {
      const n = localToday();
      if (n === today) return;
      if (sel === today) { setSel(n); setView(core.monthStart(n, cal)); }
      setToday(n);
    }, 30000);
    return () => clearInterval(h);
  }, [today, sel, cal]);

  const toast = useCallback((m: string) => {
    setToastMsg({ m, on: true });
    clearTimeout(toastTimer.current);
    toastTimer.current = window.setTimeout(() => setToastMsg((x) => ({ ...x, on: false })), 2200);
  }, []);

  // Everything shown comes from one expansion: the visible grid (with a week either side)
  // and the year after the selected day.
  const gridItems = useMemo(
    () => core.itemsBetween(events, src, core.addDays(view, -14), core.addDays(view, 45)),
    [events, src, view],
  );
  const upcoming = useMemo(() => {
    const m = core.itemsBetween(events, src, sel, core.addDays(sel, 365));
    const out: DayItem[] = [];
    for (const k of [...m.keys()].sort()) out.push(...m.get(k)!);
    return out;
  }, [events, src, sel]);
  const itemsOn = useCallback((iso: string) => core.itemsBetween(events, src, iso, iso).get(iso) || [], [events, src]);

  const select = (iso: string) => { setSel(iso); setView(core.monthStart(iso, cal)); };
  const setCal = (c: Cal) => { setPrefs({ ...prefs, cal: c }); setView(core.monthStart(sel, c)); };
  const newEvent = () => {
    const p = core.parts(sel, 'persian');
    setEditing({ isNew: true, ev: { id: 'e' + Date.now().toString(36), title: '', kind: 'birthday', m: p.m, d: p.d, y: '', list: 'ME', alarm: 1, note: '' } });
  };

  const ctx: AppCtx = { f, cal, today, rtl: lg.dir === 'rtl', toast };
  return (
    <Ctx.Provider value={ctx}>
      <header>
        <span style={{ width: 36 }} />
        <h1>{f.t.app}</h1>
        <button className="ib" id="menuBtn" aria-label="Settings" onClick={(e) => setMenu(menu ? null : e.currentTarget)}><IMenu /></button>
      </header>
      <main>
        <MonthPicker view={view} sel={sel} week={week} items={gridItems} setCal={setCal} setView={setView} select={select} />
        <DayPanel
          sel={sel} pinned={pins.includes(sel)} list={upcoming} hasSamples={events.some((e) => e.sample)}
          togglePin={() => setPins(pins.includes(sel) ? pins.filter((p) => p !== sel) : [...pins, sel])}
          setCal={setCal}
          edit={(ev) => setEditing({ ev, isNew: false })}
          newEvent={newEvent}
          exportIcs={() => setExporting(true)}
          removeSamples={() => setEvents(events.filter((e) => !e.sample))}
        />
      </main>
      <Pins pins={pins} setPins={setPins} itemsOn={itemsOn} select={select} />

      {menu && (
        <Settings
          anchor={menu} lang={lang} week={week} names={names} src={src}
          setLang={(l: Lang) => setPrefs({ ...prefs, lang: l, week: LANGS.find((x) => x.code === l)!.week })}
          setWeek={(w) => setPrefs({ ...prefs, week: w })}
          setNames={(n: NameSet) => setPrefs({ ...prefs, names: n })}
          setSrc={(s: Source[]) => setPrefs({ ...prefs, src: s })}
          backup={() => { if (saveFile('gahshomar-backup.json', core.backupJson(events))) toast(f.t.xSaved); }}
          restore={async (file) => {
            try {
              const add = core.backupEvents(await file.text(), events);
              setEvents([...events, ...add]);
              toast(f.t.bkDone(add.length));
            } catch {
              toast(f.t.bkBad);
            }
          }}
          close={() => setMenu(null)}
        />
      )}
      {editing && (
        <EventEditor
          key={editing.ev.id} ev={editing.ev} isNew={editing.isNew}
          close={() => setEditing(null)}
          save={(rec) => {
            setEvents(events.some((x) => x.id === rec.id) ? events.map((x) => (x.id === rec.id ? rec : x)) : [...events, rec]);
            if (!src.includes(rec.list)) setPrefs({ ...prefs, src: [...src, rec.list] });
            setEditing(null);
            toast(f.t.saved);
          }}
          remove={(id) => { setEvents(events.filter((x) => x.id !== id)); setEditing(null); toast(f.t.deleted); }}
        />
      )}
      {exporting && <ExportDialog events={events} close={() => setExporting(false)} />}
      <div id="toast" role="status" className={toastMsg.on ? 'on' : ''}>{toastMsg.m}</div>
    </Ctx.Provider>
  );
}
