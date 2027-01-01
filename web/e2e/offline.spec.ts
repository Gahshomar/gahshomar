// The app without a connection, and a new version arriving.
//
// The build writes a service worker (sw.js, by Workbox through vite-plugin-pwa, see
// vite.config.ts) that keeps every file the app starts with. These tests visit once, cut the
// connection and use the app; and they serve a second, different build from the same address to
// see it take over by itself. They wait for the worker's own states, never for a time to pass.
import { expect, test, type BrowserContext, type Page } from '@playwright/test';
import { execFileSync } from 'node:child_process';
import { readdirSync, readFileSync } from 'node:fs';
import { createServer } from 'node:http';
import type { AddressInfo } from 'node:net';
import { extname, join } from 'node:path';

const live = process.env.E2E_BASE_URL;
const APP = live || 'http://localhost:4173/';
// The website with the app under /app/ (site/tools/preview.py); on the live site it is the folder above.
const SITE = live ? new URL('../', live).href : 'http://localhost:4174/';

const TODAY = new Date('2026-12-18T10:00:00');

// Resolves when the worker has stored the app's files (it only becomes active after that) and serves this page.
const controlled = (page: Page) => page.evaluate(async () => {
  await navigator.serviceWorker.ready;
  if (!navigator.serviceWorker.controller) await new Promise((r) => navigator.serviceWorker.addEventListener('controllerchange', r, { once: true }));
});

// A browser that has been here before, in Persian, on a fixed day.
async function prepare(page: Page) {
  await page.clock.setFixedTime(TODAY);
  await page.addInitScript(() => {
    if (sessionStorage.getItem('seeded')) return;
    localStorage.setItem('gahshomar.webapp.v1', JSON.stringify({ v: 2, events: [], prefs: { lang: 'fa' } }));
    localStorage.setItem('gahshomar.webapp.tour', 'done');
    sessionStorage.setItem('seeded', '1');
  });
}

// Everything that goes wrong from here on: a request that fails or is answered with an error, and errors in the page.
function watch(page: Page) {
  const wrong: string[] = [];
  page.on('requestfailed', (r) => wrong.push(`failed: ${r.url()} ${r.failure()?.errorText}`));
  page.on('response', (r) => { if (r.status() >= 400) wrong.push(`${r.status()}: ${r.url()}`); });
  page.on('pageerror', (e) => wrong.push(e.message));
  page.on('console', (m) => { if (m.type() === 'error') wrong.push(m.text()); });
  return wrong;
}

// Cut the connection, and make sure it is cut for the worker too: a file it does not hold cannot be had.
async function goOffline(context: BrowserContext, page: Page) {
  await context.setOffline(true);
  expect(await page.evaluate(() => fetch('./sw.js?really-offline', { cache: 'no-store' }).then(() => 'answered', () => 'no connection'))).toBe('no connection');
}

async function expectTitle(page: Page, month: string, year: string) {
  await expect(page.locator('#mBtn')).toHaveText(month);
  await expect(page.locator('#yBtn')).toHaveText(year);
}

// Reload without a connection and use the app: the month, another month, a day, a new event, the other language.
async function useOffline(page: Page) {
  const wrong = watch(page);
  const res = await page.reload();
  expect(res!.fromServiceWorker(), 'the page comes from the worker').toBe(true);
  // The month and the date are drawn from what the WebAssembly core answers.
  await expect(page.locator('h1')).toHaveText('گاه‌شمار');
  await expectTitle(page, 'آذر', '۱۴۰۵');
  await expect(page.locator('#big')).toContainText('۲۷ آذر ۱۴۰۵');
  await expect(page.locator('#grid .day.sel')).toHaveAttribute('data-d', '2026-12-18');

  await page.locator('#nextBtn').click();
  await expectTitle(page, 'دی', '۱۴۰۵');
  await page.locator('#grid [data-d="2026-12-25"]').click();
  await expect(page.locator('#big')).toContainText('۴ دی ۱۴۰۵');

  await page.locator('#newBtn').click();
  const dlg = page.locator('dialog[open]');
  await dlg.locator('#eT').fill('Offline event');
  await dlg.getByRole('button', { name: 'ذخیره', exact: true }).click();
  await expect(page.locator('dialog[open]')).toHaveCount(0);
  await expect(page.locator('#evList .ur', { hasText: 'Offline event' })).toHaveCount(1);

  // English needs another font (Inter), which the page has not asked for until now.
  await page.locator('#menuBtn').click();
  await page.locator('.pop button[lang=en]').click();
  await expect(page.locator('html')).toHaveAttribute('dir', 'ltr');
  await expect(page.locator('h1')).toHaveText('Gahshomar');
  await expect(page.locator('#big')).toContainText('4 Dey 1405');
  await expect.poll(() => page.evaluate(() => [...document.fonts].some((f) => f.family.includes('Inter') && f.status === 'loaded'))).toBe(true);

  // What was saved and picked is still there the next time, still without a connection.
  await page.reload();
  await expect(page.locator('h1')).toHaveText('Gahshomar');
  await page.locator('#nextBtn').click();
  await page.locator('#grid [data-d="2026-12-25"]').click();
  await expect(page.locator('#evList .ur', { hasText: 'Offline event' })).toHaveCount(1);
  expect(wrong).toEqual([]);
}

test('opens and works without a connection after one visit', async ({ page, context }) => {
  await prepare(page);
  await page.goto(APP);
  await expect(page.locator('h1')).toHaveText('گاه‌شمار');
  await controlled(page);
  await goOffline(context, page);
  await useOffline(page);
});

test('works offline in its folder of the website, and leaves the other pages alone', async ({ page, context }) => {
  await prepare(page);
  const app = SITE + 'app/';
  await page.goto(app);
  await expect(page.locator('h1')).toHaveText('گاه‌شمار');
  await controlled(page);
  // The worker serves the app's folder and nothing above it.
  expect(await page.evaluate(() => navigator.serviceWorker.ready.then((r) => r.scope))).toBe(app);
  await goOffline(context, page);
  await useOffline(page);

  // The website's own pages are not the worker's: without a connection they do not open as the app…
  await expect(page.goto(SITE)).rejects.toThrow();
  await expect(page.goto(SITE + 'support/')).rejects.toThrow();
  // …and with one they are themselves, with no worker.
  await context.setOffline(false);
  for (const path of ['support/', '']) {
    const res = await page.goto(SITE + path);
    expect(res!.fromServiceWorker()).toBe(false);
    await expect(page.locator('#root')).toHaveCount(0);
    expect(await page.evaluate(() => navigator.serviceWorker.controller)).toBeNull();
  }
  await expect(page.locator('.today')).toBeVisible(); // the front page's date line
});

const TYPES: Record<string, string> = {
  '.html': 'text/html; charset=utf-8', '.js': 'text/javascript', '.css': 'text/css', '.wasm': 'application/wasm', '.woff2': 'font/woff2',
  '.png': 'image/png', '.svg': 'image/svg+xml', '.ico': 'image/x-icon', '.webmanifest': 'application/manifest+json',
};

test('a new version takes over by itself, and is what opens next, also offline', async ({ page, context }, info) => {
  test.skip(!!live, 'needs two builds of the app served from one address; a deployed site has one');
  test.skip(info.project.name !== 'desktop', 'same code path as desktop');
  test.setTimeout(60_000);

  // Two real builds that differ in the app's script (update-build.config.ts).
  const builds = ['1', '2'].map((mark) => {
    const dir = info.outputPath('build' + mark);
    execFileSync(process.execPath, ['node_modules/vite/bin/vite.js', 'build', '--config', 'e2e/update-build.config.ts', '--outDir', dir, '--emptyOutDir', '--logLevel', 'warn'],
      { env: { ...process.env, E2E_BUILD_MARK: mark }, stdio: 'inherit' });
    return { dir, script: readdirSync(join(dir, 'assets')).find((f) => /^index-.*\.js$/.test(f))! };
  });
  expect(builds[0].script).not.toBe(builds[1].script);

  // A plain file server like GitHub Pages: the app in /app/, every file may be kept for ten
  // minutes, no header of our own. `served` is the build it has; changing it is a deploy.
  let served = builds[0].dir;
  const server = createServer((req, res) => {
    const path = new URL(req.url!, 'http://x').pathname;
    const file = path.startsWith('/app/') && !path.includes('..') ? join(served, path.slice(5) || 'index.html') : '';
    try {
      const body = readFileSync(file);
      res.writeHead(200, { 'Content-Type': TYPES[extname(file)] ?? 'application/octet-stream', 'Cache-Control': 'max-age=600' }).end(body);
    } catch {
      res.writeHead(404).end('not found');
    }
  });
  await new Promise<void>((r) => server.listen(0, '127.0.0.1', r));
  const url = `http://127.0.0.1:${(server.address() as AddressInfo).port}/app/`;
  const build = () => page.evaluate(() => (globalThis as { __e2eBuild?: string }).__e2eBuild);
  const kept = () => page.evaluate(async () => {
    const urls: string[] = [];
    for (const name of await caches.keys()) for (const r of await (await caches.open(name)).keys()) urls.push(r.url);
    return urls;
  });

  try {
    await prepare(page);
    // Counts the times the page is loaded, and notes when another worker takes the page over.
    await page.addInitScript(() => {
      sessionStorage.setItem('loads', String(+(sessionStorage.getItem('loads') ?? 0) + 1));
      const w = window as { __taken?: Promise<unknown> };
      w.__taken = new Promise((r) => navigator.serviceWorker.addEventListener('controllerchange', r, { once: true }));
    });
    const loads = () => page.evaluate(() => +sessionStorage.getItem('loads')!);
    const wrong = watch(page);

    // The first visit: build 1, kept for later.
    await page.goto(url);
    await expect(page.locator('h1')).toHaveText('گاه‌شمار');
    await controlled(page);
    expect(await build()).toBe('1');
    expect(await kept()).toContain(url + 'assets/' + builds[0].script);

    // A deploy. The next visit, with a connection, still opens what is kept (build 1), and the
    // person starts typing an event.
    served = builds[1].dir;
    await page.reload();
    expect(await build()).toBe('1');
    await page.locator('#grid [data-d="2026-12-25"]').click();
    await page.locator('#newBtn').click();
    const dlg = page.locator('dialog[open]');
    await dlg.locator('#eT').fill('Half typed');
    // Meanwhile the browser finds the new worker, which fetches build 2 and takes over: nobody
    // clicked anything. The page is not loaded again and nothing is asked: the editor is as it was.
    await page.evaluate(() => (window as { __taken?: Promise<unknown> }).__taken);
    expect(await kept()).toContain(url + 'assets/' + builds[1].script);
    expect(await loads()).toBe(2);
    expect(await build()).toBe('1');
    await expect(page.locator('dialog[open]')).toHaveCount(1);
    await expect(dlg.locator('#eT')).toHaveValue('Half typed');
    await dlg.getByRole('button', { name: 'ذخیره', exact: true }).click();
    await expect(page.locator('#evList .ur', { hasText: 'Half typed' })).toHaveCount(1);
    expect(await loads()).toBe(2);

    // The next opening is build 2, and build 1's script is no longer kept.
    await page.reload();
    await expect(page.locator('h1')).toHaveText('گاه‌شمار');
    expect(await build()).toBe('2');
    await expect.poll(kept).not.toContain(url + 'assets/' + builds[0].script);

    // Without a connection (and without the server) it is still build 2, with the event.
    await context.setOffline(true);
    await new Promise((r) => { server.close(r); server.closeAllConnections(); });
    const res = await page.reload();
    expect(res!.fromServiceWorker()).toBe(true);
    expect(await build()).toBe('2');
    await expect(page.locator('#big')).toContainText('۲۷ آذر ۱۴۰۵');
    await page.locator('#grid [data-d="2026-12-25"]').click();
    await expect(page.locator('#evList .ur', { hasText: 'Half typed' })).toHaveCount(1);
    expect(wrong).toEqual([]);
  } finally {
    server.close();
    server.closeAllConnections();
  }
});
