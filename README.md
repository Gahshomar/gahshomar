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

## Licence

The code is [MIT](LICENSE) licensed. The app icon, adapted from
[Moka Icons](https://github.com/snwh/moka-icon-theme) by Sam Hewitt, is licensed under
[CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/) ([details](data/icons/LICENSE)). Versions up to 5 were released
under the GPL 3.0 and stay so at their tags.

Found a problem? [Open an issue](https://github.com/Gahshomar/gahshomar/issues).
