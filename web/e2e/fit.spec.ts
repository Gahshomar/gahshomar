// Every window width from a small phone to a wide desktop, in both languages: no control may
// sit on top of another, spill out of the window, or have text that does not fit it, and the
// page and the pinned dates may not scroll sideways. Screenshots only cover a few sizes; this
// covers the sizes in between (a tablet at 800 px once drew the month, year and arrows on top
// of each other).
import { expect, test, type Page } from '@playwright/test';

const TODAY = new Date('2026-12-18T10:00:00');
const KEY = 'gahshomar.webapp.v1';
const WIDTHS = [...Array.from({ length: 33 }, (_, i) => 320 + i * 40), 1360, 1366, 1440, 1536, 1680, 1920]; // 320 … 1600, the 3-pane edge, common laptops, 1920

// Groups of controls that sit side by side; within each, no two may overlap.
const ROWS = ['.ctrl', '.topRow', '.navRow', '.navEnd', '#mNav', '#arrows', '.sideTop', '.lead', '.acts', '#tabs', '#pins .ph', '.alt', 'main'];

async function problems(page: Page, cals: string[]) {
  return page.evaluate(([rows, cals]) => {
    const out: string[] = [];
    const W = document.documentElement.clientWidth;
    const name = (el: Element) => (el.id ? '#' + el.id : '') + ((el.textContent || el.getAttribute('aria-label') || el.tagName).trim().slice(0, 24));
    // (text kept for screen readers only, such as the page's heading, is not on screen)
    const seen = (el: Element) => { const r = el.getBoundingClientRect(); return r.width > 1 && r.height > 1 && getComputedStyle(el).visibility !== 'hidden' && !el.closest('.vh'); };
    if (document.documentElement.scrollWidth > W + 1) out.push(`page scrolls sideways (${document.documentElement.scrollWidth} > ${W})`);
    for (const sel of rows) {
      for (const row of document.querySelectorAll(sel)) {
        const items = [...row.querySelectorAll('button, .drop, h1, #big, input, select')].filter(seen)
          // a control inside another control counts as part of it
          .filter((el, _, all) => !all.some((o) => o !== el && o.contains(el)));
        const rects = items.map((el) => el.getBoundingClientRect());
        rects.forEach((r, i) => {
          if (r.left < -1 || r.right > W + 1) out.push(`${sel}: ${name(items[i])} is outside the window`);
          for (let j = i + 1; j < rects.length; j++) {
            const q = rects[j];
            const x = Math.min(r.right, q.right) - Math.max(r.left, q.left), y = Math.min(r.bottom, q.bottom) - Math.max(r.top, q.top);
            if (x > 1 && y > 1) out.push(`${sel}: ${name(items[i])} overlaps ${name(items[j])}`);
          }
        });
      }
    }
    for (const el of document.querySelectorAll<HTMLElement>('button, .dbtn, .pill, h1, th, td')) {
      if (seen(el) && el.scrollWidth > el.clientWidth + 1 && getComputedStyle(el).textOverflow !== 'ellipsis') out.push(`text does not fit: ${name(el)}`);
    }
    // Coming up: names and dates wrap, never shortened with "…" (the month's day boxes may be).
    for (const el of document.querySelectorAll<HTMLElement>('#evList .ut b, #evList .ut small')) {
      const s = getComputedStyle(el);
      if (seen(el) && (s.textOverflow === 'ellipsis' || el.scrollWidth > el.clientWidth + 1)) out.push(`Coming up cuts: ${name(el)}`);
    }
    for (const el of document.querySelectorAll<HTMLElement>('#evList .ur')) {
      if (seen(el) && el.querySelector('.ut')!.getBoundingClientRect().height > el.clientHeight) out.push(`Coming up text spills out of its row: ${name(el)}`);
    }
    const card = document.querySelector<HTMLElement>('#pins .card');
    if (card && seen(card) && card.scrollWidth > card.clientWidth + 1) out.push('pinned dates scroll sideways');
    // Pinned dates always show both dates, and the headings name both calendars (Amir: that is
    // the whole point of the table), however narrow the space.
    const table = document.querySelector<HTMLElement>('#pins table');
    if (table && seen(table)) {
      const head = table.querySelector<HTMLElement>('thead')!.innerText.toLowerCase(); // headings may be drawn in capitals
      for (const c of cals) if (!head.includes(c.toLowerCase())) out.push(`pinned headings do not name ${c}`);
      table.querySelectorAll('tbody tr').forEach((tr, i) => {
        for (const k of ['f', 'o']) {
          const td = tr.querySelector<HTMLElement>('td.' + k);
          if (!td || !seen(td) || !td.innerText.trim() || td.scrollWidth > td.clientWidth + 1) out.push(`pinned row ${i + 1}: a date is hidden or cut off`);
        }
      });
    }
    return out;
  }, [ROWS, cals] as const);
}

for (const [lang, cals] of [['fa', ['شمسی', 'میلادی']], ['en', ['Persian', 'Gregorian']]] as const) {
  test(`everything fits at every width, ${lang}`, async ({ page }, info) => {
    test.skip(info.project.name !== 'desktop', 'the widths are set here, so one run is enough');
    test.setTimeout(120_000);
    await page.clock.setFixedTime(TODAY);
    const prefs = lang === 'en' ? { lang: 'en', cal: 'gregorian', week: 1 } : { lang: 'fa' };
    await page.addInitScript(([k, p]) => {
      localStorage.setItem(k, JSON.stringify({ v: 2, prefs: JSON.parse(p), pins: ['2026-12-18', '2027-03-21'] }));
      localStorage.setItem('gahshomar.webapp.tour', 'done');
    }, [KEY, JSON.stringify(prefs)]);
    await page.setViewportSize({ width: 1600, height: 1000 });
    await page.goto('./');
    await expect(page.locator('#grid .day.today')).toHaveCount(1);
    await page.evaluate(() => document.fonts.ready);
    const bad: string[] = [];
    for (const w of WIDTHS) {
      await page.setViewportSize({ width: w, height: 1000 });
      await page.evaluate(() => new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r))));
      for (const p of await problems(page, [...cals])) bad.push(`${w}px: ${p}`);
      // on phones the pinned dates are on their own tab
      const tab = page.locator('#pinsTab');
      if (await tab.isVisible()) {
        await tab.click();
        for (const p of await problems(page, [...cals])) bad.push(`${w}px Pinned tab: ${p}`);
        await page.locator('#calTab').click();
      }
    }
    // A middle dot reads like the Persian zero (۰): Persian text separates with "، ".
    if (lang === 'fa') expect(await page.evaluate(() => document.body.innerText.includes('·')), 'a middle dot in Persian text').toBe(false);
    expect(bad).toEqual([]);
  });
}

// The month and year popovers stay whole inside the column that holds them: a column scrolls
// and clips what sticks out (the Persian year popover once hid under the side column on a tablet,
// cutting off its "earlier years" arrow).
for (const lang of ['fa', 'en'] as const) {
  test(`month and year popovers fit their column at every width, ${lang}`, async ({ page }, info) => {
    test.skip(info.project.name !== 'desktop', 'the widths are set here, so one run is enough');
    test.setTimeout(120_000);
    await page.clock.setFixedTime(TODAY);
    const prefs = lang === 'en' ? { lang: 'en', cal: 'gregorian', week: 1 } : { lang: 'fa' };
    await page.addInitScript(([k, p]) => {
      localStorage.setItem(k, JSON.stringify({ v: 2, prefs: JSON.parse(p) }));
      localStorage.setItem('gahshomar.webapp.tour', 'done');
    }, [KEY, JSON.stringify(prefs)]);
    await page.setViewportSize({ width: 1600, height: 1000 });
    await page.goto('./');
    await expect(page.locator('#grid .day.today')).toHaveCount(1);
    const bad: string[] = [];
    for (const w of WIDTHS) {
      await page.setViewportSize({ width: w, height: 1000 });
      for (const btn of ['#mBtn', '#yBtn']) {
        await page.locator(btn).click();
        await expect(page.locator('.dpop')).toHaveCount(1);
        const p = await page.evaluate(() => {
          const pop = document.querySelector<HTMLElement>('.dpop')!;
          const r = pop.getBoundingClientRect();
          const col = pop.parentElement!.closest<HTMLElement>('#left, #mid, #conv');
          const c = col ? col.getBoundingClientRect() : { left: 0, right: document.documentElement.clientWidth };
          return r.left < c.left - 1 || r.right > c.right + 1 ? `${Math.round(r.left)}–${Math.round(r.right)} outside ${Math.round(c.left)}–${Math.round(c.right)}` : '';
        });
        if (p) bad.push(`${w}px ${btn}: popover ${p}`);
        await page.keyboard.press('Escape');
        await expect(page.locator('.dpop')).toHaveCount(0);
      }
    }
    expect(bad).toEqual([]);
  });
}

// Titles inside the day boxes (wide windows) are on one line, as on iPad: one that does not fit
// must end in "…", never be cut mid-letter ("Yalda nigh" once), and no line may be cut off at the
// bottom of its box. Every month of a year, at every width, both languages.
for (const lang of ['fa', 'en'] as const) {
  test(`day box titles end in an ellipsis, never cut, ${lang}`, async ({ page }, info) => {
    test.skip(info.project.name !== 'desktop', 'the widths are set here, so one run is enough');
    test.setTimeout(180_000);
    await page.clock.setFixedTime(TODAY);
    const prefs = lang === 'en' ? { lang: 'en', cal: 'gregorian', week: 1 } : { lang: 'fa' };
    await page.addInitScript(([k, p]) => {
      localStorage.setItem(k, JSON.stringify({ v: 2, prefs: JSON.parse(p) }));
      localStorage.setItem('gahshomar.webapp.tour', 'done');
    }, [KEY, JSON.stringify(prefs)]);
    await page.setViewportSize({ width: 1600, height: 1000 });
    await page.goto('./');
    await expect(page.locator('#grid .day.today')).toHaveCount(1);
    await page.evaluate(() => document.fonts.ready);
    const bad = new Set<string>();
    let seen = 0, shortened = 0;
    for (const w of WIDTHS) {
      await page.setViewportSize({ width: w, height: 1000 });
      for (let m = 0; m < 12; m++) {
        const r = await page.evaluate(() => {
          const out: string[] = [];
          let short = 0;
          const labs = [...document.querySelectorAll<HTMLElement>('#grid .lab')];
          for (const el of labs) {
            const cs = getComputedStyle(el);
            const a = el.getBoundingClientRect(), c = el.closest('.day')!.getBoundingClientRect();
            if (el.scrollWidth > el.clientWidth + 1) {
              short++;
              // the browser draws "…" only on a block line that clips with text-overflow: ellipsis
              if (cs.display !== 'block' || cs.textOverflow !== 'ellipsis' || cs.whiteSpace !== 'nowrap' || cs.overflowX !== 'hidden') out.push('cut without …: ' + el.textContent);
              if (el.title !== el.textContent) out.push('no full title on hover: ' + el.textContent);
            }
            if (a.bottom > c.bottom + 1 || a.right > c.right + 1 || a.left < c.left - 1) out.push('outside its day box: ' + el.textContent);
          }
          return { out, n: labs.length, short };
        });
        seen += r.n; shortened += r.short;
        for (const t of r.out) bad.add(`${w}px: ${t}`);
        await page.getByLabel('Next month').click();
      }
      for (let m = 0; m < 12; m++) await page.getByLabel('Previous month').click();
    }
    expect(seen, 'titles were shown in the day boxes').toBeGreaterThan(0);
    expect(shortened, 'some titles were too long for their box (so the check ran)').toBeGreaterThan(0);
    expect([...bad]).toEqual([]);
  });
}
