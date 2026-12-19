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
- CI: `.github/workflows/garmin.yml`.
