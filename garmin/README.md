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
- `source/Day.mc` turns a view that stays on the screen to the new day: between `onShow` and
  `onHide` it compares the day every 30 seconds, and asks for a drawing only when it is another
  one. Garmin allows timers in an app and in a glance, three at a time as a rule; each of ours
  uses one. Of all the views only the converter keeps a day, the others ask `Cal.today()` each
  time they draw.
- `source/CoreTables.mc` and `test/Golden.mc` are generated from the Rust core
  (`core/examples/garmin_table.rs`): Monkey C cannot run the core, so the watch
  walks its table of Persian year lengths.
- Garmin's fonts have no Persian. `tools/fonts.py` renders Vazirmatn's joined
  letter forms into bitmap fonts (`resources*/fonts`) and writes
  `source/FaGlyphs.mc`; `source/Fa.mc` shapes and orders Persian text.
  The glance's date takes the largest of its sizes that fits (`GlanceView.mc`): 0.1 of
  the screen's width, 0.084, 0.072 and, in Persian, 0.069 for the
  longest dates on watches without a Down button, whose row is under the round edge.
- Build: `monkeyc -f monkey.jungle -d fr965 -y key.der -o gahshomar.prg`.
  Tests: `tools/ci-test.sh fr965 key.der` (needs the simulator); CI runs them on
  fr965, fr255s and venu3s.
- CI: `.github/workflows/garmin.yml`. Its `store` job makes the store package and
  `Gahshomar-beta.iq`, the same app under its own id for private betas: Garmin
  never turns a beta into a public release. `tools/check-devices.py` fails the build
  when a watch in the manifest is not round, has no resources folder for its screen
  or gives a glance less than 64 KB; its table is the artifact `garmin-devices`.
- Screenshots and videos: `tools/ci-shots.sh` drives the simulator by clicking
  each watch's own buttons (`tools/sim-button.py`) and by tapping and dragging on
  touch screens; `tools/check-walk.py` fails when a press did not do what it
  should, in the settings too (by touch on watches without Up and Down). On fr965 it
  also tries to fire the wake-up of midnight from the simulator's menu and writes
  what happened to `midnight.txt`; that step never fails the run. CI runs it for a
  dozen watches (every fēnix 8 among them) on every push to master, and for every watch weekly and whenever the manifest changes
  (`all-models` job).
- The new day: `tools/ci-midnight.sh` sets the clock of GitHub's runner to just before midnight
  and waits, on fr965, with Today, the converter and the glance open, then for the wake-up and the
  date on a watch face. It refuses to run anywhere else. What it cannot show is in `TESTING.md`.
- Watches: the products in `manifest.xml`: round, with Connect IQ API 4.2 or newer
  and 64 KB for a glance. A new one stays only when `check-devices.py` and the
  `all-models` job pass for it; of the 21 tried on 2027-01-01 (issue #353) 15 passed and
  stayed; Approach S70 42 and 47 mm, Approach S72 43 and 47 mm, D2 Mach 2 and Descent G2
  were taken out, because the walk-through's presses and touches did not do the right
  thing on them in the simulator (the screens were drawn). Then it is written into
  `tested-watches.txt`; the `store` job makes no package while a watch of the manifest
  is not in that file. The number on the website is the number of watches of the package
  that is public in the store, never more than the manifest has
  (`site_garmin_watch_count` in `qa/check.py`).
- Instinct 3 Solar (176 px with a sub-window, 32 KB for glances) is left out.
- The app starts in English (Garmin has no Persian system language); Persian is the
  last item of its settings.
- Version: the package has none inside (`manifest.xml` has no version); it is typed
  in at upload. 6.0.0 and 6.0.1 are taken (issue #353), so the next upload is 6.0.2.

The launcher icon (`resources/drawables/launcher_icon.png`, 80 px) is the
Gahshomar app icon, written by `data/icons/build.mjs`, and round like Garmin's own.
The store page's texts and pictures are not in this repository.
The dates for watch faces have no icon: Connect IQ demands one, so theirs is an
empty SVG (`resources/drawables/no_icon.svg`).
