import { useCallback, useEffect, useMemo, useRef, useState } from 'react';
import { core, type Cal, type Filter, type Month, type MonthNames, type YearlyEvent } from './core';
import { Ctx, itemColor, type AppCtx } from './ctx';
import { DayPanel } from './DayPanel';
import { saveFile } from './download';
import { EventEditor } from './EventEditor';
import { ExportDialog } from './ExportDialog';
import { makeFmt } from './format';
import { LANGS } from './i18n';
import { ICal, IMore, IPin, IPlus } from './icons';
import { SideHandle, THREE, threeWidths, useMedia, useNarrow, useWinWidth } from './layout';
import { MonthPicker } from './MonthPicker';
import { dayIn, hasBoth } from './range';
import { Pins } from './Pins';
import { Settings } from './Settings';
import { loadSaved, MONTH3, saveState, SIDE3, type Prefs } from './storage';
import { startTour, tourSeen } from './tour';

export function App() {
  const [boot] = useState(() => {
    const today = core.todayLocal();
    return { today, ...loadSaved(today) };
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
  const narrow = useNarrow();
  const three = useMedia(THREE) && !narrow;
  const win = useWinWidth();
  const [tab, setTab] = useState<'cal' | 'pins'>('cal');
  const [toastMsg, setToastMsg] = useState({ m: '', on: false });
  const toastTimer = useRef(0);

  const { lang, cal, occasions, week, names } = prefs;
  const lg = LANGS.find((l) => l.code === lang) || LANGS[1];
  const f = useMemo(() => makeFmt(lang, names), [lang, names]);
  const filter: Filter = useMemo(() => ({ occasions }), [occasions]);
  const changed = () => setRev((r) => r + 1);

  useEffect(() => saveState(prefs, book, pins), [prefs, book, pins, rev]);
  useEffect(() => {
    document.documentElement.lang = lang;
    document.documentElement.dir = lg.dir;
    document.title = f.t.full;
  }, [lang, lg.dir, f]);

  // The date changes at midnight without a reload. Timers of a page in the background are slowed or
  // stop, so the day is read again at once when the page is shown again, also from the browser's
  // memory of pages (pageshow).
  useEffect(() => {
    const check = () => {
      const n = core.todayLocal();
      if (n === today) return;
      if (sel === today) { setSel(n); setView(core.monthOf(cal, n)); }
      setToday(n);
    };
    const shown = () => { if (document.visibilityState === 'visible') check(); };
    const h = setInterval(check, 30000);
    document.addEventListener('visibilitychange', shown);
    addEventListener('pageshow', check);
    return () => {
      clearInterval(h);
      document.removeEventListener('visibilitychange', shown);
      removeEventListener('pageshow', check);
    };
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

  const weekStart = week === 6 ? 'saturday' : week === 0 ? 'sunday' : 'monday';
  // `rev` is in these lists because the book changes in place.
  const grid = useMemo(() => book.monthGrid(view, weekStart, today, filter), [book, rev, view, weekStart, today, filter]);
  // The next 60 days from the selected day (the core's comingUpDays), each event or occasion once.
  const upcoming = useMemo(() => {
    const seen = new Set<string>();
    return book.upcoming(sel, core.comingUpDays(), filter).filter((it) => {
      const k = it.kind + ':' + it.id;
      // each is listed with both dates: in the last weeks the app covers, what falls after them is left out
      if (seen.has(k) || !hasBoth(it.date)) return false;
      seen.add(k);
      return true;
    });
  }, [book, rev, sel, filter]);
  const itemsOn = useCallback((iso: string) => book.itemsOn(iso, filter), [book, rev, filter]);

  // Only a day that the core has in both calendars is selected (range.ts), so the selected day
  // can always be shown in either one, and the switch between them cannot fail.
  const select = (iso: string) => {
    if (!hasBoth(iso)) return false;
    setSel(iso); setView(core.monthOf(cal, iso));
    return true;
  };
  // Another month by the arrows, the month and year picks, a swipe or a trackpad: the selected day
  // moves along (5 Dey to 5 Bahman), so the other calendar then opens on the month being viewed.
  const showMonth = (m: Month) => { setView(m); const d = dayIn(m, sel); if (d) setSel(d); };
  const setCal = (c: Cal) => { const m = core.monthOf(c, sel); setPrefs({ ...prefs, cal: c }); setView(m); };
  const newEvent = () => {
    const p = core.ymdOf(sel, 'persian');
    // A yearly event is on a day of today's calendar: 32 Khordad 1302 starts one on 31 Khordad.
    const d = Math.min(p.day, core.maxMonthLength('persian', p.month));
    setEditing({ isNew: true, ev: { id: 'e' + Date.now().toString(36), title: '', cal: 'persian', m: p.month, d, alarm: 1, note: '' } });
  };

  const ctx: AppCtx = { f, cal, today, rtl: lg.dir === 'rtl', book, toast };
  const togglePin = (iso: string) => setPins((ps) => (ps.includes(iso) ? ps.filter((p) => p !== iso) : [...ps, iso]));
  // Wide windows: the titles inside each day box of the month.
  const labels = useCallback((iso: string) => itemsOn(iso).map((it) => ({
    title: f.itemTitle(it, it.kind === 'event' ? book.get(it.id) : undefined), color: itemColor(it.kind),
  })), [itemsOn, f, book]);
  const moreBtn = (
    <button className="ib acc" id="menuBtn" aria-label={f.t.more} aria-expanded={!!menu} onClick={(e) => setMenu(menu ? null : e.currentTarget)}><IMore /></button>
  );
  const picker = (pinMode: boolean) => (
    <MonthPicker
      view={view} sel={sel} grid={grid} setCal={setCal} setView={showMonth} select={select} narrow={narrow}
      labels={narrow ? undefined : labels}
      pins={pinMode ? { list: pins, toggle: togglePin } : undefined}
      top={narrow && (
        <>
          <button className="txt" id="todayBtn" onClick={() => select(today)}>{f.t.today}</button>
          <button className="ib acc" id={pinMode ? undefined : 'newBtn'} aria-label={f.t.add} onClick={newEvent}><IPlus /></button>
          {moreBtn}
        </>
      )}
    />
  );
  // Choosing a pinned date selects it and shows its month; on a phone it stays in the Pinned view.
  const pinsView = <Pins pins={pins} setPins={setPins} itemsOn={itemsOn} select={select} narrow={narrow} pane={three} />;
  const w3 = threeWidths(win, prefs.month, prefs.side3);
  const dayPanel = (
    <DayPanel
      sel={sel} pinned={pins.includes(sel)} list={upcoming} hasSamples={book.hasSamples()} narrow={false}
      togglePin={() => togglePin(sel)} setCal={setCal}
      edit={(ev) => setEditing({ ev, isNew: false })} newEvent={newEvent}
      exportIcs={() => setExporting(true)} removeSamples={() => { book.removeSamples(); changed(); }}
      top={<><button className="ib acc" aria-label={f.t.add} onClick={newEvent}><IPlus /></button>{moreBtn}</>}
    />
  );
  const mainStyle = three
    ? { ['--side-w' as string]: w3.side + 'px', ['--month-w' as string]: w3.cal + 'px' }
    : { ['--side-w' as string]: prefs.side + 'px' };
  return (
    <Ctx.Provider value={ctx}>
      <h1 className="vh">{f.t.app}</h1>
      <main className={narrow ? 'narrow' : three ? 'wide three' : 'wide'} style={mainStyle}>
        {narrow ? (
          tab === 'cal' ? (
            <>
              <div id="left">{picker(false)}</div>
              <DayPanel
                sel={sel} pinned={pins.includes(sel)} list={upcoming} hasSamples={book.hasSamples()} narrow
                togglePin={() => togglePin(sel)} setCal={setCal}
                edit={(ev) => setEditing({ ev, isNew: false })} newEvent={newEvent}
                exportIcs={() => setExporting(true)} removeSamples={() => { book.removeSamples(); changed(); }}
              />
            </>
          ) : (
            <>
              <div id="left" className="stick">{picker(true)}</div>
              {pinsView}
            </>
          )
        ) : three ? (
          <>
            <div id="left">{picker(false)}</div>
            <SideHandle
              id="monthHandle" from="start" min={MONTH3.min} max={w3.calMax} def={MONTH3.def} cssVar="--month-w"
              width={w3.cal} setWidth={(w) => setPrefs((p) => ({ ...p, month: w }))} label={f.t.resizeMonth}
            />
            <div id="mid">{pinsView}</div>
            <SideHandle width={w3.side} max={w3.sideMax} def={SIDE3.def} setWidth={(w) => setPrefs((p) => ({ ...p, side3: w }))} label={f.t.resize} />
            {dayPanel}
          </>
        ) : (
          <>
            <div id="left">
              {picker(false)}
              {pinsView}
            </div>
            <SideHandle width={prefs.side} setWidth={(w) => setPrefs((p) => ({ ...p, side: w }))} label={f.t.resize} />
            {dayPanel}
          </>
        )}
      </main>
      {narrow && (
        <nav id="tabs" aria-label={f.t.app}>
          <button id="calTab" aria-current={tab === 'cal' ? 'page' : undefined} onClick={() => setTab('cal')}><ICal /><span>{f.t.tabCal}</span></button>
          <button id="pinsTab" aria-current={tab === 'pins' ? 'page' : undefined} aria-label={f.t.tabPin + ' (' + f.num(pins.length) + ')'} onClick={() => setTab('pins')}>
            <IPin /><span>{f.t.tabPin}</span>
          </button>
        </nav>
      )}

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
          tour={() => { setMenu(null); setTab('cal'); requestAnimationFrame(() => startTour(f.t, f.num)); }}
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
