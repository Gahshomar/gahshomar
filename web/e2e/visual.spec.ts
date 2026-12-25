// Visual review: pictures of every user-visible surface, compared with saved baselines
// (e2e/visual.spec.ts-snapshots). A change in look fails until the baselines are updated
// on purpose (`npm run e2e -- visual --update-snapshots`) after a person or Claude has
// looked at the new pictures. Every picture is also written to visual-review/ (a CI
// artifact) so it can be looked at without opening the report.
import { expect, test, type Page, type TestInfo } from '@playwright/test';
import { mkdirSync } from 'node:fs';
import { stepsFor } from '../src/tourSpec';

const TODAY = new Date('2026-12-18T10:00:00');
const KEY = 'gahshomar.webapp.v1';

// Text that does not fit its button or field (it spills over or is clipped) fails the test,
// so a crowded control on a small phone is caught even before anyone looks at the picture.
async function noOverflow(page: Page) {
  const bad = await page.evaluate(() => {
    const out: string[] = [];
    for (const el of document.querySelectorAll<HTMLElement>('button, select, label, .pill, .seg > *, th, td small')) {
      const r = el.getBoundingClientRect();
      if (!r.width || getComputedStyle(el).visibility === 'hidden') continue;
      if (el.scrollWidth > el.clientWidth + 1 && getComputedStyle(el).overflowX !== 'auto') out.push((el.textContent || el.tagName).trim().slice(0, 40));
    }
    return out;
  });
  expect(bad, 'text that does not fit').toEqual([]);
}

async function shot(page: Page, info: TestInfo, name: string, fullPage = true) {
  await noOverflow(page);
  const file = `${info.project.name}-${name}.png`;
  mkdirSync('visual-review', { recursive: true });
  await page.screenshot({ path: `visual-review/${file}`, fullPage, animations: 'disabled', caret: 'hide' });
  await expect(page).toHaveScreenshot(file, { fullPage, animations: 'disabled', caret: 'hide', maxDiffPixelRatio: 0.01 });
}

test.describe('app pages', () => {
  for (const lang of ['fa', 'en'] as const) {
    for (const scheme of ['light', 'dark'] as const) {
      test(`${lang} ${scheme}`, async ({ page }, info) => {
        await page.emulateMedia({ colorScheme: scheme });
        await page.clock.setFixedTime(TODAY);
        const prefs = lang === 'en' ? { lang: 'en', cal: 'gregorian', week: 1 } : { lang: 'fa' };
        // A first visit: the one example event on today (what a new user sees).
        await page.addInitScript(([k, p]) => {
          localStorage.setItem(k, JSON.stringify({ v: 2, prefs: JSON.parse(p) }));
          localStorage.setItem('gahshomar.webapp.tour', 'done');
        }, [KEY, JSON.stringify(prefs)]);
        await page.goto('./');
        await expect(page.locator('#grid .day.today')).toHaveCount(1);
        await page.evaluate(() => document.fonts.ready);
        await shot(page, info, `page-${lang}-${scheme}`);
      });
    }
  }
});

// Tablets, upright and on their side (the desktop run sets the size): two columns, with the
// month column at its narrowest upright. Every other width is covered by fit.spec.ts.
// A wide desktop window (1560 px) gets three panes: month | pinned dates | the selected day.
for (const [kind, width, height] of [['upright', 800, 1280], ['sideways', 1280, 800], ['three-pane', 1560, 800]] as const) {
  for (const lang of ['fa', 'en'] as const) {
    test(`tablet ${kind} ${lang}`, async ({ page }, info) => {
      test.skip(info.project.name !== 'desktop', 'the size is set here');
      await page.setViewportSize({ width, height });
      await page.emulateMedia({ colorScheme: lang === 'fa' ? 'light' : 'dark' });
      await page.clock.setFixedTime(TODAY);
      const prefs = lang === 'en' ? { lang: 'en', cal: 'gregorian', week: 1 } : { lang: 'fa' };
      await page.addInitScript(([k, p]) => {
        localStorage.setItem(k, JSON.stringify({ v: 2, prefs: JSON.parse(p) }));
        localStorage.setItem('gahshomar.webapp.tour', 'done');
      }, [KEY, JSON.stringify(prefs)]);
      await page.goto('./');
      await expect(page.locator('#grid .day.today')).toHaveCount(1);
      await page.locator('#big').click({ trial: true });
      // pin a second date so the pinned dates show two rows
      await page.locator('#grid .day:not(.out)').nth(20).click();
      await page.locator('#pinBtn').click();
      await page.locator('#grid .day.today').click();
      await page.evaluate(() => document.fonts.ready);
      await shot(page, info, `tablet-${kind}-${lang}`, false);
    });
  }
}

// Dialogs and popovers: the event editor, the export dialog and Settings, in both languages.
for (const lang of ['fa', 'en'] as const) {
  test(`dialogs ${lang}`, async ({ page }, info) => {
    await page.clock.setFixedTime(TODAY);
    const prefs = lang === 'en' ? { lang: 'en', cal: 'gregorian', week: 1 } : { lang: 'fa' };
    await page.addInitScript(([k, p]) => {
      localStorage.setItem(k, JSON.stringify({ v: 2, prefs: JSON.parse(p) }));
      localStorage.setItem('gahshomar.webapp.tour', 'done');
    }, [KEY, JSON.stringify(prefs)]);
    await page.goto('./');
    await page.evaluate(() => document.fonts.ready);
    // Clicking a button lower down scrolls the page behind the dialog, at its own pace;
    // put the page back at the top so the backdrop is always the same.
    const settle = async () => {
      await page.evaluate(() => window.scrollTo({ top: 0, behavior: 'instant' }));
      await expect.poll(() => page.evaluate(() => window.scrollY)).toBe(0);
    };
    await page.locator('#newBtn').click();
    await expect(page.locator('dialog[open]')).toBeVisible();
    await settle();
    await shot(page, info, `editor-${lang}`, false);
    await page.keyboard.press('Escape');
    await page.locator('#expBtn').click();
    await expect(page.locator('dialog[open]')).toBeVisible();
    await settle();
    await shot(page, info, `export-${lang}`, false);
    await page.keyboard.press('Escape');
    await page.locator('#menuBtn').click();
    await expect(page.locator('.pop.open')).toBeVisible();
    await shot(page, info, `settings-${lang}`, false);
    await page.keyboard.press('Escape');
    await page.keyboard.press('Escape');
    // the month and year pickers (3 × 4 grids), and the event editor's month picker
    await page.locator('#mBtn').click();
    await expect(page.locator('.dpop')).toBeVisible();
    await shot(page, info, `months-${lang}`, false);
    await page.keyboard.press('Escape');
    await page.locator('#yBtn').click();
    await expect(page.locator('.dpop')).toBeVisible();
    await shot(page, info, `years-${lang}`, false);
    await page.keyboard.press('Escape');
    await page.locator('#newBtn').click();
    await settle();
    await page.locator('#eM').click();
    await expect(page.locator('dialog .dpop')).toBeVisible();
    await shot(page, info, `editor-month-${lang}`, false);
  });
}

// Phones: the Pinned tab, light and dark.
for (const lang of ['fa', 'en'] as const) {
  for (const scheme of ['light', 'dark'] as const) {
    test(`pinned tab ${lang} ${scheme}`, async ({ page, isMobile }, info) => {
      test.skip(!isMobile, 'phones only');
      await page.emulateMedia({ colorScheme: scheme });
      await page.clock.setFixedTime(TODAY);
      const prefs = lang === 'en' ? { lang: 'en', cal: 'gregorian', week: 1 } : { lang: 'fa' };
      await page.addInitScript(([k, p]) => {
        localStorage.setItem(k, JSON.stringify({ v: 2, prefs: JSON.parse(p) }));
        localStorage.setItem('gahshomar.webapp.tour', 'done');
      }, [KEY, JSON.stringify(prefs)]);
      await page.goto('./');
      await page.evaluate(() => document.fonts.ready);
      await page.locator('#pinsTab').click();
      await expect(page.locator('#pins tbody tr')).toHaveCount(1); // only today
      await shot(page, info, `pinned-${lang}-${scheme}`, false);
    });
  }
}

// Every step of the first-run tour, in both languages (light; dark uses the same colours as the pages).
for (const lang of ['fa', 'en'] as const) {
  test.describe(`tour in ${lang}`, () => {
  // A first visit in a browser set to this language.
  test.use({ locale: lang === 'fa' ? 'fa-IR' : 'en-US' });
  test(`tour ${lang}`, async ({ page }, info) => {
    // A fixed clock stops driver.js's timed animation, so ask for reduced motion (no animation).
    await page.emulateMedia({ reducedMotion: 'reduce' });
    await page.clock.setFixedTime(TODAY);
    await page.goto('./');
    const pop = page.locator('.driver-popover');
    await page.evaluate(() => document.fonts.ready);
    for (let i = 1; i <= stepsFor(info.project.name === 'phone').length; i++) {
      await expect(pop).toBeVisible();
      await page.waitForTimeout(200);
      const file = `${info.project.name}-tour-${lang}-${i}.png`;
      mkdirSync('visual-review', { recursive: true });
      await page.screenshot({ path: `visual-review/${file}`, animations: 'disabled' });
      await expect(page).toHaveScreenshot(file, { animations: 'disabled', maxDiffPixelRatio: 0.01 });
      await pop.locator('.driver-popover-next-btn').click();
    }
  });
  });
}

// The icons as phones and browsers show them: iOS cuts its own rounded square from the
// apple-touch-icon, Android cuts circles and squircles from the maskable icon (the dashed
// ring is the safe zone: everything important must sit inside it), and tabs show the
// favicon at 16 and 32 pixels.
test('icons on home screens and tabs', async ({ page, baseURL }, info) => {
  test.skip(info.project.name !== 'desktop', 'one picture is enough');
  // A blank page, not the app: the app's first-run tour would open on its own timer and draw into it.
  const u = (f: string) => new URL(f, baseURL).href;
  await page.setViewportSize({ width: 880, height: 372 });
  await page.setContent(`<!doctype html><meta charset="utf-8"><style>
    body{margin:0;font:13px system-ui,sans-serif}
    .row{display:flex;gap:28px;align-items:flex-start;padding:22px 26px}
    .light{background:linear-gradient(135deg,#a9c4e4,#e9d7c2)} .dark{background:linear-gradient(135deg,#1d2840,#3a2433);color:#fff}
    figure{margin:0;text-align:center;width:120px} figcaption{margin-top:6px}
    .ios{width:120px;height:120px;border-radius:26.8px;overflow:hidden;display:block}
    .and{width:120px;height:120px;position:relative} .and img{width:120px;height:120px;display:block}
    .ring{position:absolute;inset:12px;border:1.5px dashed #e01b24;border-radius:50%}
    .tabs{display:flex;gap:10px;align-items:center;background:#dfe1e5;padding:10px;border-radius:8px}
    .dark .tabs{background:#202124}
    .tab{display:flex;gap:8px;align-items:center;background:#fff;padding:6px 12px;border-radius:8px;color:#202124}
    .dark .tab{background:#35363a;color:#e8eaed}
  </style>
  ${['light', 'dark'].map((c) => `<div class="row ${c}">
    <figure><img class="ios" src="${u('apple-touch-icon.png')}"><figcaption>iPhone</figcaption></figure>
    <figure><div class="and"><img style="border-radius:50%" src="${u('icon-maskable-512.png')}"><div class="ring"></div></div><figcaption>Android circle</figcaption></figure>
    <figure><div class="and"><img style="border-radius:32%" src="${u('icon-maskable-512.png')}"></div><figcaption>Android squircle</figcaption></figure>
    <figure><img src="${u('icon-192.png')}" width="96" height="96"><figcaption>Desktop install</figcaption></figure>
    <div class="tabs"><span class="tab"><img src="${u('favicon.ico')}" width="16" height="16">گاه‌شمار</span><span class="tab"><img src="${u('icon.svg')}" width="32" height="32">32 px</span></div>
  </div>`).join('')}`);
  await page.waitForFunction(() => [...document.images].every((i) => i.complete && i.naturalWidth > 0));
  await shot(page, info, 'icons');
});

// iOS and Android cut the shape themselves, so these icons must be square, opaque to every
// edge and without a white or transparent margin of their own.
for (const [file, size] of [['apple-touch-icon.png', 180], ['icon-maskable-512.png', 512]] as const) {
  test(`${file} is full-bleed and opaque`, async ({ page }, info) => {
    test.skip(info.project.name !== 'desktop', 'checked once');
    await page.goto('./');
    const r = await page.evaluate(async (f) => {
      const img = new Image();
      img.src = f;
      await img.decode();
      const c = document.createElement('canvas');
      c.width = img.naturalWidth; c.height = img.naturalHeight;
      const x = c.getContext('2d')!;
      x.drawImage(img, 0, 0);
      const d = x.getImageData(0, 0, c.width, c.height).data;
      let transparent = 0, whiteEdge = 0;
      for (let i = 0; i < d.length; i += 4) if (d[i + 3] < 255) transparent++;
      const W = c.width;
      for (let k = 0; k < W; k++) for (const [px, py] of [[k, 0], [k, W - 1], [0, k], [W - 1, k]]) {
        const o = (py * W + px) * 4;
        if (d[o] > 245 && d[o + 1] > 245 && d[o + 2] > 245) whiteEdge++;
      }
      return { w: c.width, h: c.height, transparent, whiteEdge };
    }, file);
    expect(r).toEqual({ w: size, h: size, transparent: 0, whiteEdge: 0 });
  });
}
