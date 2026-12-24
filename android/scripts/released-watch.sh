#!/usr/bin/env bash
# On a running Wear OS emulator: does the tile of the released, minified watch app show today's Persian date?
# Usage: released-watch.sh <released watch APK> <out dir>
set -euo pipefail
apk=$1
out=$2
pkg=org.gahshomar.gahshomar
mkdir -p "$out"
adb uninstall $pkg > /dev/null 2>&1 || true
adb install "$apk"
adb logcat -c || true
adb shell am start -W -n $pkg/org.gahshomar.wear.WearActivity > /dev/null
sleep 10
adb exec-out screencap -p > "$out/watch-app.png"
added=$(adb shell am broadcast -a com.google.android.wearable.app.DEBUG_SURFACE --es operation add-tile --ecn component $pkg/org.gahshomar.wear.TodayTileService)
echo "$added"
index=$(sed -n 's/.*Index=\[\([0-9]*\).*/\1/p' <<< "$added")
sleep 3
adb shell am broadcast -a com.google.android.wearable.app.DEBUG_SYSUI --es operation show-tile --ei index "${index:-0}"
sleep 10
adb exec-out screencap -p > "$out/watch-tile.png"
adb shell uiautomator dump /sdcard/tile.xml > /dev/null
adb pull /sdcard/tile.xml "$out/watch-tile.xml" > /dev/null
adb logcat -d > "$out/watch-logcat.txt" || true
bash scripts/no-crash.sh "$out/watch-logcat.txt"
adb shell dumpsys activity service $pkg | head -20 || true
grep -qE "$(python3 -c "import datetime as d; t=d.date.today(); y=t.year-621-((t.month,t.day)<(3,21)); print(y, str(y).translate(str.maketrans('0123456789','۰۱۲۳۴۵۶۷۸۹')), sep='|')")" "$out/watch-tile.xml"
echo "released watch tile: passed"
