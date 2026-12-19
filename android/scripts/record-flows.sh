#!/usr/bin/env bash
# Records the UI flow tests on a running emulator, one video per window size and language,
# for the visual review. Usage: record-flows.sh phone|wear|device <out dir> [postures]
#   phone   one emulator resized as a phone and a tablet, plus widgets and the Quick Settings tile
#   wear    the watch app
#   device  the emulator's own screen (device matrix: one emulator model per CI job), in each
#           posture given: portrait, landscape, folded, unfolded; fa, en and fa at the largest text
set -euo pipefail
kind=$1
out=$2
mkdir -p "$out"
pkg=org.gahshomar.gahshomar
runner=$pkg.test/androidx.test.runner.AndroidJUnitRunner

# record <name> <lang> <test class> [screenrecord size]
record() {
  local name=$1 lang=$2 cls=$3 size=${4:-}
  adb shell pm clear $pkg > /dev/null
  adb shell rm -f /sdcard/flow.mp4
  adb logcat -c
  local t0
  t0=$(adb shell date +%s.%N | tr -d '\r')
  adb shell screenrecord --bit-rate 6000000 ${size:+--size $size} --time-limit 170 /sdcard/flow.mp4 &
  local rec=$!
  sleep 2
  adb shell am instrument -w -e lang "$lang" -e class "$cls" $runner | tee "$out/$name.txt"
  sleep 2
  adb shell pkill -INT screenrecord || true
  wait $rec || true
  sleep 2
  adb pull /sdcard/flow.mp4 "$out/raw.mp4" > /dev/null
  # Cut the seconds the test runner takes to start: the video begins just before the app opens.
  local t1 skip
  t1=$(adb logcat -d -v epoch -s GahshomarFlow:I | awk '/start/ {print $1; exit}')
  skip=$(awk -v a="$t0" -v b="${t1:-$t0}" 'BEGIN { s = b - a - 0.5; if (s < 0) s = 0; printf "%.2f", s }')
  ffmpeg -loglevel error -y -ss "$skip" -i "$out/raw.mp4" -c:v libx264 -preset veryfast -crf 26 -pix_fmt yuv420p -movflags +faststart "$out/$name.mp4"
  rm "$out/raw.mp4"
  grep -q "^OK (1 test)" "$out/$name.txt"
}

# size <name> <wm size> <density> <screenrecord size>: the same emulator as a phone or a tablet.
if [ "$kind" = phone ]; then
  adb shell settings put system accelerometer_rotation 0
  adb install -r app/build/outputs/apk/debug/app-debug.apk > /dev/null
  adb install -r app/build/outputs/apk/androidTest/debug/app-debug-androidTest.apk > /dev/null
  status=0
  for win in "phone 1080x2400 420 540x1200" "tablet-portrait 1600x2560 320 800x1280" "tablet-landscape 2560x1600 320 1280x800"; do
    set -- $win
    adb shell wm size "$2"
    adb shell wm density "$3"
    sleep 3
    for lang in fa en; do
      record "$1-$lang" $lang org.gahshomar.app.FlowsTest "$4" || status=1
    done
  done
  adb shell wm size reset
  adb shell wm density reset
  sleep 3
  for lang in fa en; do
    record "widgets-tile-$lang" $lang org.gahshomar.app.WidgetFlowsTest 540x1200 || status=1
  done
  exit $status
elif [ "$kind" = device ]; then
  adb install -r app/build/outputs/apk/debug/app-debug.apk > /dev/null
  adb install -r app/build/outputs/apk/androidTest/debug/app-debug-androidTest.apk > /dev/null
  adb shell settings put system accelerometer_rotation 0
  status=0
  for posture in ${3:-portrait}; do
    case $posture in
      folded) adb emu fold ;;
      unfolded) adb emu unfold ;;
      landscape) adb shell settings put system user_rotation 1 ;;
      *) adb shell settings put system user_rotation 0 ;;
    esac
    sleep 4
    # Record at half the screen's size, turned the way the screen is: encoders on the emulator
    # refuse sizes past 1920 pixels.
    size=$(adb shell dumpsys window displays | tr -d '\r' | grep -o 'cur=[0-9]*x[0-9]*' | head -1 | cut -d= -f2)
    w=${size%x*}; h=${size#*x}
    rec=$(( w / 4 * 2 ))x$(( h / 4 * 2 ))
    for pass in fa en fa-large; do
      lang=${pass%-large}
      [ "$pass" = fa-large ] && adb shell settings put system font_scale 1.3
      record "$posture-$pass" "$lang" org.gahshomar.app.FlowsTest "$rec" || status=1
      adb shell settings put system font_scale 1.0
    done
  done
  exit $status
else
  adb install -r wear/build/outputs/apk/debug/wear-debug.apk > /dev/null
  adb install -r wear/build/outputs/apk/androidTest/debug/wear-debug-androidTest.apk > /dev/null
  # A fresh watch spends its first minutes on "Starting…": wait until the app can come to front.
  for i in $(seq 1 40); do
    adb shell am start -W -n $pkg/org.gahshomar.wear.WearActivity > /dev/null 2>&1 || true
    sleep 5
    if adb shell dumpsys window | grep -E "mCurrentFocus|mFocusedApp" | grep -q "$pkg"; then break; fi
  done
  adb shell am force-stop $pkg
  status=0
  for lang in fa en; do
    record "wear-$lang" $lang org.gahshomar.wear.WearFlowsTest || status=1
  done
  exit $status
fi
