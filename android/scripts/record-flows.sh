#!/usr/bin/env bash
# Records the UI flow tests on a running emulator, one video per window size and language,
# for the visual review. Usage: record-flows.sh phone|tablet|widgets|wear|device <out dir> [postures]
#   device  the emulator's own screen as it is (device matrix: one emulator model per CI job), in
#           each posture given (portrait, landscape, folded, unfolded); fa, en and fa at text 1.3
set -euo pipefail
kind=$1
out=$2
mkdir -p "$out"
pkg=org.gahshomar.gahshomar
# Keep the screen on and unlocked: a watch dims within seconds, and an app opened then
# shows Wear's "Starting…" screen and no app.
adb shell svc power stayon true
adb shell input keyevent KEYCODE_WAKEUP
adb shell wm dismiss-keyguard || true
# Every tap shows as a dot on the video.
adb shell settings put system show_touches 1 || true
runner=$pkg.test/androidx.test.runner.AndroidJUnitRunner

# record <name> <lang> <test class> [screenrecord size]
record() {
  local name=$1 lang=$2 cls=$3 size=${4:-}
  adb shell pm clear $pkg > /dev/null
  adb shell 'rm -f /sdcard/flow_*.mp4'
  adb logcat -c
  local t0
  t0=$(adb shell date +%s.%N | tr -d '\r')
  # screenrecord stops at 3 minutes: record back-to-back parts until the test ends.
  touch "$out/.recording"
  (
    i=0
    while [ -e "$out/.recording" ]; do
      adb shell screenrecord --bit-rate 6000000 ${size:+--size $size} --time-limit 170 "/sdcard/flow_$(printf %02d $i).mp4" || true
      i=$((i + 1))
    done
  ) &
  local rec=$!
  sleep 2
  # A stuck test must not use up the job: stop it after 6 minutes and keep what the screen showed.
  timeout 360 adb shell am instrument -w -e lang "$lang" -e class "$cls" $runner | tee "$out/$name.txt" || {
    echo "TIMED OUT after 6 minutes" | tee -a "$out/$name.txt"
    adb exec-out screencap -p > "$out/$name-stuck.png" || true
    adb shell am force-stop $pkg || true
  }
  adb logcat -d > "$out/$name-logcat.txt" || true
  sleep 2
  rm -f "$out/.recording"
  adb shell pkill -INT screenrecord || true
  wait $rec || true
  sleep 2
  rm -rf "$out/parts" && mkdir -p "$out/parts"
  for f in $(adb shell 'ls /sdcard/flow_*.mp4' | tr -d '\r'); do adb pull "$f" "$out/parts/" > /dev/null; done
  # Cut the seconds the test runner takes to start: the video begins just before the app opens.
  local t1 skip
  t1=$(adb logcat -d -v epoch -s GahshomarFlow:I | awk '/start/ {print $1; exit}')
  # The video's first frame comes about 1.5 s after screenrecord's encoder is created, which
  # is a few seconds after t0 (measured on the CI emulators against the captions).
  local trec
  trec=$(adb logcat -d -v epoch | awk '/Created component \[.*(avc|h264).*encoder/ {printf "%.3f", $1 + 1.5; exit}')
  t0=${trec:-$t0}
  skip=$(awk -v a="$t0" -v b="${t1:-$t0}" 'BEGIN { s = b - a - 0.5; if (s < 0) s = 0; printf "%.2f", s }')
  : > "$out/parts/list.txt"
  for f in "$out"/parts/flow_*.mp4; do echo "file '$(basename "$f")'" >> "$out/parts/list.txt"; done
  # Captions: each `GahshomarFlow: step: <text>` the test logs shows from that moment on.
  local first w h vf
  first=$(ls "$out"/parts/flow_*.mp4 | head -1)
  w=$(ffprobe -v error -select_streams v:0 -show_entries stream=width -of csv=p=0 "$first")
  h=$(ffprobe -v error -select_streams v:0 -show_entries stream=height -of csv=p=0 "$first")
  vf="scale=trunc(iw/2)*2:trunc(ih/2)*2"
  if adb logcat -d -v epoch -s GahshomarFlow:I | grep -q "step: "; then
    adb logcat -d -v epoch -s GahshomarFlow:I | awk -v t1="$t0" -v w="$w" -v h="$h" '
      function ts(x,  hh, mm, ss) { if (x < 0) x = 0; hh = int(x / 3600); mm = int((x - hh * 3600) / 60); ss = x - hh * 3600 - mm * 60; return sprintf("%d:%02d:%05.2f", hh, mm, ss) }
      BEGIN {
        n = 0
        fs = int(h * 0.034); if (w < 600) fs = int(h * 0.055)
        print "[Script Info]\nScriptType: v4.00+\nPlayResX: " w "\nPlayResY: " h "\nWrapStyle: 0\n"
        print "[V4+ Styles]\nFormat: Name, Fontname, Fontsize, PrimaryColour, OutlineColour, BackColour, Bold, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV"
        print "Style: Cap,DejaVu Sans," fs ",&H00FFFFFF,&HB0000000,&HB0000000,1,3," int(fs * 0.35) ",0,2," int(w * 0.12) "," int(w * 0.12) "," int(h * 0.1) "\n"
        print "[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text"
      }
      / step: / { t[n] = $1 - t1; sub(/.* step: /, ""); c[n++] = $0 }
      END { for (i = 0; i < n; i++) { e = (i + 1 < n) ? t[i + 1] : t[i] + 4; print "Dialogue: 0," ts(t[i]) "," ts(e) ",Cap,,0,0,0,," c[i] } }
    ' > "$out/parts/captions.ass"
    vf="$vf,ass=$out/parts/captions.ass"
  fi
  ffmpeg -loglevel error -y -f concat -safe 0 -i "$out/parts/list.txt" -ss "$skip" -c:v libx264 -preset veryfast -crf 26 -pix_fmt yuv420p -vf "$vf" -movflags +faststart "$out/$name.mp4"
  rm -rf "$out/parts"
  grep -q "^OK (1 test)" "$out/$name.txt"
}

# size <name> <wm size> <density> <screenrecord size>: the same emulator as a phone or a tablet.
if [ "$kind" != wear ]; then
  adb shell settings put system accelerometer_rotation 0
  adb install -r app/build/outputs/apk/play/debug/app-play-debug.apk > /dev/null
  adb install -r app/build/outputs/apk/androidTest/play/debug/app-play-debug-androidTest.apk > /dev/null
  # Open the app once first: on a just-booted emulator its first start can take over 30 s
  # (Play services is still settling) and Android kills it mid-test as "failed to complete startup".
  timeout 90 adb shell am start -W -n $pkg/org.gahshomar.app.MainActivity > /dev/null 2>&1 || true
  sleep 15
  adb shell am force-stop $pkg
  status=0
  case $kind in
    phone) wins=("phone 1080x2400 420 540x1200") ;;
    tablet) wins=("tablet-portrait 1600x2560 320 800x1280" "tablet-landscape 2560x1600 320 1280x800" "tablet-wide 3200x2000 320 1600x1000") ;;
    *) wins=() ;;
  esac
  for win in "${wins[@]}"; do
    set -- $win
    adb shell wm size "$2"
    adb shell wm density "$3"
    sleep 3
    for lang in fa en; do
      record "$1-$lang" $lang org.gahshomar.app.FlowsTest "$4" || status=1
    done
  done
  if [ "$kind" = device ]; then
    # `adb emu fold` alone leaves the 7.6in Foldable's screen as it was: set the device state the
    # system itself uses (its name from print-states: 'CLOSED', 'OPENED').
    fold_to() {
      local id
      id=$(adb shell cmd device_state print-states | tr -d '\r' | grep "name='$1'" | grep -o 'identifier=[0-9]*' | head -1 | cut -d= -f2)
      # Turn the hinge too: the emulator folds its screen from the hinge angle.
      case $1 in CLOSED) adb emu sensor set hinge-angle0 0 || true ;; OPENED) adb emu sensor set hinge-angle0 180 || true ;; esac
      sleep 2
      if [ -n "$id" ]; then adb shell cmd device_state state "$id"; adb shell cmd device_state print-state || true; else echo "no device state $1:"; adb shell cmd device_state print-states || true; fi
    }
    for posture in ${3:-portrait}; do
      case $posture in
        # The state changes (apps get the folded posture), but a window-less emulator keeps its
        # full screen: show the outer screen's size too, half of the open one (as the AVD's
        # hw.displayRegion.0.1 says for the 7.6in Foldable: 884x2208 of 1768x2208).
        folded) fold_to CLOSED
          full=$(adb shell wm size | tr -d '\r' | grep -o 'Physical size: [0-9x]*' | cut -d' ' -f3)
          adb shell wm size "$(( ${full%x*} / 2 ))x${full#*x}" ;;
        unfolded) fold_to OPENED; adb shell wm size reset ;;
        landscape) adb shell settings put system user_rotation 1 ;;
        *) adb shell settings put system user_rotation 0 ;;
      esac
      sleep 4
      # Record at half the screen's size, turned the way the screen is: encoders on the emulator
      # refuse sizes past 1920 pixels.
      size=$(adb shell dumpsys window displays | tr -d '\r' | grep -o 'cur=[0-9]*x[0-9]*' | head -1 | cut -d= -f2)
      echo "$posture: screen $size"
      adb shell wm size || true
      rec=$(( ${size%x*} / 4 * 2 ))x$(( ${size#*x} / 4 * 2 ))
      for pass in fa en fa-large; do
        [ "$pass" = fa-large ] && adb shell settings put system font_scale 1.3
        record "$posture-$pass" "${pass%-large}" org.gahshomar.app.FlowsTest "$rec" || status=1
        adb shell settings put system font_scale 1.0
      done
    done
  fi
  if [ "$kind" = widgets ]; then
    for lang in fa en; do
      record "widgets-tile-$lang" $lang org.gahshomar.app.WidgetFlowsTest 540x1200 || status=1
    done
  fi
  exit $status
else
  adb install -r wear/build/outputs/apk/debug/wear-debug.apk > /dev/null
  adb install -r wear/build/outputs/apk/androidTest/debug/wear-debug-androidTest.apk > /dev/null
  # The watch shows a full-screen charging card when the emulator's charger state changes, and
  # that once covered the app mid-recording ("No compose hierarchies"): run on battery, with a
  # long screen timeout so it stays awake without the charger.
  adb shell dumpsys battery unplug
  adb shell dumpsys battery set level 100
  adb shell settings put system screen_off_timeout 600000
  # A fresh watch spends its first minutes on "Starting…" (its own set-up), and the app opened
  # then is sent back to the watch face: wait until the app is really in front, then a bit more.
  for i in $(seq 1 40); do
    adb shell am start -W -n $pkg/org.gahshomar.wear.WearActivity > /dev/null 2>&1 || true
    sleep 5
    if adb shell dumpsys activity activities | grep -E "mResumedActivity|topResumedActivity" | grep -q "WearActivity"; then break; fi
  done
  sleep 20
  adb shell am force-stop $pkg
  status=0
  for lang in fa en; do
    record "wear-$lang" $lang org.gahshomar.wear.WearFlowsTest || status=1
  done
  exit $status
fi
