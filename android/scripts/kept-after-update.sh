#!/usr/bin/env bash
# On a running emulator: changes pinned dates, events, settings and pane widths in the app, kills it, installs
# it again as an update, and checks that everything is still there (androidTest KeptTest).
# Run from android/ after :app:assemblePlayDebug :app:assemblePlayDebugAndroidTest.
set -euo pipefail
pkg=org.gahshomar.gahshomar
app=app/build/outputs/apk/play/debug/app-play-debug.apk
tests=app/build/outputs/apk/androidTest/play/debug/app-play-debug-androidTest.apk

run() {
  adb shell am instrument -w -e class "org.gahshomar.app.KeptTest#$1" $pkg.test/androidx.test.runner.AndroidJUnitRunner | tee /tmp/kept.txt
  grep -q '^OK (1 test)' /tmp/kept.txt
}

adb uninstall $pkg > /dev/null 2>&1 || true
adb install -r $app
adb install -r $tests
run change
adb shell am force-stop $pkg
run kept
adb install -r $app
run kept
adb uninstall $pkg.test
adb uninstall $pkg
