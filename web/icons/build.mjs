// Builds the app icons in web/public from the Gahshomar icon (data/icons).
// Run from web/: `node icons/build.mjs`. Needs Playwright's Chromium (a dev dependency).
//
// - favicon.ico, icon.svg, icon-192.png, icon-512.png: the icon as it is (rounded tile on
//   a transparent background), for browser tabs and desktop installs.
// - apple-touch-icon.png and icon-maskable-512.png: full-bleed and opaque, with no rounded
//   corners or margin of their own. iOS and Android cut the shape themselves; a tile with its
//   own margin ends up inset on a white square (Amir, 2026-12-18).
import { readFileSync, writeFileSync } from 'node:fs';
import { chromium } from '@playwright/test';

const here = new URL('.', import.meta.url);
const pub = new URL('../public/', here);
const src = readFileSync(new URL('../../data/icons/hicolor/scalable/apps/org.gahshomar.Gahshomar.svg', here), 'utf8');

// The handwriting is layer6 of the source; its box in the 256 grid (measured in Chromium).
const layer = src.match(/<g[^>]*id="layer6"[\s\S]*?<g[^>]*id="layer5"/)[0].replace(/<g[^>]*id="layer5"$/, '');
const ink = { x: 19, y: 88.81, w: 218, h: 128.88 };

// A full-bleed tile in the source's colours: orange header band, light grey page.
// `width` is how much of the tile the handwriting spans; it is centred on the page area.
export function fullBleed(width, head = 58) {
  const s = (256 * width) / ink.w;
  const cx = 128, cy = head + (256 - head) / 2;
  const tx = cx - (ink.x + ink.w / 2) * s, ty = cy - (ink.y + ink.h / 2) * s;
  return `<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">
  <defs>
    <linearGradient id="head" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#df651b"/><stop offset="1" stop-color="#df7e1b"/></linearGradient>
    <linearGradient id="page" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#f1f1f1"/><stop offset="1" stop-color="#dcdcdc"/></linearGradient>
  </defs>
  <rect width="256" height="256" fill="url(#page)"/>
  <rect width="256" height="${head}" fill="url(#head)"/>
  <rect y="${head}" width="256" height="1" fill="#000" opacity="0.12"/>
  <g transform="translate(${tx.toFixed(3)} ${ty.toFixed(3)}) scale(${s.toFixed(5)})"><g transform="translate(0,-44)">${layer}</g></g>
</svg>
`;
}

const touch = fullBleed(0.72); // iOS: comfortable margin inside Apple's rounded mask
const maskable = fullBleed(0.6, 84); // Android: handwriting inside the 80% safe circle, band visible in a circle
writeFileSync(new URL('icon-full.svg', pub), touch);
writeFileSync(new URL('icon.svg', pub), src);

const browser = await chromium.launch();
const page = await browser.newPage();
async function png(svg, size, opaque) {
  await page.setViewportSize({ width: size, height: size });
  await page.setContent(`<style>html,body{margin:0;background:${opaque ? '#fff' : 'transparent'}}</style>
    <img src="data:image/svg+xml;base64,${Buffer.from(svg).toString('base64')}" width="${size}" height="${size}" style="display:block">`);
  await page.waitForFunction(() => document.images[0].complete);
  return page.screenshot({ omitBackground: !opaque, type: 'png' });
}
writeFileSync(new URL('apple-touch-icon.png', pub), await png(touch, 180, true));
writeFileSync(new URL('icon-maskable-512.png', pub), await png(maskable, 512, true));
writeFileSync(new URL('icon-192.png', pub), await png(src, 192, false));
writeFileSync(new URL('icon-512.png', pub), await png(src, 512, false));
await browser.close();
console.log('icons written to', pub.pathname);
