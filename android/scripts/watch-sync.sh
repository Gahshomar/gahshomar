#!/usr/bin/env bash
# On a running Wear OS emulator: do personal events get from the phone app to the watch app through
# Wear OS's own Data Layer? The phone app adds, changes and deletes events; then the watch app takes its
# place (same app id and signature, so it sees the same data), finds what was left there, and
# follows further changes. Run from android/ after the debug and test APKs are built.
set -euo pipefail
pkg=org.gahshomar.gahshomar
run() { # <test class#method>
  adb shell am instrument -w -e class "$1" $pkg.test/androidx.test.runner.AndroidJUnitRunner | tee /tmp/sync.txt
  grep -q '^OK (1 test)' /tmp/sync.txt
}
adb uninstall $pkg.test > /dev/null 2>&1 || true
adb uninstall $pkg > /dev/null 2>&1 || true
adb install -r app/build/outputs/apk/play/debug/app-play-debug.apk
adb install -r app/build/outputs/apk/androidTest/play/debug/app-play-debug-androidTest.apk
run org.gahshomar.app.WatchSendTest#changesReachTheDataLayer
adb install -r wear/build/outputs/apk/debug/wear-debug.apk
adb install -r wear/build/outputs/apk/androidTest/debug/wear-debug-androidTest.apk
run org.gahshomar.wear.PhoneSyncDeviceTest#whatThePhoneLeft
run org.gahshomar.wear.PhoneSyncDeviceTest#changesArrive
adb uninstall $pkg.test
adb uninstall $pkg
echo "watch sync: all passed"
