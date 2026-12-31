// Draws the Widgets board cards (written by GahshomarKit.Tests' WriteCardsForPictures into
// GAHSHOMAR_CARDS) with the Adaptive Cards JavaScript renderer, at the board's sizes, light and dark,
// for the website and the visual review. The real board is filmed by windows-widgets.yml.
//   node windows/scripts/render-widgets.mjs <cards dir> <out dir> <adaptivecards.js> [fonts dir]
import { createRequire } from 'node:module';
import fs from 'node:fs';
import path from 'node:path';

// Playwright through require(), so a global install (NODE_PATH) is found.
const { chromium } = createRequire(import.meta.url)('playwright');
const [cards, out, acJs, fonts] = process.argv.slice(2);
fs.mkdirSync(out, { recursive: true });
const size = { 'today-small': [300, 146], 'today-medium': [300, 304], month: [300, 462], months: [300, 462] };

// Close to the Widgets board's host config: Segoe UI Variable, its text sizes, system accent.
const host = (dark) => ({
  fontFamily: "'Segoe UI Variable', 'Segoe UI', Vazirmatn, Inter, sans-serif",
  spacing: { small: 4, default: 8, medium: 12, large: 16, extraLarge: 20, padding: 16 },
  fontSizes: { small: 12, default: 14, medium: 16, large: 20, extraLarge: 28 },
  fontWeights: { lighter: 300, default: 400, bolder: 600 },
  actions: { actionsOrientation: 'horizontal', buttonSpacing: 8, maxActions: 6, actionAlignment: 'stretch' },
  containerStyles: {
    default: {
      backgroundColor: dark ? '#2B2B2B' : '#FBFBFB',
      foregroundColors: {
        default: { default: dark ? '#FFFFFF' : '#1A1A1A', subtle: dark ? '#C5C5C5' : '#5D5D5D' },
        accent: { default: dark ? '#60CDFF' : '#005FB8', subtle: dark ? '#60CDFF' : '#005FB8' },
        good: { default: '#0F7B0F' }, warning: { default: dark ? '#FCA35B' : '#C84B00' }, attention: { default: '#C42B1C' },
        light: { default: '#FFFFFF' }, dark: { default: '#1A1A1A' },
      },
    },
    emphasis: { backgroundColor: dark ? '#3A3A3A' : '#F0F0F0' },
    accent: { backgroundColor: dark ? '#60CDFF' : '#005FB8' },
  },
});

const browser = await chromium.launch();
const page = await browser.newPage({ deviceScaleFactor: 2 });
const font = (f, fam) => fonts && fs.existsSync(path.join(fonts, f))
  ? `@font-face{font-family:${fam};src:url(data:font/woff2;base64,${fs.readFileSync(path.join(fonts, f)).toString('base64')})}` : '';
await page.setContent(`<html><head><style>${font('vazirmatn-arabic-wght-normal.woff2', 'Vazirmatn')}${font('inter-latin-wght-normal.woff2', 'Inter')}
  body,button{font-family:'Segoe UI Variable','Segoe UI',Vazirmatn,Inter,sans-serif} body{margin:0;padding:16px;background:#888} #w{position:relative;border-radius:8px;overflow:hidden;box-shadow:0 2px 8px #0004}
  .ac-pushButton{border-radius:4px;border:1px solid #8884;padding:6px 10px;font:inherit;background:transparent;color:inherit}
  .ac-pushButton.style-positive{background:#005FB8;color:#fff}</style></head><body><div id="w"></div></body></html>`);
await page.addScriptTag({ path: acJs });
// The board's renderer pads a container only for its style, this one for a background picture too
// (StyledCollectionElement::ConfigPadding in Microsoft's shared model).
await page.evaluate(() => {
  const padding = AdaptiveCards.Container.prototype.getDefaultPadding;
  AdaptiveCards.Container.prototype.getDefaultPadding = function () {
    return this.style || !this.backgroundImage?.isValid() ? padding.call(this) : new AdaptiveCards.PaddingDefinition();
  };
});
for (const f of fs.readdirSync(cards).filter((f) => f.endsWith('.json')).sort()) {
  const name = f.replace('.json', '');
  const kind = name.replace(/-(fa|en)$/, '');
  const [w, h] = size[kind] ?? (kind.startsWith('month') ? size.month : kind.startsWith('medium') ? size['today-medium'] : size['today-small']); // <size>-<state>
  for (const dark of [false, true]) {
    await page.evaluate(({ json, cfg, w, h }) => {
      const card = new AdaptiveCards.AdaptiveCard();
      card.hostConfig = new AdaptiveCards.HostConfig(cfg);
      card.parse(JSON.parse(json));
      const el = document.getElementById('w');
      el.innerHTML = '';
      el.style.width = w + 'px';
      el.style.height = h + 'px';
      el.style.background = cfg.containerStyles.default.backgroundColor;
      el.style.color = cfg.containerStyles.default.foregroundColors.default.default;
      el.appendChild(card.render());
      // The board's "…" menu, which lies over the card's top corner: the right one, also for a Persian card.
      const menu = document.createElement('div');
      menu.textContent = '•••';
      menu.style.cssText = `position:absolute;top:10px;right:14px;width:28px;height:28px;font-size:7px;line-height:28px;letter-spacing:1px;text-align:center`;
      el.append(menu);
      // The board keeps the height of a line that holds only a space (a day without a dot).
      for (const t of el.querySelectorAll('.ac-textBlock')) if (!t.textContent.trim()) (t.querySelector('p') ?? t).textContent = '\u00a0';
    }, { json: fs.readFileSync(path.join(cards, f), 'utf8'), cfg: host(dark), w, h });
    await page.locator('#w').screenshot({ path: path.join(out, `widget-${name}-${dark ? 'dark' : 'light'}.png`) });
  }
}
await browser.close();
