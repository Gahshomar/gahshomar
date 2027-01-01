// Every window width from a small phone to a wide desktop, in both languages: no control may
// sit on top of another, spill out of the window, or have text that does not fit it, and the
// page and the pinned dates may not scroll sideways. Screenshots only cover a few sizes; this
// covers the sizes in between (a tablet at 800 px once drew the month, year and arrows on top
// of each other).
import { expect, test, type Page } from '@playwright/test';

const TODAY = new Date('2026-12-18T10:00:00');
const KEY = 'gahshomar.webapp.v1';
const WIDTHS = [...Array.from({ length: 33 }, (_, i) => 320 + i * 40), 599, 641, 719, 740, 1360, 1366, 1440, 1536, 1680, 1920]; // 320 … 1600, both sides of the one-column edge (720), the 3-pane edge, common laptops, 1920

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

// Two pinned dates, and the first visit's one, with its line about pinning another.
for (const pins of [['2026-12-18', '2027-03-21'], ['2026-12-18']]) for (const [lang, cals] of [['fa', ['شمسی', 'میلادی']], ['en', ['Persian', 'Gregorian']]] as const) {
  test(`everything fits at every width, ${lang}, ${pins.length} pinned`, async ({ page }, info) => {
    test.skip(info.project.name !== 'desktop', 'the widths are set here, so one run is enough');
    test.setTimeout(120_000);
    await page.clock.setFixedTime(TODAY);
    const prefs = lang === 'en' ? { lang: 'en', cal: 'gregorian', week: 1 } : { lang: 'fa' };
    await page.addInitScript(([k, r]) => {
      localStorage.setItem(k, r);
      localStorage.setItem('gahshomar.webapp.tour', 'done');
    }, [KEY, JSON.stringify({ v: 2, prefs, pins })]);
    await page.setViewportSize({ width: 1600, height: 1000 });
    await page.goto('./');
    await expect(page.locator('#grid .day.today')).toHaveCount(1);
    await page.evaluate(() => document.fonts.ready);
    const bad: string[] = [];
    for (const w of WIDTHS) {
      await page.setViewportSize({ width: w, height: 1000 });
      // The layout follows the width a moment later: measure when the phone's tabs have come or gone.
      await expect(page.locator('#tabs')).toHaveCount(w < 720 ? 1 : 0);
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

// Under 720 px there is one column, in the middle and at most 640 px wide; from 720 px two.
test('one column of at most 640 px under 720 px', async ({ page }, info) => {
  test.skip(info.project.name !== 'desktop', 'the widths are set here, so one run is enough');
  await page.addInitScript(() => localStorage.setItem('gahshomar.webapp.tour', 'done'));
  await page.goto('./');
  for (const w of [600, 680, 719]) {
    await page.setViewportSize({ width: w, height: 1000 });
    await expect(page.locator('main.narrow')).toHaveCount(1);
    const r = (await page.locator('#left .ctrl').boundingBox())!;
    expect(r.width).toBeCloseTo(Math.min(w, 640), 0);
    expect(r.x).toBeCloseTo((w - r.width) / 2, 0);
  }
  await page.setViewportSize({ width: 720, height: 1000 });
  await expect(page.locator('main.wide #conv')).toBeVisible();
  expect((await page.locator('main.wide #conv').boundingBox())!.width).toBeCloseTo(300, 0);
  // both columns are at their narrowest there, so the line between them does not move
  await expect(page.locator('#sideHandle')).not.toHaveAttribute('role');
  await page.setViewportSize({ width: 800, height: 1000 });
  await expect(page.locator('#sideHandle')).toHaveAttribute('role', 'separator');
});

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
        await page.locator('#nextBtn').click();
      }
      for (let m = 0; m < 12; m++) await page.locator('#prevBtn').click();
    }
    expect(seen, 'titles were shown in the day boxes').toBeGreaterThan(0);
    expect(shortened, 'some titles were too long for their box (so the check ran)').toBeGreaterThan(0);
    expect([...bad]).toEqual([]);
  });
}

// Event names in the pinned dates wrap at every width, never shortened with "…"; the row grows,
// and dragging still lands where it was dropped when the rows differ in height.
for (const lang of ['fa', 'en'] as const) {
  test(`long names wrap in the pinned dates, ${lang}`, async ({ page }, info) => {
    test.skip(info.project.name !== 'desktop', 'the widths are set here, so one run is enough');
    test.setTimeout(120_000);
    await page.clock.setFixedTime(TODAY);
    const prefs = lang === 'en' ? { lang: 'en', cal: 'gregorian', week: 1 } : { lang: 'fa' };
    const title = lang === 'en' ? "Baba Bozorg and Maman Bozorg's wedding anniversary, dinner at their home" : 'سالگرد ازدواج پدربزرگ و مادربزرگ، شام در خانهٔ آن‌ها همراه با همهٔ خانواده';
    const pins = ['2026-12-19', '2026-12-21', '2027-03-21'];
    await page.addInitScript(([k, r]) => {
      localStorage.setItem(k, r);
      localStorage.setItem('gahshomar.webapp.tour', 'done');
    }, [KEY, JSON.stringify({ v: 2, prefs, pins, events: [{ id: 'long', title, cal: 'persian', m: 9, d: 28, y: null, alarm: 1, note: '' }] })]);
    await page.setViewportSize({ width: 1600, height: 1000 });
    await page.goto('./');
    const rows = page.locator('#pins tbody tr');
    const bad: string[] = [];
    for (const w of WIDTHS) {
      await page.setViewportSize({ width: w, height: 1000 });
      await page.evaluate(() => new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r))));
      const tab = page.locator('#pinsTab'), phone = await tab.isVisible();
      if (phone) await tab.click();
      await expect(rows).toHaveCount(3);
      for (const p of await page.evaluate((title) => {
        const out: string[] = [], td = document.querySelector<HTMLElement>('#pins tbody td.d')!, tr = td.closest('tr')!;
        const range = document.createRange(); range.selectNodeContents(td);
        const text = range.getBoundingClientRect(), cell = td.getBoundingClientRect(), row = tr.getBoundingClientRect(), card = document.querySelector('#pins .card')!;
        if (!td.innerText.includes(title)) out.push('the name is not there');
        if (text.left < cell.left - 1 || text.right > cell.right + 1 || text.bottom > row.bottom + 1 || text.top < row.top - 1) out.push('the name is cut off');
        if (card.scrollWidth > card.clientWidth + 1) out.push('the pinned dates scroll sideways');
        // both dates of every row too, beside the days from the row before
        for (const d of document.querySelectorAll('#pins td.f, #pins td.o')) if (d.scrollWidth > d.clientWidth + 1) out.push('a date is cut off: ' + d.textContent);
        return out;
      }, title)) bad.push(`${w}px: ${p}`);
      if (phone) await page.locator('#calTab').click();
    }
    expect(bad).toEqual([]);

    // at 800 px the rows are a list and the first one is taller
    await page.setViewportSize({ width: 800, height: 1000 });
    await expect(page.locator('#pins')).toHaveClass(/plist/);
    const h = async (i: number) => (await rows.nth(i).boundingBox())!;
    // (the page has settled into the new width once the first row is the taller one)
    await expect.poll(async () => { const a = await rows.nth(0).boundingBox(), b = await rows.nth(1).boundingBox(); return a && b ? a.height - b.height : 0; }).toBeGreaterThan(0);
    const grip = (await rows.first().locator('td.g').boundingBox())!;
    const x = grip.x + grip.width / 2, y = grip.y + grip.height / 2;
    await page.mouse.move(x, y);
    await page.mouse.down();
    await page.mouse.move(x, y + (await h(1)).height, { steps: 10 }); // one row down
    await page.mouse.up();
    await expect(rows.nth(1)).toHaveAttribute('data-go', pins[0]);
    await expect(rows.first()).toHaveAttribute('data-go', pins[1]);
    await expect(page.locator('body')).not.toHaveClass(/dragging/);
    const top = (await rows.nth(1).locator('td.g').boundingBox())!;
    await page.mouse.move(x, top.y + top.height / 2);
    await page.mouse.down();
    await page.mouse.move(x, top.y + top.height / 2 - (await h(0)).height, { steps: 10 }); // and back
    await page.mouse.up();
    await expect(rows.first()).toHaveAttribute('data-go', pins[0]);
  });
}

// The month grid, in the main view and in the event editor: all names have one text size and room in
// their buttons, and all buttons are equal, also with the longest name chosen, which is drawn bold
// (Amir: "Ordibehesht" was smaller on the iPhone; here it ran into "Khordad" in a narrow editor).
for (const prefs of [
  { lang: 'en', cal: 'persian' }, { lang: 'en', cal: 'gregorian' }, { lang: 'en', cal: 'persian', names: 'afghan' },
  { lang: 'fa', cal: 'persian' }, { lang: 'fa', cal: 'gregorian' }, { lang: 'fa', cal: 'persian', names: 'afghan' },
]) {
  const tag = Object.values(prefs).join('-');
  test(`month names fit their buttons, ${tag}`, async ({ page }, info) => {
    test.skip(info.project.name !== 'desktop', 'the widths are set here, so one run is enough');
    await page.clock.setFixedTime(TODAY);
    await page.addInitScript(([k, p]) => {
      localStorage.setItem(k, JSON.stringify({ v: 2, prefs: JSON.parse(p) }));
      localStorage.setItem('gahshomar.webapp.tour', 'done');
    }, [KEY, JSON.stringify(prefs)]);
    await page.goto('./');
    await expect(page.locator('#grid .day.today')).toHaveCount(1);
    const bad: string[] = [];
    const check = async (where: string) => {
      const months = page.locator('.dpop [role=option]');
      await expect(months).toHaveCount(12);
      bad.push(...(await months.evaluateAll((all, where) => {
        const out: string[] = [];
        const b0 = all[0].getBoundingClientRect();
        for (const b of all) {
          const r = b.getBoundingClientRect(), text = document.createRange();
          text.selectNodeContents(b);
          const w = text.getBoundingClientRect().width;
          if (w > r.width) out.push(`${where}: ${b.textContent} is ${w.toFixed(1)} px in a button of ${r.width.toFixed(1)}`);
          if (Math.abs(r.width - b0.width) > 0.5 || Math.abs(r.height - b0.height) > 0.5) out.push(`${where}: the button ${b.textContent} has a size of its own`);
          if (r.left < 0 || r.right > document.documentElement.clientWidth) out.push(`${where}: ${b.textContent} is outside the window`);
          if (getComputedStyle(b).fontSize !== getComputedStyle(all[0]).fontSize) out.push(`${where}: ${b.textContent} has a text size of its own`);
        }
        return out;
      }, where)));
    };
    const longest = prefs.cal === 'gregorian' ? 8 : 1; // September, Ordibehesht
    for (const w of [320, 340, 360, 375, 430, 800, 1400]) {
      await page.setViewportSize({ width: w, height: 1000 });
      await page.locator('#mBtn').click();
      await page.locator('.dpop [role=option]').nth(longest).click();
      await page.locator('#mBtn').click();
      await check(`${w} px`);
      await page.keyboard.press('Escape');
      await page.locator('#newBtn').click();
      await page.locator('#eM').click();
      await page.locator('.dpop [role=option]').nth(1).click();
      await page.locator('#eM').click();
      await check(`${w} px, event editor`);
      // the month's own button in the date row: its name does not reach the arrow
      const over = await page.locator('#eM').evaluate((b) => {
        const text = document.createRange();
        text.selectNodeContents(b.querySelector('span')!);
        const t = text.getBoundingClientRect(), a = b.querySelector('svg')!.getBoundingClientRect();
        return Math.min(t.right, a.right) - Math.max(t.left, a.left);
      });
      if (over > 0) bad.push(`${w} px, event editor: the month reaches ${over.toFixed(1)} px into its arrow`);
      await page.keyboard.press('Escape');
      await page.keyboard.press('Escape');
      await expect(page.locator('dialog[open]')).toHaveCount(0);
    }
    expect(bad).toEqual([]);
  });
}
