// Captures the web app pictures used on the website from a running build of the web app:
//   node site/tools/capture-web.mjs [base URL, default http://localhost:4173/]
// Writes PNGs to $CAPTURE (default /tmp/shots); site/tools/run.py web wtab wphone export frames them.
// Same content every time: the clock is fixed, four sample events (the public subset of the test samples),
// and the device sizes the frames expect: laptop 1440x852, tablet 1280x800,
// phone 412x924 less the 37 px its status bar takes (run.py adds that above the picture).
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';
const require = createRequire(new URL('../../web/package.json', import.meta.url));
const { chromium, devices } = require('@playwright/test');

const BASE = process.argv[2] || 'http://localhost:4173/';
const OUT = (process.env.CAPTURE || '/tmp/shots') + '/';
mkdirSync(OUT, { recursive: true });
const NOW = new Date('2026-12-18T10:00:00');
const SAMPLES = [
  { id: 's1', title: 'تولد سارا', titleEn: "Sara's birthday", cal: 'persian', m: 9, d: 28, y: 1371, alarm: 1, note: '' },
  { id: 's2', title: 'سالگرد ازدواج', titleEn: 'Wedding anniversary', cal: 'persian', m: 5, d: 12, y: 1395, alarm: 7, note: '' },
  { id: 's3', title: 'سالگرد پدربزرگ', titleEn: "Baba Bozorg's memorial", cal: 'persian', m: 11, d: 3, y: 1380, alarm: 3, note: '' },
  { id: 's4', title: 'تولد مامان', titleEn: "Maman's birthday", cal: 'persian', m: 12, d: 5, y: 1338, alarm: 3, note: '' },
];

async function open(b, lang, scheme, opts) {
  const p = await b.newPage({ colorScheme: scheme, ...opts });
  await p.clock.setFixedTime(NOW);
  const prefs = lang === 'en' ? { lang: 'en', cal: 'gregorian', week: 1 } : { lang: 'fa' };
  const events = lang === 'en' ? SAMPLES.map((e) => ({ ...e, title: e.titleEn })) : SAMPLES;
  await p.addInitScript(([r]) => {
    localStorage.setItem('gahshomar.webapp.v1', r);
    localStorage.setItem('gahshomar.webapp.tour', 'done');
  }, [JSON.stringify({ v: 2, events, prefs })]);
  await p.goto(BASE);
  await p.waitForSelector('#grid .day.today');
  await p.evaluate(() => document.fonts.ready);
  return p;
}

// Wide windows: today and next Nowruz start pinned; pin Yalda too (three days later) and show it.
async function pinTwo(p) {
  await p.locator('#grid [data-d="2026-12-21"]').click();
  await p.click('#pinBtn');
  await p.mouse.move(0, 0);
  await p.waitForTimeout(300);
}

const b = await chromium.launch();
for (const lang of ['fa', 'en']) {
  for (const scheme of ['light', 'dark']) {
    const p = await open(b, lang, scheme, { viewport: { width: 1440, height: 852 }, deviceScaleFactor: 2 });
    await pinTwo(p);
    await p.screenshot({ path: `${OUT}web-${lang}-${scheme}.png` });
    await p.close();
  }
  // the tablet picture: Persian in light, English in dark
  const t = await open(b, lang, lang === 'fa' ? 'light' : 'dark', { viewport: { width: 1280, height: 800 }, deviceScaleFactor: 2 });
  await pinTwo(t);
  await t.screenshot({ path: `${OUT}wtab-${lang}.png` });
  await t.close();
  // the phone, and its "Add to my calendar" sheet
  const ph = await open(b, lang, lang === 'fa' ? 'light' : 'dark', { ...devices['Pixel 7'], viewport: { width: 412, height: 887 } });
  await ph.screenshot({ path: `${OUT}wphone-${lang}.png` });
  await ph.locator('#expBtn').scrollIntoViewIfNeeded();
  await ph.locator('#expBtn').click();
  await ph.waitForTimeout(500);
  await ph.screenshot({ path: `${OUT}export-${lang}.png` });
  await ph.close();
}
await b.close();
console.log('captured into', OUT);
