// The website around the web app: the front page of gahshomar.org and its Support page.
//
// The front page has no date rules of its own. After its first paint it loads the Rust core, as
// this build of the web app has it (app/site-core.js), and takes from it today's date in both
// calendars, the next occasion with its countdown, and the names of the occasions. These tests
// compare what the page says with what the core answers when asked in the same page, on a fixed
// clock. No occasion's date is written down here: an occasion that is added or moved in the core
// changes both sides. The dates that are written down are plain conversions.
//
// Locally the website is served as it is published (site/tools/preview.py, started by
// playwright.config.ts); with E2E_BASE_URL (the web app on the live site) it is the folder above.
import { expect, test, type Page, type TestInfo } from '@playwright/test';

const live = process.env.E2E_BASE_URL;
const SITE = live ? new URL('../', live).href : 'http://localhost:4174/';

type Lang = 'fa' | 'en';
const LANGS: Lang[] = ['fa', 'en'];

// The browser is in Tehran, three and a half hours ahead of UTC all year, so that a page which
// took the day from UTC instead of the visitor's own clock would be a day behind until 03:30.
test.use({ timezoneId: 'Asia/Tehran' });
const tehran = (wall: string) => new Date(wall + '+03:30');

function desktopOnly(info: TestInfo) {
  test.skip(info.project.name !== 'desktop', 'same code path as desktop');
}

// Open a page of the website in a language, on a fixed clock, and note everything that goes wrong.
async function open(page: Page, lang: Lang, when: Date, path = '') {
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text()); });
  // Privacy: everything comes from the site itself.
  const origin = new URL(SITE).origin;
  page.on('request', (r) => { const u = r.url(); if (!u.startsWith(origin + '/') && !u.startsWith('data:')) errors.push('external request: ' + u); });
  await page.clock.setFixedTime(when);
  await page.addInitScript((l) => { try { localStorage.setItem('gahshomar.site.lang', l); } catch { /* no storage */ } }, lang);
  await page.goto(SITE + path);
  return errors;
}

const line = (page: Page) => page.locator('.today');
const loaded = (page: Page) => expect(line(page)).toHaveAttribute('data-core', 'ok');

// What the page should say today, asked of the core in the page itself.
function expected(page: Page, lang: Lang) {
  return page.evaluate(async (lang) => {
    const { core } = await import(new URL('app/site-core.js', document.baseURI).href);
    const iso: string = core.todayLocal();
    const next = core.occasionsBetween(iso, core.addDays(iso, 366))[0];
    const days: number = core.daysBetween(iso, next.date);
    const keys: string[] = core.occasionsInYear(core.ymdOf(iso, 'persian').year).map((o: { key: string }) => o.key);
    return {
      iso,
      weekday: core.weekdayName(core.weekdayOf(iso), lang, false) as string,
      persian: core.formatDate(iso, 'persian', 'long', lang, 'iranian') as string,
      gregorian: core.formatDate(iso, 'gregorian', 'long', lang, 'iranian') as string,
      next: { date: next.date as string, name: core.occasionName(next.key, lang) as string, days, count: core.formatNumber(days, lang) as string },
      occasions: [...new Set(keys)].map((k) => core.occasionName(k, lang) as string),
    };
  }, lang);
}
type Expected = Awaited<ReturnType<typeof expected>>;

// The page's own words around the core's (site/index.html).
const comma = (lang: Lang) => (lang === 'fa' ? '، ' : ', ');
function countdown(lang: Lang, { name, days, count }: Expected['next']) {
  if (lang === 'fa') return days === 0 ? `${name} امروز است` : days === 1 ? `${name} فرداست` : `${count} روز تا ${name}`;
  return days === 0 ? `${name} is today` : days === 1 ? `${name} is tomorrow` : `${name} in ${count} days`;
}

async function expectToday(page: Page, lang: Lang, e: Expected) {
  await expect(line(page)).toHaveAttribute('data-day', e.iso);
  await expect(page.locator('#tFa')).toHaveText(e.weekday + comma(lang) + e.persian);
  await expect(page.locator('#tGr')).toHaveText(e.gregorian);
  await expect(page.locator('#tNext')).toHaveText(countdown(lang, e.next));
}

// The words of the date line on each day of a year from the page's own day on, by the core.
async function linesOfAYear(page: Page, lang: Lang): Promise<{ iso: string; parts: string[] }[]> {
  const days = await page.evaluate(async (lang) => {
    const { core } = await import(new URL('app/site-core.js', document.baseURI).href);
    const out = [];
    for (let i = 0, iso: string = core.todayLocal(); i < 366; i++, iso = core.addDays(iso, 1)) {
      const next = core.occasionsBetween(iso, core.addDays(iso, 366))[0];
      const days: number = core.daysBetween(iso, next.date);
      out.push({
        iso,
        date: core.weekdayName(core.weekdayOf(iso), lang, false) + '|' + core.formatDate(iso, 'persian', 'long', lang, 'iranian'),
        gregorian: core.formatDate(iso, 'gregorian', 'long', lang, 'iranian') as string,
        next: { date: next.date as string, name: core.occasionName(next.key, lang) as string, days, count: core.formatNumber(days, lang) as string },
      });
    }
    return out;
  }, lang);
  return days.map((d) => ({ iso: d.iso, parts: [d.date.replace('|', comma(lang)), d.gregorian, countdown(lang, d.next)] }));
}

// Puts each day's words into the date line, as the page does, and names the days on which the
// line needs more room than is kept for it (what is under it would move), or on which a part
// of it is outside the window.
async function daysThatDoNotFit(page: Page, year: { iso: string; parts: string[] }[]) {
  const bad = await page.evaluate((year) => {
    const line = document.querySelector('.today')!, W = document.documentElement.clientWidth;
    const places = ['tFa', 'tGr', 'tNext'].map((id) => document.getElementById(id)!);
    const shown = places.map((el) => el.textContent);
    const fill = (parts: (string | null)[]) => places.forEach((el, i) => { el.textContent = parts[i]; });
    fill(['', '', '']);
    const room = line.getBoundingClientRect().height;
    const bad: string[] = [];
    for (const day of year) {
      fill(day.parts);
      const more = line.getBoundingClientRect().height - room;
      if (more > 0.5) bad.push(`${day.iso}: ${Math.round(more)}px more than its room (${day.parts.join(' / ')})`);
      for (const el of places) {
        const r = el.getBoundingClientRect();
        if (r.left < -1 || r.right > W + 1) bad.push(`${day.iso}: outside the window: ${el.textContent}`);
      }
    }
    fill(shown);
    return bad;
  }, year);
  // a few of them say what is wrong
  return bad.length > 4 ? [...bad.slice(0, 4), `and ${bad.length - 4} more`] : bad;
}

// A few days with what they are in both calendars; the first is twenty seconds after midnight.
const DAYS: { at: string; iso: string; fa: [string, string]; en: [string, string] }[] = [
  { at: '2026-12-30T00:00:20', iso: '2026-12-30', fa: ['چهارشنبه، ۹ دی ۱۴۰۵', '۳۰ دسامبر ۲۰۲۶'], en: ['Wednesday, 9 Dey 1405', 'December 30, 2026'] },
  { at: '2026-12-29T23:59:40', iso: '2026-12-29', fa: ['سه‌شنبه، ۸ دی ۱۴۰۵', '۲۹ دسامبر ۲۰۲۶'], en: ['Tuesday, 8 Dey 1405', 'December 29, 2026'] },
  // the last day of a Persian leap year, and a Gregorian leap day
  { at: '2025-03-20T12:00:00', iso: '2025-03-20', fa: ['پنجشنبه، ۳۰ اسفند ۱۴۰۳', '۲۰ مارس ۲۰۲۵'], en: ['Thursday, 30 Esfand 1403', 'March 20, 2025'] },
  { at: '2028-02-29T18:30:00', iso: '2028-02-29', fa: ['سه‌شنبه، ۱۰ اسفند ۱۴۰۶', '۲۹ فوریه ۲۰۲۸'], en: ['Tuesday, 10 Esfand 1406', 'February 29, 2028'] },
];

for (const lang of LANGS) {
  test.describe(`front page in ${lang}`, () => {
    for (const day of DAYS) {
      test(`the date, the countdown and the occasions are the core's at ${day.at}`, async ({ page }, info) => {
        desktopOnly(info);
        const errors = await open(page, lang, tehran(day.at));
        await loaded(page);
        await expect(page.locator('html')).toHaveAttribute('lang', lang);
        const e = await expected(page, lang);
        expect(e.iso).toBe(day.iso);
        expect([e.weekday + comma(lang) + e.persian, e.gregorian]).toEqual(day[lang]);
        await expectToday(page, lang, e);
        // the countdown counts to a day that is still to come, or is today
        expect(e.next.days).toBeGreaterThanOrEqual(0);
        expect(e.next.name).toBeTruthy();
        // every occasion the core has, by the core's name, and no other
        expect(e.occasions.length).toBeGreaterThan(5);
        await expect(page.locator('#occ span')).toHaveText(e.occasions);
        expect(errors).toEqual([]);
      });
    }

    test('says "today" and "tomorrow" for the next occasion', async ({ page }, info) => {
      desktopOnly(info);
      const errors = await open(page, lang, tehran(DAYS[0].at));
      await loaded(page);
      // when the next occasion is, by the core; then the clock is set to that day, and to the day before it
      const { next } = await expected(page, lang);
      for (const [daysBefore, said] of [[0, lang === 'fa' ? `${next.name} امروز است` : `${next.name} is today`], [1, lang === 'fa' ? `${next.name} فرداست` : `${next.name} is tomorrow`]] as const) {
        const noon = new Date(tehran(next.date + 'T12:00:00').getTime() - daysBefore * 86_400_000);
        await page.clock.setFixedTime(noon);
        await page.reload();
        await loaded(page);
        const e = await expected(page, lang);
        expect(e.next.days).toBe(daysBefore);
        await expectToday(page, lang, e);
        await expect(page.locator('#tNext')).toHaveText(said);
      }
      expect(errors).toEqual([]);
    });

    // The page with the core held back: it is complete without it, with the date's place empty.
    // Returns what lets the core through, and how far down the part under the date line is.
    async function openWithoutCore(page: Page, when: Date) {
      let release!: () => void;
      const held = new Promise<void>((r) => { release = r; });
      await page.route('**/app/site-core.js', async (route) => { await held; await route.continue(); });
      const errors = await open(page, lang, when);
      await expect(page.locator('#devs .dev')).toHaveCount(8);
      await expect(page.locator('.hero h1')).toBeVisible();
      await expect(line(page)).not.toHaveAttribute('data-core');
      await expect(line(page)).toHaveText('');
      await expect(page.locator('#occ span')).toHaveCount(0);
      const top = () => page.locator('.lineup').evaluate((el) => el.getBoundingClientRect().top);
      return { errors, release, top };
    }

    test('nothing moves when the date arrives, on any day of a year, and nothing is cut at any width', async ({ page }) => {
      const { errors, release, top } = await openWithoutCore(page, tehran(DAYS[0].at));
      const before = await top();
      release();
      await loaded(page);
      await expect(page.locator('#tNext')).not.toHaveText('');
      expect(await top()).toBe(before);
      // From a small phone to a desktop, and on both sides of each width at which the layout changes:
      // the page does not scroll sideways, the date and the occasions are inside it, and the room
      // kept for the date line is enough on every day of the year ahead.
      const year = await linesOfAYear(page, lang);
      expect(year).toHaveLength(366);
      for (const width of [320, 340, 359, 360, 390, 480, 560, 600, 700, 767, 768, 1024, 1280, 1600]) {
        await page.setViewportSize({ width, height: 800 });
        const out = await page.evaluate(() => {
          const W = document.documentElement.clientWidth, bad: string[] = [];
          if (document.documentElement.scrollWidth > W + 1) bad.push(`page scrolls sideways (${document.documentElement.scrollWidth} > ${W})`);
          for (const el of document.querySelectorAll('.today > *, #occ span, footer a')) {
            const r = el.getBoundingClientRect();
            if (r.width > 0 && (r.left < -1 || r.right > W + 1)) bad.push(`outside the window: ${el.textContent}`);
          }
          return bad;
        });
        expect(out, `at ${width}px`).toEqual([]);
        expect(await daysThatDoNotFit(page, year), `at ${width}px`).toEqual([]);
      }
      expect(errors).toEqual([]);
    });

    test('nothing moves on the day with the longest countdown, on a phone and a small tablet', async ({ page }, info) => {
      desktopOnly(info);
      // Which day that is, by the core: the one whose countdown has the most letters.
      await open(page, lang, tehran(DAYS[0].at));
      await loaded(page);
      const year = await linesOfAYear(page, lang);
      const longest = year.reduce((a, b) => (b.parts[2].length > a.parts[2].length ? b : a));
      // Then the page is opened on that day, the core arriving late, at widths where the line used to grow.
      for (const width of [320, 360, 600]) {
        await page.setViewportSize({ width, height: 800 });
        await page.unrouteAll();
        const { errors, release, top } = await openWithoutCore(page, tehran(longest.iso + 'T12:00:00'));
        const before = await top();
        release();
        await loaded(page);
        await expect(page.locator('#tNext')).toHaveText(longest.parts[2]);
        expect(await top(), `at ${width}px`).toBe(before);
        expect(errors).toEqual([]);
      }
    });
  });
}

test('the date changes at local midnight without a reload', async ({ page }, info) => {
  desktopOnly(info);
  await page.clock.install({ time: tehran('2026-12-29T23:59:40') });
  await page.addInitScript(() => localStorage.setItem('gahshomar.site.lang', 'en'));
  await page.goto(SITE);
  await loaded(page);
  await expect(line(page)).toHaveAttribute('data-day', '2026-12-29');
  await expect(page.locator('#tFa')).toHaveText('Tuesday, 8 Dey 1405');
  await page.clock.runFor(60_000);
  await expect(line(page)).toHaveAttribute('data-day', '2026-12-30');
  await expectToday(page, 'en', await expected(page, 'en'));
  await expect(page.locator('#tFa')).toHaveText('Wednesday, 9 Dey 1405');
});

test('the date is read again when the tab is looked at again', async ({ page }, info) => {
  desktopOnly(info);
  const errors = await open(page, 'fa', tehran('2026-12-29T22:00:00'));
  await loaded(page);
  await expect(page.locator('#tFa')).toHaveText('سه‌شنبه، ۸ دی ۱۴۰۵');
  // A tab left in the background over midnight: its timers did not run, then it is shown again.
  await page.clock.setFixedTime(tehran('2026-12-30T07:00:00'));
  await page.evaluate(() => document.dispatchEvent(new Event('visibilitychange')));
  await expect(page.locator('#tFa')).toHaveText('چهارشنبه، ۹ دی ۱۴۰۵');
  await expectToday(page, 'fa', await expected(page, 'fa'));
  expect(errors).toEqual([]);
});

test.describe('west of UTC', () => {
  // Late evening in Los Angeles is already the next day in UTC: the visitor's own day counts.
  test.use({ timezoneId: 'America/Los_Angeles' });
  test('the day is the visitor\'s own, late in the evening', async ({ page }, info) => {
    desktopOnly(info);
    const errors = await open(page, 'en', new Date('2026-12-29T23:30:00-08:00'));
    await loaded(page);
    await expect(line(page)).toHaveAttribute('data-day', '2026-12-29');
    await expect(page.locator('#tFa')).toHaveText('Tuesday, 8 Dey 1405');
    await expectToday(page, 'en', await expected(page, 'en'));
    expect(errors).toEqual([]);
  });
});

test('the other language says the same day in its own words', async ({ page }, info) => {
  desktopOnly(info);
  const errors = await open(page, 'en', tehran(DAYS[0].at));
  await loaded(page);
  await expectToday(page, 'en', await expected(page, 'en'));
  await page.locator('#langBtn').click();
  await expect(page.locator('html')).toHaveAttribute('dir', 'rtl');
  const fa = await expected(page, 'fa');
  await expectToday(page, 'fa', fa);
  await expect(page.locator('#occ span')).toHaveText(fa.occasions);
  expect(errors).toEqual([]);
});

// Without the core there is no date: never one worked out by the browser's own calendar.
for (const [what, glob] of [['its script', '**/app/site-core.js'], ['its WebAssembly file', '**/app/assets/*.wasm']] as const) {
  test(`shows no date when the core cannot be loaded (${what})`, async ({ page }, info) => {
    desktopOnly(info);
    const failures: string[] = [];
    page.on('pageerror', (e) => failures.push(e.message));
    await page.route(glob, (route) => route.fulfill({ status: 404, body: 'not found' }));
    await page.clock.setFixedTime(tehran(DAYS[0].at));
    await page.goto(SITE);
    await expect(line(page)).toHaveAttribute('data-core', 'none');
    await expect(line(page)).toBeHidden();
    await expect(line(page)).toHaveText('');
    await expect(page.locator('#occ span')).toHaveCount(0);
    // the rest of the page is whole
    await expect(page.locator('#devs .dev')).toHaveCount(8);
    await expect(page.locator('.hero h1')).toBeVisible();
    expect(failures).toEqual([]);
  });
}

test('a platform page finds the core and the Support page from its own folder', async ({ page }, info) => {
  desktopOnly(info);
  const errors = await open(page, 'en', tehran(DAYS[0].at), 'android/');
  await expect(page.locator('#plat h1')).toBeVisible();
  await loaded(page);
  await page.locator('footer a', { hasText: 'Support' }).click();
  await expect(page).toHaveURL(SITE + 'support/');
  await expect(page.locator('section[lang=en] h1')).toHaveText('Support');
  expect(errors).toEqual([]);
});

// Google lets only members of the group into the test, so a page that offers the test without the
// group, or before it, sends people to "app not available".
test('Android is offered through the test on Google Play, the group first, in both languages', async ({ page }, info) => {
  desktopOnly(info);
  for (const lang of LANGS) {
    const errors = await open(page, lang, tehran(DAYS[0].at));
    await page.locator('#devs .dev', { hasText: 'Wear OS' }).locator('.pill').click();
    await expect(page).toHaveURL(SITE + 'android/');
    for (const part of ['.phero', '.pget']) {
      const steps = page.locator(`#plat ${part} .cta .pill`);
      await expect(steps).toHaveCount(2);
      await expect(steps.nth(0)).toHaveAttribute('href', /^https:\/\/groups\.google\.com\/g\/[a-z0-9-]+\/about$/);
      await expect(steps.nth(1)).toHaveAttribute('href', 'https://play.google.com/apps/testing/org.gahshomar.gahshomar');
    }
    // not a file from GitHub any more
    await expect(page.locator('a[href*="/releases"]')).toHaveCount(0);
    expect(errors).toEqual([]);
  }
});

// The public beta, until the app is in the App Store. The Mac app is not part of it.
test('iPhone and iPad are offered through the public TestFlight beta, in both languages', async ({ page }, info) => {
  desktopOnly(info);
  const beta = 'https://testflight.apple.com/join/9sggzpdq';
  for (const lang of LANGS) {
    const errors = await open(page, lang, tehran(DAYS[0].at));
    await expect(page.locator('#devs .pill[href*="testflight"]')).toHaveCount(1);
    const card = page.locator('#devs .dev', { has: page.locator('.more[href="apple/"]') });
    await expect(card.locator('.pill')).toHaveAttribute('href', beta);
    await expect(card).toContainText('TestFlight');
    await card.locator('.more').click();
    await expect(page).toHaveURL(SITE + 'apple/');
    for (const part of ['.phero', '.pget']) {
      await expect(page.locator(`#plat ${part} .cta .pill`)).toHaveCount(1);
      await expect(page.locator(`#plat ${part} .cta .pill`)).toHaveAttribute('href', beta);
    }
    await expect(page.locator('a[href*="apps.apple.com"]')).toHaveCount(0);
    expect(errors).toEqual([]);
  }
});

test.describe('Support page', () => {
  test('says in English and Persian where to get help, and names no person', async ({ page }, info) => {
    desktopOnly(info);
    const errors = await open(page, 'en', tehran(DAYS[0].at));
    await page.locator('footer a', { hasText: 'Support' }).click();
    await expect(page).toHaveURL(SITE + 'support/');
    await expect(page).toHaveTitle('Support | Gahshomar Persian Calendar');
    let address = '';
    for (const [lang, dir, h1] of [['en', 'ltr', 'Support'], ['fa', 'rtl', 'پشتیبانی']]) {
      const part = page.locator(`section[lang=${lang}]`);
      await expect(part).toHaveAttribute('dir', dir);
      await expect(part.locator('h1')).toHaveText(h1);
      // where to report a problem, and the privacy page
      await expect(part.locator('a[href="https://github.com/Gahshomar/gahshomar/issues"]')).toHaveCount(1);
      await expect(part.locator('a[href="../privacy/"]')).toHaveCount(1);
      await expect(part.locator('li')).toHaveCount(5);
      // the email address, before GitHub: a link to itself, on one line, left to right also in the Persian text
      const mail = part.locator('a').first();
      address = (await mail.textContent())!;
      expect(address).toMatch(/^[\w.-]+@[\w-]+\.\w+$/);
      await expect(mail).toHaveAttribute('href', 'mailto:' + address);
      await expect(mail).toHaveCSS('direction', 'ltr');
      await expect(mail).toHaveCSS('unicode-bidi', 'isolate');
      expect(await mail.evaluate((a) => a.getClientRects().length)).toBe(1);
    }
    // no phone number, and no address but the one in the two links (qa/check.py knows which it is)
    await expect(page.locator('a[href^="mailto:"]')).toHaveCount(2);
    await expect(page.locator('a[href^="tel:"]')).toHaveCount(0);
    const text = (await page.locator('body').innerText()).replaceAll(address, '');
    expect(text).not.toMatch(/@|\+?\d[\d\s().-]{7,}\d/);
    await page.locator('section[lang=en] a[href="../privacy/"]').click();
    await expect(page).toHaveTitle('Privacy | Gahshomar Persian Calendar');
    expect(errors).toEqual([]);
  });

  test('fits every width', async ({ page }) => {
    const errors = await open(page, 'en', tehran(DAYS[0].at), 'support/');
    for (const width of [320, 390, 768, 1280]) {
      await page.setViewportSize({ width, height: 800 });
      expect(await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth), `at ${width}px`).toBeLessThanOrEqual(1);
    }
    expect(errors).toEqual([]);
  });
});
