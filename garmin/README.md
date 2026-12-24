# Gahshomar for Garmin watches

A Connect IQ app (Monkey C) for round Garmin watches: a glance with today's Persian
date, Today, Coming up with the Persian cultural occasions, a converter between Persian
and Gregorian dates on one screen, settings, and a "Persian date" complication for
watch faces.
It gets nothing from the phone. Its only background work is one wake-up just after
midnight for the complication, which a setting turns off (`Publish` in `source/App.mc`).

- `source/MainView.mc` is Today and Coming up: a swipe or Up and Down turn the page, a
  tap or Start opens the converter.
- `source/Converter.mc` holds the day and what changing a part of a date does;
  `source/ConvertView.mc` draws it and answers buttons, taps and moving fingers.
  A tap also calls `onSelect` and a swipe `onNextPage`: answering those hides the
  touch from `onTap` and `onSwipe`, so in the converter buttons are read in `onKey`.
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
  each watch's own buttons (`tools/sim-button.py`) and by tapping and dragging on
  touch screens; `tools/check-walk.py` fails when a press did not do what it
  should. CI runs it for a dozen watches (every fēnix 8 among them) on every push
  to master and for every watch weekly (`all-models` job).
- Instinct 3 Solar (176 px with a sub-window, 32 KB for glances) is left out.

The launcher icon (`resources/drawables/launcher_icon.png`, 80 px) and the store
icon (`store/icon.png`, 500 px) are the Gahshomar app icon, written by
`data/icons/build.mjs`; the launcher icon is round, like Garmin's own.
The dates for watch faces have no icon: Connect IQ demands one, so theirs is an
empty SVG (`resources/drawables/no_icon.svg`).
