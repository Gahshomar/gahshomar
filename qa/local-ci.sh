#!/usr/bin/env bash
# Runs, on this machine, the CI checks that the committed change can break, before you push.
#
#   qa/local-ci.sh             compare HEAD with origin/master
#   qa/local-ci.sh BASE        compare HEAD with BASE
#   qa/local-ci.sh --all       every check, whatever changed
#
# Which workflows a change affects comes from qa/ci_paths.py (the same map CI's path filters
# are checked against). Each affected workflow's Linux-runnable commands are run here, the
# same commands as in .github/workflows. A check that needs a tool this machine lacks (GTK,
# Qt/KDE, Android SDK, gjs) is listed as SKIPPED with the reason, and checks that need macOS,
# Windows, an emulator with KVM or CI secrets are listed as CI ONLY. Exit status 1 if any
# check failed. Commit first: it checks HEAD, not uncommitted edits.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)"

BASE=origin/master
ALL=0
case "${1:-}" in
  --all) ALL=1 ;;
  '') ;;
  *) BASE=$1 ;;
esac
if [ "$ALL" = 0 ] && [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  echo "note: uncommitted changes are not part of the comparison (HEAD vs $BASE) but are in the files tested."
fi

OUT=$(mktemp -d /tmp/local-ci.XXXXXX)
declare -a RESULTS=()
FAILED=0

have() { command -v "$1" >/dev/null 2>&1; }
pass() { RESULTS+=("PASS      $1"); }
# The workflow at the end is for qa/review_folder.py: a review folder must name it as pending.
skip() { RESULTS+=("SKIPPED   $1 ($2) [$WORKFLOW]"); }
cionly() { RESULTS+=("CI ONLY   $1 ($2) [$WORKFLOW]"); }

# check NAME COMMAND...: runs the command, log in $OUT/NAME.log
check() {
  local name=$1; shift
  local log="$OUT/${name//[^A-Za-z0-9_.-]/_}.log"
  printf '%-58s ' "$name"
  if ( "$@" ) >"$log" 2>&1; then
    echo ok; pass "$name"
  else
    echo "FAILED (log: $log)"; RESULTS+=("FAILED    $name  -> $log"); FAILED=1
    tail -n 15 "$log" | sed 's/^/    /'
  fi
}

if [ "$ALL" = 1 ]; then
  AFFECTED=$(python3 -c 'import sys; sys.path.insert(0, "qa"); import ci_paths; print("\n".join(sorted(ci_paths.WORKFLOWS)))')
else
  git rev-parse -q --verify "$BASE" >/dev/null || { echo "unknown base $BASE (git fetch origin master?)"; exit 2; }
  LIST=$(python3 qa/ci_paths.py --list-affected "$BASE" HEAD) || exit 2
  echo "$LIST" | sed 's/^/  /'
  AFFECTED=$(echo "$LIST" | awk -F'\t' '$2=="run"{print $1}')
fi
# runs WORKFLOW: whether the change affects it; the skip and cionly lines after it name it.
WORKFLOW=
runs() { WORKFLOW=$1; echo "$AFFECTED" | grep -qx "$1"; }
echo

# qa/check.py reads pictures for private names with tesseract and fails without it.
if ! have tesseract && [ "$(id -u)" = 0 ] && have apt-get; then
  echo "installing tesseract (needed by qa/check.py)..."
  (apt-get update -qq && apt-get install -y -qq tesseract-ocr tesseract-ocr-fas) >/dev/null 2>&1 || true
fi

# ---- Decisions (every push and PR) ------------------------------------------------------
check "decisions: pytest qa" python3 -m pytest qa -q
check "decisions: qa/check.py" env GITHUB_EVENT_NAME=pull_request python3 qa/check.py
check "decisions: CI path map" python3 qa/ci_paths.py

# ---- Rust core (core.yml) ---------------------------------------------------------------
if runs core.yml; then
  check "core: cargo fmt" cargo fmt --all --check
  check "core: clippy" cargo clippy --all-targets -- -D warnings
  if rustup target list --installed 2>/dev/null | grep -q wasm32-unknown-unknown; then
    check "core: clippy wasm32" cargo clippy -p gahshomar-wasm --target wasm32-unknown-unknown -- -D warnings
  else skip "core: clippy wasm32" "rustup target add wasm32-unknown-unknown"; fi
  check "core: cargo test" cargo test --workspace --exclude gahshomar-gtk
  if have cargo-deny; then
    check "core: cargo deny" cargo deny check advisories licenses sources
  else skip "core: cargo deny" "cargo install --locked cargo-deny@0.22.3"; fi
  if [ -x mcp/tests/inspector/check.sh ] && have npx; then
    check "core: MCP inspector" bash -c 'cargo build -q -p gahshomar-mcp -p gahshomar-cli && mcp/tests/inspector/check.sh target/debug/gahshomar-mcp && mcp/tests/inspector/check.sh target/debug/gahshomar mcp'
  fi
fi

# ---- Calendar files (ics.yml) -----------------------------------------------------------
if runs ics.yml; then
  if have npm; then
    check "ics: fixtures + parsers" bash -c 'd=$(mktemp -d) && cargo run -q -p gahshomar-core --example ics_fixtures -- "$d" && cd core/tests/ics && npm ci --silent && node check.mjs "$d" && pip install -q -r requirements.txt && python3 check.py "$d"'
  else skip "ics: parsers" "needs node/npm"; fi
fi

# ---- Web app (web.yml) ------------------------------------------------------------------
if runs web.yml; then
  if have wasm-pack && have npm; then
    check "web: wasm build" wasm-pack build wasm --mode no-install --target web --profile wasm-release --out-dir pkg
    check "web: wasm smoke" node wasm/tests/smoke.mjs
    check "web: npm ci" bash -c 'cd web && npm ci --silent'
    check "web: typecheck" bash -c 'cd web && npm run -s typecheck'
    check "web: vitest" bash -c 'cd web && npm test --silent'
    check "web: build" bash -c 'cd web && npm run -s build'
    # visual.spec.ts compares pixels with baselines rendered on GitHub's runner; fonts and
    # anti-aliasing differ on any other machine, so those tests only mean something in CI.
    check "web: Playwright e2e (except visual)" bash -c 'cd web && npx playwright test $(cd e2e && ls *.spec.ts | grep -vx visual.spec.ts)'
    cionly "web: Playwright visual baselines" "pixel baselines are rendered on GitHub's runner; review its visual-baselines/<branch> diff after CI"
    cionly "web: the new day on the real clock" "it sets the computer's clock and time zone; web/e2e/real-clock.sh refuses anywhere but on GitHub's runners"
  else skip "web: all" "needs wasm-pack and npm; see .github/actions/wasm-tools for the versions"; fi
fi

# ---- Linux (linux.yml) ------------------------------------------------------------------
if runs linux.yml; then
  check "linux: fmt/clippy/test cli" bash -c 'cargo fmt --check -p gahshomar-linux -p gahshomar-cli && cargo clippy -p gahshomar-linux -p gahshomar-cli --all-targets -- -D warnings && cargo test -p gahshomar-linux -p gahshomar-cli'
  if have dbus-run-session; then
    check "linux: D-Bus smoke" bash -c 'cargo build -q -p gahshomar-cli && dbus-run-session -- linux/tests/dbus-smoke.sh target/debug/gahshomar'
    check "linux: tray smoke" bash -c 'cargo build -q -p gahshomar-cli && linux/tests/tray-smoke.sh target/debug/gahshomar "$1"' _ "$OUT/tray"
    if have gjs; then
      check "linux: extension follows the settings of an app in another home" bash -c 'cargo build -q -p gahshomar-cli && linux/tests/extension-settings.sh target/debug/gahshomar'
      check "linux: Cinnamon applet opens an app that is not on PATH" bash -c 'cargo build -q -p gahshomar-cli && linux/tests/cinnamon-open.sh target/debug/gahshomar'
    else skip "linux: extension settings and Cinnamon opening under gjs" "needs gjs"; fi
  else skip "linux: D-Bus smoke" "needs dbus-run-session"; fi
  check "linux: GNOME tables current" bash -c 'cargo run -q -p gahshomar-linux --example gnome_tables > "linux/gnome-shell/gahshomar@gahshomar.org/tables.js" && git diff --exit-code -- linux/gnome-shell'
  if pkg-config --exists gtk4 libadwaita-1 2>/dev/null && have Xvfb; then
    check "linux: GTK clippy + build" bash -c 'cargo clippy -p gahshomar-gtk --all-targets -- -D warnings && cargo build -p gahshomar-gtk'
    check "linux: GTK restart keeps everything" linux/tests/gtk.sh restart "$OUT/gtk-restart"
    if have xdotool; then check "linux: GTK keeps a dragged pane width" linux/tests/gtk.sh drag "$OUT/gtk-drag"
    else skip "linux: GTK keeps a dragged pane width" "needs xdotool"; fi
    check "linux: GTK width sweep" linux/tests/gtk.sh sweep "$OUT/gtk-sweep"
    # CI has Fedora's newest GTK, which lays out differently from an older one here.
    if docker image inspect gahshomar-desktops >/dev/null 2>&1; then
      for t in sweep flows; do
        mkdir -p "$OUT/fedora-$t"
        check "linux: GTK $t on Fedora, as in CI" docker run --rm -v "$PWD:/src:ro" -v "$OUT/fedora-$t:/out" -w /src \
          -e GAHSHOMAR_TEST_FAST=1 gahshomar-desktops linux/tests/gtk.sh "$t" /out
      done
      mkdir -p "$OUT"/{panels,mate,cinnamon,budgie,lxqt,cosmic,omarchy4,gnome-shell}
      check "linux: panels' month popup" docker run --rm -v "$PWD:/src:ro" -v "$OUT/panels:/out" gahshomar-desktops \
        /src/linux/tests/panels.sh /out /src/target/debug/gahshomar
      check "linux: Walker results" docker run --rm -v "$PWD:/src:ro" gahshomar-desktops /src/linux/tests/walker.sh /src/target/debug/gahshomar
      check "linux: MATE applet" docker run --rm -v "$PWD:/src:ro" -v "$OUT/mate:/out" gahshomar-desktops \
        /src/linux/tests/mate.sh /out /src/target/debug/gahshomar
      for t in budgie lxqt; do
        check "linux: $t applet" docker run --rm -v "$PWD:/src:ro" -v "$OUT/$t:/out" gahshomar-desktops "/src/linux/tests/$t.sh" /out /src/target/debug/gahshomar
      done
      check "linux: COSMIC applet fmt/clippy/build" bash -c 'cd linux/cosmic && cargo fmt --check && cargo clippy --locked -- -D warnings && cargo build --locked'
      check "linux: COSMIC applet" docker run --rm -v "$PWD:/src:ro" -v "$OUT/cosmic:/out" gahshomar-desktops \
        /src/linux/tests/cosmic.sh /out /src/target/debug/gahshomar /src/linux/cosmic/target/debug/gahshomar-cosmic-applet
      check "linux: Omarchy 4 plugin" docker run --rm -v "$PWD:/src:ro" -v "$OUT/omarchy4:/out" gahshomar-desktops \
        /src/linux/tests/omarchy4.sh /out /src/target/debug/gahshomar
      check "linux: Cinnamon applet" docker run --rm -v "$PWD:/src:ro" -v "$OUT/cinnamon:/out" gahshomar-desktops \
        /src/linux/tests/cinnamon.sh /out /src/target/debug/gahshomar
      check "linux: extension date logic" docker run --rm -v "$PWD:/src:ro" -w /src gahshomar-desktops gjs -m linux/gnome-shell/tests/test-cal.js
      check "linux: extension and search in GNOME Shell" docker run --rm -v "$PWD:/src:ro" -v "$OUT/gnome-shell:/out" gahshomar-desktops \
        /src/linux/tests/gnome-shell.sh /out /src/target/debug/gahshomar
    else skip "linux: GTK, panels and GNOME Shell on Fedora, as in CI" "needs Docker and: docker build -t gahshomar-desktops linux/tests/desktops"; fi
  else skip "linux: GTK app + sweep" "needs gtk4/libadwaita dev files and Xvfb; CI uses a Fedora container"; fi
fi

# ---- The new day on Linux (linux.yml, kde.yml) ------------------------------------------
if runs linux.yml || runs kde.yml; then
  cionly "linux, kde: the new day on a real clock" "it sets the computer's clock; linux/tests/new-day.sh refuses anywhere but on GitHub's runners (new-day.py --rehearse runs with a made-up one)"
fi

# ---- KDE (kde.yml) ----------------------------------------------------------------------
if runs kde.yml || runs linux-packages.yml; then
  check "kde: flatpak cargo sources current" python3 kde/flatpak/cargo_sources.py --check
  [ -f linux/packaging/flatpak/cargo_sources.py ] && check "linux packages: flatpak cargo sources current" python3 linux/packaging/flatpak/cargo_sources.py --check
fi
if runs kde.yml; then
  if pkg-config --exists Qt6Core 2>/dev/null || have qmake6; then
    check "kde: fmt/clippy/test" bash -c 'cd kde && cargo fmt --all --check && cargo clippy --all-targets -- -D warnings && cargo test --workspace'
  else skip "kde: app build, UI sweep, applet" "needs Qt 6 + KDE Frameworks; CI uses an Arch container"; fi
fi
runs linux-packages.yml && cionly "linux packages: AUR + Flatpak build" "Arch and Flathub containers"

# ---- Android (android.yml) --------------------------------------------------------------
if runs android.yml; then
  if [ -n "${ANDROID_HOME:-}" ] && [ -d "${ANDROID_HOME:-/nonexistent}/ndk" ]; then
    check "android: unit + screenshot tests" bash -c 'cd android && ./gradlew --console=plain -PrustAbis=x86_64 :app:recordRoborazziPlayDebug :wear:recordRoborazziDebug'
    check "android: assemble" bash -c 'cd android && ./gradlew --console=plain -PrustAbis=x86_64 :app:assemblePlayDebug :app:assembleFossRelease :wear:assembleRelease'
  else skip "android: unit tests + build" "needs ANDROID_HOME with the NDK"; fi
  cionly "android: emulator flows, videos, reproducible build" "KVM emulator / long build"
fi

# ---- Garmin (garmin.yml) ----------------------------------------------------------------
if runs garmin.yml; then
  check "garmin: generated tables current" bash -c 'cargo run -q -p gahshomar-core --example garmin_table > garmin/source/CoreTables.mc && cargo run -q -p gahshomar-core --example garmin_table golden > garmin/test/Golden.mc && git diff --exit-code -- garmin'
  cionly "garmin: compile, simulator tests, screenshots" "watch definitions need the Garmin login secret"
  cionly "garmin: the new day on a real clock" "it sets the computer's clock; garmin/tools/ci-midnight.sh refuses anywhere but on GitHub's runners"
fi

if runs devices.yml; then
  check "devices: script syntax" bash -c 'for script in .github/scripts/{contact-sheet,firebase-test-lab}.sh ios/scripts/watch-pages.sh android/scripts/record-flows.sh; do bash -n "$script" || exit 1; done'
  cionly "Device matrix: Android, iOS, watches and weekly physical devices" "KVM, macOS and Firebase"
fi
runs ios.yml && cionly "iOS: logic, UI, layout and watch tests" "macOS"
runs windows.yml && cionly "Windows: build and UI tests" "Windows"
runs windows-widgets.yml && cionly "Windows: widgets board" "Windows"
runs cli.yml && cionly "Command line on macOS: Homebrew, films" "macOS"
runs site.yml && cionly "Website pictures" "uses other workflows' artifacts"
runs ios-submit.yml && cionly "App Store page: status, pictures, prepare" "Apple's key is a CI secret; pytest qa tests the scripts against a stand-in"
if runs macos.yml; then
  check "macOS: script syntax" bash -c 'for script in ios/scripts/{build-core,mac-display,record-mac}.sh; do bash -n "$script" || exit 1; done && python3 -m py_compile ios/scripts/{mac-captions,xcresult-shots}.py'
  cionly "Mac app: widgets, UI and layout tests" "macOS"
fi

echo
echo "== Summary of $(git rev-parse --short HEAD) vs $BASE (logs in $OUT)"
printf '%s\n' "${RESULTS[@]}"
if printf '%s\n' "${RESULTS[@]}" | grep -q '^SKIPPED'; then
  echo
  echo "Some affected checks were SKIPPED for missing tools: CI is the first to run them. Install the tools to check them here."
fi
exit $FAILED
