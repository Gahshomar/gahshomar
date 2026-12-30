// End-to-end tests of the built web app, in Persian and English, on a desktop and a phone.
// The clock is fixed at Friday 18 December 2026 (27 Azar 1405) so dates are predictable.
import { expect, test, type Page, type TestInfo } from '@playwright/test';
import { readFileSync } from 'node:fs';
import { S } from '../src/i18n';
import { stepsFor, targetOf } from '../src/tourSpec';

// Tests that check data, timers or files rather than layout or touch run on the desktop only:
// the phone run would repeat the same code path. See TESTING.md.
function logicOnly(info: TestInfo) {
  test.skip(info.project.name !== 'desktop', 'same code path as desktop');
}

const TODAY = new Date('2026-12-18T10:00:00');
const KEY = 'gahshomar.webapp.v1';
// Most tests start from a browser that already holds five example events;
// a first visit is tested on its own.
const SAMPLES = [{"id":"s1","title":"تولد سارا","titleEn":"Sara's birthday","cal":"persian","m":9,"d":28,"y":1371,"alarm":1,"note":"","sample":true},{"id":"s2","title":"سالگرد ازدواج","titleEn":"Wedding anniversary","cal":"persian","m":5,"d":12,"y":1395,"alarm":7,"note":"","sample":true},{"id":"s3","title":"سالگرد پدربزرگ","titleEn":"Baba Bozorg's memorial","cal":"persian","m":11,"d":3,"y":1380,"alarm":3,"note":"","sample":true},{"id":"s4","title":"تولد مامان","titleEn":"Maman's birthday","cal":"persian","m":12,"d":5,"y":1338,"alarm":3,"note":"","sample":true},{"id":"s5","title":"تولد کیان","titleEn":"Kian's birthday","cal":"persian","m":4,"d":2,"y":1400,"alarm":1,"note":"","sample":true}];

type L = {
  lang: 'fa' | 'en';
  dir: 'rtl' | 'ltr';
  title: string;
  full: string;
  month: string;
  big: string;
  alt: string;
  tomorrow: string;
  sara: string;
  yalda: string;
  save: string;
  download: string;
  nowruz: string;
};
const LANGS: L[] = [
  {
    lang: 'fa', dir: 'rtl', title: 'گاه‌شمار', full: 'گاه‌شمار، تقویم شمسی', month: 'آذر ۱۴۰۵', big: '۲۷ آذر ۱۴۰۵', alt: '۱۸ دسامبر ۲۰۲۶', tomorrow: 'فردا',
    sara: 'تولد سارا', yalda: 'شب یلدا', save: 'ذخیره', download: 'دریافت فایل', nowruz: 'نوروز',
  },
  {
    lang: 'en', dir: 'ltr', title: 'Gahshomar', full: 'Gahshomar Persian Calendar', month: 'December 2026', big: 'December 18, 2026', alt: '27 Azar 1405', tomorrow: 'Tomorrow',
    sara: "Sara's birthday", yalda: 'Yalda night', save: 'Save', download: 'Download .ics', nowruz: 'Nowruz',
  },
];

// Open the app on a fresh browser profile in the given language (English opens on the Gregorian calendar).
async function open(page: Page, l: L, errors: string[]) {
  page.on('pageerror', (e) => errors.push(e.message));
  page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text()); });
  // Everything comes from the site itself: no fonts, scripts or calls to other hosts.
  const origin = new URL(process.env.E2E_BASE_URL || 'http://localhost:4173').origin;
  page.on('request', (r) => { const u = r.url(); if (!u.startsWith(origin + '/') && !u.startsWith('data:') && !u.startsWith('blob:')) errors.push('external request: ' + u); });
  await page.clock.setFixedTime(TODAY);
  const record = { v: 2, events: SAMPLES, prefs: l.lang === 'en' ? { lang: 'en', cal: 'gregorian', week: 1 } : { lang: 'fa' } };
  await page.addInitScript(([k, r]) => {
    if (!sessionStorage.getItem('seeded')) {
      localStorage.setItem(k, r);
      sessionStorage.setItem('seeded', '1');
    }
  }, [KEY, JSON.stringify(record)]);
  await page.goto('./');
  await expect(page.locator('h1')).toHaveText(l.title);
  await expect(page).toHaveTitle(l.full);
}

const pickDay = (page: Page, iso: string) => page.locator(`#grid [data-d="${iso}"]`).click();
// The month and year shown, as "month year" (two buttons: one opens the months, one the years).
async function expectTitle(page: Page, s: string) {
  const i = s.lastIndexOf(' ');
  await expect(page.locator('#mBtn')).toHaveText(s.slice(0, i));
  await expect(page.locator('#yBtn')).toHaveText(s.slice(i + 1));
}
// On phones the pinned dates are a view of their own.
const showPins = async (page: Page, isMobile: boolean) => { if (isMobile) await page.locator('#pinsTab').click(); };
const showCal = async (page: Page, isMobile: boolean) => { if (isMobile) await page.locator('#calTab').click(); };

for (const l of LANGS) {
  test.describe(l.lang, () => {
    let errors: string[];
    test.beforeEach(async ({ page }) => { errors = []; await open(page, l, errors); });
    test.afterEach(() => expect(errors).toEqual([]));

    test('opens on today in both calendars', async ({ page }) => {
      await expect(page.locator('html')).toHaveAttribute('dir', l.dir);
      await expectTitle(page, l.month);
      await expect(page.locator('#big')).toContainText(l.big);
      // the date alone: the calendar's name is only read out
      await expect(page.locator('.alt')).toHaveText(l.alt);
      await expect(page.locator('#grid .day.today')).toHaveCount(1);
      await expect(page.locator('#grid .day.sel')).toHaveAttribute('data-d', '2026-12-18');
    });

    test('lists what comes next, with sample events and occasions', async ({ page }) => {
      const rows = page.locator('#evList .ur');
      await expect(rows.nth(0)).toContainText(l.sara);
      await expect(rows.nth(0)).toContainText(l.tomorrow);
      await expect(rows.nth(1)).toContainText(l.yalda);
      // dots in the grid: Sara's birthday on the 19th, Yalda (occasion) on the 21st
      await expect(page.locator('#grid [data-d="2026-12-19"] :is(.dots i, .lab i)')).toHaveCount(1);
      await expect(page.locator('#grid [data-d="2026-12-21"] :is(.dots i, .lab i)')).toHaveCount(1);
      // Coming up looks 60 days ahead: Yalda (2 days) is listed, Nowruz (93 days) is not
      await expect(page.locator('#evList .ur', { hasText: l.yalda })).toHaveCount(1);
      await expect(page.locator('#evList .ur', { hasText: l.nowruz })).toHaveCount(0);
    });

    test('converts by picking a day, in either calendar', async ({ page }) => {
      for (let i = 0; i < 4 && !(await page.locator('#grid [data-d="2027-03-21"]').count()); i++) await page.getByLabel('Next month').click();
      await pickDay(page, '2027-03-21');
      await expect(page.locator('#big')).toContainText(l.lang === 'fa' ? '۱ فروردین ۱۴۰۶' : 'March 21, 2027');
      await expect(page.locator('.alt b')).toHaveText(l.lang === 'fa' ? '۲۱ مارس ۲۰۲۷' : '1 Farvardin 1406');
      await expect(page.locator('#evList .ur').first()).toContainText(l.nowruz);
      // the other calendar's row switches the grid to it, keeping the day
      await page.locator('.alt').click();
      await expect(page.locator('#grid .day.sel')).toHaveAttribute('data-d', '2027-03-21');
      await expectTitle(page, l.lang === 'fa' ? 'مارس ۲۰۲۷' : 'Farvardin 1406');
      await page.getByRole('button', { name: l.lang === 'fa' ? 'امروز' : 'Today', exact: true }).click();
      await expect(page.locator('#grid .day.sel')).toHaveAttribute('data-d', '2026-12-18');
    });

    test('moves between months and years', async ({ page }) => {
      await page.getByLabel('Next month').click();
      await expectTitle(page, l.lang === 'fa' ? 'دی ۱۴۰۵' : 'January 2027');
      await page.getByLabel('Previous month').click();
      await page.getByLabel('Previous month').click();
      await expectTitle(page, l.lang === 'fa' ? 'آبان ۱۴۰۵' : 'November 2026');
      // the year button: type any year, or pick one of twelve (arrows for earlier and later ones)
      await page.locator('#yBtn').click();
      const typed = page.getByLabel('Type a year');
      // digit by digit and with no Enter, as on the iPhone number pad (it has no Enter key):
      // the grid stays open until the fourth digit, then goes straight to that year
      await typed.pressSequentially(l.lang === 'fa' ? '۱۴۱' : '203');
      await expect(page.locator('.dpop')).toHaveCount(1);
      await typed.pressSequentially(l.lang === 'fa' ? '۰' : '0');
      await expectTitle(page, l.lang === 'fa' ? 'آبان ۱۴۱۰' : 'November 2030');
      await expect(page.locator('.dpop')).toHaveCount(0);
      if (l.lang === 'fa') {
        // a year the calendar does not cover (Persian years start at 1178) keeps the popover open, marked
        await page.locator('#yBtn').click();
        await typed.pressSequentially('۱۰۰۰');
        await expect(typed).toHaveAttribute('aria-invalid', 'true');
        await expectTitle(page, 'آبان ۱۴۱۰');
        await typed.fill('');
        await expect(typed).not.toHaveAttribute('aria-invalid', 'true');
        await page.keyboard.press('Escape');
      }
      await page.locator('#yBtn').click();
      await expect(page.locator('.dpop [role=option]')).toHaveCount(12);
      await page.getByLabel('Later years').click();
      await page.locator('.dpop [role=option]').nth(0).click();
      await expectTitle(page, l.lang === 'fa' ? 'آبان ۱۴۱۸' : 'November 2038');
      // the month button: the twelve months in a 3 × 4 grid
      await page.locator('#mBtn').click();
      const months = page.locator('.dpop [role=option]');
      await expect(months).toHaveCount(12);
      const box0 = (await months.nth(0).boundingBox())!, box3 = (await months.nth(3).boundingBox())!;
      expect(Math.abs(box3.x - box0.x)).toBeLessThan(2); // three to a row
      await months.nth(0).click();
      await expectTitle(page, l.lang === 'fa' ? 'فروردین ۱۴۱۸' : 'January 2038');
      await expect(page.locator('.dpop')).toHaveCount(0);
    });

    // Both calendars are shown for every day, so the app goes as far as the core has both:
    // 1 Farvardin 1178 (21 March 1799) to the last day of Esfand 3000 (20 March 3622).
    test('stops at the first and the last month it covers', async ({ page }) => {
      const fa = l.lang === 'fa';
      const typeYear = async (y: string) => { await page.locator('#yBtn').click(); await page.getByLabel('Type a year').pressSequentially(y); };
      const months = page.locator('.dpop [role=option]');
      const pickMonth = async (i: number) => { await page.locator('#mBtn').click(); await months.nth(i).click(); };
      // A sideways two-finger swipe on a trackpad, and a finger's swipe: towards the earlier (-1) or the later month (1).
      // After a month the trackpad's scroll rests for a moment, so the fixed clock is moved on.
      let later = 0;
      const wheel = async (to: number) => {
        await page.locator('#grid').dispatchEvent('wheel', { deltaX: (fa ? -200 : 200) * to, deltaY: 0, bubbles: true, cancelable: true });
        await page.clock.setFixedTime(new Date(TODAY.getTime() + (later += 1000)));
      };
      const swipe = (to: number) => page.locator('#grid').evaluate((g, dx) => {
        const at = (type: string, x: number) => g.dispatchEvent(new PointerEvent(type, { pointerId: 7, pointerType: 'touch', clientX: x, clientY: 300, bubbles: true }));
        at('pointerdown', 200); at('pointermove', 200 + dx / 2); at('pointermove', 200 + dx); at('pointerup', 200 + dx);
      }, (fa ? 120 : -120) * to);
      const prev = page.getByLabel('Previous month'), next = page.getByLabel('Next month');
      const sel = page.locator('#grid .day.sel');

      // the first month
      if (fa) {
        await typeYear('۱۱۷۸');
        await pickMonth(0);
      } else {
        // 1799 starts in March here: from January the year opens on its first month, and the two before it cannot be picked
        await pickMonth(0);
        await typeYear('1799');
        await expectTitle(page, 'March 1799');
        await page.locator('#mBtn').click();
        await expect(months.nth(1)).toBeDisabled();
        await expect(months.nth(2)).toBeEnabled();
        await page.keyboard.press('Escape');
      }
      const first = fa ? 'فروردین ۱۱۷۸' : 'March 1799', second = fa ? 'اردیبهشت ۱۱۷۸' : 'April 1799';
      await expectTitle(page, first);
      await expect(prev).toBeDisabled();
      await expect(next).toBeEnabled();
      // a swipe and a trackpad's scroll move by a month, and stay on the first one
      for (const move of [swipe, wheel]) {
        await move(1);
        await expectTitle(page, second);
        await move(-1);
        await expectTitle(page, first);
        await move(-1);
        await expectTitle(page, first);
      }
      // the day before the first one is not in the grid; the arrow keys stop at the first day
      await expect(page.locator('#grid [data-d="1799-03-20"]')).toHaveCount(0);
      await pickDay(page, '1799-03-21');
      await expect(page.locator('.alt b')).toHaveText(fa ? '۲۱ مارس ۱۷۹۹' : '1 Farvardin 1178');
      await page.keyboard.press('ArrowUp');
      await page.keyboard.press(fa ? 'ArrowRight' : 'ArrowLeft');
      await expect(sel).toHaveAttribute('data-d', '1799-03-21');
      // a yearly event has a month of every year: in its editor all twelve can be picked, here too
      await page.locator('#newBtn').click();
      await page.locator('#eM').click();
      await expect(page.locator('dialog .dpop [role=option]:enabled')).toHaveCount(12);
      await page.locator('dialog .dpop [role=option]').nth(11).click();
      await expect(page.locator('#eM')).toHaveText(fa ? 'اسفند' : 'Esfand');
      await page.locator('dialog').getByRole('button', { name: fa ? 'انصراف' : 'Cancel' }).click();
      await expect(page.locator('dialog')).toHaveCount(0);
      // the years before it cannot be picked or typed
      await page.locator('#yBtn').click();
      await expect(page.getByLabel('Earlier years')).toBeDisabled();
      await expect(page.locator('.dpop [role=option]').first()).toBeDisabled();
      await page.getByLabel('Type a year').pressSequentially(fa ? '۱۱۷۷' : '1798');
      await expect(page.getByLabel('Type a year')).toHaveAttribute('aria-invalid', 'true');
      await page.keyboard.press('Escape');
      // the other calendar's first month is the one with the same day
      await page.locator('.alt').click();
      await expectTitle(page, fa ? 'مارس ۱۷۹۹' : 'Farvardin 1178');
      await expect(prev).toBeDisabled();
      await expect(sel).toHaveAttribute('data-d', '1799-03-21');
      await page.locator('.alt').click();

      // the last month
      await typeYear(fa ? '۳۰۰۰' : '3622');
      if (fa) await pickMonth(11);
      const last = fa ? 'اسفند ۳۰۰۰' : 'March 3622';
      await expectTitle(page, last);
      await expect(next).toBeDisabled();
      await expect(prev).toBeEnabled();
      await wheel(1);
      await swipe(1);
      await expectTitle(page, last);
      await expect(page.locator('#grid [data-d="3622-03-21"]')).toHaveCount(0);
      await pickDay(page, '3622-03-20');
      await expect(page.locator('.alt b')).toHaveText(fa ? '۲۰ مارس ۳۶۲۲' : '30 Esfand 3000');
      await page.keyboard.press('ArrowDown');
      await page.keyboard.press(fa ? 'ArrowLeft' : 'ArrowRight');
      await expect(sel).toHaveAttribute('data-d', '3622-03-20');
      await page.locator('#yBtn').click();
      await expect(page.getByLabel('Later years')).toBeDisabled();
      await expect(page.locator('.dpop [role=option]').last()).toBeDisabled();
      await page.keyboard.press('Escape');
      if (!fa) {
        await page.locator('#mBtn').click();
        await expect(months.nth(2)).toBeEnabled();
        await expect(months.nth(3)).toBeDisabled();
        await page.keyboard.press('Escape');
      }
      // back among the months in between, both arrows work again
      await prev.click();
      await expectTitle(page, fa ? 'بهمن ۳۰۰۰' : 'February 3622');
      await expect(next).toBeEnabled();
    });

    test('keyboard moves the selected day', async ({ page, isMobile }) => {
      test.skip(isMobile, 'keyboard only');
      await page.locator('#grid .day.sel').focus();
      await page.keyboard.press('ArrowDown');
      await expect(page.locator('#grid .day.sel')).toHaveAttribute('data-d', '2026-12-25');
      // the next-day arrow follows the reading direction
      await page.keyboard.press(l.dir === 'rtl' ? 'ArrowLeft' : 'ArrowRight');
      await expect(page.locator('#grid .day.sel')).toHaveAttribute('data-d', '2026-12-26');
    });

    test('adds, keeps, edits and deletes a yearly event', async ({ page }) => {
      await pickDay(page, '2026-12-25');
      await page.locator('#newBtn').click();
      const dlg = page.locator('dialog[open]');
      await dlg.getByRole('button', { name: l.save, exact: true }).click();
      await expect(dlg.locator('.err')).not.toBeEmpty(); // a title is needed
      await dlg.locator('#eT').fill('Test event');
      await dlg.getByLabel('Year').fill('1300'.replace(/\d/g, (d) => (l.lang === 'fa' ? '۰۱۲۳۴۵۶۷۸۹'[+d] : d)));
      await expect(dlg.locator('.prev')).toContainText(l.lang === 'fa' ? '۱۰۵ سال' : '105 years'); // 4 Dey: 1405 - 1300
      await dlg.getByLabel('Year').fill('1500');
      await expect(dlg.locator('.prev')).toContainText(l.lang === 'fa' ? 'درست' : 'does not look right');
      await dlg.getByLabel('Year').fill('');
      await dlg.getByRole('button', { name: l.save, exact: true }).click();
      await expect(page.locator('dialog[open]')).toHaveCount(0);
      // listed once
      const row = page.locator('#evList .ur', { hasText: 'Test event' });
      await expect(row).toHaveCount(1);
      await expect(row.first()).toContainText(l.lang === 'fa' ? 'همین روز' : 'This day');
      await expect(page.locator('#grid [data-d="2026-12-25"] :is(.dots i, .lab i)')).toHaveCount(1);

      await page.reload();
      await pickDay(page, '2026-12-25');
      await expect(page.locator('#evList .ur', { hasText: 'Test event' })).toHaveCount(1);

      await page.locator('#evList .ur', { hasText: 'Test event' }).first().click();
      await page.locator('#eT').fill('Renamed');
      await page.locator('dialog[open]').getByRole('button', { name: l.save, exact: true }).click();
      await expect(page.locator('#evList .ur', { hasText: 'Renamed' })).toHaveCount(1);
      await page.locator('#evList .ur', { hasText: 'Renamed' }).first().click();
      await page.locator('dialog[open] .danger').click();
      await expect(page.locator('#evList .ur', { hasText: 'Renamed' })).toHaveCount(0);
    });

    test('exports a calendar file', async ({ page }) => {
      await page.locator('#expBtn').click();
      if (l.lang === 'fa') await expect(page.locator('ol.steps')).toHaveCSS('list-style-type', 'persian');
      const dlg = page.locator('dialog[open]');
      await expect(dlg.locator('.prev')).toContainText(l.lang === 'fa' ? '۵ رویداد، ۱۰۰ تاریخ' : '5 events, 100 dates');
      const [dl] = await Promise.all([page.waitForEvent('download'), dlg.getByRole('button', { name: l.download }).click()]);
      expect(dl.suggestedFilename()).toBe('gahshomar.ics');
      const ics = readFileSync((await dl.path())!, 'utf8');
      expect(ics.startsWith('BEGIN:VCALENDAR\r\n')).toBe(true);
      expect(ics.match(/BEGIN:VEVENT/g)).toHaveLength(100);
      expect(ics).toContain('DTSTART;VALUE=DATE:20261219');
      expect(ics).toContain(l.lang === 'fa' ? 'SUMMARY:تولد سارا (۳۴ سال)' : "SUMMARY:Sara's birthday (34 years)");
      expect(ics).toContain('BEGIN:VALARM');
      // without reminders, and fewer years
      await dlg.locator('input[type=checkbox]').last().uncheck();
      await dlg.locator('#xYears').selectOption('5');
      await expect(dlg.locator('.prev')).toContainText(l.lang === 'fa' ? '۲۵ تاریخ' : '25 dates');
      const [dl2] = await Promise.all([page.waitForEvent('download'), dlg.getByRole('button', { name: l.download }).click()]);
      const ics2 = readFileSync((await dl2.path())!, 'utf8');
      expect(ics2).not.toContain('VALARM');
      // nothing picked: no file
      for (const c of await dlg.locator('.elist input').all()) await c.uncheck();
      await expect(dlg.getByRole('button', { name: l.download })).toBeDisabled();
    });

    test('backs up and restores events', async ({ page }) => {
      await page.locator('#menuBtn').click();
      const [dl] = await Promise.all([page.waitForEvent('download'), page.locator('.pop .pill').first().click()]);
      const backup = readFileSync((await dl.path())!, 'utf8');
      expect(JSON.parse(backup)).toMatchObject({ app: 'gahshomar', v: 2 });
      await page.locator('#menuBtn').click(); // close
      await page.locator('#conv .note .link').click(); // remove samples
      await expect(page.locator('#evList .ur', { hasText: l.sara })).toHaveCount(0);
      await page.locator('#menuBtn').click();
      await page.locator('.pop input[type=file]').setInputFiles({ name: 'b.json', mimeType: 'application/json', buffer: Buffer.from(backup) });
      await expect(page.locator('#toast')).toContainText(l.lang === 'fa' ? '۵' : '5 events added');
      await expect(page.locator('#evList .ur', { hasText: l.sara })).toHaveCount(1);
      // a file that is not a backup is refused
      await page.locator('.pop input[type=file]').setInputFiles({ name: 'x.json', mimeType: 'application/json', buffer: Buffer.from('{"hello":1}') });
      await expect(page.locator('#toast')).toContainText(l.lang === 'fa' ? 'پشتیبان گاه‌شمار نیست' : 'not a Gahshomar backup');
    });

    test('pins dates and counts the days between them', async ({ page, isMobile }) => {
      const rows = page.locator('#pins tbody tr');
      await showPins(page, isMobile);
      // only today at first, with a line about pinning another date, which goes with the second
      await expect(rows).toHaveCount(1);
      await expect(rows.first()).toHaveAttribute('data-go', '2026-12-18');
      await expect(page.locator('#pins .one')).toHaveText(S[l.lang].one!);
      await showCal(page, isMobile);
      await pickDay(page, '2026-12-22');
      await page.locator('#pinBtn').click();
      await showPins(page, isMobile);
      await expect(rows.nth(1)).toContainText(l.lang === 'fa' ? '۴ روز' : '4 days');
      await expect(page.locator('#pins .one')).toHaveCount(0);
      await showCal(page, isMobile);
      await pickDay(page, '2026-12-25');
      await page.locator('#pinBtn').click();
      if (isMobile) await expect(page.locator('#pinsTab')).toHaveAttribute('aria-label', new RegExp(l.lang === 'fa' ? '۳' : '3'));
      await showPins(page, isMobile);
      await expect(rows).toHaveCount(3);
      await expect(rows.nth(2)).toContainText(l.lang === 'fa' ? '۳ روز' : '3 days');
      await expect(page.locator('#pins .note:not(.hint)')).toHaveCount(0); // no first-to-last line
      if (!isMobile) {
        await rows.nth(2).focus();
        await page.keyboard.press('Alt+ArrowUp');
        await expect(rows.nth(1)).toHaveAttribute('data-go', '2026-12-25');
        await expect(rows.nth(1)).toContainText(l.lang === 'fa' ? '۷ روز' : '7 days');
      }
      await rows.first().locator('[data-rm]').click();
      await expect(rows).toHaveCount(2);
      await page.locator('#clrPins').click();
      await expect(rows).toHaveCount(0);
      await expect(page.locator('#pins .empty')).toBeVisible();
    });

    test('reorders pins by dragging', async ({ page, isMobile }) => {
      test.skip(isMobile, 'mouse drag');
      const rows = page.locator('#pins tbody tr');
      await pickDay(page, '2026-12-22');
      await page.locator('#pinBtn').click();
      await page.locator('#pins').scrollIntoViewIfNeeded();
      const box = (await rows.first().boundingBox())!;
      await page.mouse.move(box.x + box.width / 2, box.y + box.height / 2);
      await page.mouse.down();
      await page.mouse.move(box.x + box.width / 2, box.y + box.height * 1.8, { steps: 10 });
      await page.mouse.up();
      await expect(rows.first()).toHaveAttribute('data-go', '2026-12-22');
      await expect(rows.nth(1)).toContainText(l.lang === 'fa' ? '۴ روز پیش‌تر' : '4 days earlier');
      expect(await page.evaluate(() => String(getSelection())), 'dragging a row selects no text').toBe('');
    });

    test('settings change names, week start and what is shown, and are kept', async ({ page }) => {
      await page.locator('#menuBtn').click();
      const pop = page.locator('.pop');
      await pop.getByRole('button', { name: l.lang === 'fa' ? 'حمل… (افغانستان)' : 'Hamal… (Afghan)' }).click();
      // week-start choices follow the order of the week: Saturday, Sunday, Monday
      const week = l.lang === 'fa' ? ['شنبه', 'یکشنبه', 'دوشنبه'] : ['Saturday', 'Sunday', 'Monday'];
      await expect(pop.locator('.seg').filter({ hasText: week[2] }).locator('button')).toHaveText(week);
      await pop.getByRole('button', { name: l.lang === 'fa' ? 'یکشنبه' : 'Sunday' }).click();
      await expect(pop.locator('.clist input')).toHaveCount(1); // only cultural occasions can be hidden
      await pop.locator('.clist input').uncheck();
      await page.keyboard.press('Escape'); // close
      await expect(pop).toHaveCount(0);
      if (l.lang === 'fa') await expect(page.locator('#big')).toContainText('۲۷ قوس ۱۴۰۵');
      else await expect(page.locator('.alt b')).toHaveText('27 Qaws 1405');
      await expect(page.locator('#grid .wd').first()).toHaveAttribute('title', l.lang === 'fa' ? 'یکشنبه' : 'Sun');
      await expect(page.locator('#evList .ur', { hasText: l.yalda })).toHaveCount(0);
      await page.reload();
      await expect(page.locator('#grid .wd').first()).toHaveAttribute('title', l.lang === 'fa' ? 'یکشنبه' : 'Sun');
      await expect(page.locator('#evList .ur', { hasText: l.yalda })).toHaveCount(0);
    });
  });
}

for (const l of LANGS) {
  test.describe(`${l.lang} browser`, () => {
  test.use({ locale: l.lang === 'fa' ? 'fa-IR' : 'en-US' });
  test(`${l.lang}: a first visit starts with one example event today`, async ({ page }) => {
    await page.clock.setFixedTime(TODAY);
    await page.goto('./');
    // the guided tour opens on a first visit; skip it
    await page.locator('.driver-popover-close-btn').click();
    await expect(page.locator('.driver-popover')).toHaveCount(0);
    await expect(page.locator('h1')).toHaveText(l.title); // in the browser's language
    const mine = page.locator('#evList button.ur');
    await expect(mine).toHaveCount(1);
    await expect(mine).toContainText(l.lang === 'fa' ? 'نمونه' : 'Example');
    await expect(mine).toContainText(l.lang === 'fa' ? 'امروز' : 'Today');
    await expect(page.locator('#grid [data-d="2026-12-18"] :is(.dots i, .lab i)')).toHaveCount(1);
    // no list to choose in the editor: there is one calendar of your own events
    await mine.click();
    await expect(page.locator('dialog[open] .seg')).toHaveCount(0); // no list and no event type to choose
    // making the example your own gives it a fresh id, so a backup restored on another
    // device (which has its own example) keeps it
    await page.locator('#eT').fill('Mine now');
    await page.locator('dialog[open] .sugg').click();
    await page.locator('#menuBtn').click();
    const [dl] = await Promise.all([page.waitForEvent('download'), page.locator('.pop .pill').first().click()]);
    const backup = JSON.parse(readFileSync((await dl.path())!, 'utf8'));
    expect(backup.events).toHaveLength(1);
    expect(backup.events[0].id).not.toBe('welcome');
    expect(backup.events[0].sample).toBeFalsy();
    await page.keyboard.press('Escape');
    await page.locator('#evList button.ur', { hasText: 'Mine now' }).click();
    await page.locator('dialog[open] .danger').click();
    await expect(page.locator('#evList button.ur')).toHaveCount(0);
    await page.reload();
    await expect(page.locator('#evList button.ur')).toHaveCount(0); // removing it sticks
  });
  });
}

// A first visit opens in the browser's language (the first one the app has), with that language's
// calendar and first day of the week; a language picked in Settings is kept from then on.
for (const [locale, want] of [
  ['fa-IR', { h1: 'گاه‌شمار', dir: 'rtl', month: 'آذر ۱۴۰۵', big: '۲۷ آذر ۱۴۰۵', wd: 'شنبه' }],
  ['fa-AF', { h1: 'گاه‌شمار', dir: 'rtl', month: 'قوس ۱۴۰۵', big: '۲۷ قوس ۱۴۰۵', wd: 'شنبه' }],
  ['en-US', { h1: 'Gahshomar', dir: 'ltr', month: 'December 2026', big: 'December 18, 2026', wd: 'Mon' }],
  ['de-CH', { h1: 'Gahshomar', dir: 'ltr', month: 'December 2026', big: 'December 18, 2026', wd: 'Mon' }],
] as const) {
  test.describe(`browser in ${locale}`, () => {
    test.use({ locale });
    test(`a first visit in ${locale} follows it, and a picked language is kept`, async ({ page }) => {
      await page.clock.setFixedTime(TODAY);
      await page.addInitScript(() => localStorage.setItem('gahshomar.webapp.tour', 'done'));
      await page.goto('./');
      await expect(page.locator('h1')).toHaveText(want.h1);
      await expect(page.locator('html')).toHaveAttribute('dir', want.dir);
      await expectTitle(page, want.month);
      await expect(page.locator('#big')).toContainText(want.big);
      await expect(page.locator('#grid .wd').first()).toHaveAttribute('title', want.wd);
      // still the same after a reload
      await page.reload();
      await expect(page.locator('h1')).toHaveText(want.h1);
      // pick the other language: it stays, whatever the browser says
      const other = want.dir === 'rtl' ? 'en' : 'fa';
      await page.locator('#menuBtn').click();
      await page.locator(`.pop button[lang=${other}]`).click();
      await page.reload();
      await expect(page.locator('html')).toHaveAttribute('dir', other === 'fa' ? 'rtl' : 'ltr');
    });
  });
}

test('switches language and direction', async ({ page }) => {
  const errors: string[] = [];
  await open(page, LANGS[0], errors);
  await page.locator('#menuBtn').click();
  await page.locator('.pop button[lang=en]').click();
  await expect(page.locator('html')).toHaveAttribute('dir', 'ltr');
  await expect(page.locator('h1')).toHaveText('Gahshomar');
  await expect(page.locator('#big')).toContainText('27 Azar 1405');
  expect(errors).toEqual([]);
});

test('rolls over to the next day at midnight without a reload', async ({ page }, info) => {
  logicOnly(info);
  await page.clock.install({ time: new Date('2026-12-18T23:59:40') });
  await page.goto('./');
  await expect(page.locator('#grid .day.sel')).toHaveAttribute('data-d', '2026-12-18');
  await page.clock.runFor(60_000);
  await expect(page.locator('#grid .day.sel')).toHaveAttribute('data-d', '2026-12-19');
  await expect(page.locator('#grid .day.today')).toHaveAttribute('data-d', '2026-12-19');
});

test('keeps a copy of saved data it cannot read, instead of overwriting it', async ({ page }, info) => {
  logicOnly(info);
  await page.clock.setFixedTime(TODAY);
  await page.addInitScript(([k]) => {
    if (!sessionStorage.getItem('seeded')) { localStorage.setItem(k, '{"v":2,"events":'); sessionStorage.setItem('seeded', '1'); }
  }, [KEY]);
  await page.goto('./');
  await expect(page.locator('h1')).toBeVisible();
  const kept = await page.evaluate((k) => Object.keys(localStorage).filter((x) => x.startsWith(k + '.unreadable.')).map((x) => localStorage.getItem(x)), KEY);
  expect(kept).toEqual(['{"v":2,"events":']);
});

test('leaves out a pinned date it does not cover, and keeps a copy of the saved data', async ({ page }, info) => {
  logicOnly(info);
  // 1 January 1500 could be pinned before the app stopped at the days it has in both calendars
  const raw = JSON.stringify({ v: 2, events: [], prefs: { lang: 'en' }, pins: ['1500-01-01', '2026-12-21'] });
  const errors: string[] = [];
  page.on('pageerror', (e) => errors.push(e.message));
  await page.clock.setFixedTime(TODAY);
  await page.addInitScript(([k, r]) => {
    if (!sessionStorage.getItem('seeded')) { localStorage.setItem(k, r); sessionStorage.setItem('seeded', '1'); }
  }, [KEY, raw]);
  await page.goto('./');
  await expect(page.locator('#pins tbody tr')).toHaveCount(1);
  await expect(page.locator('#pins tbody tr')).toContainText('30 Azar 1405');
  const kept = await page.evaluate((k) => Object.keys(localStorage).filter((x) => x.startsWith(k + '.unreadable.')).map((x) => localStorage.getItem(x)), KEY);
  expect(kept).toEqual([raw]);
  // once is enough: the next start finds nothing left out
  await page.reload();
  await expect(page.locator('#pins tbody tr')).toHaveCount(1);
  expect(await page.evaluate((k) => Object.keys(localStorage).filter((x) => x.startsWith(k + '.unreadable.')).length, KEY)).toBe(1);
  expect(errors).toEqual([]);
});

test('edits an event on a Gregorian date from a backup in its own calendar', async ({ page }) => {
  await page.clock.setFixedTime(TODAY);
  await page.addInitScript(([k]) => {
    if (!sessionStorage.getItem('seeded')) {
      localStorage.setItem(k, JSON.stringify({ v: 2, prefs: { lang: 'en', cal: 'gregorian', week: 1 }, events: [{ id: 'g1', title: 'Feb thing', cal: 'gregorian', m: 2, d: 28, alarm: -1, note: '' }] }));
      sessionStorage.setItem('seeded', '1');
    }
  }, [KEY]);
  await page.goto('./');
  // 28 February is 72 days away, past Coming up's 60: pick a day in February to list it.
  for (let i = 0; i < 3 && !(await page.locator('#grid [data-d="2027-02-01"]').count()); i++) await page.getByLabel('Next month').click();
  await pickDay(page, '2027-02-01');
  await page.locator('#evList .ur', { hasText: 'Feb thing' }).click();
  const dlg = page.locator('dialog[open]');
  // the month is a button that opens the twelve months (3 × 4), never a long list
  await expect(dlg.locator('select[aria-label=Month]')).toHaveCount(0);
  await expect(dlg.locator('#eM')).toHaveText('February');
  await dlg.locator('#eM').click();
  await expect(dlg.locator('.dpop [role=option]')).toHaveCount(12);
  await expect(dlg.locator('.dpop [aria-selected=true]')).toHaveText('February');
  await dlg.locator('.dpop [role=option]').nth(2).click();
  await expect(dlg.locator('#eM')).toHaveText('March');
  await dlg.locator('#eM').click();
  await dlg.locator('.dpop [role=option]').nth(1).click();
  await expect(dlg.locator('#eM')).toHaveText('February');
  await expect(dlg.getByLabel('Day').locator('option')).toHaveCount(29);
  await dlg.getByLabel('Year').fill('123456789');
  await expect(dlg.getByLabel('Year')).toHaveValue('1234'); // at most four digits
  await dlg.getByLabel('Year').fill('');
  await dlg.locator('#eT').fill('Feb thing 2');
  await dlg.getByRole('button', { name: 'Save', exact: true }).click();
  await expect(page.locator('#evList .ur', { hasText: 'Feb thing 2' }).first()).toContainText('February 28');
});

test('has the Gahshomar icon for tabs, home screens and installs', async ({ page, request }, info) => {
  logicOnly(info);
  await page.goto('./');
  for (const sel of ['link[rel=icon][href$=".ico"]', 'link[rel=icon][type="image/svg+xml"]', 'link[rel=apple-touch-icon]', 'link[rel=manifest]']) {
    const href = await page.locator(sel).getAttribute('href');
    expect(href, sel).toBeTruthy();
    const res = await request.get(new URL(href!, page.url()).href);
    expect(res.status(), href!).toBe(200);
  }
  const manifest = await (await request.get(new URL('manifest.webmanifest', page.url()).href)).json();
  for (const icon of manifest.icons) expect((await request.get(new URL(icon.src, page.url()).href)).status(), icon.src).toBe(200);
});

// Every step of the tour (src/tourSpec.ts) spotlights exactly the element its text is about, with
// both the element and the popover on screen, in each language, on phone and desktop.
for (const [lang, locale] of [['fa', 'fa-IR'], ['en', 'en-US']] as const) {
  test.describe(`tour in ${lang}`, () => {
    test.use({ locale });
    test(`${lang}: a first visit opens the guided tour once; each step rings what it names`, async ({ page, isMobile }) => {
      await page.emulateMedia({ reducedMotion: 'reduce' }); // a fixed clock would freeze the tour's animation
      await page.clock.setFixedTime(TODAY);
      await page.goto('./');
      const pop = page.locator('.driver-popover');
      const steps = stepsFor(isMobile);
      const total = steps.length.toLocaleString(lang);
      for (let i = 0; i < steps.length; i++) {
        const { id } = steps[i], target = targetOf(steps[i], isMobile)!;
        const what = `${id} (${target})`;
        await expect(pop.locator('.driver-popover-title'), what).toHaveText(S[lang]!.tour![id][0]);
        await expect(pop.locator('.driver-popover-progress-text')).toHaveText(`${(i + 1).toLocaleString(lang)} / ${total}`);
        // the named element, and only it, is spotlighted and ringed
        const active = page.locator('.driver-active-element');
        await expect(active, what).toHaveCount(1);
        await expect(page.locator(target), what).toHaveClass(/driver-active-element/);
        await expect(page.locator(target), what).toHaveCSS('outline-style', 'solid');
        await expect(page.locator(target), what).toBeInViewport({ ratio: 0.9 });
        await expect(pop, what).toBeInViewport({ ratio: 1 });
        // the popover sits beside what it explains, not on top of it
        const a = (await page.locator(target).boundingBox())!, b = (await pop.boundingBox())!;
        const overlap = Math.max(0, Math.min(a.x + a.width, b.x + b.width) - Math.max(a.x, b.x)) * Math.max(0, Math.min(a.y + a.height, b.y + b.height) - Math.max(a.y, b.y));
        expect(overlap / (a.width * a.height), what).toBeLessThan(0.25);
        await pop.locator('.driver-popover-next-btn').click();
      }
      await expect(pop).toHaveCount(0);
      await expect(page.locator('.driver-active-element')).toHaveCount(0);
      // the app works normally after it, and the tour does not come back
      await page.locator('#grid [data-d="2026-12-19"]').click();
      await expect(page.locator('#grid .day.sel')).toHaveAttribute('data-d', '2026-12-19');
      await page.reload();
      await expect(page.locator('#grid .day.today')).toHaveCount(1);
      await expect(pop).toHaveCount(0);
      // Settings shows it again
      await page.locator('#menuBtn').click();
      await page.locator('#tourBtn').click();
      await expect(pop.locator('.driver-popover-title')).toHaveText(S[lang]!.tour!.calendar[0]);
      await page.keyboard.press('Escape');
      await expect(pop).toHaveCount(0);
    });
  });
}

test('a returning visitor with saved events does not get the tour', async ({ page }, info) => {
  logicOnly(info);
  await page.clock.setFixedTime(TODAY);
  await page.addInitScript(([k, r]) => localStorage.setItem(k, r), [KEY, JSON.stringify({ v: 2, events: SAMPLES, prefs: {} })]);
  await page.goto('./');
  await expect(page.locator('#grid .day.today')).toHaveCount(1);
  await page.waitForTimeout(300);
  await expect(page.locator('.driver-popover')).toHaveCount(0);
});

// Wide windows: the side column (the selected day and its events) can be made wider or narrower by
// dragging the line before it, or with the arrow keys on that line; the width is kept.
for (const l of LANGS) {
  test(`${l.lang}: the side column can be resized, and keeps its width`, async ({ page, isMobile }) => {
    test.skip(isMobile, 'wide windows only');
    const errors: string[] = [];
    await open(page, l, errors);
    const side = page.locator('#conv'), handle = page.locator('#sideHandle');
    await expect(handle).toHaveAttribute('role', 'separator');
    const w0 = (await side.boundingBox())!.width;
    expect(Math.round(w0)).toBe(420);
    // drag the line 100px towards the month: the side column grows by 100px
    const h = (await handle.boundingBox())!;
    const towardsMonth = l.dir === 'rtl' ? 100 : -100;
    await page.mouse.move(h.x + h.width / 2, h.y + 200);
    await page.mouse.down();
    await page.mouse.move(h.x + h.width / 2 + towardsMonth, h.y + 200, { steps: 8 });
    await page.mouse.up();
    await expect.poll(async () => Math.round((await side.boundingBox())!.width)).toBe(520);
    await expect(handle).toHaveAttribute('aria-valuenow', '520');
    // keyboard: the arrow that points towards the month widens it by 16px
    await handle.focus();
    await page.keyboard.press(l.dir === 'rtl' ? 'ArrowRight' : 'ArrowLeft');
    await expect(handle).toHaveAttribute('aria-valuenow', '536');
    await page.keyboard.press('Home');
    await expect(handle).toHaveAttribute('aria-valuenow', '300');
    await page.keyboard.press(l.dir === 'rtl' ? 'ArrowLeft' : 'ArrowRight'); // no narrower than 300
    await expect(handle).toHaveAttribute('aria-valuenow', '300');
    await page.keyboard.press(l.dir === 'rtl' ? 'ArrowRight' : 'ArrowLeft');
    await page.reload();
    await expect(handle).toHaveAttribute('aria-valuenow', '316');
    expect(Math.round((await side.boundingBox())!.width)).toBe(316);
    // the month and the pinned dates still fit beside it
    await expect(page.locator('#grid')).toBeInViewport();
    await expect(page.locator('#pins')).toBeVisible();
    expect(errors).toEqual([]);
  });
}

// Very wide windows (1360 px and up): three panes, the month | the pinned dates | the selected day,
// as the mockups' Web page draws them. Both lines can be dragged, and the widths are kept.
for (const l of LANGS) {
  test(`${l.lang}: a very wide window shows three panes, each resizable`, async ({ page, isMobile }) => {
    test.skip(isMobile, 'wide windows only');
    const errors: string[] = [];
    await page.setViewportSize({ width: 1560, height: 800 });
    await open(page, l, errors);
    const month = page.locator('#left'), mid = page.locator('#mid'), side = page.locator('#conv');
    await expect(page.locator('main')).toHaveClass(/three/);
    await expect(mid.locator('#pins h2.big')).toBeVisible();
    const [m, p, s] = [(await month.boundingBox())!, (await mid.boundingBox())!, (await side.boundingBox())!];
    expect(Math.round(m.width)).toBe(500);
    expect(Math.round(s.width)).toBe(340);
    // in reading order: month, then pinned dates, then the day
    if (l.dir === 'ltr') expect(m.x < p.x && p.x < s.x).toBe(true);
    else expect(m.x > p.x && p.x > s.x).toBe(true);
    // Today sits between the two arrows
    const [pv, td, nx] = [await page.locator('#prevBtn').boundingBox(), await page.locator('#todayBtn').boundingBox(), await page.locator('#nextBtn').boundingBox()];
    if (l.dir === 'ltr') expect(pv!.x < td!.x && td!.x < nx!.x).toBe(true);
    else expect(pv!.x > td!.x && td!.x > nx!.x).toBe(true);
    // drag the month's line 80px into the pinned dates: the month grows by 80px
    const h = (await page.locator('#monthHandle').boundingBox())!;
    const intoPins = l.dir === 'rtl' ? -80 : 80;
    // (the month ends where the line starts: its left side in English, its right side in Persian)
    const x0 = l.dir === 'rtl' ? h.x + h.width : h.x;
    await page.mouse.move(x0, h.y + 300);
    await page.mouse.down();
    await page.mouse.move(x0 + intoPins, h.y + 300, { steps: 8 });
    await page.mouse.up();
    await expect.poll(async () => Math.round((await month.boundingBox())!.width)).toBe(580);
    // the side column's line, from the keyboard
    await page.locator('#sideHandle').focus();
    await page.keyboard.press(l.dir === 'rtl' ? 'ArrowRight' : 'ArrowLeft');
    await expect(page.locator('#sideHandle')).toHaveAttribute('aria-valuenow', '356');
    await page.reload();
    await expect.poll(async () => Math.round((await month.boundingBox())!.width)).toBe(580);
    expect(Math.round((await side.boundingBox())!.width)).toBe(356);
    // the pinned dates keep at least 560px however wide the others are dragged
    await page.locator('#monthHandle').focus();
    await page.keyboard.press('End');
    expect((await mid.boundingBox())!.width).toBeGreaterThanOrEqual(559);
    // narrower than 1360 px: back to two panes, with the pinned dates under the month
    await page.setViewportSize({ width: 1280, height: 800 });
    await expect(page.locator('main')).not.toHaveClass(/three/);
    await expect(page.locator('#left #pins')).toBeVisible();
    await expect(page.locator('#monthHandle')).toHaveCount(0);
    expect(errors).toEqual([]);
  });
}

// The app is closed (or killed, or updated) and opened again the next day: the pinned dates, their
// order and removals are kept, also when none are left.
for (const l of LANGS) {
  test(`${l.lang}: pinned dates are kept after the app is closed`, async ({ page, context, isMobile }) => {
    const errors: string[] = [];
    await open(page, l, errors);
    const rows = (p: Page) => p.locator('#pins tbody tr').evaluateAll((trs) => trs.map((tr) => (tr as HTMLElement).dataset.go));
    // Opens the app in a new page with the same storage, the way a Home Screen app starts again.
    const reopen = async (old: Page, day: string) => {
      await old.close();
      const p = await context.newPage();
      p.on('pageerror', (e) => errors.push(e.message));
      await p.clock.setFixedTime(new Date(day + 'T10:00:00'));
      await p.goto('./');
      await expect(p.locator('#grid .day.today')).toHaveAttribute('data-d', day);
      await showPins(p, isMobile);
      return p;
    };
    if (isMobile) {
      await showPins(page, isMobile);
      for (const d of ['2026-12-22', '2026-12-21']) await pickDay(page, d);
    } else {
      for (const d of ['2026-12-22', '2026-12-21']) {
        await pickDay(page, d);
        await page.locator('#pinBtn').click();
      }
    }
    await page.locator('#pins tr[data-go="2026-12-18"] [data-rm]').click();
    await page.locator('#pins tr[data-go="2026-12-21"]').focus();
    await page.keyboard.press('Alt+ArrowUp');
    await expect.poll(() => rows(page)).toEqual(['2026-12-21', '2026-12-22']);

    const second = await reopen(page, '2026-12-19');
    await expect.poll(() => rows(second)).toEqual(['2026-12-21', '2026-12-22']);
    for (const d of ['2026-12-21', '2026-12-22']) await second.locator(`#pins tr[data-go="${d}"] [data-rm]`).click();
    await expect.poll(() => rows(second)).toEqual([]);

    const third = await reopen(second, '2026-12-20');
    await expect(third.locator('#pins')).toBeVisible();
    await expect.poll(() => rows(third)).toEqual([]);
    expect(errors).toEqual([]);
  });
}

// Phones: the pinned dates are their own view, reached from the tab bar at the bottom.
for (const l of LANGS) {
  test(`${l.lang}: on a phone the pinned dates have their own tab`, async ({ page, isMobile }) => {
    test.skip(!isMobile, 'phones only');
    const errors: string[] = [];
    await open(page, l, errors);
    await expect(page.locator('#tabs')).toBeInViewport();
    await expect(page.locator('#pins')).toHaveCount(0); // not on the calendar view
    await expect(page.locator('#sideHandle')).toHaveCount(0);
    await expect(page.locator('#pinsTab')).toHaveAttribute('aria-label', new RegExp(l.lang === 'fa' ? '۱' : '1'));
    await page.locator('#pinsTab').click();
    await expect(page.locator('#pinsTab')).toHaveAttribute('aria-current', 'page');
    // the month stays on top: tap a day to pin it, tap it again to unpin it
    // it looks as in the Calendar view: pinned days are not marked, only the selected one
    await expect(page.locator('#grid .day.sel')).toHaveAttribute('data-d', '2026-12-18');
    await page.locator('#grid [data-d="2026-12-21"]').click();
    await expect(page.locator('#grid .day.sel')).toHaveAttribute('data-d', '2026-12-21');
    await expect(page.locator('#pins tbody tr')).toHaveCount(2);
    await page.locator('#grid [data-d="2026-12-21"]').click();
    await expect(page.locator('#pins tbody tr')).toHaveCount(1);
    // a date in another month
    for (let i = 0; i < 4 && !(await page.locator('#grid [data-d="2027-03-21"]').count()); i++) await page.locator('#nextBtn').click();
    await page.locator('#grid [data-d="2027-03-21"]').click();
    await expect(page.locator('#pins tbody tr')).toHaveCount(2);
    await page.locator('#todayBtn').click();
    // with many pins the month folds to one week, and its handle opens it again
    for (const d of ['2026-12-01', '2026-12-02', '2026-12-03']) await page.locator(`#grid [data-d="${d}"]`).click();
    await expect(page.locator('#grid .day')).toHaveCount(7);
    await expect(page.locator('#grid [data-d="2026-12-03"]')).toBeVisible();
    await page.locator('#pick .grab').click();
    await expect(page.locator('#grid .day')).not.toHaveCount(7);
    await page.locator('#pick .grab').click();
    await expect(page.locator('#grid .day')).toHaveCount(7);
    for (const d of ['2026-12-01', '2026-12-02', '2026-12-03']) await page.locator('#pins tbody tr[data-go="' + d + '"] [data-rm]').click();
    await expect(page.locator('#pick .grab')).toHaveCount(0);
    const rows = page.locator('#pins tbody tr');
    await expect(rows).toHaveCount(2);
    await expect(rows.nth(1)).toContainText(l.lang === 'fa' ? '۱ فروردین ۱۴۰۶' : 'March 21, 2027');
    // choosing a pinned date shows its month, and stays in the Pinned view (Amir)
    await rows.nth(1).locator('td.f').click();
    await expect(page.locator('#pinsTab')).toHaveAttribute('aria-current', 'page');
    await expect(page.locator('#grid .day.sel')).toHaveAttribute('data-d', '2027-03-21');
    // holding a row to drag it selects no text
    await expect(rows.first()).toHaveCSS('user-select', 'none');
    await page.locator('#calTab').click();
    await expect(page.locator('#grid .day.sel')).toHaveAttribute('data-d', '2027-03-21');
    // Today in the header goes back to today
    await page.locator('#todayBtn').click();
    await expect(page.locator('#grid .day.sel')).toHaveAttribute('data-d', '2026-12-18');
    expect(errors).toEqual([]);
  });
}
