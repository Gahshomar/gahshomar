// Builds the Android adaptive icon layers from the Gahshomar icon (data/icons), the same
// artwork as the web app's icons (web/icons/build.mjs): orange band, light page, handwriting.
// Run: `node android/icons/build.mjs` (needs Playwright's Chromium). Writes 432 px layers
// (108 dp at xxxhdpi) into app/src/main/res/mipmap-xxxhdpi and wear/src/main/res/mipmap-xxxhdpi.
// Android cuts the shape itself; only the middle 72 dp of the 108 dp layers is ever visible.
// Also writes the store icon and feature graphic into fastlane/metadata/android/en-US/images.
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { createRequire } from 'node:module';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const here = new URL('.', import.meta.url);
const src = readFileSync(new URL('../../data/icons/hicolor/scalable/apps/org.gahshomar.Gahshomar.svg', here), 'utf8');
const layer = src.match(/<g[^>]*id="layer6"[\s\S]*?<g[^>]*id="layer5"/)[0].replace(/<g[^>]*id="layer5"$/, '');
const ink = { x: 19, y: 88.81, w: 218, h: 128.88 };

// In the 108-unit layer, the visible square is 18..90.
const V0 = 18, V = 72, head = V0 + V * (58 / 256);
const pageMid = head + (V0 + V - head) / 2;
const background = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 108 108">
  <defs>
    <linearGradient id="h" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#df651b"/><stop offset="1" stop-color="#df7e1b"/></linearGradient>
    <linearGradient id="p" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#f1f1f1"/><stop offset="1" stop-color="#dcdcdc"/></linearGradient>
  </defs>
  <rect width="108" height="108" fill="url(#p)"/><rect width="108" height="${head}" fill="url(#h)"/>
  <rect y="${head}" width="108" height="0.4" fill="#000" opacity="0.12"/></svg>`;
function writing(width, cy) {
  const s = width / ink.w;
  const tx = 54 - (ink.x + ink.w / 2) * s, ty = cy - (ink.y + ink.h / 2) * s;
  return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 108 108"><g transform="translate(${tx} ${ty}) scale(${s})"><g transform="translate(0,-44)">${layer}</g></g></svg>`;
}
const foreground = writing(V * 0.7, pageMid);
// Themed icons (Android 13+) use only the alpha of this layer: the handwriting, centred.
const monochrome = writing(V * 0.75, 54);

const browser = await chromium.launch();
const page = await browser.newPage({ viewport: { width: 432, height: 432 } });
async function png(svg) {
  await page.setContent(`<style>html,body{margin:0;background:transparent}</style><img src="data:image/svg+xml;base64,${Buffer.from(svg).toString('base64')}" width="432" height="432" style="display:block">`);
  await page.waitForFunction(() => document.images[0].complete);
  return page.screenshot({ omitBackground: true, type: 'png' });
}
const out = { ic_launcher_background: background, ic_launcher_foreground: foreground, ic_launcher_monochrome: monochrome };
for (const app of ['app', 'wear']) {
  const dir = new URL(`../${app}/src/main/res/mipmap-xxxhdpi/`, here);
  mkdirSync(dir, { recursive: true });
  for (const [name, svg] of Object.entries(out)) writeFileSync(new URL(name + '.png', dir), await png(svg));
}

// Store listing art (fastlane/metadata/android, read by Google Play and F-Droid): the 512 px icon
// is the visible square of the layers (Play rounds the corners itself); the 1024x500 feature
// graphic is the same page, band and handwriting, made wide.
const inner = (svg) => svg.replace(/^<svg[^>]*>/, '').replace(/<\/svg>$/, '');
const icon = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${V0} ${V0} ${V} ${V}">${inner(background)}${inner(foreground)}</svg>`;
const fw = 108 * 1024 / 500;
const feature = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${fw} 108" preserveAspectRatio="none">
  <svg x="0" y="0" width="${fw}" height="108" viewBox="0 0 108 108" preserveAspectRatio="none">${inner(background)}</svg>
  <svg x="${(fw - 108) / 2}" y="0" width="108" height="108" viewBox="0 0 108 108">${inner(writing(V * 0.95, pageMid + 4))}</svg></svg>`;
async function shot(svg, w, h) {
  await page.setViewportSize({ width: w, height: h });
  await page.setContent(`<style>html,body{margin:0}</style><img src="data:image/svg+xml;base64,${Buffer.from(svg).toString('base64')}" width="${w}" height="${h}" style="display:block">`);
  await page.waitForFunction(() => document.images[0].complete);
  return page.screenshot({ type: 'png' });
}
const store = new URL('../../fastlane/metadata/android/en-US/images/', here);
mkdirSync(store, { recursive: true });
writeFileSync(new URL('icon.png', store), await shot(icon, 512, 512));
writeFileSync(new URL('featureGraphic.png', store), await shot(feature, 1024, 500));
await browser.close();
console.log('icons written');
