# Gahshomar web app

The public web app for [gahshomar.org](https://gahshomar.org): a Persian (شمسی) and Gregorian
calendar with cultural occasions, yearly events on Persian dates, `.ics` export and pinned dates.

- React + TypeScript, built with Vite into static files. There is no server: it runs fully in the
  browser and keeps events and settings in `localStorage` (with JSON backup and restore).
- All date logic, names, events, occasions and the `.ics` file come from the Rust core
  (`../core`), compiled to WebAssembly by `../wasm`. `src/core.ts` is the only place that loads it.
- UI strings are in `src/i18n.ts` (Persian and English; missing keys fall back to English).
- It opens without a connection after one visit, also from a Home Screen: the build writes a service
  worker (`sw.js`, by Workbox through `vite-plugin-pwa`, set up in `vite.config.ts`) that keeps every
  file the app starts with, and `src/main.tsx` registers it (not in `npm run dev`). After a deploy the
  browser fetches the new files in the background and the next opening shows them; an open page is
  not reloaded and nothing is asked. `public/manifest.webmanifest` stays the manifest.
- The build also writes `site-core.js` (from `src/site.ts`), always under that name: the front page
  of gahshomar.org loads it as `app/site-core.js` for today's date, the next occasion and the names
  of the occasions, so the website runs on the same core as the app. `python3 ../site/tools/preview.py`
  serves the website with this build under `/app/`, as it is published.

## Develop

```sh
# from the repository root: build the core for the web (needs Rust, the wasm32-unknown-unknown target and wasm-pack)
wasm-pack build wasm --target web --profile wasm-release
cd web
npm install
npm run dev        # http://localhost:5173
npm run typecheck && npm test && npm run build   # what CI runs; output in dist/
```

## Look before you ship

`e2e/visual.spec.ts` takes pictures of every page (Persian and English, light and dark, desktop and
phone), the dialogs, each step of the first-run tour and the icons as iOS, Android and browser tabs
show them. They are compared with the saved baselines in `e2e/visual.spec.ts-snapshots/`, so a change
in look fails CI until the baselines are updated on purpose. Text renders slightly differently on
each machine, so the baselines are rendered on GitHub's runner: when the pictures differ on a pull
request, CI pushes freshly rendered ones to the branch `visual-baselines/<branch>`. Look at them, and if
they are right, copy `web/e2e/visual.spec.ts-snapshots/` from there into the pull request. Locally,
`npx playwright test visual` shows the pictures in `visual-review/` (expect small text differences).

The same test fails on text that does not fit its button or field. CI keeps the pictures as the
`visual-review` artifact of each run; look at them before merging.

Icons: `node ../data/icons/build.mjs` writes every app's icons, those in `public/` too. The iOS and Android
(maskable) icons are full-bleed and opaque, as those systems cut the shape themselves.

## Deploy

`.github/workflows/web.yml` checks every change (type check, unit tests, build, Playwright end-to-end
tests in Persian and English on a desktop and a phone, without a connection, with a new version
arriving, and of the website with this build under `/app/`). The site itself is published by
[Gahshomar/gahshomar.github.io](https://github.com/Gahshomar/gahshomar.github.io), whose workflow pulls
`master` of this repository hourly, builds `web/` and commits the result there; GitHub Pages serves it at
gahshomar.org.
