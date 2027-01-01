# Gahshomar on Linux

- `gahshomar-gtk`: the app (GTK 4 and libadwaita). `gahshomar open` starts the
  right app for the desktop (the Plasma app on KDE).
- `gahshomar`: the command line, the panel text for bars, the tray icon and the
  D-Bus service that the GNOME Shell extension and the Plasma applet read.
- `panels/`: the Xfce, MATE and Budgie panel applets, in C with GTK 3, which share the date and
  the month popup, and the LXQt one, in C++ with Qt. Everything in them comes from the D-Bus service.
- `cosmic/`: the COSMIC panel applet, in Rust with COSMIC's own toolkit, from the same service.
- `cinnamon/`: the Cinnamon panel applet, from the same service.
- `walker/`: search results for the Walker launcher, from `gahshomar search`.
- `omarchy/`: the plugin for Omarchy 4's bar, in QML, from the same service (through `gahshomar applet`,
  as the shell cannot call D-Bus itself).
- `gnome-shell/`: the GNOME top-bar extension. It works on its own (date, month,
  occasions); with the app installed it also shows your events and follows the app's
  settings, through the D-Bus service, so also when the app is a Flatpak.

Panels show the Persian date only; the Gregorian date, the month and what is
coming up are in the tooltip or menu. Everything follows the app's settings
(language, month names, panel style); `--lang` and `--style` override them.

## macOS and Windows

The same `gahshomar` command (`today`, `month`, `upcoming`, `convert`, `panel`,
`export`, `open`) runs on macOS and Windows and shows the events saved in the
Mac or Windows app (it only reads them; `native.rs` in `common/`). The tray icon
and the D-Bus service are Linux only.

- macOS: `brew tap gahshomar/gahshomar https://github.com/Gahshomar/gahshomar`,
  then `brew install --HEAD gahshomar` (`HomebrewFormula/gahshomar.rb`).
- Windows: it comes with the app from the Microsoft Store; type `gahshomar` in
  any terminal (an App Execution Alias of the package).

`gahshomar open` starts the app on Windows on the given day; on macOS it opens
the app on today (the Mac app takes no day from outside yet).

## GNOME's Activities search

Typing in Activities finds your events and the occasions by name ("yalda" or «یلدا»), today,
and a date in either calendar (`1405/9/30`, `2026-12-21`), shown in the other one. A result
opens the app on its day. The package installs it; turn it on or off in GNOME's Settings, Search
(from Flathub it starts off, as every Flatpak's search does).

## The Walker launcher (Omarchy 3 and others)

Walker finds the same as GNOME's search. The package installs the menu for Elephant, Walker's data
provider (its `elephant-menus` part is needed); by hand, copy `walker/gahshomar.lua` to
`~/.config/elephant/menus/`. Then add it to what Walker searches, in `~/.config/walker/config.toml`:

```toml
[providers]
default = ["desktopapplications", "menus:gahshomar", "websearch"]
```

and restart both (on Omarchy 3: `omarchy-restart-walker`). Without that line, Gahshomar is in Walker's list
of providers (`/` on Omarchy 3). In a terminal, `gahshomar search yalda` prints the same results.
Omarchy 4 has its own launcher in place of Walker, which plugins can't add results to; its bar can show the date (below).

## Tray icon (KDE, Xfce, LXQt, Cinnamon, MATE, Budgie, Waybar, GNOME with AppIndicator)

```sh
gahshomar tray
```

The icon is today's Persian day, as large as the tray allows; the menu shows both dates and
what is coming up. To start it with the desktop, copy
`gahshomar-tray.desktop` from the package into `~/.config/autostart/` (it starts
by itself on Xfce, LXQt, Cinnamon, MATE and Budgie; KDE has the Gahshomar widget
instead), or run
`gahshomar tray &` from your session's startup file. While Gahshomar's own applet is on an Xfce,
MATE, Cinnamon, Budgie, LXQt, COSMIC or Omarchy 4 panel, the tray icon hides itself.

## Bars

`gahshomar panel` prints the date once. `--watch` keeps running and prints again
only when the date changes (midnight, waking from sleep, a time-zone change), so
the bar costs nothing in between.

**Waybar** (Omarchy and others), in `~/.config/waybar/config.jsonc`:

```jsonc
"custom/gahshomar": {
  "exec": "gahshomar panel --format waybar --watch",
  "return-type": "json",
  "on-click": "gahshomar open"
}
```

and add `"custom/gahshomar"` to `modules-center` (or left or right). The tooltip
shows the full date, the Gregorian date, the month (in English) and what is coming up. Waybar's `tray` module also shows
`gahshomar tray`.

**Xfce** (4.18 or newer): right-click the panel, *Panel*, *Add New Items*, and add
*Gahshomar Persian Calendar*. It shows today's Persian date; clicking it opens the month
with your events, and *Properties* in its menu opens the app's settings. It is built from
`panels/` (`meson setup build linux/panels --prefix=/usr && meson install -C build`; the AUR
package has it). A Flatpak cannot add panel plugins. Without the plugin, add a *Generic
Monitor* with the command `gahshomar panel --format genmon` and a period of 60 seconds:
clicking it opens the app; the tooltip is the same as Waybar's.

**MATE** (1.24 or newer, on X11): right-click the panel, *Add to Panel…*, and add *Gahshomar Persian
Calendar*. It is the same date and month as on Xfce; *Preferences* in its menu opens the app's settings.
It is built from `panels/` too, where MATE's panel library is installed.

**Budgie** (10.10 or newer): in *Budgie Desktop Settings*, *Panels*, add the applet *Gahshomar Persian
Calendar*. It is the same date and month again; its settings there have a button for the app's. Built
from `panels/` where Budgie's development files are installed.

**LXQt** (2.0 or newer): right-click the panel, *Manage Widgets*, *Add*, and pick *Gahshomar Persian
Calendar*. Clicking the date opens the month; *Configure* in its menu opens the app's settings. Built from
`panels/` where LXQt's development files are installed.

**COSMIC**: in *Settings*, *Desktop*, *Panel*, *Configure panel applets*, add *Gahshomar Persian Calendar*.
Clicking the date opens the month. To build it, `cargo build --release --manifest-path linux/cosmic/Cargo.toml
--target-dir target`; `linux/install.sh` then installs it with the rest.

**Omarchy 4**: the date goes on Omarchy's own bar, after the clock. With the package installed:

```sh
cp -r /usr/share/gahshomar/omarchy/org.gahshomar.Gahshomar ~/.config/omarchy/plugins/
omarchy-shell shell rescanPlugins
omarchy plugin enable org.gahshomar.Gahshomar --after omarchy.clock
```

(by hand, copy it from `linux/omarchy/`; after an update of the package, copy it again). Clicking the date opens the month. Keys: the arrows pick a day,
`[` and `]` change the month, `{` and `}` the year, `t` is today, `c` changes the calendar, Enter opens the
app on the day. Tested with Omarchy 4.6.3. To open it from a key: `omarchy-shell org.gahshomar.Gahshomar toggle`.

**Cinnamon** (6.0 or newer): right-click the panel, *Applets*, and add *Gahshomar Persian Calendar*.
It shows today's Persian month over the day (only the day where the month has no room); the tooltip has the date and
clicking it opens the month with your events. *Settings* in its right-click menu opens the app's. The
package installs it; by hand, copy `cinnamon/gahshomar@gahshomar.org` to
`~/.local/share/cinnamon/applets/` (it needs the app, from a package or as a Flatpak: its D-Bus
service, and its launcher for *Open*, *New Event* and *Settings*; no `gahshomar` command on `PATH`).

**Polybar**:

```ini
[module/gahshomar]
type = custom/script
exec = gahshomar panel --watch
tail = true
click-left = gahshomar open
```

Polybar does not join Persian letters, so in Persian use the numeric style there:
`exec = gahshomar panel --watch --style numeric` (۱۴۰۵/۰۹/۲۸).

**i3blocks**:

```ini
[gahshomar]
command=[ -n "$button" ] && (gahshomar open >/dev/null 2>&1 &); gahshomar panel --format i3blocks
interval=60
```

(The first part opens the app when the date is clicked.) Polybar's and i3bar's trays
are the older XEmbed kind; to see `gahshomar tray` there, run a bridge such as
`snixembed` first.

**i3status-rust, swaybar, dwm, eww...**: any bar that runs a
command can use `gahshomar panel` (once) or `gahshomar panel --watch` (a line per day).

Styles: `--style short` (27 Azar, the default: a clock beside it needs no year), `date`
(27 Azar 1405), `weekday` (Friday 27 Azar 1405), `numeric` (1405/09/27). In Persian the digits are Persian.

## Other commands

`gahshomar` (today in both calendars), `gahshomar month`, `gahshomar upcoming`, `gahshomar search`,
`gahshomar convert 1405-09-27`, `gahshomar export > events.ics`. See `gahshomar --help`.
