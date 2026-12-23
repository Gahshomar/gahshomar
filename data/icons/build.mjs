// Draws the Gahshomar icon and writes every app's copy of it: `node data/icons/build.mjs`
// (needs Playwright's Chromium). This file is the only source; never edit an icon by hand.
//
// The icon is an ibex as on the painted beakers of Susa. Its horn is the Persian year, clockwise
// from 1 Farvardin at the top (red). The ring inside is the Gregorian year; 1 January (blue)
// comes 79 days, 78 degrees, before the top. Licence: LICENSE in this folder.
//
// Everything is drawn on a 100 x 100 square with plain paths and one gradient, which every SVG
// renderer in use (Qt, GTK, browsers, Connect IQ) can show.
import { mkdirSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';

const { chromium } = createRequire(import.meta.url)('playwright');
const root = new URL('../../', import.meta.url);
const ID = 'org.gahshomar.Gahshomar';

// ---- Drawing ----------------------------------------------------------------------------
const FULL = { ink: '#3A1712', nowruz: '#D9481C', ring: '#9A5B3A', january: '#1F5FC4', bg: ['#F7DDB8', '#E9B27C'] };
const DARK = { ink: '#F2B98A', nowruz: '#FF7A45', ring: '#A8703F', january: '#6BB1FF', bg: ['#313131', '#141414'] };
// iOS colours the tinted icon itself, from its greys.
const TINTED = { ink: '#A8A8A8', nowruz: '#FFFFFF', ring: '#8A8A8A', january: '#FFFFFF', bg: DARK.bg };
// One colour: the two New Years are solid, the rest of the horn and the ring see-through.
const mono = (color, soft = 0.6) => ({ ink: color, nowruz: color, ring: color, january: color, soft });

const X = 55, Y = 36, HORN = 27; // the horn's centre and outer radius
const JANUARY = (-79 / 365) * 360;
const num = (v) => +v.toFixed(2);
const at = (r, deg) => `${num(X + r * Math.sin((deg * Math.PI) / 180))} ${num(Y - r * Math.cos((deg * Math.PI) / 180))}`;

// A band from one angle to another, clockwise from the top, between two radii (functions of the angle).
function band(outer, inner, from, to) {
  const n = Math.ceil((to - from) / 3), out = [], back = [];
  for (let k = 0; k <= n; k++) {
    const a = from + ((to - from) * k) / n;
    out.push(at(outer(a), a));
    back.unshift(at(inner(a), a));
  }
  return `M${out.join('L')}L${back.join('L')}Z`;
}
// The horn leaves the head at 210 degrees and thins all the way round to its tip at 206.
function horn(from, to, small) {
  const [thick, thin] = small ? [11.5, 4.2] : [10.5, 3];
  const width = (a) => { const t = (((a - 210 + 720) % 360) / 360); return thick * (1 - t) + thin * t; };
  // Just before 360, so that the last point of a piece ending at the top isn't taken for its start.
  return band(() => HORN, (a) => HORN - width(Math.min(a, to - 0.01)), from, to);
}
const ring = (r, w, from, to) => band(() => r + w / 2, () => r - w / 2, from, to);
const BODY = 'M48 50.5C44 50 39 52 35 55.5L20.5 65.5C19 66.5 19.5 68.5 21.5 68.5L28.5 68L27.5 77L33 68.5C35 70.5 35.5 74 35.5 80L40 82C46 76 60 76 66 82L70 82C70.5 76 71.5 72.5 73 69.5L80.5 62.5L73.5 64C66 64 62 70 54.5 69.5C49 69 47.5 63 48.5 57Z';
// Drawn the same way round as the body, so that the overlap stays filled.
const leg = (x, w) => `M${x + w / 2} 77H${x - w / 2}V90.5C${x - w / 2} 91.5 ${num(x - w / 4)} 92 ${x} 92C${num(x + w / 4)} 92 ${x + w / 2} 91.5 ${x + w / 2} 90.5Z`;

// The parts as [colour name, path data]. `small` is the version for 32 px and less: two thicker
// legs instead of four, a thicker horn and wider New Year marks.
function parts(small) {
  const gap = small ? 17 : 13, r = small ? 10.5 : 12.5, w = small ? 5 : 4.2, j = gap * 1.4;
  const legs = small ? [leg(38, 5), leg(66, 5)] : [leg(37.2, 3), leg(43, 3), leg(62, 3), leg(68, 3)];
  return [
    ['ink', BODY + legs.join('')],
    ['horn', horn(212, 360 - gap, small)], ['horn', horn(gap, 206, small)],
    ['nowruz', horn(360 - gap + 4, 360, small) + horn(0, gap - 4, small)],
    ['ring', ring(r, w, JANUARY + j + 6, JANUARY + 360 - j - 6)],
    ['january', ring(r, w + 1.2, JANUARY - j, JANUARY + j)],
  ];
}
const art = (c, small) => parts(small).map(([part, d]) =>
  `<path fill="${c[part] ?? c.ink}"${c.soft && (part === 'horn' || part === 'ring') ? ` opacity="${c.soft}"` : ''} d="${d}"/>`).join('\n  ');

const gradient = (c, id = 'bg') => `<defs><linearGradient id="${id}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${c.bg[0]}"/><stop offset="1" stop-color="${c.bg[1]}"/></linearGradient></defs>`;
const wrap = (view, inside) => `<svg xmlns="http://www.w3.org/2000/svg" viewBox="${view}">\n  ${inside}\n</svg>\n`;
const scaled = (k, inside) => (k === 1 ? inside : `<g transform="translate(${num(50 - 50 * k)} ${num(50 - 50 * k)}) scale(${k})">${inside}</g>`);

// Edge to edge, for the systems that cut the shape themselves.
const full = (c, k = 1) => wrap('0 0 100 100', `${gradient(c)}\n  <rect width="100" height="100" fill="url(#bg)"/>\n  ${scaled(k, art(c))}`);
// A tile with its own rounded corners and a transparent margin (in units of 100).
function tile({ margin = 7, corner = 0.225, small = false, shadow = '', c = FULL } = {}) {
  const k = 100 / (100 - 2 * margin), o = num(-margin * k), side = num(100 * k);
  return wrap(`${o} ${o} ${side} ${side}`, `${gradient(c)}\n  ${shadow}<rect width="100" height="100" rx="${num(100 * corner)}" fill="url(#bg)"/>\n  ${art(c, small)}`);
}

// ---- Rendering --------------------------------------------------------------------------
const browser = await chromium.launch();
const page = await browser.newPage();
function write(path, data) {
  const file = new URL(path, root);
  mkdirSync(new URL('.', file), { recursive: true });
  writeFileSync(file, data);
}
async function render(svg, w, h = w, opaque = false) {
  await page.setViewportSize({ width: w, height: h });
  await page.setContent(`<style>html,body{margin:0;background:transparent}</style>
    <img src="data:image/svg+xml;base64,${Buffer.from(svg).toString('base64')}" width="${w}" height="${h}" style="display:block">`);
  await page.waitForFunction(() => document.images[0].complete);
  return page.screenshot({ omitBackground: !opaque, type: 'png' }); // opaque: no alpha channel, as Apple's stores want
}
// The tile at a pixel size: its edges sit on whole pixels, and small sizes get the simple drawing.
const tileAt = (px) => tile({ margin: (100 * (px < 24 ? 0 : px <= 32 ? 1 : Math.round(px * 0.07))) / px, small: px <= 32 });
// A Windows icon file holding PNGs.
async function ico(sizes) {
  const pngs = [];
  for (const s of sizes) pngs.push(await render(tileAt(s), s));
  const head = Buffer.alloc(6 + 16 * sizes.length);
  head.writeUInt16LE(1, 2);
  head.writeUInt16LE(sizes.length, 4);
  let offset = head.length;
  sizes.forEach((s, i) => {
    const e = 6 + 16 * i;
    head.writeUInt8(s % 256, e);
    head.writeUInt8(s % 256, e + 1);
    head.writeUInt16LE(1, e + 4);
    head.writeUInt16LE(32, e + 6);
    head.writeUInt32LE(pngs[i].length, e + 8);
    head.writeUInt32LE(offset, e + 12);
    offset += pngs[i].length;
  });
  return Buffer.concat([head, ...pngs]);
}

// ---- Linux ------------------------------------------------------------------------------
const icon = tile();
write(`data/icons/hicolor/scalable/apps/${ID}.svg`, icon);
for (const s of [16, 22, 24, 32, 48, 64, 96, 256]) write(`data/icons/hicolor/${s}x${s}/apps/${ID}.png`, await render(tileAt(s), s));
write(`data/icons/HighContrast/scalable/apps/${ID}.svg`, wrap('-8.14 -8.14 116.28 116.28',
  `<rect x="2" y="2" width="96" height="96" rx="21" fill="#fff" stroke="#000" stroke-width="4"/>\n  ${scaled(0.92, art(mono('#000', 0)))}`));

// ---- Apple ------------------------------------------------------------------------------
write('ios/Gahshomar/Assets.xcassets/AppIcon.appiconset/AppIcon.png', await render(full(FULL), 1024, 1024, true));
write('ios/Gahshomar/Assets.xcassets/AppIcon.appiconset/AppIcon-dark.png', await render(full(DARK), 1024, 1024, true));
write('ios/Gahshomar/Assets.xcassets/AppIcon.appiconset/AppIcon-tinted.png', await render(full(TINTED), 1024, 1024, true));
write('ios/GahshomarWatch/Assets.xcassets/AppIcon.appiconset/AppIcon.png', await render(full(FULL, 0.94), 1024, 1024, true)); // cut to a circle
// macOS doesn't cut or shade the icon: Apple's template has an 824 px tile on 1024 px, with a soft shadow.
const macShadow = '<filter id="s" x="-20%" y="-20%" width="140%" height="140%"><feGaussianBlur stdDeviation="1.4"/></filter><rect y="1.3" width="100" height="100" rx="22.5" opacity=".32" filter="url(#s)"/>\n  ';
for (const s of [16, 32, 128, 256, 512]) for (const x of [1, 2]) {
  const px = s * x;
  write(`ios/GahshomarMac/Assets.xcassets/AppIcon.appiconset/icon_${s}x${s}@${x}x.png`,
    await render(tile({ margin: (100 * Math.floor(px * 0.0977)) / px, small: px <= 32, shadow: px > 32 ? macShadow : '' }), px));
}

// ---- Android ----------------------------------------------------------------------------
// Adaptive layers are 108 dp; Android shows at most the middle 72 (18 to 90) and never cuts the
// middle circle of 66. The one-colour layer is for themed icons, which use only its alpha.
const layer = (inside) => wrap('-25 -25 150 150', inside);
const layers = {
  background: layer(`${gradient(FULL)}\n  <rect x="-25" y="-25" width="150" height="25.5" fill="${FULL.bg[0]}"/><rect x="-25" y="99.5" width="150" height="25.5" fill="${FULL.bg[1]}"/><rect x="-25" width="150" height="100" fill="url(#bg)"/>`),
  foreground: layer(scaled(0.94, art(FULL))),
  monochrome: layer(scaled(0.94, art(mono('#000')))),
};
for (const app of ['app', 'wear']) for (const [name, svg] of Object.entries(layers)) {
  write(`android/${app}/src/main/res/mipmap-xxxhdpi/ic_launcher_${name}.png`, await render(svg, 432, 432, name === 'background'));
}
const store = 'fastlane/metadata/android/en-US/images';
write(`${store}/icon.png`, await render(full(FULL, 0.94), 512, 512, true));
write(`${store}/featureGraphic.png`, await render(wrap('0 0 1024 500',
  `${gradient(FULL)}\n  <rect width="1024" height="500" fill="url(#bg)"/>\n  <g transform="translate(297 35) scale(4.3)">${art(FULL)}</g>`), 1024, 500, true));

// ---- Web --------------------------------------------------------------------------------
write('web/public/icon.svg', icon);
write('site/icon.svg', icon);
write('web/public/icon-full.svg', full(FULL));
write('web/public/apple-touch-icon.png', await render(full(FULL), 180, 180, true));
write('web/public/icon-maskable-512.png', await render(full(FULL, 0.88), 512, 512, true)); // Android: inside the 80% circle
write('web/public/icon-192.png', await render(tileAt(192), 192));
write('web/public/icon-512.png', await render(tileAt(512), 512));
write('web/public/favicon.ico', await ico([16, 32]));

// ---- Garmin -----------------------------------------------------------------------------
// Garmin's own launcher icons are round. The complication is drawn in one colour.
write('garmin/resources/drawables/launcher_icon.png', await render(tile({ margin: 2.5, corner: 0.5 }), 80));
write('garmin/store/icon.png', await render(tileAt(500), 500));
write('garmin/resources/drawables/date_icon.svg',
  `<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="4 4 92 92">${art(mono('#ffffff', 0), true)}</svg>\n`);

// ---- Windows ----------------------------------------------------------------------------
const assets = 'windows/Gahshomar/Assets';
const scales = [100, 125, 150, 200, 400];
write(`${assets}/AppIcon.ico`, await ico([16, 24, 32, 48, 256]));
write('fastlane/metadata/windows/icon.png', await render(tileAt(300), 300));
for (const s of [16, 20, 24, 30, 32, 36, 40, 48, 60, 64, 72, 80, 96, 256]) {
  const png = await render(tileAt(s), s);
  for (const plate of ['', '_altform-unplated', '_altform-lightunplated']) write(`${assets}/Square44x44Logo.targetsize-${s}${plate}.png`, png);
}
for (const p of scales) {
  const px = (v) => Math.floor((v * p) / 100 + 0.5);
  write(`${assets}/Square44x44Logo.scale-${p}.png`, await render(tileAt(px(44)), px(44)));
  write(`${assets}/StoreLogo.scale-${p}.png`, await render(tileAt(px(50)), px(50)));
  const medium = tile({ margin: 20.67 });
  write(`${assets}/Square150x150Logo.scale-${p}.png`, await render(medium, px(150)));
  write(`${assets}/Wide310x150Logo.scale-${p}.png`, await render(medium, px(310), px(150)));
}

await browser.close();
console.log('icons written');
