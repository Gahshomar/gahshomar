# Testing Gahshomar

What is tested, where it runs and why. The aim: every pull request gets a clear answer in
about a minute, the slow or external checks run only when what they check has changed,
and each test checks something no other test already does.

## What runs where

| Workflow | Runs when | What it checks | Usual time |
|---|---|---|---|
| `core.yml` (Rust core) | `core/`, `wasm/`, `ffi/`, `mcp/`, Cargo files change | `cargo fmt`, `clippy` (native and wasm32), `cargo test` (unit tests and the golden tests in `core/tests/golden.rs`: Nowruz against the official calendar and browser ICU4C, every day round-trips; the MCP server's tools, and its binary over stdio in `mcp/tests/stdio.rs`), then the official MCP Inspector calls the server as a second client and fails on unportable tool schemas (`mcp/tests/inspector/check.sh`) | about 1 min |
| `ics.yml` (Calendar files) | `core/` or Cargo files change | The .ics export, read by real parsers: ical.js (Thunderbird), Python icalendar, ical, vobject, the Radicale CalDAV server, and Node's ICU4C recomputing every date (`core/tests/ics/`) | under 1 min, in parallel |
| `web.yml` (Web app) | `core/`, `wasm/`, `web/`, Cargo files change | Builds the WebAssembly package **once**, smoke-tests it in Node, then type check, unit tests (`web/test`, vitest against the real wasm), production build, and the Playwright suite (`web/e2e`): behaviour in Persian and English on a desktop and a phone, plus the visual comparisons | 1 to 1.5 min |
| `ios.yml` (iPhone, iPad, Apple Watch) | `core/`, `ffi/`, `ios/`, Cargo files change | Three parallel jobs. `ui`: builds the core (UniFFI Swift bindings, xcframework), `swift test` of `ios/GahshomarKit` (the app's logic), then the UI tests in the iOS Simulator (`ios/GahshomarUITests`): behaviour in Persian and English, the tour, quick actions, screenshots of every screen and widget in light and dark. `layout`: `testLayouts` on a small iPhone and an 11-inch iPad at every Split View and Slide Over width and at large text sizes, failing on overlapping or clipped controls or a pinned date missing either calendar. `watch`: builds the Apple Watch app and screenshots each page. Artifacts `ios-screenshots-<job>` for the visual review | about 35 min (macOS runners) |
| `android.yml` (Android) | `android/`, `core/`, `ffi/`, Cargo files change; `android-v*` tags | Robolectric unit tests (`android/*/src/test`: logic, tour steps on screen, phone sync on the watch) and screenshots of every phone, tablet, widget and watch screen in Persian and English (artifact `screenshots`), signed release APKs for phone and Wear OS (artifact `apks`), and on an emulator the `androidTest` smoke test plus a launch of the minified release build. On master each run publishes the APKs as a GitHub pre-release `android-v6.0.0-dev.N` (a tag `android-vX.Y.Z` names its own) | about 10 min |
| `linux.yml` (Linux) | `core/`, `linux/`, Cargo files change | `cli`: lints and unit tests of `linux/common` (store, settings, what each surface shows, panel text) and `linux/cli`, the `gahshomar` command line on a fixed date, and `linux/tests/dbus-smoke.sh`: the D-Bus service on a private bus, every method, both signals, and that `linux/dbus/*.xml` matches the service. `linux/tests/tray-smoke.sh`: `gahshomar tray` in English and Persian (title is the Persian date only, tooltip, menu, right to left, the day-number icon drawn at every size; artifact `tray-icons`). `gtk` (Fedora container, current GTK and libadwaita): lints, then `linux/tests/gtk.sh sweep` (11 window sizes from phone to desktop, portrait and landscape, Persian and English, normal and large text, plus dark; fails on overlap, parts sticking out, sideways scrolling, cut text, a pinned date missing a calendar, the wrong layout for the width, or any GTK warning) and `gtk.sh flows` (pick a day, months, the 3x4 month grid, Gregorian, pin, new/edit/delete event, export, settings, three panes, phone Pinned tap-to-pin, then every tour step in both languages, checking each against the app's state), filmed. Artifacts `gtk-screenshots`, `videos-gtk`. `gtk-oldest`: builds against GTK 4.14 / libadwaita 1.5 (Ubuntu 24.04). `gnome-shell` (Fedora container): checks `tables.js` matches the core, runs the extension's date logic under gjs against the core's golden dates, then `linux/tests/gnome-shell.sh`: the extension in a headless GNOME Shell, alone (date, month grid, 3x4 months, Gregorian, Today, occasions, app items hidden) and with the app's service (events, dots), in English and Persian (right to left); fails on any check or extension warning. Artifacts `gnome-shell-screenshots`, `videos-gnome-shell`. The extension and tray tests use the real date, so their pictures agree with the desktop's clock. `desktops`: `linux/tests/desktops/run.sh` installs the build as a package would and films each desktop with the mouse, in Persian and English, on the real date: GNOME (top-bar extension, app grid, app), Xfce (genmon date, tray, app), Sway with Waybar (Omarchy-style, tray), i3 with Polybar and i3blocks, and the first start with the whole tour; fails if `gahshomar open` starts the wrong app or the tour does not end as seen; captions from `qa/caption_video.py`, checked by `qa/media.py`. Artifact `desktop-films` | about 1 min (`cli`), about 10 min (`gtk`), about 20 min (`desktops`) |
| `linux-packages.yml` (Linux packages) | `core/`, `linux/`, `kde/`, app icons, Cargo files change | `aur`: builds the AUR package (both UIs) from the commit on Arch, installs it, runs `gahshomar panel` and checks every installed part (apps, launcher, D-Bus service file, GNOME extension, Plasma widget). `flatpak`: checks the vendored crates match `Cargo.lock`, builds the Flatpak (KDE runtime with GTK 4 and libadwaita built in) as Flathub would, installs the bundle and runs it, then Flathub's own checks (`flatpak-builder-lint` on the manifest, app info and built repo, `appstreamcli validate --pedantic`); artifacts `gahshomar-x86_64.flatpak`, `flathub-lint` | about 20 min (`aur`), about 45 min (`flatpak`) |
| `publish.yml` (in gahshomar.github.io) | every 10 min, only builds when master moved | Builds master, type check and unit tests again, publishes to gahshomar.org | under 1 min when it builds |
| `check-live.yml` (in gahshomar.github.io) | after every Pages deploy, daily, on demand | Waits until gahshomar.org serves the new commit, checks DNS, redirects and HTTPS, then runs the Playwright suite against the live site | 1 to 2 min |

A pull request that only touches `web/` runs only `web.yml`. One that only touches docs or
the v5 app runs none of these.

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
- **One run per change:** workflows run on pull requests and on pushes to master, not on
  every branch push as well; a new push to a pull request cancels its older run.
- **Only what a change can break runs:** each workflow has `paths:` filters. `qa/ci_paths.py`
  is the dependency map (Rust crates from `cargo metadata`, local actions and scripts, and
  other cross-project files such as the Garmin message the phone apps send); the Decisions
  check fails when a filter would miss one. Add a new workflow or cross-project file there.
- **Run it locally first:** `qa/local-ci.sh` runs, before you push, the Linux-runnable checks
  of every workflow your commit affects (same map, same commands) and lists what only CI can
  run. Required before every push (qa/review.md, section 1).
- **Cargo changes are checked, not assumed:** a path filter sees only that `Cargo.lock` or
  `Cargo.toml` changed. The iOS, Android and Windows workflows start with a `changes` job
  (`qa/ci_paths.py --affected`) that compares what their crates build with (`cargo tree`,
  versions and features) before and after; when a PR only adds a crate elsewhere, such as the
  MCP server, their slow jobs are skipped.
- **Heavy jobs wait for ready PRs:** the account gets 20 runners at once, only 5 of them Macs.
  On a draft pull request, `ios.yml` runs only `ui` and `android.yml` skips `videos`; the
  iOS `layout` and `watch` jobs and the Android videos run when the PR is marked ready for
  review, and on master. Keep a PR in draft while iterating; mark it ready to get the full set
  before merging.
- **Playwright uses every core** of the runner (4 workers instead of the default 2).

## Keeping the suite lean

Before adding a test, check that it checks something new, at the cheapest level that can see it:

1. **Date logic, events, .ics text:** a Rust unit test in `core/`. Milliseconds, and every
   app (web and native) shares the result.
2. **Something only the JavaScript side does** (formatting, storage): a vitest test in `web/test`.
3. **Behaviour a person sees in the browser:** a Playwright test in `web/e2e/app.spec.ts`.
   Each runs on a desktop and a phone. If the test checks data, timers or files rather than
   layout or touch, call `logicOnly(info)` so it runs on the desktop only.
4. **How it looks:** `web/e2e/visual.spec.ts` (screenshot comparisons against baselines
   rendered on GitHub's runner; they also feed the visual review before each release).
   Every width from 320 to 1600 px is checked by `web/e2e/fit.spec.ts`.
   **How it moves:** `web/e2e/flows.spec.ts` records a video of every main flow on a phone,
   a tablet and a desktop in both languages (`npm run videos`, CI artifact `videos`). A new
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

The visual comparisons only match on GitHub's runner (fonts differ between machines); when a
pull request changes the pictures on purpose, CI pushes new ones to `visual-baselines/<branch>`.
