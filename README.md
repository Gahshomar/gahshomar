# Gahshomar Persian Calendar (گاه‌شمار، تقویم شمسی)

Persian (شمسی) and Gregorian dates on every screen you use: flip any month between the two
calendars in one tap, pin dates to compare them, and keep yearly events (birthdays,
anniversaries) on their Persian date, added to the calendar you already use.

**Try it:** [gahshomar.org](https://gahshomar.org) · the web app is at [gahshomar.org/app](https://gahshomar.org/app/)

## What is in this repository

Version 6 is one Rust core with a native app for each platform:

| Folder | What |
| --- | --- |
| `core/`, `ffi/`, `wasm/` | Date logic, events, occasions and .ics export (Rust), and its bindings |
| `web/` | The web app (React, TypeScript) |
| `ios/` | iPhone, iPad, Apple Watch and Mac apps (SwiftUI) |
| `android/` | Android phone, tablet and Wear OS apps (Jetpack Compose) |
| `windows/` | Windows 11 app (WinUI 3) |
| `linux/`, `kde/` | GNOME (GTK 4) and KDE Plasma apps, panels and the `gahshomar` command |
| `garmin/` | Garmin watch app (Connect IQ) |
| `site/` | The gahshomar.org website |
| `data/icons/` | The app icon every platform's icons are made from |
| `qa/` | The product decisions every release is checked against ([decisions.yml](qa/decisions.yml), [review.md](qa/review.md)) |

Version 5, the GTK app on Flathub until version 6 replaces it, is no longer on this branch: its
source is at its release tags, the last being
[`v5.0.3`](https://github.com/Gahshomar/gahshomar/tree/v5.0.3). How the code is tested is in
[TESTING.md](TESTING.md).
This project is tested with BrowserStack.

## The icon

<img src="data/icons/hicolor/scalable/apps/org.gahshomar.Gahshomar.svg" width="96" alt="The Gahshomar icon: an ibex with a round horn">

The ibex comes from the painted cups of Susa, in the southwest of Iran, made about 6,000 years ago.
Its great round horn is the Persian year, running clockwise from the red mark at the top: 1 Farvardin,
Nowruz. The ring inside is the Gregorian year, with 1 January in blue at its place in the Persian
year, 79 days before Nowruz. Two calendars, one round of the sun.

`node data/icons/build.mjs` draws it and writes the icon files of every app.

## Licence

The code is [MIT](LICENSE) licensed. The app icon is not: © Gahshomar, all rights reserved. You may
share it as part of unmodified Gahshomar; if you publish a changed version, give it its own name and
icon ([details](data/icons/LICENSE)). Versions up to 5 were released
under the GPL 3.0 and stay so at their tags.

Found a problem? [Open an issue](https://github.com/Gahshomar/gahshomar/issues).
