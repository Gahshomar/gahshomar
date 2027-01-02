# Testing Gahshomar

Automatic branch CI runs on pushes to `master`, including merges. Opening, updating or
marking a pull request ready does not start tests. Manual dispatch is disabled. Release tags and scheduled
maintenance keep their own triggers.

Every job runs on GitHub's own machines (Linux, macOS, Windows). The only testing service from
outside that a workflow uses is Firebase Test Lab, in `devices.yml`, and only when it is configured.
No workflow uses BrowserStack.

## What runs where

Every workflow in `.github/workflows/` has a row here (`qa/check.py` fails when one is missing or a
row names a file that is gone). "Usual time" is a whole run on master in the last days of December
2026, the wait for a machine included; a limit is the job's `timeout-minutes`.

| Workflow | Runs when | What it checks | Usual time |
|---|---|---|---|
| `core.yml` (Rust core) | `core/`, `wasm/`, `ffi/`, `mcp/`, `linux/cli/`, `linux/common/`, Cargo files or `deny.toml` change | `cargo fmt`, `clippy` (native and wasm32), `cargo test` of every crate but the GTK app (unit tests and the golden tests in `core/tests/golden.rs`: Nowruz and the leap years against the official calendar, the Calendar Center's table for 1206 to 1498 and browser ICU4C, every day of the range round-trips and nothing converts outside it, and 1290 to 1303 have the months of the time: the dated documents in `core/tests/data/dated_documents.txt` give the days the core gives, the ones it does not give are listed with their reasons beside it, the one night sitting kept among them has the daytime heading of the day before beside it, and every year still fits between the same Nowruz days; the MCP server's tools, and its binary over stdio in `mcp/tests/stdio.rs`), then the official MCP Inspector calls the server as a second client and fails on unportable tool schemas (`mcp/tests/inspector/check.sh`), stand-alone and as `gahshomar mcp`. Before that, `cargo deny check advisories licenses sources` (cargo-deny at a named version; the policy is `deny.toml`, rule `dependencies-checked`): no crate in `Cargo.lock` has a known security problem or was withdrawn, each has a licence the file allows, and all come from crates.io. It reads the day's list of advisories, so it can fail for a crate the push did not touch | 1 to 3 min; limit 15 |
| `ics.yml` (Calendar files) | `core/` or Cargo files change | The .ics export, read by real parsers: ical.js (Thunderbird), Python icalendar, ical, vobject, the Radicale CalDAV server, and Node's ICU4C recomputing every date (`core/tests/ics/`) | under 1 min, in parallel; limit 15 |
| `web.yml` (Web app) | `core/`, `wasm/`, `web/`, the website's pages in `site/` (not its pictures), Cargo files change | Builds the WebAssembly package **once**, smoke-tests it in Node, then type check, unit tests (`web/test`, vitest against the real wasm), production build, and the Playwright suite (`web/e2e`): behaviour in Persian and English on a desktop and a phone, plus the visual comparisons. The tests of the first and the last month (`web/test/range.test.ts`, and `stops at the first and the last month it covers` in `web/e2e/app.spec.ts`) name no month: they find the two ends by asking the core, so a change of the core's range needs no change in them. `web/e2e/site.spec.ts` opens the website as it is published, with this build under `/app/` (`site/tools/preview.py`): the front page's date, countdown and occasions against the core on a fixed clock (just after midnight, east and west of UTC, at midnight without a reload, and no date when the core cannot be loaded), that nothing under the date moves when it arrives, on any day of a year from a small phone to a desktop, that nothing is cut at any width, and the Support page. `web/e2e/offline.spec.ts` visits the app once, cuts the connection, reloads and uses it (a month, a day, a new event, the other language), at `/` and under `/app/` of the website, whose other pages the service worker must leave alone; and it makes two builds that differ, serves the second from the first one's address and checks that it takes over by itself, without reloading a page that is open, and is what opens next, also offline. The last test, `web/e2e/real-clock.ts` (`npm run e2e:clock`, rule `site-date-from-core`), makes nothing up: it sets the runner's own clock (`web/e2e/real-clock.sh`, which refuses on any other computer) and looks at the web app and the front page in the runner's Chrome, left open over a midnight, frozen in the background for eight hours and then shown (the new day within 2 s), and open while the time zone changes, and at the installed app's address opened after midnight without a connection. Each is first seen on the old day; the lines `NEW DAY` in the log say how late each was, and a place still on the old day fails. The next step, which always runs, puts the clock and the zone back, and nothing comes after it. It cannot show a phone's own freezing of an installed app, or Safari | about 6 min, and about 2 more on the real clock; limit 20 |
| `devices.yml` (Device matrix) | Mondays at 03:17 UTC | Shared builds for nine Android and nine Apple simulator profiles, including watches, and up to five physical Android devices when Firebase Test Lab is configured. The app workflows below test every change; this wide sweep looks for what only other devices show. Recordings and contact sheets are in the `devices-*` artifacts. | 30 min to 2 hours; limits of 30 to 90 min per job |
| `macos.yml` (Mac) | `core/`, `ffi/`, Cargo files, the caption script or `ios/` change, except files only the iPhone, iPad and Watch apps use | Builds the Mac app and widgets once, with the TestFlight build's Xcode. The UI suite (macOS 27, the newest) checks the main window, menu bar, event editor, export, settings and widget gallery, every step of the tour, the sentence under a date before 1304, that everything is kept after quitting, and the menu bar with the whole Mac in dark mode; last, it lives through two midnights (see "The Mac over midnight"). The layout suite (macOS 15) runs the same tests, then checks both languages from 800 to 1920 points. Both upload screenshots and captioned recordings. | about 1 hour; limit 45 min per job |
| `mac-release.yml` (Mac, TestFlight) | `ios/mac-testflight-version.txt` changes | Not a test. First the job `tested`: `macos.yml` passed on master for the app that is built (see "A release waits for the tests"). Then it builds the Mac app for the App Store, checks the archive and uploads it to TestFlight, never to the App Store; `arrived` waits until TestFlight has the build and removes the certificate made for the upload | about 15 min; limit 90 for the build, 60 for the wait |
| `ios.yml` (iPhone, iPad, Apple Watch) | `core/`, `ffi/`, Cargo files or `ios/` change, except the Mac app's own files and the App Store page in `ios/appstore/` | Parallel jobs. `ui`: builds the core (UniFFI Swift bindings, xcframework), `swift test` of `ios/GahshomarKit` (the app's logic), then the UI tests in the iOS Simulator (`ios/GahshomarUITests`): behaviour in Persian and English, the tour, "Clear All" beside the title of the pinned dates and above the tab bar before anything is scrolled, the end of the pinned dates above the tab bar (three dates under the whole month, nine under the folded one), the sentence under a date before 1304 (`testOldDateNote`, on the iPad `testTabletOldDateNote`), screenshots of every screen and widget in light and dark; the website's and the App Store's pictures are made from this job's screenshots. `ui-system`: on the same iPhone, the eight UI tests that go through iOS's own screens or open the app many times (`SYSTEM_TESTS` in the workflow: the iPhone's search, Control Center, the Lock Screen, quick actions, Shortcuts, adding to the Calendar, the settings, and what is kept after reopening), which `ui` leaves out. `ipad`: the iPad's UI tests. `layout`: `testLayouts` on a small iPhone and an 11-inch iPad at every Split View and Slide Over width and at large text sizes, failing on overlapping or clipped controls, a pinned date missing either calendar, "Clear All" anywhere but beside the title over the pinned dates, or a phone list whose end stays under the tab bar. `small`: the UI tests on an iPhone SE with the oldest iOS on the runner. `watch`: builds the Apple Watch app and screenshots each page. `newest (iphone)`, `newest (iphone-system)` and `newest (ipad)`: the same UI tests on the newest iOS, the phone's in the same two parts, each job building the app with the TestFlight build's Xcode. `ui-system` and `newest (iphone-system)` then live through a midnight (`testMidnight`, see "The iPhone over midnight"), and `watch` through two with the watch app ("The Apple Watch over midnight"). `videos (<job>)` cuts and captions each job's recording on Linux and `ios-videos` puts the clips into the artifact `ios-videos`. A recording that cannot be read makes `videos (<job>)` and the run red, since those tests then have no film; the job that recorded it has a warning with the time it was last written (`ios/scripts/record.sh`). When the simulator does not open or close the app within XCTest's minute, the test opens it once more and goes on, and the run's page gets a warning (`openApp`); no test is run again, and only `testSearch` may repeat its search (see "The one test that may repeat"). Artifacts `ios-screenshots-<job>` for the visual review | 1 to 2 hours, mostly waiting for Macs; limit 95 per job |
| `ios-release.yml` (iPhone, TestFlight) | `ios/testflight-version.txt` changes; `ios-v*` tags | Not a test. First the job `tested`: `ios.yml` passed on master for the app that is built, which is the commit on the file's second line or else the one that changed it (see "A release waits for the tests"). `key` checks the App Store Connect key with Apple. `release` builds the iPhone app with its widgets and Apple Watch app, checks the archive (the watch app and both its architectures, privacy manifests, versions, entitlements), signs it with a certificate made for this one upload and uploads it to TestFlight, never to the App Store. `arrived` waits until TestFlight has the build and removes the certificate. Without the secrets it only builds and checks | about 30 min; limit 90 for the build, 60 for the wait |
| `requeue.yml` (Queue again) | after a red run of `ios.yml` or `macos.yml` on master | Not a test. GitHub sometimes has no Mac for a job: it is cancelled after 15 minutes or more without having started, and the run is red though no test failed. When that is all that is wrong with the run, `.github/scripts/requeue.py` queues those jobs again, three times at most. A job that ran is never run again, so a run with a failed test is left as it is | under 1 min; limit 5 |
| `ios-submit.yml` (iPhone, App Store page and review) | `ios/appstore/` changes, or the scripts and tools that send it or draw its pictures | Not a test: keeps the App Store page of the iPhone app as `ios/appstore/` says and hands a version to App Review, through Apple's API (`ios/scripts/asc-submit.py`). Every run starts with `status`, which only reads what Apple has and lists what still blocks a submission. With a file `ios/appstore/submit.txt` (version, build number, `manual` or `after-approval`; see `ios/appstore/README.md`) it goes on: a job without any secret makes the pictures with `ios/scripts/appstore-pictures.py` (artifact `app-store-pictures`, kept 14 days), from the screenshots of the newest run of `ios.yml` whose `ui`, `ipad` and `watch` jobs passed and that tested the app the build is (no file of the app differs between the two commits); then `prepare` sets the version, build, release type, age rating, price, texts and pictures, and sends only what differs. Only a push that changes what `submit.txt` says goes on to `submit`, which hands exactly that version and build to App Review and refuses when the build attached at Apple is another, is not valid or has expired, when the release type at Apple is not the file's, or when `status` still lists anything. Before `submit`, the job `tested` asks for more than the pictures do: the whole of `ios.yml` passed on master for the build's commit (see "A release waits for the tests"). Such a push stops before anything is sent when no run of the tests showed the build's app, or when master has moved on in `ios/appstore/`. Nothing is handed in twice: a version in review or further is left alone, and a run started again finds its own earlier submission at Apple. The submit job names the GitHub environment `app-store` and waits for an approval only if that environment has required reviewers. The scripts are tested against a stand-in for Apple and with stand-in screenshots in `qa/test_asc_submit.py` and `qa/test_appstore_pictures.py`, with the other tests of `qa/` | under 1 min for `status` alone; limits 10 to 45 per job |
| `ios-howto.yml` (iPhone and iPad how-to pictures) | `qa/howto/iphone.swift` or `qa/howto/ipad.swift` changes | Not a test: walks through the app on the newest iOS in English and Persian, for the how-to video of the device whose walk changed. Artifacts `iphone-howto` and `ipad-howto`: a picture after every step and the places of the touches | 15 min to over 1 hour (macOS runners); limits 45 and 60 |
| `mac-howto.yml` (Mac how-to pictures) | `qa/howto/mac.swift` changes | Not a test: walks through the Mac app on macOS 27 in English and Persian, for the Mac's how-to video, on a display with two pixels per point (`qa/howto/mac-retina.m`). Artifact `mac-howto`: a picture of the screen after every step and the places of the clicks | 10 to 25 min (macOS runners); limits 45 and 30 |
| `android.yml` (Android) | `android/`, `core/`, `ffi/`, Cargo files change; `android-v*` tags; Mondays at 02:17 UTC. The full set of tablet videos and the reproducible build only on tags and Mondays | Robolectric unit tests (`android/*/src/test`: logic, tour steps on screen, the sentence under a date before 1304 on every layout and in the assistant's answer, phone sync on the watch, the watch app left open or away over midnight, the app's language with Android's App languages, a long event name and the month grid at twice the text size, the Coming up widget for a Flip's outer screen at its full and half height, with what its taps ask for and how the manifest offers it, and its sentence for no events with the full stop at its end on a phone of either language, and WorkManager's receiver switched on at the app's start, so that placing the first widget changes nothing in the package) and screenshots of every phone, tablet, widget and watch screen in Persian and English (artifact `screenshots`), signed release APKs for phone and Wear OS (artifact `apks`), and on an emulator the `androidTest` smoke test plus a launch of the minified release build. The `released` job puts every widget of that minified APK on a screen (`scripts/released-widgets.sh`: the home screen's three, and the outer screen's Coming up at 361 x 399 dp in English and Persian), new and as an update, and fails on one that does not load, or that shows today's date and then loses it again while the test watches (6 s; the first widgets of a new installation went back to loading for a moment, rule `android-widgets-stay-loaded`). The app is opened once before its widgets are placed; a widget placed before the app was ever opened is not tried. On master each run publishes the APKs as a GitHub pre-release `android-v6.0.0-dev.N` (a tag `android-vX.Y.Z` names its own) | about 25 min; limits 20 to 45 per job, 60 for the reproducible build |
| `garmin.yml` (Garmin watches) | `garmin/`, `core/`, Cargo files or `web/e2e/real-clock.sh` change; Mondays at 04:17 UTC | `tables`: the generated files match the core. `devices`: downloads Garmin's watch definitions (the one job with Garmin's login) and caches them. `build`: checks what Garmin says about every watch in the manifest (`garmin/tools/check-devices.py`), builds the app for each of them, takes screenshots of six watches in the simulator, and runs the unit tests on three (a large screen, the smallest one, a touch watch without Up and Down). `midnight`: lives through a midnight on a real clock (`garmin/tools/ci-midnight.sh`, see "The new day on a Garmin watch"). `more-models`: screenshots of the other fēnix 8 sizes and the smallest screens. `all-models`, weekly and when the list of watches changes (`plan` decides): every watch in the manifest, each screen in English and Persian and a film. `store`, on master: the packages for the Connect IQ Store, signed with the release key, only after every other job of the run has passed and every watch is in `garmin/tested-watches.txt`; nothing is uploaded from here. Artifacts with the pictures, films and the package | 30 to 50 min; limits 115 (`build`), 40 (`midnight`), 75 (`more-models`), 105 (`all-models`), 40 (`store`) |
| `linux.yml` (Linux) | `core/`, `linux/`, Cargo files or `web/e2e/real-clock.sh` change | `cli`: lints and unit tests of `linux/common` (store, settings, what each surface shows, panel text) and `linux/cli`, the `gahshomar` command line on a fixed date, and `linux/tests/dbus-smoke.sh`: the D-Bus service on a private bus, every method, its signals (`SettingsChanged` for a changed setting that a panel shows, not for a pane's width), the same over `gahshomar applet` (what Omarchy's plugin reads), the answers to GNOME's Activities search, and that `linux/dbus/*.xml` matches the service. `linux/tests/tray-smoke.sh`: `gahshomar tray` in English and Persian (title is the Persian date only, tooltip, menu, right to left, the day-number icon drawn at every size; artifact `tray-icons`). `gtk` (Fedora container, current GTK and libadwaita): lints, then `linux/tests/gtk.sh sweep` (11 window sizes from phone to desktop, portrait and landscape, Persian and English, normal and large text, plus dark; fails on overlap, parts sticking out, sideways scrolling, cut text, a pinned date missing a calendar, the wrong layout for the width, or any GTK warning; a day of 1299 and one of 1285 have the core's sentence under the date on a phone and a tablet, today has none), `gtk.sh restart` (changes pinned dates, events and every setting through the app's controls, kills the app, opens it again: all still there and in order; empties the table, reopens: still empty), `gtk.sh drag` (drags the divider of the two panes with the mouse in the app as people run it, stops the app at once with SIGTERM, a normal close and Quit, or kills it a second later, and opens it again each time: the side column is as wide as it was dragged; then the same after moving the divider with the keyboard) and `gtk.sh flows` (pick a day, months, the 3x4 month grid, Gregorian, pin, new/edit/delete event, export, settings, three panes, phone Pinned tap-to-pin, then every tour step in both languages, checking each against the app's state), filmed. Artifacts `gtk-screenshots`, `gtk-recordings`. `gtk-oldest`: builds against GTK 4.14 / libadwaita 1.5 (Ubuntu 24.04). `gnome-shell` (Fedora container): checks `tables.js` matches the core, runs the extension's date logic under gjs against the core's golden dates, `linux/tests/extension-settings.sh` (the extension's settings code under gjs on a private bus, with the app's service in another home folder as a Flatpak's is: alone it follows the user's own file and starts nothing; once D-Bus has started the service it shows that service's settings, follows a change of them, has them again at the next login before the service runs, starts the service when the GTK or the KDE app opens so that a setting changed in it shows, and forgets them once the app is removed) and `linux/tests/cinnamon-open.sh` (the Cinnamon applet's code that opens the app, under gjs: with no `gahshomar` on PATH and nothing running, Open starts the app on the day through the service that D-Bus starts, New Event and Settings through the launcher's actions; a service that takes 7 seconds to start opens the app once, and one that cannot start leaves it to the launcher), then `linux/tests/gnome-shell.sh`: the extension in a headless GNOME Shell, alone (date, month grid, 3x4 months, Gregorian, Today, occasions, app items hidden, the sentence under 32 Khordad 1302 wrapped inside the menu and gone on today) and with the app's service (events, dots, and its results in the Activities search), in English and Persian (right to left), then with the service in a home of its own (the top bar follows that service's settings and a change of them); fails on any check or extension warning. Artifacts `gnome-shell-screenshots`, `gnome-shell-recordings`. The extension and tray tests use the real date, so their pictures agree with the desktop's clock. `desktops`: `linux/tests/panels.sh` presses every control of the panels' month popup (days, months, years, Gregorian, Today, opening the app, a changed language, a stopped service) in Persian and English, light and dark, and fails on cut text or any warning (artifact `panel-popup`); `linux/tests/mate.sh` runs the applet in a real MATE panel on each edge of the screen (the month opens beside the panel and inside the screen, every way of closing it, its menu, the tray icon that steps aside); `linux/tests/budgie.sh`, `lxqt.sh` and `cosmic.sh` do the same in a real Budgie, LXQt and COSMIC panel (COSMIC's and Budgie's on labwc), and `panels.sh` presses the LXQt month's controls too; `linux/tests/cinnamon.sh` does the same as `panels.sh` with the panel applet in a real Cinnamon, also in Persian on an English desktop, with the app as a Flatpak has it (no `gahshomar` on PATH: Open, New Event and Settings go through the D-Bus service and the launcher), and checks that the tray icon steps aside for it (same artifact); `linux/tests/omarchy4.sh` runs the plugin in Omarchy 4's own shell (on labwc, as its compositor isn't in Fedora) with the bar at each edge, presses the month's controls and keys, and removes and adds it with Omarchy's own commands; `linux/tests/walker.sh` asks the Walker launcher's data provider for events, occasions and dates and opens one; and `linux/tests/desktops/run.sh` installs the build as a package would and films each desktop with the mouse, in Persian and English, on the real date: GNOME (top-bar extension, app grid, app, Activities search), Xfce (Gahshomar's panel plugin with its month, tray, app), Cinnamon, Budgie, LXQt and COSMIC (the panel applet with its month, app), Omarchy 4 (the plugin on its bar with its month, app), Sway with Waybar (as on Omarchy 3, tray), the Walker launcher as Omarchy 3 sets it up, i3 with Polybar and i3blocks, and the first start with the whole tour; fails if `gahshomar open` starts the wrong app or the tour does not end as seen; captions from `qa/caption_video.py`, checked by `qa/media.py`. Artifact `desktop-films` (of a film that failed: its stills so far, its log and the screen as it was then, `*-failed.png`). `new-day`, a job of its own: the service and its signal, the search, the output for bars, the tray icon, the GTK app and the GNOME extension over midnight on the real clock (see "Linux and KDE over midnight"; artifact `new-day`) | about 35 min in all: about 1 min (`cli`, limit 15), about 10 min (`gtk`, limit 40), limit 30 (`new-day`, after `gtk` and `gnome-shell`), about 35 min (`desktops`, limit 60) |
| `kde.yml` (KDE Plasma) | `kde/`, `core/`, `mcp/`, `linux/` (not the GTK app, the GNOME extension, packaging or tests, except `linux/tests/new-day.*`), `web/e2e/real-clock.sh`, the caption scripts or Cargo files change | On Arch Linux, with the current Plasma, Qt and Kirigami, in a headless session: lints and the model's tests (also that the selected day moves along with the month and year), then the app, its Plasma applet and its KRunner runner. Width sweeps from a phone to a wide desktop in Persian and English at normal and large text, failing on overlapping, spilling or cut text; screenshots of every screen in light and dark; the applet's Open, New Event and Settings with the app as a Flatpak has it, no command on PATH and nothing running, so that D-Bus starts the service and that the app (`kde/tests/applet-open.sh`); the runner called over D-Bus as KRunner calls it; the app killed and opened again with pinned dates, events, settings and pane widths kept; pinned rows moved by mouse, touch and keyboard; the installed applet loaded by `plasmoidviewer`; and the main flows filmed with captions, checked by `qa/media.py`. `new-day`, a job of its own after that: the app and the applet over midnight on the real clock (see "Linux and KDE over midnight"; artifact `new-day`) | about 22 min, limit 45, then `new-day`, limit 40 |
| `cli.yml` (Command line on macOS) | `core/`, `mcp/`, `linux/cli/`, `linux/common/`, `HomebrewFormula/`, Cargo files change | `lint` (Linux): the Mac code compiles and passes clippy for Apple silicon, and compiles for Intel. `mac`, only when `linux/cli`, `linux/common`, the formula or the workflow itself changed: the Homebrew formula installed from the commit and `brew test`, that `gahshomar` and `gahshomar mcp` show what the Mac app saved in its App Group (written with `defaults`, as the app does), and films of the command in Terminal, captioned on Linux (artifact `mac-cli-videos`). The Windows command is tested inside the Store package in `windows.yml` (`CliTests`, artifact `windows-cli-videos`) | about 5 min of macOS runner, 5 to 30 min with the wait for it; limits 15 and 25 |
| `windows.yml` (Windows) | `core/`, `ffi/`, `windows/`, `linux/cli/`, `linux/common/`, `mcp/`, the caption scripts, Cargo files or `.cargo/config.toml` change | `build`: the core for x64 and ARM64 with its C# bindings, a look at every program in both packages that stops the build when one needs the Visual C++ runtime, which a clean Windows lacks (`windows/scripts/needs_no_runtime.py`), the logic tests of `GahshomarKit`, the WinUI 3 app as an MSIX signed with a certificate made for the run, an older version installed and updated to this one with everything kept, then the UI tests with screenshots and recordings, the `gahshomar` command inside the package (`CliTests`), Microsoft's Windows App Certification Kit (reported, not required), and the new day on the real clock (see "Windows over midnight"). `widgets-board` runs `windows-widgets.yml` with that package; `cli-films` and `captions` put the caption band on the films and check it. `release`, on master, after every other job but `store-package` has passed: the tested x64 package as a GitHub pre-release `windows-v6.0.0-dev.N` with its test certificate. `store-package` names the package for the Store `windows-store` when both widget tests passed too (see "A release waits for the tests"). Nothing goes to the Store from here | about 65 min, and about 5 more on the real clock; limit 75 (`build`, which took 49 before that), none for `release` |
| `windows-widgets.yml` (Windows widgets) | called by `windows.yml`; by itself when its own script or the caption scripts change | On Windows 11 (ARM), which has the Widgets board that Windows Server lacks: `board` pins Gahshomar's widgets on the real board and uses them; `palette` uses the app's extension in the PowerToys Command Palette; both end with a midnight on the real clock (see "Windows over midnight"); `captions` captions the films. The board and PowerToys are Microsoft's and change, so a failure of these jobs does not turn the run red: read each job's own result. A release needs both passed | about 18 min, and about 4 more on the real clock; limits 60, 40 and 15 |
| `windows-release.yml` (Windows, Microsoft Store) | `windows-v*` tags, except the test builds' `windows-v*-dev.*` | Not a test. First the job `tested`: the tag's commit is on master and `windows.yml` passed there for the same app (see "A release waits for the tests"). `store` builds the x64 and ARM64 bundle and, when the Partner Center secrets and the Store's product number are set, submits it; without them it only builds (artifact `windows-store`). Since 2027-01-02 `tested` also needs the Widgets board and the Command Palette test passed, and asks the maintainer in an issue when they did not. It has not run yet | no run yet; limit 60 |
| `linux-packages.yml` (Linux packages) | packaging files, install scripts, desktop and D-Bus files, the GNOME extension, the panel applets, the Plasma widget, app icons or Cargo files change; Mondays at 05:17 UTC | `aur`: builds the AUR package (both UIs) from the commit on Arch, installs it, runs `gahshomar panel` and checks every installed part (apps, launcher, D-Bus service file, GNOME extension, Xfce, MATE, Cinnamon, Budgie, LXQt and COSMIC applets, Omarchy's plugin, Plasma widget). `flatpak`: checks the vendored crates match `Cargo.lock`, builds the Flatpak (KDE runtime with GTK 4 and libadwaita built in) as Flathub would, installs the bundle and runs it, checks that Plasma's search (KRunner) is exported and answers from the sandbox (`kde/flatpak/krunner-smoke.sh`), then Flathub's own checks (`flatpak-builder-lint` on the manifest, app info and built repo, `appstreamcli validate --pedantic`); artifacts `gahshomar-x86_64.flatpak`, `flathub-lint` | about 20 min; limits 60 (`aur`) and 90 (`flatpak`) |
| `site.yml` (Website pictures) | the website, the web app's sources, `core/`, `wasm/` or Cargo files change; after a green master run of the iPhone, Android, Garmin, Mac, KDE or Windows workflow | `pictures`: builds the web app and photographs it (`site/tools/capture-web.mjs`), takes each app's newest pictures from its own master run (artifact `website-shots`, `site/tools/app_shots.py`), frames them and commits what changed to `site/shots` ("Website pictures from ..."). `sync`: the site builds (`site/tools/build_site.py`) and no picture is older than the app it shows (`site/tools/check_sync.py`). It reads no text of the pages: those are tested in `web.yml` | about 4 min; limits 30 and 5 |
| `decisions.yml` (Decisions) | every push to master; after each run of an app workflow that makes videos | `static`: the tests of `qa/` (`pytest qa`, which hold the checks and the release scripts true), then `qa/check.py`: every rule of `qa/decisions.yml` that a script can see. `videos`: the caption band on each video artifact of the app run that just ended (`qa/media.py`), reported as the commit status "decisions / videos" | 1 to 3 min; limits 20 and 40 |
| `publish.yml` (in gahshomar.github.io) | every 10 min, only builds when master moved | Builds master, type check and unit tests again, publishes to gahshomar.org | under 1 min when it builds |
| `check-live.yml` (in gahshomar.github.io) | after every Pages deploy, daily, on demand | Waits until gahshomar.org serves the new commit, checks DNS, redirects and HTTPS, then runs the Playwright suite against the live site: the web app, and the website above it (`web/e2e/site.spec.ts`), which is the only test of the two as that repository puts them together | 1 to 2 min |

## A release waits for the tests

Nothing is signed with a real key, uploaded or published before the app's own tests have passed
on master for the same app files (rule `release-needs-passing-tests`; `qa/check.py` fails when a
job that names a secret does not wait).

- **Tests and release in one run** (`android.yml`: `release` and `play`; `garmin.yml`: `store`;
  the test builds of `windows.yml`: `release`): the releasing job `needs` every other job of the
  run, so a failed, cancelled or skipped one leaves it out. Android's `build` job signs the APKs
  before the tests, because the tests run the very APKs that are released; they leave the run
  only through `release` and `play`.
- **A version file or a tag starts the release** (`ios-release.yml`, `mac-release.yml`,
  `windows-release.yml`, and handing a version to App Review in `ios-submit.yml`): such a push
  starts no tests. A first job `tested`, without any secret, runs
  `.github/scripts/release_gate.py`, and everything else waits for it. The release commit must be
  on master. The run that counts is the newest run of the app's test workflow (`ios.yml`,
  `macos.yml`, `windows.yml`) for a push to master whose commit has the same app files, which
  are the files under that workflow's `paths:`, and that had a machine for every job. It must
  be green. The gate does not wait: while that run is still going it stops, and the release job
  is started again ("Re-run failed jobs" on its page; it is no test) once the tests are green.

- **Windows needs its widget tests too.** `board` and `palette` of `windows-widgets.yml` may fail and master
  stays green, daily work goes on, and the test builds of `windows.yml` still come out. A Windows release and the
  package for the Store need both passed: see "When the Widgets board or the Command Palette test failed".

When the gate stops, its message names the test workflow, the commit, the run and what to do:

| It says | Then |
|---|---|
| No run tested this app | Release a commit whose app the tests have run for (the tests start when a file under the workflow's `paths:` changes on master) |
| The tests have not finished | Wait for the run, then start the release job again |
| The tests did not pass | Fix what failed and merge it; release the commit whose tests pass |
| A failed test was run again | The same: that run never counts, green or not, because a failed test is fixed and not tried again |
| Not every test ran: GitHub had no machine | See below |
| Widgets board or Command Palette did not pass, or did not run to its end (Windows) | See below: only the maintainer's yes lets it out |

**When GitHub had no Mac.** A job that waited for a Mac and was cancelled before it started has
run nothing: it has neither failed nor passed, so the release waits for it. `requeue.yml` queues
such jobs of `ios.yml` and `macos.yml` again by itself, three times. After that there are two
ways, and no third: a person queues them again on the run's page ("Re-run failed jobs"), which is
allowed only when no job that ran is among the failed ones (GitHub would run that one again too,
and the gate then refuses the run for good); or the next change to the app starts a new run,
which tests it anew. No list of exceptions lets a release out on tests that did not run.

**When the Widgets board or the Command Palette test failed** (issue #396). The gate reads the results of the jobs
`widgets-board / board` and `widgets-board / palette` in the very run of `windows.yml` that counts, and of runs of
`windows-widgets.yml` by itself that began after it for the same app files. A failure stays one, also when the test
passed later. Then:

- **Which package may go to the Store.** Each run of `windows.yml` on master has the artifact
  `windows-store-unchecked`, which must not be submitted. When all its jobs and both widget tests passed the first
  time, the job `store-package` adds the same package as **`windows-store`**: only that one may be submitted. When it is
  not there, the run's summary says why. A run in which another test failed and was started again never has one, and no
  yes changes that. The run is green either way. Older runs, without a job
  `store-package`, have a `windows-store` that was named before the widget tests: do not submit those.
  The name is not taken back later. Before submitting by hand, look for runs of `windows-widgets.yml` by itself that
  began after that run for the same app files, and for later tries of the run itself: if `board` or `palette` failed
  there, do not submit the package, and ask the maintainer as below.
- **A tag.** `windows-release.yml` stops before it builds anything and opens an issue with the label `question`, once
  for each release, that names what failed. For a package of `windows.yml` that is to be submitted by hand, whoever
  wants to submit it asks in the same way: a failure on an ordinary day asks nobody.
- **The maintainer's yes**, and nobody else's, is written into `qa/windows-released-anyway.json` on master:

  ```json
  [{"commit": "<all 40 characters: the tag's commit, or the commit of the windows.yml run>",
    "failed": {"Widgets board": {"https://github.com/Gahshomar/gahshomar/actions/runs/<run>": "did not pass"}},
    "answer": "https://github.com/Gahshomar/gahshomar/issues/<issue>#issuecomment-<comment>",
    "on": "<day of the answer>"}]
  ```

  `failed` names each test (`Widgets board`, `Command Palette`) with every run the message names and what the message
  says of it there: `did not pass` or `did not run to its end`. It counts for that commit, those tests, those runs and
  those results only: a yes to a test that had no machine does not cover its failure when it is queued again.
  `qa/check.py` checks the form. Then start the job again that had stopped
  (`tested` of the release, or `store-package` of the `windows.yml` run: "Re-run job"; neither is a test). Nobody but the
  reviewer of that change checks that the linked comment really is the maintainer's yes.
- **Without a yes:** fix what failed. When the fault was in the app, the fix starts `windows.yml`, and the commit whose
  tests pass is released. When it was in the widget test itself (`.github/scripts/widgets-board/`,
  `windows-widgets.yml`), the fix starts only `windows-widgets.yml`, and a pass there does not clear the failure: the
  release waits for the maintainer's yes or for the next change under the `paths:` of `windows.yml`, which tests the app anew.
- The job `widgets-board / captions` only captions the films of these two tests. Its result neither stops a release nor lets one out.

## The iPhone over midnight

`ios/scripts/midnight-test.sh` (rule `control-turns-after-midnight`, issue #378) is the last test step of
`ui-system` and `newest (iphone-system)`, when their other tests have passed. It restarts their
simulator with the Mac's clock on 23:40 of the day before, and sets the clock right again at its end, also
after a failed test, and after 38 minutes, when it stops a test that hangs. If GitHub kills the step
first, or the clock could not be set, the next step (`midnight-test.sh restore`, which always runs) does
it from the times kept in a file. If that fails too, a warning says so.

`testMidnight` puts the 2 x 2 widget on the Home Screen, closes the app and waits. From 00:02 it looks at
the Control Center controls, the Home Screen widget and the Lock Screen's line, until 00:12 at most. One
still on the old day then fails the test, and so does a clock that was put right in between. The step took
18 minutes in `ui-system`, and the whole job 49 (run 53206837608); it began at 23:45 then, so it now takes
about 5 more.

**The app is closed for certain, or the test fails.** In run 53218519912 XCTest could not close it on iOS 27:
"Failed to terminate" after its minute, and the test ended at 23:51. Why is not known. So `testMidnight`
still asks XCTest first, but its failure there is only a warning. What counts is the Mac's own list of
processes, which the script reads every second. An app that is still there about 10 seconds after XCTest has
finished or given up is ended by the script: `simctl terminate`, 20 seconds later `kill`, 10 later
`kill -KILL`. When the app is not gone within two minutes, was never seen running (then the script looks for
the wrong name), or ran again before the first look after midnight, the test fails and says so. The lines are
under "The app's process".
The clock starts at 23:40 because that Mac needed 6 minutes 21 until XCTest gave up, and closing the app and
looking at the four places can take 6 more; the places have to be read by 23:58:30.

**When no test began, xcodebuild is started once more**, for the iPhone, the watch and the Mac. In run 53271518401
XCTest's own runner crashed before the first test, at 23:44:59. A test that began is never run again. The clock is not set
back for the second start, because the simulator has planned its updates with it. So there is one only before 23:47
for the iPhone, 23:56 for the watch and 23:05 for the Mac, and the step takes no longer than its limit. The result
has a line that says it ("no test began at the first start"); the result bundle is the second start's. When no test
began in the end, the step fails with "nothing was tested" and the reason.

- In the log, the lines that start with `MIDNIGHT` are the result: what each showed before and after and
  when, and the path: whether the control was given the new day before Control Center was opened. The
  widgets' and controls' own lines (category `midnight`, only the day) and iOS's are above them.
- **The control has to turn by itself.** Seen on iOS 26 (run 53206837608, `MIDNIGHT: path: a widget's
  timeline`): the control had the new day at 00:00:46, and Control Center was opened only after the first
  look at 00:02:02. So when the log says that it was given the new day only after the test began to open
  Control Center (`MIDNIGHT: opening Control Center`, printed just before), or at no time, the job fails,
  with the reason between two lines of `#` and on the run's page. No run on iOS 27 had got this far when
  this was written.
- That line proves it for **at least one of the two controls**, the small or the large one: both write the
  same line into the log. Nor does the test see it when the other one turned only as Control Center was
  opened, because it looks at them after that.
- A log with a gap is not a control that is late. When the simulator's log does not reach from before
  midnight to the opening of Control Center, or iOS says that it dropped messages, the same place says "NOT KNOWN"
  with what is missing. That is a warning and the job passes. When iOS's lines are there and only ours are
  missing, the log is whole and the job fails.
- **Read the lines even when the job is green.** Whatever could not be placed is a warning, "not checked",
  and without the control the test is skipped. `testLockScreen` places the Lock Screen's line. It used to
  touch the date while iOS's editor was still opening, in the run above and in five runs on iOS 27, and was
  skipped then. It now waits for the editor, and touches the date once more when no list opens. That is one
  more touch inside the test, not the test again. With that it passed on both versions in run 53218519912.
- It does not cover the background refresh, which a simulator never runs, nor an iPhone without a
  Gahshomar widget, nor how long iOS lets a locked iPhone wait or how it limits reloads. No test can
  promise that a real iPhone's control turns at midnight, as iOS does not.

## The Apple Watch over midnight

`ios/scripts/midnight-test.sh watch` (rule `apple-watch-turns-at-midnight`, issue #379) is the last test step of
`watch`. It erases the simulators, so that no events from the iPhone are left on the watch, sets the Mac's clock to 23:50 of two days before and starts `testMidnight` of
`ios/GahshomarWatchUITests` on the 46 mm watch. The clock, and the time zone, are right again at its end or in the
step after it, as for the iPhone. It took 13 minutes in run 53271518401, the first that passed (stopped after 21). A stale date fails it:

1. **Open and untouched.** Today is on the screen, last touched about 45 seconds before midnight. The app has to
   be in front still when the new day is seen.
2. **In the background.** Home is pressed, again if the app stays in front (in run 53271518401 the second press put it
   away), and as a last way the watch's Settings are opened; the picture `midnight-2-away` shows what is there then. An app that is in front 3 seconds before midnight, or
   20 seconds after it, fails it.
   The clock goes to 23:58 of the same day, midnight passes, and the app is shown again.
   When watchOS ended the app meanwhile, this is a warning, "the background is not checked", and not a failure.
3. **Another time zone,** with the app open: Honolulu, where it is still the day before. When the Mac's zone cannot
   be changed, or the simulator does not tell its programs of it, this is a warning, "the time zone is not checked".

Each time the weekday, the date, the first item of Coming up and its days left have to be right. The lines that
start with `MIDNIGHT` say so, and how many seconds late it was. Read them, and the warnings, also when the job is
green. "The app is not in front any more" means that the test saw nothing of an open app. Without the result
lines of 1 and 2 (for 2 also the warning) the step fails.

The first run on master (53259387268) found that the open app showed tomorrow, at every hour: watchOS had been given
only midnights to come, and it draws the first date of such a list at once, though Apple's documentation says that it
takes the current date. All other watch tests had a fixed day. So `testWatchOnTheClock`, in the normal watch steps on
both sizes, starts the app without one and compares it with the clock, and `DayTimelineTests` checks the list and the day.

What it does not show:

- **The complications on a watch face.** No test here puts one on a face, and Apple documents no way for a test to do it.
  The unit tests (`DayTimelineTests`) check the days and midnights they get, over changed clocks and a journey.
  Whether and when watchOS draws them is not checked.
- **The wrist down (Always On).** The app is inactive then, and watchOS draws only what it was told ahead. By
  Apple's documentation that lasts usually two minutes, an hour at most, and an update may be late. Not tested.
- **Sleep, and a real watch.** Apple does not promise when a new day is announced; after sleep it is on waking.
- **A change of the time zone while the app is closed.** The complications are right at the next midnight of the old
  zone, or when the app is opened. watchOS may run a reload late.
- **A picked day in the converter over midnight.** The converter goes to the new today; that is not tested.

## The Mac over midnight

`ios/scripts/midnight-test.sh mac` (rule `mac-turns-at-midnight`, issue #379) is the last test step of `ui` in
`macos.yml`. It starts the Mac app without the tests' fixed day and sets the clock to 23:58 each time the test is
ready, so a slow Mac is not too late. Then midnight really passes. The clock and the time zone are right again at its
end or in the step after it, which always runs. The real time comes from a file that the step "The tests' day on the
Mac's clock" writes first. It should take about 8 minutes (an estimate; stopped after 13). A stale date fails it:

1. **The window open and untouched.** The window, the menu bar item and the Dock's picture have to turn.
2. **The window closed.** The menu bar item and the Dock's picture have to turn. Then the menu bar's panel and the
   window, opened again, have to be on the new day.
3. **Another time zone,** with the window open: Honolulu, where it is still the day before. When the Mac's zone
   cannot be changed, or macOS did not tell the test of the new one and the app did not follow, this is a warning,
   "the time zone is not checked".

In the window the weekday, both dates, the first item of Coming up with its days left and the mark of today are
checked, before and after. Each place has 75 seconds, as the app looks at the clock every minute in case macOS's
notice does not come. The lines that start with `MIDNIGHT` say how late each was. Read them, and the warnings, also
when the job is green; without them the step fails. The app's own lines (`app <day>`) say when it asked the
desktop widgets to reload.

What it does not show:

- **The number in the Dock.** It is a picture, so the test only sees that it is another one than before midnight. Look at
  the pictures `midnight-*-screen`. When the Dock cannot be read, this is a warning, "the Dock is not checked".
- **The desktop widgets.** Apple documents no way for a test to place one. The unit tests (`DayTimelineTests`)
  check the days and midnights they get, over changed clocks and a journey. Whether and when macOS draws them is not
  checked.
- **A change of the time zone while the app is closed.** The widgets then turn at the old zone's midnights until they
  ask for their next timeline: at the next midnight of the old zone at the earliest, or when the app is opened.
- **Sleep.** GitHub's Macs are not put to sleep here. By Apple's documentation the notice of a new day comes on waking, and
  the app also looks at the clock then.
- **After Quit** there is no menu bar item, and the Dock shows the app's icon without a date.

## The new day on a Garmin watch

`garmin/tools/ci-midnight.sh` is the job `midnight` of `garmin.yml`, which the store package waits for as for every other job. It sets the runner's clock to
just before midnight and starts the simulator of a Forerunner 965 three times: with Today open, with the
converter, and with the glance. Nobody touches them. Each must show the old day before midnight and the new
one after it, drawn because the app's own timer saw it. After the first midnight the wake-up of 00:01 must publish the new
day, and a small watch face must then show it. The run's page says how many seconds each was late, and the
artifact `garmin-midnight` has the logs and pictures.

- "The date is stale" and "the app crashed" are faults of the app. "The simulator did not ..." means that the
  test could not see it. "The new day was seen but not drawn" can be either: `qa/check.py` makes sure that the
  app asks for the drawing. All of them fail the job, and nothing is tried twice.
- When the wake-up does not come by itself within half a minute, the test sends it from the simulator's menu, and
  says so. Then it shows what the wake-up does and the time that was asked for, not that the watch keeps to it.

What it does not show:

- **How late a real watch is.** Garmin's documentation does not promise when a wake-up comes, nor what
  sleep mode or a low battery does to it. No test here uses a real watch.
- **A change of the time zone.** The app and the glance turn within half a minute while they are on the
  screen. Other watch faces get the date only when the app or its glance is opened, or at the next
  wake-up, which is still at the old zone's midnight. This is accepted (rule `garmin-battery`). The unit tests
  cover an earlier and a later day, not a zone.
- **The glance on watches with little memory.** Garmin draws it there once and closes it, and decides
  alone when to draw it again. Until then it can show the day before.

## Windows over midnight

`MidnightTests` (rule `windows-turns-at-midnight`, issue #379) is a required step of `windows.yml`. It makes nothing
up: `.github/scripts/windows-clock/clock.ps1`, which refuses on any other computer, sets the runner's clock to
23:59:30 of a later day (about six days ahead at the end) and the app is left alone over midnight, over a jump of
eight hours and over a change of the time zone, once in English with its window open and once in Persian with it
closed. The window's today, its first Coming up item with the days left, the notification-area icon's name, the Jump
List's picture (`today-<date>.png`) and the taskbar badge (compared with the badges of the three days) must say the
old day before and the new one within 45 s after: the app looks every 20 s. What a closed window and its badge say is
looked at when it is opened again. The icon's name must hold no other day either: Windows 11 puts the tooltip an icon
appeared with before every later one. The next step always runs and puts the zone, the clock and the time services right;
if it cannot, the job fails, so nothing is released.

- The lines `NEW DAY` in the step's log say how late each place was. `STALE` names a place on the old day and fails.
  The lines with `InitialTooltip` only say what Windows has written down for the icon; they never fail.
  `NOT CHECKED` is a warning and never a pass; only the badge may be that, and only when there was none at the start;
  one that is gone when the window is opened again fails.
- The board and the palette go over midnight at the end of their jobs in `windows-widgets.yml`: with the app
  running, and with it ended just before and the board or the palette opened after. Those jobs may fail, so read
  their lines `NEW DAY`.
- **Real sleep is not tested**: a hosted runner cannot sleep. The jump of eight hours stands in for it, as the
  app's timer only reads the clock. Microsoft promises no longest delay for that timer (`DispatcherQueueTimer`).
- **When the app ends**, the Jump List's Today gets the app's plain icon, without a number (issue #396).
  `ShellTests.JumpListAfterQuit` looks at it: today's number after the start and with the window closed, the plain
  icon as soon as the process has ended by Quit in the icon's menu, the number again after the next start, and the plain icon
  once the app has answered the message with which Windows signs out (sent to the app alone; nobody signs out).
  After a crash, or when Windows ends the process without a word, the old number may stay.
  When Quit has not ended the app after eight seconds, the app writes that to its `crash.log` and ends itself; the
  test fails then too. `ShellTests.TrayMenu` chooses the menu's other two entries.
- The Jump List is checked by the file the app gives Windows (`today-<date>-<l or d>.png`, `today-plain.png`), not by
  opening the menu: the app deletes the other pictures only after Windows has saved the list. What Start's search shows
  after Quit is in the picture `shell-start-after-quit-*.png`, to be looked at.

## Linux and KDE over midnight

`linux/tests/new-day.py` (rule `linux-turns-at-midnight`, issue #379) is the job `new-day` of `linux.yml` (in a Fedora
container) and of `kde.yml` (in an Arch one), with the apps those workflows have just built. No date is made up and
nobody touches anything. Every place must show the old day, and then the new one in time: the date, and where it has
them today's mark and the days left to an event.

| Place | Looked at by | In time |
|---|---|---|
| D-Bus service, its signal `DayChanged`, GNOME's search | its answers on the bus | 10 s (it looks every 2 s) |
| `gahshomar panel --watch`, tray icon | its output; title, tooltip and icon on the bus, asked again only after the tray's signal that they are new, as a panel does | 40 s (every 30 s) |
| GTK app, KDE app | the texts in the window, said by the app's own test mode | 40 s (every 30 s), 15 s (every 5 s) |
| GNOME extension | the top bar and its menu, left open, in a headless GNOME Shell | 40 s (every 30 s, or with the service's signal) |
| Plasma widget | the texts of a copy of it in `plasmoidviewer` | 10 s (with the signal) |

It goes over a midnight that is really waited for, over eight hours at once, and to another time zone and back. For
the extension and the widget there is then a midnight with the service ended just before: the extension has its own
timer, and the widget asks again every five minutes, so it may be up to five minutes late. If anything has started the
service again by midnight, that is `NOT CHECKED`.

- A container has the computer's clock but may not set it, and cannot stop network time. So
  `linux/tests/new-day.sh` runs on the runner itself and sets the clock with `web/e2e/real-clock.sh`, which refuses
  anywhere but there. The next step always puts it right, before anything is uploaded. The time zone is the
  container's own.
- The lines `NEW DAY` in the step's log and on the run's page say how late each place was. `STALE` names a place on another day
  and what it showed. `NOT CHECKED` is a place that could not be looked at: it never counts as passed and
  fails the job too. Nothing is tried twice.
- At your desk: `linux/tests/new-day.py --rehearse .../libfaketimeMT.so.1 OUT target/debug service signal search panel tray`
  gives only the test's own programs a made-up time. It leaves out the time zone outside a container.

What it does not show:

- **A real sleep**: a hosted runner cannot sleep. The eight hours stand in for it, because these places only look at the
  clock, by timers that stand still meanwhile. After waking they may be as late as their timer is long.
- **The applets of Xfce, MATE, Cinnamon, Budgie, LXQt, COSMIC and Omarchy**: they have no clock of their own and turn
  with the signal `DayChanged`, which is tested. That each of them then draws the new day, also when the service was ended
  before midnight, is not tested yet.
- **The app as a Flatpak.** In there `/etc/localtime` stays what it was when the app started, so the apps read the
  computer's zone from `/run/host/monitor/timezone`, which Flatpak keeps current. A unit test of `linux/common` reads
  such a file; the KDE app's own reading of it has no automatic test, and no test runs a real Flatpak through a change
  of the zone.
- **`gahshomar mcp`**: after a changed zone its answers may be in the old one for up to five minutes.
- **GNOME's search page** itself: only what the service answers it is looked at.

## The one test that may repeat

A failed test is never run again: it is fixed. Since 2027-01-01 there is one exception, `testSearch` of
the iPhone app (rule `only-test-search-repeats`, decided in issue #354), because the simulator's own
search sometimes has the app's entries only after ten minutes, or not at all, and one such job stopped
every iPhone release. It repeats its search inside itself; no job and no other test is started again.
(When no test began at all, the newest iOS's job and `midnight-test.sh` start xcodebuild once more: that repeats no test.)

1. It saves an event that no other test has, leaves the app, opens it again and waits, five minutes at
   most, until the app finds the event in the index itself (`-GahshomarSearchProbe`, a launch argument
   that only this test gives). If the app does not say within about 20 seconds that it asked for the
   event to be written, or the write was refused, the test fails and says that the app is at fault. If it
   asked and has no answer yet, the simulator's search is slow: the test goes on. An answer counts only
   for the write it belongs to. If what the app says cannot be read, or not which write it is about, that
   is not known: the log says so, an older reading never stands in for it, and where the test needs to
   know it (during this wait, and before a repeat) it fails with that reason. The app says it over the event editor too, which the second search leaves open.
2. It searches, and looks at the results of a search for a minute or more, typing the last letter again.
   Only when they have nothing for the words, or the search's screen does not work, it ends the search,
   goes back to the app and reads anew that the app, since it was left for this search, asked for the
   write and was not refused. If that cannot be read there is no repeat, and the test fails. Then it
   waits half a minute, and while the app does not find the event in the index up to two and a half
   minutes more, and searches again: four times at most in the whole test, and none is begun once
   20 minutes have passed.
3. Each repeat is a warning in the log and on the run's page, "testSearch repeats its search", with its
   number, the reason and what the app says of the index.
4. Two smaller things are asked for again and are not counted among the four. Both are warnings too. A
   search that opens without its field is closed and opened again, five times at most for each search
   ("testSearch opened the search again", with the count). When the simulator does not bring the running
   app back to the front within XCTest's minute, it is asked once more (`bringBack`, "The simulator did
   not bring the app back"); a second loss fails the test. An app that iOS ended meanwhile, or that
   crashed, is not started again: the test fails and says that the app no longer runs, not that it
   failed to write to the search.
5. A wrong date fails at once. The deleted event may stay in the results for some seconds: it is looked
   for five times in the same search, and if it is still there the test fails. When the last repeat
   finds nothing the test fails, the job is red, and the release gate stops as for any other test.

At worst the test takes about 35 minutes, by an estimate that no run has measured yet; the limits of the jobs that run it (`ui-system`, `small`,
`newest (iphone-system)` and the iPhones of `devices.yml`) leave room for that. The rule's check reads the
texts of the workflows, scripts and UI tests and finds the usual ways to repeat a test, not every one.

## How the runs are kept fast

- **No downloads during a build.** `wasm-pack` used to fetch wasm-bindgen and binaryen itself,
  with no timeout; once that hung for 13 minutes. `.github/actions/wasm-tools` installs
  wasm-pack, the wasm-bindgen CLI that matches `Cargo.lock`, and `wasm-opt` (cached) up front,
  and builds run `wasm-pack build --mode no-install`, which fails instead of downloading.
- **Jobs have a time limit** (`timeout-minutes`), so a hang fails instead of holding the queue.
  Each is set to what the job needs: 5 minutes for the smallest (`requeue`, Garmin's `plan`, the
  `key` jobs), 15 for the quick Linux ones (`core.yml`, `ics.yml`, `cli` in `linux.yml`), up to
  115 for Garmin's `build`, whose long steps have shorter limits of their own so that the pictures
  taken so far are still uploaded. Five jobs have none, and GitHub's own six hours apply:
  `release` in `android.yml` and in `windows.yml`, `films` in `cli.yml`, and `cli-films` and
  `widgets-board` in `windows.yml` (the last only calls `windows-widgets.yml`, whose jobs have
  limits).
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
fix them (`retries` is 0 on purpose). Of the web tests only `web/e2e/real-clock.ts` waits for a real midnight; a new
place that holds the day is added there too. The one exception to the rule on repeats is above ("The one test that may repeat").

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
