# Gahshomar web app

The public web app for [gahshomar.org](https://gahshomar.org): a Persian (شمسی) and Gregorian
calendar with cultural occasions, yearly events on Persian dates, `.ics` export and pinned dates.

- React + TypeScript, built with Vite into static files. There is no server: it runs fully in the
  browser and keeps events and settings in `localStorage` (with JSON backup and restore).
- All date logic, names, events, occasions and the `.ics` file come from the Rust core
  (`../core`), compiled to WebAssembly by `../wasm`. `src/core.ts` is the only place that loads it.
- UI strings are in `src/i18n.ts` (Persian and English; missing keys fall back to English).

## Develop

```sh
# from the repository root: build the core for the web (needs Rust, the wasm32-unknown-unknown target and wasm-pack)
wasm-pack build wasm --target web --profile wasm-release
cd web
npm install
npm run dev        # http://localhost:5173
npm run typecheck && npm test && npm run build   # what CI runs; output in dist/
```

## Deploy

`.github/workflows/web.yml` checks every change (type check, unit tests, build, Playwright end-to-end
tests in Persian and English on a desktop and a phone). The site itself is published by
[Gahshomar/gahshomar.github.io](https://github.com/Gahshomar/gahshomar.github.io), whose workflow pulls
`master` of this repository hourly, builds `web/` and commits the result there; GitHub Pages serves it at
gahshomar.org.
