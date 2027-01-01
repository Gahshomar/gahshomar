# Testing Gahshomar

Automatic branch CI runs on pushes to `master`, including merges. Opening, updating or
marking a pull request ready does not start tests. Manual dispatch is disabled. Release tags and scheduled
maintenance keep their own triggers.

## What runs where

| Workflow | Runs when | What it checks | Usual time |
|---|---|---|---|
| `core.yml` (Rust core) | `core/`, `wasm/`, `ffi/`, `mcp/`, Cargo files change | `cargo fmt`, `clippy` (native and wasm32), `cargo test` (unit tests and the golden tests in `core/tests/golden.rs`: Nowruz and the leap years against the official calendar, the Calendar Center's table for 1206 to 1498 and browser ICU4C, every day of the range round-trips and nothing converts outside it, and 1290 to 1303 have the months of the time: the dated documents in `core/tests/data/dated_documents.txt` give the days the core gives, the ones it does not give are listed with their reasons beside it, the one night sitting kept among them has the daytime heading of the day before beside it, and every year still fits between the same Nowruz days; the MCP server's tools, and its binary over stdio in `mcp/tests/stdio.rs`), then the official MCP Inspector calls the server as a second client and fails on unportable tool schemas (`mcp/tests/inspector/check.sh`) | about 1 min |
| `ics.yml` (Calendar files) | `core/` or Cargo files change | The .ics export, read by real parsers: ical.js (Thunderbird), Python icalendar, ical, vobject, the Radicale CalDAV server, and Node's ICU4C recomputing every date (`core/tests/ics/`) | under 1 min, in parallel |
| `web.yml` (Web app) | `core/`, `wasm/`, `web/`, the website's pages in `site/` (not its pictures), Cargo files change | Builds the WebAssembly package **once**, smoke-tests it in Node, then type check, unit tests (`web/test`, vitest against the real wasm), production build, and the Playwright suite (`web/e2e`): behaviour in Persian and English on a desktop and a phone, plus the visual comparisons. The tests of the first and the last month (`web/test/range.test.ts`, and `stops at the first and the last month it covers` in `web/e2e/app.spec.ts`) name no month: they find the two ends by asking the core, so a change of the core's range needs no change in them. `web/e2e/site.spec.ts` opens the website as it is published, with this build under `/app/` (`site/tools/preview.py`): the front page's date, countdown and occasions against the core on a fixed clock (just after midnight, east and west of UTC, at midnight without a reload, and no date when the core cannot be loaded), that nothing under the date moves when it arrives, on any day of a year from a small phone to a desktop, that nothing is cut at any width, and the Support page. `web/e2e/offline.spec.ts` visits the app once, cuts the connection, reloads and uses it (a month, a day, a new event, the other language), at `/` and under `/app/` of the website, whose other pages the service worker must leave alone; and it makes two builds that differ, serves the second from the first one's address and checks that it takes over by itself, without reloading a page that is open, and is what opens next, also offline | 1 to 1.5 min |
| `devices.yml` (Device matrix) | Mondays at 03:17 UTC | Shared builds for nine Android and nine Apple simulator profiles, including watches, and up to five physical Android devices when Firebase Test Lab is configured. The app workflows below test every change; this wide sweep looks for what only other devices show. Recordings and contact sheets are in the `devices-*` artifacts. | Up to 60 min per job |
| `macos.yml` (Mac) | `core/`, `ffi/`, Cargo files, the caption script or `ios/` change, except files only the iPhone, iPad and Watch apps use | Builds the Mac app and widgets once, with the TestFlight build's Xcode. The UI suite (macOS 27, the newest) checks the main window, menu bar, event editor, export, settings and widget gallery, every step of the tour, the sentence under a date before 1304, that everything is kept after quitting, and the menu bar with the whole Mac in dark mode. The layout suite (macOS 15) runs the same tests, then checks both languages from 800 to 1920 points. Both upload screenshots and captioned recordings. | 45 min limit per job |
| `mac-release.yml` (Mac, TestFlight) | `ios/mac-testflight-version.txt` changes | Builds the Mac app for the App Store, checks the archive and uploads it to TestFlight, never to the App Store | 90 min limit |
| `ios.yml` (iPhone, iPad, Apple Watch) | `core/`, `ffi/`, Cargo files or `ios/` change, except the Mac app's own files and the App Store page in `ios/appstore/` | Parallel jobs. `ui`: builds the core (UniFFI Swift bindings, xcframework), `swift test` of `ios/GahshomarKit` (the app's logic), then the UI tests in the iOS Simulator (`ios/GahshomarUITests`): behaviour in Persian and English, the tour, "Clear All" beside the title of the pinned dates and above the tab bar before anything is scrolled, the end of the pinned dates above the tab bar (three dates under the whole month, nine under the folded one), the sentence under a date before 1304 (`testOldDateNote`, on the iPad `testTabletOldDateNote`), screenshots of every screen and widget in light and dark; the website's and the App Store's pictures are made from this job's screenshots. `ui-system`: on the same iPhone, the eight UI tests that go through iOS's own screens or open the app many times (`SYSTEM_TESTS` in the workflow: the iPhone's search, Control Center, the Lock Screen, quick actions, Shortcuts, adding to the Calendar, the settings, and what is kept after reopening), which `ui` leaves out. `ipad`: the iPad's UI tests. `layout`: `testLayouts` on a small iPhone and an 11-inch iPad at every Split View and Slide Over width and at large text sizes, failing on overlapping or clipped controls, a pinned date missing either calendar, "Clear All" anywhere but beside the title over the pinned dates, or a phone list whose end stays under the tab bar. `small`: the UI tests on an iPhone SE with the oldest iOS on the runner. `watch`: builds the Apple Watch app and screenshots each page. `newest (iphone)`, `newest (iphone-system)` and `newest (ipad)`: the same UI tests on the newest iOS, the phone's in the same two parts, each job building the app with the TestFlight build's Xcode. `videos (<job>)` cuts and captions each job's recording on Linux and `ios-videos` puts the clips into the artifact `ios-videos`. When the simulator does not open or close the app within XCTest's minute, the test opens it once more and goes on, and the run's page gets a warning (`openApp`); no test is run again. Artifacts `ios-screenshots-<job>` for the visual review | about 35 min (macOS runners) |
| `requeue.yml` (Queue again) | after a red run of `ios.yml` on master | Not a test. GitHub sometimes has no Mac for a job: it is cancelled after 15 minutes or more without having started, and the run is red though no test failed. When that is all that is wrong with the run, `.github/scripts/requeue.py` queues those jobs again, three times at most. A job that ran is never run again, so a run with a failed test is left as it is | under 1 min |
| `ios-submit.yml` (iPhone, App Store page and review) | `ios/appstore/` changes, or the scripts and tools that send it or draw its pictures | Not a test: keeps the App Store page of the iPhone app as `ios/appstore/` says and hands a version to App Review, through Apple's API (`ios/scripts/asc-submit.py`). Every run starts with `status`, which only reads what Apple has and lists what still blocks a submission. With a file `ios/appstore/submit.txt` (version, build number, `manual` or `after-approval`; see `ios/appstore/README.md`) it goes on: a job without any secret makes the pictures with `ios/scripts/appstore-pictures.py` (artifact `app-store-pictures`, kept 14 days), from the screenshots of the newest run of `ios.yml` whose `ui`, `ipad` and `watch` jobs passed and that tested the app the build is (no file of the app differs between the two commits); then `prepare` sets the version, build, release type, age rating, price, texts and pictures, and sends only what differs. Only a push that changes what `submit.txt` says goes on to `submit`, which hands exactly that version and build to App Review and refuses when the build attached at Apple is another, is not valid or has expired, when the release type at Apple is not the file's, or when `status` still lists anything. Such a push stops before anything is sent when no run of the tests showed the build's app, or when master has moved on in `ios/appstore/`. Nothing is handed in twice: a version in review or further is left alone, and a run started again finds its own earlier submission at Apple. The submit job names the GitHub environment `app-store` and waits for an approval only if that environment has required reviewers. The scripts are tested against a stand-in for Apple and with stand-in screenshots in `qa/test_asc_submit.py` and `qa/test_appstore_pictures.py`, with the other tests of `qa/` | a few minutes |
| `ios-howto.yml` (iPhone and iPad how-to pictures) | `qa/howto/iphone.swift` or `qa/howto/ipad.swift` changes | Not a test: walks through the app on the newest iOS in English and Persian, for the how-to video of the device whose walk changed. Artifacts `iphone-howto` and `ipad-howto`: a picture after every step and the places of the touches | about 40 min (macOS runners) |
| `mac-howto.yml` (Mac how-to pictures) | `qa/howto/mac.swift` changes | Not a test: walks through the Mac app on macOS 27 in English and Persian, for the Mac's how-to video, on a display with two pixels per point (`qa/howto/mac-retina.m`). Artifact `mac-howto`: a picture of the screen after every step and the places of the clicks | about 30 min (macOS runners) |
| `android.yml` (Android) | `android/`, `core/`, `ffi/`, Cargo files change; `android-v*` tags; Mondays at 02:17 UTC. The full set of tablet videos and the reproducible build only on tags and Mondays | Robolectric unit tests (`android/*/src/test`: logic, tour steps on screen, the sentence under a date before 1304 on every layout and in the assistant's answer, phone sync on the watch, the watch app left open or away over midnight, the app's language with Android's App languages, a long event name and the month grid at twice the text size) and screenshots of every phone, tablet, widget and watch screen in Persian and English (artifact `screenshots`), signed release APKs for phone and Wear OS (artifact `apks`), and on an emulator the `androidTest` smoke test plus a launch of the minified release build. On master each run publishes the APKs as a GitHub pre-release `android-v6.0.0-dev.N` (a tag `android-vX.Y.Z` names its own) | about 10 min |
| `linux.yml` (Linux) | `core/`, `linux/`, Cargo files change | `cli`: lints and unit tests of `linux/common` (store, settings, what each surface shows, panel text) and `linux/cli`, the `gahshomar` command line on a fixed date, and `linux/tests/dbus-smoke.sh`: the D-Bus service on a private bus, every method, both signals, the same over `gahshomar applet` (what Omarchy's plugin reads), the answers to GNOME's Activities search, and that `linux/dbus/*.xml` matches the service. `linux/tests/tray-smoke.sh`: `gahshomar tray` in English and Persian (title is the Persian date only, tooltip, menu, right to left, the day-number icon drawn at every size; artifact `tray-icons`). `gtk` (Fedora container, current GTK and libadwaita): lints, then `linux/tests/gtk.sh sweep` (11 window sizes from phone to desktop, portrait and landscape, Persian and English, normal and large text, plus dark; fails on overlap, parts sticking out, sideways scrolling, cut text, a pinned date missing a calendar, the wrong layout for the width, or any GTK warning; a day of 1299 and one of 1285 have the core's sentence under the date on a phone and a tablet, today has none), `gtk.sh restart` (changes pinned dates, events and every setting through the app's controls, kills the app, opens it again: all still there and in order; empties the table, reopens: still empty) and `gtk.sh flows` (pick a day, months, the 3x4 month grid, Gregorian, pin, new/edit/delete event, export, settings, three panes, phone Pinned tap-to-pin, then every tour step in both languages, checking each against the app's state), filmed. Artifacts `gtk-screenshots`, `gtk-recordings`. `gtk-oldest`: builds against GTK 4.14 / libadwaita 1.5 (Ubuntu 24.04). `gnome-shell` (Fedora container): checks `tables.js` matches the core, runs the extension's date logic under gjs against the core's golden dates, then `linux/tests/gnome-shell.sh`: the extension in a headless GNOME Shell, alone (date, month grid, 3x4 months, Gregorian, Today, occasions, app items hidden, the sentence under 32 Khordad 1302 wrapped inside the menu and gone on today) and with the app's service (events, dots, and its results in the Activities search), in English and Persian (right to left); fails on any check or extension warning. Artifacts `gnome-shell-screenshots`, `gnome-shell-recordings`. The extension and tray tests use the real date, so their pictures agree with the desktop's clock. `desktops`: `linux/tests/panels.sh` presses every control of the panels' month popup (days, months, years, Gregorian, Today, opening the app, a changed language, a stopped service) in Persian and English, light and dark, and fails on cut text or any warning (artifact `panel-popup`); `linux/tests/mate.sh` runs the applet in a real MATE panel on each edge of the screen (the month opens beside the panel and inside the screen, every way of closing it, its menu, the tray icon that steps aside); `linux/tests/budgie.sh`, `lxqt.sh` and `cosmic.sh` do the same in a real Budgie, LXQt and COSMIC panel (COSMIC's and Budgie's on labwc), and `panels.sh` presses the LXQt month's controls too; `linux/tests/cinnamon.sh` does the same as `panels.sh` with the panel applet in a real Cinnamon, also in Persian on an English desktop, and checks that the tray icon steps aside for it (same artifact); `linux/tests/omarchy4.sh` runs the plugin in Omarchy 4's own shell (on labwc, as its compositor isn't in Fedora) with the bar at each edge, presses the month's controls and keys, and removes and adds it with Omarchy's own commands; `linux/tests/walker.sh` asks the Walker launcher's data provider for events, occasions and dates and opens one; and `linux/tests/desktops/run.sh` installs the build as a package would and films each desktop with the mouse, in Persian and English, on the real date: GNOME (top-bar extension, app grid, app, Activities search), Xfce (Gahshomar's panel plugin with its month, tray, app), Cinnamon, Budgie, LXQt and COSMIC (the panel applet with its month, app), Omarchy 4 (the plugin on its bar with its month, app), Sway with Waybar (as on Omarchy 3, tray), the Walker launcher as Omarchy 3 sets it up, i3 with Polybar and i3blocks, and the first start with the whole tour; fails if `gahshomar open` starts the wrong app or the tour does not end as seen; captions from `qa/caption_video.py`, checked by `qa/media.py`. Artifact `desktop-films` | about 1 min (`cli`), about 10 min (`gtk`), about 35 min (`desktops`) |
| `cli.yml` (Command line on macOS) | `core/`, `mcp/`, `linux/cli/`, `linux/common/`, `HomebrewFormula/`, Cargo files change | `lint` (Linux): the Mac code compiles and passes clippy for Apple silicon, and compiles for Intel. `mac`, only when `linux/cli`, `linux/common`, the formula or the workflow itself changed: the Homebrew formula installed from the commit and `brew test`, that `gahshomar` and `gahshomar mcp` show what the Mac app saved in its App Group (written with `defaults`, as the app does), and films of the command in Terminal, captioned on Linux (artifact `mac-cli-videos`). The Windows command is tested inside the Store package in `windows.yml` (`CliTests`, artifact `windows-cli-videos`) | about 5 min of macOS runner |
| `linux-packages.yml` (Linux packages) | packaging files, install scripts, desktop and D-Bus files, the GNOME extension, the panel applets, the Plasma widget, app icons or Cargo files change; Mondays at 05:17 UTC | `aur`: builds the AUR package (both UIs) from the commit on Arch, installs it, runs `gahshomar panel` and checks every installed part (apps, launcher, D-Bus service file, GNOME extension, Xfce, MATE, Cinnamon, Budgie, LXQt and COSMIC applets, Omarchy's plugin, Plasma widget). `flatpak`: checks the vendored crates match `Cargo.lock`, builds the Flatpak (KDE runtime with GTK 4 and libadwaita built in) as Flathub would, installs the bundle and runs it, then Flathub's own checks (`flatpak-builder-lint` on the manifest, app info and built repo, `appstreamcli validate --pedantic`); artifacts `gahshomar-x86_64.flatpak`, `flathub-lint` | about 30 min (`aur`), about 45 min (`flatpak`) |
| `publish.yml` (in gahshomar.github.io) | every 10 min, only builds when master moved | Builds master, type check and unit tests again, publishes to gahshomar.org | under 1 min when it builds |
| `check-live.yml` (in gahshomar.github.io) | after every Pages deploy, daily, on demand | Waits until gahshomar.org serves the new commit, checks DNS, redirects and HTTPS, then runs the Playwright suite against the live site: the web app, and the website above it (`web/e2e/site.spec.ts`), which is the only test of the two as that repository puts them together | 1 to 2 min |

## How the runs are kept fast

- **No downloads during a build.** `wasm-pack` used to fetch wasm-bindgen and binaryen itself,
  with no timeout; once that hung for 13 minutes. `.github/actions/wasm-tools` installs
  wasm-pack, the wasm-bindgen CLI that matches `Cargo.lock`, and `wasm-opt` (cached) up front,
  and builds run `wasm-pack build --mode no-install`, which fails instead of downloading.
- **Every job has a timeout** (15 minutes), so a hang fails fast instead of holding the queue.
- **Caches:** Rust builds (`Swatinem/rust-cache`, written only from master so branches do not
  evict it), npm, pip, binaryen, and the Playwright browser (`.github/actions/playwright`,
  only the headless shell, which is what headless tests use).
- **The WebAssembly package is built in one job only** (`web.yml`); `core.yml` lints and tests
  the Rust code without packaging it.
- **Busy branches.** Each platform finishes its active master run. GitHub keeps only the
  newest pending run in the same concurrency group, so a run can cover several merges.
- **Only what a change can break runs:** each workflow has `paths:` filters. `qa/ci_paths.py`
  is the dependency map (Rust crates from `cargo metadata`, local actions and scripts, and
  other cross-project files such as the Mac app's share of the iPhone sources); the Decisions
  check fails when a filter would miss one. Add a new workflow or cross-project file there.
- **Run it locally first:** `qa/local-ci.sh` runs, before you push, the Linux-runnable checks
  of every workflow your commit affects (same map, same commands) and lists what only CI can
  run. Required before every push (qa/review.md, section 1).
- **Playwright uses every core** of the runner (4 workers instead of the default 2).

## Keeping the suite lean

Before adding a test, check that it checks something new, at the cheapest level that can see it:

1. **Date logic, events, .ics text:** a Rust unit test in `core/`. Milliseconds, and every
   app (web and native) shares the result.
2. **Something only the JavaScript side does** (formatting, storage): a vitest test in `web/test`.
3. **Behaviour a person sees in the browser:** a Playwright test in `web/e2e/app.spec.ts`.
   Each runs on a desktop and a phone. If the test checks data, timers or files rather than
   layout or touch, call `logicOnly(info)` so it runs on the desktop only. The website's pages
   (`site/`) are tested in `web/e2e/site.spec.ts`; it may import nothing from `site/`, because
   the live check copies only `web/e2e` and `web/src`.
   What must work without a connection, or after a new deploy, goes in `web/e2e/offline.spec.ts`;
   against a deployed site its update test is skipped (it needs two builds at one address).
4. **How it looks:** `web/e2e/visual.spec.ts` (screenshot comparisons against baselines
   rendered on GitHub's runner; they also feed the visual review before each release).
   Every width from 320 to 1600 px is checked by `web/e2e/fit.spec.ts`.
   **How it moves:** `web/e2e/flows.spec.ts` records a video of every main flow on a phone,
   a tablet and a desktop in both languages (`npm run videos`, CI artifact `web-recordings`, without a caption band). A new
   flow gets a step there (a caption plus a check that the step worked); its pauses are on
   purpose, so people can follow the video.
5. **Compatibility with other calendar apps:** a fixture in `core/examples/ics_fixtures.rs`,
   checked by `core/tests/ics/`.

Avoid fixed waits (`waitForTimeout`) where an `expect` can wait for the thing itself, keep
the clock fixed (`page.clock`) so dates are predictable, and do not retry flaky tests:
fix them (`retries` is 0 on purpose).

## Running locally

```sh
cargo fmt --all --check && cargo clippy --all-targets -- -D warnings && cargo test --workspace
wasm-pack build wasm --target web --profile wasm-release --out-dir pkg
node wasm/tests/smoke.mjs
cd web && npm ci && npm run typecheck && npm test && npm run build && npm run e2e
```

Fonts vary between machines. To run the visual tests before pushing, draw text as GitHub's
runner does (from `web/`):

```sh
FONTCONFIG_FILE=$PWD/e2e/runner-fonts.conf npx playwright test visual --grep-invert "icons on home"
```

Add `--update-snapshots=all` when the look changed on purpose, and look at the updated
pictures (`changed` would leave small differences behind). The master run still has the last
word. This needs Playwright's own browser without a wrapper: a wrapped one passes here but draws some
text a little differently from the runner. In a Claude Code cloud session, add
`CHROMIUM_BIN=/opt/pw-browsers/headless_shell_as_downloaded/chrome-headless-shell` to the command.
The icon sheet's labels use a system font, so its test is left out here and runs in CI only.

## Trying the Linux desktops by hand

GNOME, KDE Plasma, Xfce, MATE, Cinnamon, Budgie, LXQt, COSMIC (its panel), Omarchy 4 (its bar), Sway and i3, each with Gahshomar installed, open in a browser, also a
tablet's: create a [GitHub Codespace](https://codespaces.new/Gahshomar/gahshomar) (the first
start builds the desktops, about 20 minutes) and open port 6080. On your own computer:

```sh
docker build -t gahshomar-try --target try -f linux/tests/desktops/Dockerfile .
docker run --init -p 127.0.0.1:6080:6080 -v "$PWD:/src:ro" gahshomar-try sh -c '/src/linux/try/start.sh && sleep infinity'
```

then open http://localhost:6080. Plasma runs without its own window manager there (KWin needs a
graphics card), so its menus open in the middle of the screen. The code is in `linux/try`.
