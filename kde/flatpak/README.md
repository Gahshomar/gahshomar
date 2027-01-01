Flatpak modules for the Qt (Plasma) UI, on `org.kde.Platform`. The Flathub manifest for the one
Gahshomar package (both UIs) lives with the Linux build and includes `kirigami-addons.json` and
`gahshomar-kde.json`; linux-packages.yml builds them there.
`cargo-sources.json` comes from `../Cargo.lock` (`python3 cargo_sources.py`; CI checks it).

Plasma's search (KRunner) works with the Flatpak: it exports the plugin
(`share/krunner/dbusplugins`) and the D-Bus service that starts `gahshomar-kde --krunner` in the
sandbox. It starts off, because Flatpak leaves out the line that turns a plugin on: turn it on in
System Settings, Search, Plasma Search. `krunner-smoke.sh` checks the installed Flatpak (CI runs it).

Flatpak cannot install the Plasma applet: that comes with the AUR and distribution packages
(`../install.sh`). It works with the app from a Flatpak too, through its D-Bus service.
