#!/usr/bin/env bash
# Records the UI flow tests on a running emulator, one video per window size and language,
# for the visual review. Usage: record-flows.sh phone|tablet|widgets|wear|device <out dir> [postures]
#   tablet  every window size in fa and en; with `short` as the third argument, portrait in fa and
#           landscape in en only (master pushes)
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
# A slow emulator can raise "System UI isn't responding" over the launcher's add-widget sheet:
# hide such dialogs so they never cover a flow (the tests also tap Wait if one shows).
adb shell settings put global hide_error_dialogs 1 || true
runner=$pkg.test/androidx.test.runner.AndroidJUnitRunner

# Right after a boot adbd can refuse ("adb: unable to connect for root: closed"), and it starts again
# for root: wait for the device and ask again, a few times, before giving up.
adb_root() {
  local try
  for try in 1 2 3 4 5; do
    adb wait-for-device
    if adb root > /dev/null 2>&1 && adb wait-for-device && [ "$(adb shell id -u 2> /dev/null | tr -d '\r')" = 0 ]; then return 0; fi
    sleep 3
  done
  echo "adb root: no root after 5 tries" >&2
  return 1
}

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
  # Cut the seconds the test runner and the app's cold start take: the video begins just before
  # the first step, when the app is on screen, and ends when the test finishes (the test closes
  # the app, which would leave the home screen under the last caption).
  local t1 tend skip
  t1=$(adb logcat -d -v epoch -s GahshomarFlow:I | awk '/ step: / {printf "%.3f", $1 - 0.8; exit}')
  [ -n "$t1" ] || t1=$(adb logcat -d -v epoch -s GahshomarFlow:I | awk '/start/ {print $1; exit}')
  tend=$(adb logcat -d -v epoch -s TestRunner:I | awk '/TestRunner: finished:/ {e = $1} END {if (e) printf "%.3f", e - 0.3}')
  # The video's first frame comes about 1.5 s after screenrecord's encoder is created, which
  # is a few seconds after t0 (measured on the CI emulators against the captions).
  local trec
  trec=$(adb logcat -d -v epoch | awk '/Created component \[.*(avc|h264).*encoder/ {printf "%.3f", $1 + 1.5; exit}')
  t0=${trec:-$t0}
  skip=$(awk -v a="$t0" -v b="${t1:-$t0}" 'BEGIN { s = b - a - 0.5; if (s < 0) s = 0; printf "%.2f", s }')
  : > "$out/parts/list.txt"
  for f in "$out"/parts/flow_*.mp4; do echo "file '$(basename "$f")'" >> "$out/parts/list.txt"; done
  # Captions (rule videos-captioned, qa/caption_video.py): each `GahshomarFlow: step: <text>` the
  # test logs names what happens from that moment on, in a dark band below the picture, in the
  # video's language. qa/media.py (videos job) checks the result.
  local len
  len=$(awk -v a="$t0" -v s="$skip" -v e="${tend:-}" 'BEGIN { if (e != "" && e - a - s > 5) printf "-t %.2f", e - a - s }')
  # shellcheck disable=SC2086
  ffmpeg -loglevel error -y -f concat -safe 0 -i "$out/parts/list.txt" -ss "$skip" $len -c:v libx264 -preset veryfast -crf 20 -pix_fmt yuv420p \
    -vf "scale=trunc(iw/2)*2:trunc(ih/2)*2" "$out/parts/raw.mp4"
  adb logcat -d -v epoch -s GahshomarFlow:I | awk -v t0="$t0" -v skip="$skip" '
    BEGIN { printf "["; n = 0 }
    / step: / {
      t = $1 - t0 - skip; if (t < 0) t = 0
      sub(/.* step: /, ""); gsub(/\\/, "\\\\"); gsub(/"/, "\\\""); sub(/\r$/, "")
      printf "%s{\"t\": %.2f, \"text\": \"%s\"}", (n++ ? ", " : ""), t, $0
    }
    END { print "]" }
  ' > "$out/$name-steps.json"
  local cap_ok=1
  python3 ../qa/caption_video.py "$out/parts/raw.mp4" "$out/$name-steps.json" "$out/$name.mp4" --lang "$lang" || {
    cap_ok=0; echo "NO CAPTIONS on $name.mp4 (the test logged no steps?)" | tee -a "$out/$name.txt"
    mv "$out/parts/raw.mp4" "$out/$name.mp4"
  }
  rm -rf "$out/parts"
  [ "$cap_ok" = 1 ] || return 1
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
  short=${3:-}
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
      if [ "$short" = short ]; then
        case $1-$lang in tablet-portrait-en | tablet-landscape-fa | tablet-wide-*) continue ;; esac
      fi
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
        # Rotation 0 is a phone's portrait but many tablets' landscape: turn until it fits.
        *) for turn in 0 1; do
            adb shell settings put system user_rotation $turn
            sleep 3
            now=$(adb shell dumpsys window displays | tr -d '\r' | grep -o 'cur=[0-9]*x[0-9]*' | head -1 | cut -d= -f2)
            if [ "${now%x*}" -gt "${now#*x}" ]; then now=landscape; else now=portrait; fi
            [ "$now" = "$posture" ] && break
          done ;;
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
    # Widgets show the device's own date: film them on the day the other videos are set to.
    adb_root
    adb shell settings put global auto_time 0
    adb shell date 121910002026.00 > /dev/null
    adb shell am broadcast -a android.intent.action.TIME_SET > /dev/null || true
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
