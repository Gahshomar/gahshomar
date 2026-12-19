Flatpak modules for the Qt (Plasma) UI, on `org.kde.Platform`. The Flathub manifest for the one
Gahshomar package (both UIs) lives with the Linux build and includes `kirigami-addons.json` and
`gahshomar-kde.json`; `ci-manifest.json` only lets kde.yml build these modules alone.
`cargo-sources.json` comes from `../Cargo.lock` (`python3 cargo_sources.py`; CI checks it).
Flatpak cannot install the Plasma applet or the KRunner plugin: those come with the AUR and
distribution packages (`../install.sh`).
