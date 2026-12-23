# Gahshomar for Garmin watches

A Connect IQ app (Monkey C) for round Garmin watches: a glance with today's
Persian date, Today, Coming up, a month grid (Persian or Gregorian) with a 3×4
month picker, settings, and a "Persian date" complication for watch faces.
Events come from the Gahshomar phone app.

- `source/CoreTables.mc` and `test/Golden.mc` are generated from the Rust core
  (`core/examples/garmin_table.rs`): Monkey C cannot run the core, so the watch
  walks its table of Persian year lengths.
- Garmin's fonts have no Persian. `tools/fonts.py` renders Vazirmatn's joined
  letter forms into bitmap fonts (`resources*/fonts`) and writes
  `source/FaGlyphs.mc`; `source/Fa.mc` shapes and orders Persian text.
- Build: `monkeyc -f monkey.jungle -d fr965 -y key.der -o gahshomar.prg`.
  Tests: `tools/ci-test.sh fr965 key.der` (needs the simulator).
- CI: `.github/workflows/garmin.yml`. Its `store` job makes the store package and
  `Gahshomar-beta.iq`, the same app under its own id for private betas: Garmin
  never turns a beta into a public release.
- Screenshots and videos: `tools/ci-shots.sh` drives the simulator by clicking
  each watch's own buttons (`tools/sim-button.py`). CI runs it for a dozen
  watches (every fēnix 8 among them) on every push to master and for every watch
  weekly (`all-models` job).
- Instinct 3 Solar (176 px with a sub-window, 32 KB for glances) is left out
  for now: its month grid and month picker still overlap the sub-window.

The launcher icon (`resources/drawables/launcher_icon.png`, 80 px) and the store
icon (`store/icon.png`, 500 px) are the Gahshomar app icon, `web/public/icon.svg`,
rendered at those sizes.
The complication icon (`resources/drawables/date_icon.svg`; Connect IQ wants an
SVG there) is a one-colour silhouette of that icon: white page and band, the
wordmark cut out, traced from a render of `web/public/icon.svg`.
