#!/usr/bin/env bash
# On a running emulator: do the widgets (the home screen's, and the one for a Galaxy Z Flip's outer
# screen) and the Quick Settings tile work in the released, minified app?
# Usage: released-widgets.sh <released APK> <out dir> [older released APK, same key]
# With an older APK its widgets are put on a Home Screen first, and must work once the app is updated.
# Run from android/ after :homescreen:assembleDebug :homescreen:assembleDebugAndroidTest.
set -euo pipefail
new=$1
out=$2
old=${3:-}
app=org.gahshomar.gahshomar
home=org.gahshomar.homescreen
mkdir -p "$out"

run() { # <test method> <name of its picture and log>
  local ok=0
  adb logcat -c || true
  adb shell am instrument -w -e class "$home.ReleasedWidgetsTest#$1" $home.test/androidx.test.runner.AndroidJUnitRunner | tee "$out/$2.txt"
  grep -q '^OK (1 test)' "$out/$2.txt" || ok=1
  adb logcat -d > "$out/$2-logcat.txt" || true
  grep -E "HomeScreen|WM-|GlanceAppWidget|FATAL" "$out/$2-logcat.txt" | tail -40 || true
  bash scripts/no-crash.sh "$out/$2-logcat.txt" || ok=1
  adb pull "/sdcard/$([ "$1" = tile ] && echo tile || echo widgets).png" "$out/$2.png" > /dev/null || true
  return $ok
}
open_app() { # as someone does after installing it
  adb shell am start -W -n $app/org.gahshomar.app.MainActivity > /dev/null
  sleep 6
  adb shell input keyevent KEYCODE_HOME
}
install_home() {
  adb uninstall $home.test > /dev/null 2>&1 || true
  adb uninstall $home > /dev/null 2>&1 || true
  adb install homescreen/build/outputs/apk/debug/homescreen-debug.apk
  adb install homescreen/build/outputs/apk/androidTest/debug/homescreen-debug-androidTest.apk
}

adb uninstall $app > /dev/null 2>&1 || true
if [ -n "$old" ]; then
  echo "== The older app, then an update"
  install_home
  adb install "$old"
  open_app
  run put before-update
  adb install -r "$new"
  run loadedAndWorking after-update
  run cover after-update-cover # new in the update
  adb uninstall $app
fi
echo "== A new installation"
install_home
adb install "$new"
open_app
run loadedAndWorking new
run cover cover
run tile tile
# And one put there in Persian, as Android's App languages sets it.
adb shell cmd locale set-app-locales $app --locales fa
open_app
run coverInPersian cover-fa
run inPersian home-fa
echo "released widgets: all passed"
