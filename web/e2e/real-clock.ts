// The new day on a real clock: nothing in the page is made up here. The computer's clock is set
// (real-clock.sh, which refuses anywhere but on GitHub's runners) and the browser is the whole Chrome, not
// the headless shell of the other tests, because only that hides, freezes and shows a tab as people's do.
//
// Each test first sees the old day and then the new one, and prints how late that was, in lines that
// start with NEW DAY. A place that still shows the old day after its time fails.
//
// The days are the two before the real one: a time in the future could end the runner's sign-in at GitHub.
import { chromium, expect, test as base, type Browser, type BrowserContext, type Page } from '@playwright/test';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';

const APP = 'http://localhost:4173/';
const SITE = 'http://localhost:4174/';
// An open page looks at the day every 30 seconds, and Chrome wakes a tab in the background once a second.
const OPEN = 35_000;
// A page that is shown again looks at once.
const SHOWN = 2_000;

const SCRIPT = fileURLToPath(new URL('real-clock.sh', import.meta.url));
const sh = (...args: string[]) => execFileSync(SCRIPT, args, { encoding: 'utf8' }).trim();
const DAY = 86_400_000;
const today = Number(sh('now')) * 1000;
const iso = (t: number) => new Date(t).toISOString().slice(0, 10);
const OLD = iso(today - 2 * DAY), NEW = iso(today - DAY), NEXT = iso(today);

// Where the clock was set to, to notice when something else sets it (network time).
let set = { wall: 0, steady: 0 };
function setClock(time: string) {
  sh('set', time, 'Etc/UTC');
  set = { wall: Date.parse(time), steady: performance.now() };
}
const clockHeld = () => expect(Math.abs(Date.now() - set.wall - (performance.now() - set.steady)), 'the clock went on as it was set').toBeLessThan(1500);

const pause = (ms: number) => new Promise((r) => setTimeout(r, ms));
const inUtc = (day: string, locale: string, options: Intl.DateTimeFormatOptions) => new Intl.DateTimeFormat(locale, { ...options, timeZone: 'UTC' }).format(new Date(day));
const persian = (day: string, part: 'day' | 'month' | 'year') => parseInt(inUtc(day, 'en-u-ca-persian-nu-latn', { [part]: 'numeric' }), 10);

const test = base.extend<{ chrome: Browser; tabs: BrowserContext }>({
  // Playwright tells the pages it opens that they always have the focus, and they are then never hidden. The
  // browser's own window, reached over its debugging port with `noDefaults`, is left as people have it.
  chrome: async ({}, use) => {
    const own = await chromium.launch({
      ...(process.env.CHROMIUM_BIN ? { executablePath: process.env.CHROMIUM_BIN } : { channel: 'chrome' }),
      args: ['--remote-debugging-port=9379'],
      ignoreDefaultArgs: ['--disable-background-timer-throttling', '--disable-backgrounding-occluded-windows', '--disable-renderer-backgrounding'],
    });
    const chrome = await chromium.connectOverCDP('http://127.0.0.1:9379', { noDefaults: true });
    await use(chrome);
    await chrome.close();
    await own.close();
  },
  tabs: async ({ chrome }, use) => {
    await seed(chrome.contexts()[0]);
    await use(chrome.contexts()[0]);
  },
});

// In English, with one yearly event on the day after the new day: first two days away, then tomorrow.
async function seed(context: BrowserContext) {
  const event = { id: 'n1', title: 'The day after', cal: 'persian', m: persian(NEXT, 'month'), d: persian(NEXT, 'day'), alarm: -1, note: '' };
  await context.addInitScript((record) => {
    localStorage.setItem('gahshomar.webapp.v1', record);
    localStorage.setItem('gahshomar.webapp.tour', 'done');
    localStorage.setItem('gahshomar.site.lang', 'en');
  }, JSON.stringify({ v: 2, events: [event], prefs: { lang: 'en', cal: 'gregorian', week: 1, occasions: false } }));
}

type Place = { name: string; page: Page; front?: boolean };

// A window of its own, so that several pages are in view at once.
async function newWindow(tabs: BrowserContext) {
  const browser = await tabs.browser()!.newBrowserCDPSession();
  const [page] = await Promise.all([tabs.waitForEvent('page'), browser.send('Target.createTarget', { url: 'about:blank', newWindow: true })]);
  return page;
}

const dayOf = ({ page, front }: Place) => page.evaluate((front) => (front
  ? document.querySelector<HTMLElement>('.today')?.dataset.day
  : document.querySelector<HTMLElement>('#grid .day.today')?.dataset.d) ?? '', !!front);

// The time zone that the page believes the computer has.
const zoneOf = ({ page }: Place) => page.evaluate(() => Intl.DateTimeFormat().resolvedOptions().timeZone);

// Chrome begins to watch the computer's time zone only some seconds after its start, and it never learns of a change
// made before that. So the zone goes to and fro between two that both have UTC's time until the pages follow.
async function zoneIsWatched(places: Place[]) {
  const from = performance.now();
  while (performance.now() - from < 40_000) {
    sh('zone', 'Africa/Abidjan');
    for (let i = 0; i < 10; i++) {
      if ((await Promise.all(places.map(zoneOf))).every((z) => z === 'Africa/Abidjan')) {
        console.log(`Chrome follows the computer's time zone, ${((performance.now() - from) / 1000).toFixed(1)} s after the first change`);
        return;
      }
      await pause(100);
    }
    sh('zone', 'Etc/UTC');
    await pause(500);
  }
  throw new Error("Chrome did not follow the computer's time zone for 40 s: this says nothing about the app or the front page");
}

// Everything in the place that says which day it is.
async function expectDay({ page, front }: Place, day: string) {
  if (front) {
    await expect(page.locator('.today')).toHaveAttribute('data-day', day);
    await expect(page.locator('#tFa')).toHaveText(new RegExp(`^${inUtc(day, 'en-US', { weekday: 'long' })}, ${persian(day, 'day')} .* ${persian(day, 'year')}$`));
    return;
  }
  await expect(page.locator('#grid .day.today')).toHaveAttribute('data-d', day);
  await expect(page.locator('#grid .day.sel')).toHaveAttribute('data-d', day);
  await expect(page.locator('#big')).toContainText(inUtc(day, 'en-US', { dateStyle: 'long' }));
  await expect(page.locator('#altDate')).toHaveText(new RegExp(`^${persian(day, 'day')} .* ${persian(day, 'year')}$`));
  await expect(page.locator('#evList .ur .cd')).toHaveText([day === OLD ? 'in 2 days' : 'Tomorrow']);
}

async function open(page: Page, name: string, url: string): Promise<Place> {
  await page.goto(url);
  const place = { name, page, front: url === SITE };
  await expectDay(place, OLD);
  return place;
}

// Waits for the new day; `since` is how long ago it should have come.
async function expectTurn(place: Place, since: () => number, limit: number) {
  for (;;) {
    const day = await dayOf(place), late = since();
    if (day === NEW) {
      console.log(`NEW DAY: ${place.name}: ${(late / 1000).toFixed(1)} s late (at most ${limit / 1000})`);
      expect(late, `${place.name}: the new day came too early`).toBeGreaterThanOrEqual(0);
      expect(late, `${place.name}: the new day came too late`).toBeLessThanOrEqual(limit);
      return expectDay(place, NEW);
    }
    expect(day, place.name).toBe(OLD);
    if (late > limit) {
      const stale = `NEW DAY: ${place.name}: STILL ON ${day}, ${(late / 1000).toFixed(1)} s after it should have turned to ${NEW}; the page's time zone is ${await zoneOf(place)}`;
      console.log(stale);
      throw new Error(stale);
    }
    await pause(50);
  }
}

// Every place is waited for, and has its line in the log, also after one has failed.
async function all(turns: Promise<void>[]) {
  for (const r of await Promise.allSettled(turns)) if (r.status === 'rejected') throw r.reason;
}

// The app's files are kept and the connection is cut, for the worker too.
async function cut(context: BrowserContext, page: Page) {
  await page.evaluate(async () => {
    await navigator.serviceWorker.ready;
    if (!navigator.serviceWorker.controller) await new Promise((r) => navigator.serviceWorker.addEventListener('controllerchange', r, { once: true }));
  });
  await context.setOffline(true);
  expect(await page.evaluate(() => fetch('./sw.js?really-offline', { cache: 'no-store' }).then(() => 'answered', () => 'no connection'))).toBe('no connection');
}

test('left open over a real midnight, and opened after it without a connection', async ({ chrome, tabs }) => {
  setClock(OLD + 'T23:59:00Z');
  const midnight = Date.parse(NEW);
  const app = await open(await newWindow(tabs), 'web app, left open', APP);
  const front = await open(await newWindow(tabs), 'front page, left open', SITE);

  // The installed app opens the address that its manifest names.
  const away = await chrome.newContext();
  await seed(away);
  const installed = await open(await away.newPage(), 'web app without a connection, left open', APP);
  const start = await installed.page.evaluate(async () => {
    const at = document.querySelector<HTMLLinkElement>('link[rel=manifest]')!.href;
    return new URL((await (await fetch(at)).json()).start_url, at).href;
  });
  await cut(away, installed.page);
  const before = await away.newPage();
  await open(before, 'installed app', start);
  await before.close();

  for (const p of [app, front]) expect(await p.page.evaluate(() => document.visibilityState)).toBe('visible');
  await pause(midnight - 1000 - Date.now());
  clockHeld();
  expect(Date.now(), 'there was time to see the old day').toBeLessThan(midnight);
  for (const p of [app, front, installed]) await expectDay(p, OLD);

  await all([app, front, installed].map((p) => expectTurn(p, () => Date.now() - midnight, OPEN)));
  const page = await away.newPage();
  const response = await page.goto(start);
  expect(response!.fromServiceWorker(), 'the page comes from the worker').toBe(true);
  await expectDay({ name: 'installed app', page }, NEW);
  console.log('NEW DAY: installed app, opened after midnight without a connection: right from the start');
  clockHeld();
});

test('frozen in the background for eight hours, then shown', async ({ tabs }) => {
  setClock(OLD + 'T20:00:00Z');
  const opened = performance.now();
  const app = await open(await tabs.newPage(), 'web app without a connection, shown again', APP);
  const front = await open(await tabs.newPage(), 'front page, shown again', SITE);
  await cut(tabs, app.page);
  const other = await tabs.newPage();
  await other.bringToFront();
  for (const { page } of [app, front]) {
    await expect.poll(() => page.evaluate(() => document.visibilityState)).toBe('hidden');
    await page.evaluate(() => document.addEventListener('freeze', () => { document.documentElement.dataset.frozen = 'yes'; }));
    await (await tabs.newCDPSession(page)).send('Page.setWebLifecycleState', { state: 'frozen' });
  }
  clockHeld();
  setClock(NEW + 'T04:00:00Z');
  for (const p of [app, front]) {
    const from = performance.now();
    await p.page.bringToFront();
    await expectTurn(p, () => performance.now() - from, SHOWN);
    await expect(p.page.locator('html')).toHaveAttribute('data-frozen', 'yes');
    expect(await p.page.evaluate(() => document.visibilityState)).toBe('visible');
  }
  // Later than this, the 30 seconds' timer could have been what turned the day.
  expect(performance.now() - opened, 'the timer was not due yet').toBeLessThan(28_000);
  clockHeld();
});

test('open while the time zone changes', async ({ tabs }) => {
  setClock(OLD + 'T20:00:00Z');
  const app = await open(await newWindow(tabs), 'web app, new time zone', APP);
  const front = await open(await newWindow(tabs), 'front page, new time zone', SITE);
  await zoneIsWatched([app, front]);
  for (const p of [app, front]) await expectDay(p, OLD);
  clockHeld();
  // 20:00 in UTC is 05:00 of the next day in Tokyo.
  sh('zone', 'Asia/Tokyo');
  const from = performance.now();
  await all([app, front].map((p) => expectTurn(p, () => performance.now() - from, OPEN)));
  clockHeld();
});
