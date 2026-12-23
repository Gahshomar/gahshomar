#!/usr/bin/env bash
# Takes simulator screenshots of every screen, and a video per watch, for visual
# review (CI, under Xvfb).
#   tools/ci-shots.sh KEY.der OUTDIR DEVICE...
# Each device: glance, Today, Coming up, month, month picker and settings, in
# English and in Persian (a build whose default language is Persian), then Today and
# Coming up with a long event name (a build with a demo event).
set -uo pipefail
key=$1
outdir=$2
shift 2
here=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$outdir"
sim=
start_sim() {
  # A new simulator for every try: one that has stopped redrawing stays that way.
  if [ -n "$sim" ]; then
    pkill -f "monkeydo|shell --transport" 2>/dev/null || true
    kill "$sim" 2>/dev/null || true
    wait "$sim" 2>/dev/null || true
  fi
  simulator >/tmp/simulator-shots.log 2>&1 &
  sim=$!
  sleep 8
}
# The complication test face runs on every watch the app does.
face=$here/tools/complication-face
grep '<iq:product ' "$here/manifest.xml" > "$face/products.tmp"
sed -e "/<!-- PRODUCTS -->/r $face/products.tmp" -e '/<!-- PRODUCTS -->/d' "$face/manifest.in.xml" > "$face/manifest.xml"
rm -f "$face/products.tmp"

win() {
  local w=""
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    w=$(xdotool search --onlyvisible --name "CIQ Simulator" 2>/dev/null | head -n 1)
    [ -n "$w" ] && break
    sleep 1
  done
  echo "${w:-root}"
}
shot() {
  sleep 2.5
  import -window "$(win)" "$outdir/$1.png"
}
press() {
  # Presses a watch button by clicking it on the simulator's watch image
  # (key presses do not reach the simulator without a window manager).
  local w how x y arg
  w=$(win)
  read -r how x y arg < <(python3 "$here/tools/sim-button.py" "$device" "$1") || return 0
  xdotool mousemove --window "$w" "$x" "$y"
  if [ "$how" = swipe ]; then
    xdotool mousedown 1 mousemove_relative --sync -- 0 "$((arg / 2))" mousemove_relative --sync -- 0 "$((arg / 2))" mouseup 1
  elif [ "$arg" = 1 ]; then
    xdotool mousedown 1; sleep 1.5; xdotool mouseup 1
  else
    xdotool click 1
  fi
  sleep 1
}
run() {
  # monkeydo keeps running with the app, so it goes to the background.
  for _ in 1 2 3 4 5 6; do
    pkill -f "monkeydo|shell --transport" 2>/dev/null || true
    monkeydo "$1" "$2" >"$outdir/$2-$3.log" 2>&1 &
    sleep 6
    grep -q "Unable to connect" "$outdir/$2-$3.log" || return 0
  done
  return 1
}

# The simulator shows an app with a glance only as its glance and does not
# open it from there, so the walk-through uses a build without the glance
# (getGlanceView is left out), built as a device app, which opens straight
# into its first screen.
sed 's/type="widget"/type="watch-app"/' "$here/manifest.xml" > "$here/shots-manifest.xml"
printf 'project.manifest = shots-manifest.xml\nbase.sourcePath = source\nbase.excludeAnnotations = withGlance;defaultFa;demoEvents\n' > "$here/shots.jungle"
# The Persian walk-through: the same build, Persian until the phone says otherwise.
printf 'project.manifest = shots-manifest.xml\nbase.sourcePath = source\nbase.excludeAnnotations = withGlance;defaultEn;demoEvents\n' > "$here/shots-fa.jungle"
printf 'project.manifest = manifest.xml\nbase.sourcePath = source\nbase.excludeAnnotations = defaultEn;demoEvents\n' > "$here/glance-fa.jungle"
# The same walk-through builds with a long event name, which has to wrap.
sed 's/demoEvents/realEvents/' "$here/shots.jungle" > "$here/long-shots.jungle"
sed 's/demoEvents/realEvents/' "$here/shots-fa.jungle" > "$here/long-shots-fa.jungle"
trap 'kill $sim 2>/dev/null || true; rm -f "$here/shots-manifest.xml" "$here"/*shots*.jungle "$here/glance-fa.jungle"' EXIT

record() {
  # A video of one walk-through, cropped to the simulator window.
  X=0 Y=0 WIDTH=1600 HEIGHT=1200
  local w
  w=$(win)
  [ "$w" = root ] || eval "$(xdotool getwindowgeometry --shell "$w")"
  t0=$(date +%s.%N)
  echo "[" > "$outdir/$1.steps.json"
  ffmpeg -loglevel error -y -f x11grab -framerate 15 -video_size "$((WIDTH / 2 * 2))x$((HEIGHT / 2 * 2))" \
    -i "$DISPLAY+$X,$Y" -c:v libx264 -pix_fmt yuv420p -preset veryfast "$outdir/$1.mp4" &
  rec=$!
}
stop() {
  kill -INT $rec 2>/dev/null
  wait $rec 2>/dev/null
  sed -i '$ s/,$//' "$outdir/$1.steps.json"
  echo "]" >> "$outdir/$1.steps.json"
}
step() {
  # A caption for the video from now on (qa/caption_video.py): English, then Persian.
  local text=$1
  [ "$lang" = fa ] && text=$2
  printf '  {"t": %s, "text": "%s"},\n' "$(awk "BEGIN{print $(date +%s.%N) - $t0}")" "$text" >> "$outdir/$device-$lang.steps.json"
}
walk() {
  # Today -> Coming up -> month (next month and back) -> month picker -> back -> settings.
  local p=$device-$1
  step "Today: weekday, Persian date, next event" "امروز: روز هفته، تاریخ شمسی، رویداد بعدی"
  shot "$p-1-today"
  step "Down: coming up" "پایین: پیش رو"
  press down;  shot "$p-2-coming"
  step "Down: the month grid" "پایین: جدول ماه"
  press down;  shot "$p-3-month"
  step "Down, Up: next month and back" "پایین، بالا: ماه بعد و برگشت"
  press down;  press up
  step "Start: pick a month (3×4)" "شروع: انتخاب ماه (۳ در ۴)"
  press enter; shot "$p-4-picker"
  step "Back to the month, then to coming up" "برگشت به ماه، سپس پیش رو"
  press esc
  press esc
  step "Menu: settings" "منو: تنظیمات"
  press menu;  shot "$p-5-settings"
  press down;  sleep 1
  # Watches with buttons only: the second setting has the focus now.
  if [ "$(python3 "$here/tools/sim-button.py" "$device" down | cut -d' ' -f1)" != swipe ]; then
    step "Occasions off: nothing coming up" "مناسبت‌ها خاموش: رویدادی نیست"
    press enter; sleep 1
    press esc;   shot "$p-9-empty-coming"
    press up;    shot "$p-10-empty-today"
    step "Occasions on again" "مناسبت‌ها دوباره روشن"
    press menu;  press down
    press enter; sleep 1
    press esc
  else
    press esc
  fi
}

for device in "$@"; do
  dir=$(mktemp -d)
  for lang in en fa; do
    # The simulator sometimes stops redrawing after the first page, so every page comes
    # out the same: then that watch and language are taken again, once.
    for attempt in 1 2; do
      start_sim
      # Every run starts from a fresh install: nothing left by the previous one.
      find /tmp -path "*com.garmin.connectiq*" \( -ipath "*APPS/DATA*" -o -ipath "*APPS/SETTINGS*" \) -type f -delete 2>/dev/null
      glance=$here/monkey.jungle app=$here/shots.jungle long=$here/long-shots.jungle
      [ $lang = fa ] && glance=$here/glance-fa.jungle app=$here/shots-fa.jungle long=$here/long-shots-fa.jungle
      monkeyc -f "$glance" -d "$device" -y "$key" -w -o "$dir/glance-$lang.prg" || continue 3
      monkeyc -f "$app" -d "$device" -y "$key" -w -o "$dir/app-$lang.prg" || continue 3
      monkeyc -f "$long" -d "$device" -y "$key" -w -o "$dir/long-$lang.prg" || continue 3
      run "$dir/glance-$lang.prg" "$device" "glance-$lang" || { echo "$device: simulator did not take the app"; continue 3; }
      sleep 10
      # One video per watch and language: the glance (launcher icon and date), the
      # app's pages, then the complication on a watch face.
      record "$device-$lang"
      step "Glance list: Gahshomar icon and today's Persian date" "فهرست نگاه سریع: نماد گاه‌شمار و تاریخ شمسی امروز"
      sleep 2
      # The glance list opens with ours at the top; one step brings it to the middle.
      press down
      sleep 1  # let the list finish scrolling (instinctcrossoveramoled was caught mid-scroll)
      shot "$device-$lang-0-glance"
      step "Opening Gahshomar" "باز کردن گاه‌شمار"
      run "$dir/app-$lang.prg" "$device" "app-$lang" || { stop "$device-$lang"; continue 3; }
      sleep 8
      walk $lang
      if [ -f "$dir/face.prg" ] || monkeyc -f "$here/tools/complication-face/monkey.jungle" -d "$device" -y "$key" -w -o "$dir/face.prg"; then
        step "Watch face with the “Persian date” complication" "صفحه‌ساعت با کمپلیکیشن «تاریخ شمسی»"
        run "$dir/face.prg" "$device" "face-$lang" && { sleep 6; shot "$device-$lang-6-complication"; sleep 2; }
      fi
      step "Many events with long names: they wrap, nothing is cut" "رویدادهای زیاد با نام‌های بلند: در چند خط، بدون کوتاه شدن"
      run "$dir/long-$lang.prg" "$device" "long-$lang" && { sleep 4; shot "$device-$lang-7-long-today"; press down; shot "$device-$lang-8-long-coming"; step "The month grid with many events" "جدول ماه با رویدادهای زیاد"; press down; shot "$device-$lang-11-long-month"; sleep 1; }
      stop "$device-$lang"
      # The app must not crash, with the heaviest list of events included.
      if grep -liE "app crash|watchdog" "$outdir/$device"-*-"$lang.log"; then
        echo "::error::$device $lang: the app crashed"; failed=1
      fi
      n=$(md5sum "$outdir/$device-$lang"-[1234]-*.png 2>/dev/null | cut -c1-32 | sort -u | wc -l)
      [ "$n" -ge 4 ] && break
      if [ $attempt = 1 ]; then echo "$device $lang: only $n distinct pages, taking them again"
      else echo "::error::$device $lang: only $n distinct pages after a second try"; failed=1; fi
    done
  done
done
find /tmp -maxdepth 7 -ipath "*connectiq*" 2>/dev/null | head -80 > "$outdir/simulator-files.txt"
ls "$outdir"
exit ${failed:-0}
