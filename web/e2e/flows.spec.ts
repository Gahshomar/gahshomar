// Videos of the app in use, for people (and Claude) to watch before a release: every main flow
// on a phone, a tablet and a desktop, in Persian and English. A caption at the top names each
// step and a ring shows each tap. Runs only with RECORD=1 (`npm run videos`); each video is
// saved as videos/<size>-<lang>.webm. Screenshots catch
// how things look; these catch how they move (popovers, the tour, dragging, the Pinned tab).
import { devices, expect, test, type Page } from '@playwright/test';
import { readFileSync, writeFileSync } from 'node:fs';

const TODAY = new Date('2026-12-18T10:00:00');
const PAUSE = 700;

test.skip(!process.env.RECORD, 'videos are made with RECORD=1 (npm run videos)');

type Lang = 'fa' | 'en';
const WORDS = {
  en: { tour: 'Guided tour', cal: 'Switch Persian / Gregorian', month: 'Pick a month (3×4 grid)', year: 'Pick a year', typeYear: 'Type a year', arrows: 'Next and previous month', today: 'Back to today', day: 'Choose a day', pin: 'Pin dates', pinsTab: 'Pinned tab', tapPin: 'Pinned tab: tap days to pin them', fold: 'Many pins: the month folds to one week; pull it open', reorder: 'Reorder pinned dates', unpin: 'Unpin', keep: 'Close and open again: pinned dates are kept', ev: 'New yearly event', exp: 'Add to my calendar', side: 'Resize the side column', menu: 'Settings', title: 'Mum’s birthday', sLang: 'Settings: language', sWeek: 'Settings: week starts on', sNames: 'Settings: Afghan month names', sOcc: 'Settings: cultural occasions off and on', sBackup: 'Settings: download a backup', sDel: 'Delete the event', sRestore: 'Settings: restore the backup', sTheme: 'Dark mode follows the system', sTour: 'Settings: show the tour again', yalda: 'Yalda night' },
  fa: { tour: 'راهنمای آغاز', cal: 'شمسی / میلادی', month: 'انتخاب ماه (جدول ۳×۴)', year: 'انتخاب سال', typeYear: 'نوشتن سال', arrows: 'ماه بعد و قبل', today: 'بازگشت به امروز', day: 'انتخاب روز', pin: 'سنجاق کردن', pinsTab: 'زبانهٔ سنجاق‌شده', tapPin: 'زبانهٔ سنجاق‌شده: روزها را بزنید تا سنجاق شوند', fold: 'سنجاق‌های زیاد: ماه به یک هفته جمع می‌شود؛ بکشید تا باز شود', reorder: 'جابه‌جایی سنجاق‌ها', unpin: 'برداشتن سنجاق', keep: 'بستن و باز کردن دوباره: سنجاق‌ها می‌مانند', ev: 'رویداد سالانهٔ تازه', exp: 'افزودن به تقویم خودم', side: 'پهنای ستون کناری', menu: 'تنظیمات', title: 'تولد مامان', sLang: 'تنظیمات: زبان', sWeek: 'تنظیمات: آغاز هفته', sNames: 'تنظیمات: نام ماه‌های افغانستان', sOcc: 'تنظیمات: مناسبت‌ها خاموش و روشن', sBackup: 'تنظیمات: دریافت پشتیبان', sDel: 'حذف رویداد', sRestore: 'تنظیمات: بازگردانی پشتیبان', sTheme: 'حالت تیره از سیستم پیروی می‌کند', sTour: 'تنظیمات: نمایش دوبارهٔ راهنما', yalda: 'شب یلدا' },
};

// A caption naming the step, and a ring wherever the pointer goes down: drawn by the page,
// ignored by clicks, so they show in the video without changing the app.
async function overlay(page: Page) {
  await page.addInitScript(() => {
    addEventListener('DOMContentLoaded', () => {
      const cap = document.createElement('div');
      cap.id = 'rec-cap';
      cap.style.cssText = 'position:fixed;z-index:2147483647;top:6px;left:50%;transform:translateX(-50%);padding:4px 12px;border-radius:12px;background:#000c;color:#fff;font:600 13px system-ui,sans-serif;pointer-events:none;white-space:nowrap';
      cap.hidden = true;
      document.body.append(cap);
      addEventListener('pointerdown', (e) => {
        const r = document.createElement('div');
        r.style.cssText = `position:fixed;z-index:2147483647;left:${e.clientX - 18}px;top:${e.clientY - 18}px;width:36px;height:36px;border-radius:50%;border:3px solid #f80;background:#f803;pointer-events:none;transition:opacity .6s;`;
        document.body.append(r);
        setTimeout(() => (r.style.opacity = '0'), 400);
        setTimeout(() => r.remove(), 1100);
      }, true);
    });
  });
}

// Each caption with its time from the page's start, saved beside the video as <video>.steps.json
// for qa/caption_video.py (the caption band below the picture).
const steps = new WeakMap<Page, { start: number; list: { t: number; text: string }[] }>();
async function say(page: Page, text: string) {
  const s = steps.get(page);
  if (s) s.list.push({ t: (Date.now() - s.start) / 1000, text });
  await page.evaluate((t) => { const c = document.getElementById('rec-cap')!; c.textContent = t; c.hidden = false; }, text);
  await page.waitForTimeout(PAUSE);
}
const tap = async (page: Page, sel: string | ReturnType<Page['locator']>) => {
  const l = typeof sel === 'string' ? page.locator(sel).first() : sel;
  await l.click();
  await page.waitForTimeout(PAUSE);
};

async function walkthrough(page: Page, lang: Lang, kind: 'phone' | 'tablet' | 'desktop') {
  steps.set(page, { start: Date.now(), list: [] });
  const w = WORDS[lang];
  const phone = kind === 'phone';
  // the clock starts at 18 December 2026 and runs, so animations play as they do for people
  await page.clock.install({ time: TODAY });
  await overlay(page);
  await page.goto('./');
  await expect(page.locator('#grid .day.today')).toHaveCount(1);
  await page.evaluate(() => document.fonts.ready);

  // The tour a first-time visitor sees, every step.
  const pop = page.locator('.driver-popover');
  await expect(pop).toBeVisible();
  for (let i = 1; await pop.isVisible(); i++) {
    await say(page, `${w.tour} ${lang === 'fa' ? String(i).replace(/\d/g, d => "۰۱۲۳۴۵۶۷۸۹"[+d]) : i}`);
    await page.waitForTimeout(PAUSE);
    await pop.locator('.driver-popover-next-btn').click();
    await page.waitForTimeout(400);
  }

  await say(page, w.cal);
  await tap(page, page.locator('#calSeg button[aria-pressed=false]'));
  await tap(page, page.locator('#calSeg button[aria-pressed=false]'));

  await say(page, w.month);
  await tap(page, '#mBtn');
  await tap(page, page.locator('.dpop [role=option]').nth(2));

  await say(page, w.year);
  await tap(page, '#yBtn');
  await tap(page, page.locator('.dpop .ypick .ib').last());
  await tap(page, page.locator('.dpop [role=option]').nth(1));
  await say(page, w.typeYear);
  await tap(page, '#yBtn');
  const yearNow = lang === 'fa' ? '۱۴۰۴' : '2025';
  // no Enter: the fourth digit takes it there, as on the iPhone number pad
  await page.locator('.dpop input').pressSequentially(yearNow, { delay: 120 });
  await page.waitForTimeout(PAUSE);

  await say(page, w.arrows);
  const next = page.getByRole('button', { name: 'Next month' }), prev = page.getByRole('button', { name: 'Previous month' });
  await tap(page, next);
  await tap(page, next);
  await tap(page, prev);

  await say(page, w.today);
  await tap(page, '#todayBtn');

  await say(page, w.day);
  // A plain day, neither Yalda nor Nowruz: pinned dates are for one's own dates.
  await tap(page, page.locator('#grid .day:not(.out)').nth(21));
  if (phone) await page.locator('#conv').scrollIntoViewIfNeeded();
  await page.waitForTimeout(PAUSE);

  await say(page, w.pin);
  // the walkthrough is also a test: each step must do what the caption says
  const pinRows = page.locator('#pins tbody tr');
  const pinned = phone ? 1 : await pinRows.count();
  await tap(page, '#pinBtn');
  if (phone) await page.evaluate(() => scrollTo({ top: 0 }));
  await tap(page, page.locator('#grid .day:not(.out)').nth(5));
  await tap(page, '#pinBtn');
  let extra = 0;
  if (phone) {
    await say(page, w.pinsTab);
    await tap(page, '#pinsTab');
    // In the Pinned tab the month stays on top: tapping a day pins it (and tapping it again unpins it).
    await say(page, w.tapPin);
    const free = page.locator('#grid .day:not(.out):not(.pinned)');
    await tap(page, free.nth(12));
    await tap(page, free.nth(1)); // the month has folded to that day's week by now
    extra = 2;
    await expect(pinRows).toHaveCount(pinned + 4);
    // six pins: the month folds to the week of the last tapped day; the handle pulls it open and shut
    await say(page, w.fold);
    await expect(page.locator('#grid .day')).toHaveCount(7);
    const g = (await page.locator('#pick .grab').boundingBox())!;
    await page.mouse.move(g.x + g.width / 2, g.y + g.height / 2);
    await page.mouse.down();
    await page.mouse.move(g.x + g.width / 2, g.y + 120, { steps: 12 });
    await page.mouse.up();
    await page.waitForTimeout(PAUSE);
    await expect(page.locator('#grid .day')).not.toHaveCount(7);
    await tap(page, '#pick .grab');
    await expect(page.locator('#grid .day')).toHaveCount(7);
    // tapping a pinned date shows its week and stays in the Pinned tab
    await tap(page, page.locator('#pins tbody tr').first().locator('td.f'));
    await expect(page.locator('#pinsTab')).toHaveAttribute('aria-current', 'page');
    await expect(page.locator('#grid [data-d="' + (await page.locator('#pins tbody tr').first().getAttribute('data-go')) + '"]')).toBeVisible();
    await page.locator('#pins').evaluate((el) => el.scrollIntoView({ block: 'end' }));
  } else {
    await page.locator('#pins').scrollIntoViewIfNeeded();
  }
  await page.waitForTimeout(PAUSE);

  // Drag the last pinned date to the top by its grip (mouse; touch dragging is checked in app.spec).
  if (!phone) {
    await say(page, w.reorder);
    const rows = page.locator('#pins tbody tr');
    const from = await rows.last().locator('td.g').boundingBox(), to = await rows.first().boundingBox();
    if (from && to) {
      await page.mouse.move(from.x + from.width / 2, from.y + from.height / 2);
      await page.mouse.down();
      await page.mouse.move(from.x + from.width / 2, to.y + 4, { steps: 20 });
      await page.mouse.up();
      await page.waitForTimeout(PAUSE);
    }
  }

  await expect(pinRows).toHaveCount(pinned + 2 + extra);
  await say(page, w.unpin);
  await tap(page, page.locator('#pins [data-rm]').last());
  await expect(pinRows).toHaveCount(pinned + 1 + extra);

  // Starting the app again keeps the pinned dates, in the same order.
  await say(page, w.keep);
  const order = () => pinRows.evaluateAll((trs) => trs.map((tr) => (tr as HTMLElement).dataset.go));
  const before = await order();
  await page.reload();
  await expect(page.locator('#grid .day.today')).toHaveCount(1);
  await page.evaluate(() => document.fonts.ready);
  await say(page, w.keep);
  if (phone) await tap(page, '#pinsTab');
  await page.locator('#pins').evaluate((el) => el.scrollIntoView({ block: 'end' }));
  await page.waitForTimeout(PAUSE);
  expect(await order()).toEqual(before);
  if (phone) await tap(page, '#calTab');

  await say(page, w.ev);
  await page.locator('#newBtn').scrollIntoViewIfNeeded();
  await tap(page, '#newBtn');
  await page.locator('#eT').pressSequentially(w.title, { delay: 80 });
  await tap(page, '#eM');
  // Dey: within Coming up's 60 days, so the new event shows in the list.
  await tap(page, page.locator('dialog[open] .dpop [role=option]').nth(9));
  await page.waitForTimeout(PAUSE);
  await tap(page, page.locator('dialog[open] .pill.sugg'));
  await expect(page.locator('dialog[open]')).toHaveCount(0);
  await expect(page.locator('#evList')).toContainText(w.title);
  await page.waitForTimeout(PAUSE);

  await say(page, w.exp);
  await page.locator('#expBtn').scrollIntoViewIfNeeded();
  await tap(page, '#expBtn');
  await page.waitForTimeout(PAUSE);
  await tap(page, page.locator('dialog[open] .pill:not(.sugg)').last());

  if (!phone) {
    await say(page, w.side);
    const h = await page.locator('#sideHandle').boundingBox();
    const side = (await page.locator('#conv').boundingBox())!.width;
    if (h) {
      // towards the side column first (narrower), then part of the way back
      const x = h.x + h.width / 2, y = h.y + 300, dir = lang === 'fa' ? -1 : 1;
      await page.mouse.move(x, y);
      await page.mouse.down();
      await page.mouse.move(x + dir * 120, y, { steps: 20 });
      await page.mouse.move(x + dir * 40, y, { steps: 15 });
      await page.mouse.up();
      await page.waitForTimeout(PAUSE);
      expect((await page.locator('#conv').boundingBox())!.width, 'the side column got narrower').toBeLessThan(side - 20);
    }
  }

  // Settings: every setting is changed on camera, its effect on the app is checked, then it is put back.
  const sp = page.locator('.pop.open');
  const openSettings = async () => {
    if (await sp.isVisible()) return;
    if (phone) await page.evaluate(() => scrollTo({ top: 0 }));
    await tap(page, '#menuBtn');
    await expect(sp).toBeVisible();
  };
  const seg = (i: number) => sp.locator('.seg').nth(i).locator('button');
  // Change a setting, then close Settings and show the part of the app it changed.
  const change = async (control: () => ReturnType<Page['locator']>, shows: string) => {
    await openSettings();
    await tap(page, control());
    await page.keyboard.press('Escape');
    await expect(sp).toHaveCount(0);
    await page.locator(shows).first().scrollIntoViewIfNeeded();
    await page.locator(shows).first().evaluate((el) => { el.style.outline = '3px solid #f80'; el.style.outlineOffset = '2px'; });
    await page.waitForTimeout(PAUSE * 2);
    await page.locator(shows).first().evaluate((el) => { el.style.outline = ''; el.style.outlineOffset = ''; });
  };
  await say(page, w.menu);
  await openSettings();
  await page.waitForTimeout(PAUSE);

  await say(page, w.sLang);
  const other = lang === 'fa' ? 'en' : 'fa', html = page.locator('html');
  await change(() => sp.locator(`.seg button[lang=${other}]`), '#calSeg');
  await expect(html).toHaveAttribute('dir', other === 'fa' ? 'rtl' : 'ltr');
  await expect(page.locator('h1')).toHaveText(other === 'fa' ? 'گاه‌شمار' : 'Gahshomar');
  await change(() => sp.locator(`.seg button[lang=${lang}]`), '#calSeg');
  await expect(html).toHaveAttribute('dir', lang === 'fa' ? 'rtl' : 'ltr');

  await say(page, w.sWeek);
  const firstDay = page.locator('#grid .wd').first();
  await openSettings();
  const startWeek = await seg(1).evaluateAll((b) => b.findIndex((x) => x.getAttribute('aria-pressed') === 'true'));
  const seen = new Set<string>();
  for (const i of [0, 1, 2, startWeek]) {
    await change(() => seg(1).nth(i), '#grid .wd');
    seen.add((await firstDay.getAttribute('title'))!); // phones show one letter, which can repeat (S, S)
  }
  expect(seen.size, 'each week start puts a different day first').toBe(3);

  await say(page, w.sNames);
  const persian = lang === 'fa' ? '#big' : '#altDate';
  const iranian = await page.locator(persian).textContent();
  await change(() => seg(2).nth(1), persian);
  await expect(page.locator(persian)).not.toHaveText(iranian!);
  await change(() => seg(2).nth(0), persian);
  await expect(page.locator(persian)).toHaveText(iranian!);

  await say(page, w.sOcc);
  const box = () => sp.locator('.clist input[type=checkbox]');
  await expect(page.locator('#evList')).toContainText(w.yalda);
  await change(box, '#evList');
  await expect(page.locator('#evList')).not.toContainText(w.yalda);
  await change(box, '#evList');
  await expect(page.locator('#evList')).toContainText(w.yalda);

  await say(page, w.sBackup);
  await openSettings();
  const [dl] = await Promise.all([page.waitForEvent('download'), sp.locator('.row .pill').first().click()]);
  await page.waitForTimeout(PAUSE);
  const file = (await dl.path())!;
  expect(readFileSync(file, 'utf8'), 'the backup holds the new event').toContain(w.title);

  await say(page, w.sDel);
  await page.keyboard.press('Escape');
  const mine = page.locator('#evList button.ur', { hasText: w.title });
  await mine.scrollIntoViewIfNeeded();
  await tap(page, mine);
  await tap(page, page.locator('dialog[open] .pill.danger'));
  await expect(page.locator('#evList')).not.toContainText(w.title);

  await say(page, w.sRestore);
  await openSettings();
  await sp.locator('input[type=file]').setInputFiles(file);
  await expect(page.locator('#evList')).toContainText(w.title);
  await expect(page.locator('#toast')).toHaveClass(/on/);
  await page.waitForTimeout(PAUSE);

  await say(page, w.sTheme);
  const bg = () => page.evaluate(() => getComputedStyle(document.body).backgroundColor);
  const light = await bg();
  await page.emulateMedia({ colorScheme: 'dark' });
  await expect.poll(bg).not.toBe(light);
  await page.waitForTimeout(PAUSE * 2);
  await page.emulateMedia({ colorScheme: 'light' });
  await expect.poll(bg).toBe(light);

  await say(page, w.sTour);
  await openSettings();
  await tap(page, '#tourBtn');
  await expect(page.locator('.driver-popover')).toBeVisible();
  await page.waitForTimeout(PAUSE);
  await tap(page, '.driver-popover-close-btn');
  await expect(page.locator('.driver-popover')).toHaveCount(0);
  await page.close();
  await page.video()!.saveAs(`videos/${kind}-${lang}.webm`);
  writeFileSync(`videos/${kind}-${lang}.steps.json`, JSON.stringify(steps.get(page)!.list, null, 1));
}

// Each video gets its own browser context, so its size is the screen's size (not the default 800 px).
const SIZES = {
  desktop: { viewport: { width: 1280, height: 800 } },
  tablet: { viewport: { width: 800, height: 1280 }, hasTouch: true },
  phone: devices['Pixel 7'],
};
for (const kind of ['desktop', 'tablet', 'phone'] as const) {
  for (const lang of ['fa', 'en'] as const) {
    test(`${kind} ${lang}`, async ({ browser }, info) => {
      test.skip(info.project.name !== 'desktop', 'every size is set here, so one run is enough');
      test.setTimeout(180_000);
      const size = SIZES[kind].viewport!;
      const ctx = await browser.newContext({ ...SIZES[kind], baseURL: info.project.use.baseURL, recordVideo: { dir: 'test-results/videos', size },
        // a first visit: the language follows the browser's, and the tour opens
        locale: lang === 'fa' ? 'fa-IR' : 'en-US' });
      await walkthrough(await ctx.newPage(), lang, kind);
      await ctx.close();
    });
  }
}
