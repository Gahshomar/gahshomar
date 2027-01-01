#!/usr/bin/env bash
# Takes simulator screenshots of every screen, and a video per watch, for visual
# review (CI, under Xvfb).
#   [FILMS=DIR] tools/ci-shots.sh KEY.der OUTDIR DEVICE...
# Each device, in English and in Persian (a build whose default language is
# Persian): the glance, Today, Coming up, then the converter used with every button the
# watch has and, on touch watches, with taps and moving fingers, then the settings (with
# buttons, or by touch on watches without Up and Down), and last the date on a watch face. The app prints what each press did (Walk in Ui.mc) and
# check-walk.py fails the run when a press, tap or finger did nothing or the wrong thing.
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
products=$(mktemp)
grep '<iq:product ' "$here/manifest.xml" > "$products"
sed -e "/<!-- PRODUCTS -->/r $products" -e '/<!-- PRODUCTS -->/d' "$face/manifest.in.xml" > "$face/manifest.xml"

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
lit() {
  # Whether a picture shows anything bright inside the watch's screen, such as text.
  local x y size
  read -r x y size < <(python3 "$here/tools/sim-button.py" "$device" screen 17 17 66) && [ -n "$size" ] || return 1
  [ "$(convert "$outdir/$1.png" -crop "${size}x$size+$x+$y" +repage -colorspace Gray -threshold 60% -format '%[fx:round(mean*w*h)]' info:)" -gt 200 ]
}
face_of() {
  # What a picture shows inside the watch's screen, without the simulator's window around it.
  local x y size
  read -r x y size < <(python3 "$here/tools/sim-button.py" "$device" screen 17 17 66)
  convert "$outdir/$1.png" -crop "${size}x$size+$x+$y" +repage rgb:- | md5sum
}
press() {
  # Presses a watch button by clicking it on the simulator's watch image
  # (key presses do not reach the simulator without a window manager).
  local w x y hold
  w=$(win)
  read -r _ x y hold < <(python3 "$here/tools/sim-button.py" "$device" "$1") || return 0
  xdotool mousemove --window "$w" "$x" "$y"
  if [ "$hold" = 1 ]; then
    xdotool mousedown 1; sleep 1.5; xdotool mouseup 1
  else
    xdotool click 1
  fi
  sleep 1
}
# Watches with a touch screen, and those with Up and Down buttons.
has_touch() { python3 "$here/tools/sim-button.py" "$device" touch; }
has_updown() { python3 "$here/tools/sim-button.py" "$device" down >/dev/null 2>&1; }
# Notes what check-walk.py should find in the app's log.
did() { echo "$*" >> "$outdir/$device-$lang-walk.txt"; }
finger() {
  # finger X Y [DY]: taps the screen at X, Y percent of its size, or puts the finger
  # there and moves it by DY percent (up when negative), slowly like a hand.
  local w x y dy
  w=$(win)
  read -r x y dy < <(python3 "$here/tools/sim-button.py" "$device" screen "$1" "$2" "${3:-0}")
  xdotool mousemove --window "$w" "$x" "$y"
  if [ -z "${3:-}" ]; then
    xdotool click 1
  else
    xdotool mousedown 1
    for _ in 1 2 3 4 5 6 7 8; do
      sleep 0.05
      xdotool mousemove_relative --sync -- 0 "$((dy / 8))"
    done
    sleep 0.2
    xdotool mouseup 1
  fi
  sleep 1
}
# The next page: Down, or a swipe on watches without that button.
down() { if has_updown; then press down; else finger 50 75 -40; fi; }
run() {
  # monkeydo keeps running with the app, so it goes to the background.
  for _ in 1 2 3 4 5 6; do
    pkill -f "monkeydo|shell --transport" 2>/dev/null || true
    stdbuf -oL monkeydo "$1" "$2" >"$outdir/$2-$3.log" 2>&1 &
    sleep 6
    grep -q "Unable to connect" "$outdir/$2-$3.log" || return 0
  done
  return 1
}

# The simulator shows an app with a glance only as its glance and does not open it
# from there, so the walk-through uses a build without getGlanceView, which opens
# straight into Today, and which prints what each press did.
# In all of these builds today is 21 May 2026 (31 Ordibehesht 1405, a date that takes much room).
printf 'project.manifest = manifest.xml\nbase.sourcePath = source\nbase.excludeAnnotations = withGlance;defaultFa;noTrace;realDay\n' > "$here/shots.jungle"
# The Persian builds: the same, but Persian until another language is chosen.
printf 'project.manifest = manifest.xml\nbase.sourcePath = source\nbase.excludeAnnotations = withGlance;defaultEn;noTrace;realDay\n' > "$here/shots-fa.jungle"
printf 'project.manifest = manifest.xml\nbase.sourcePath = source\nbase.excludeAnnotations = defaultEn;trace;realDay\n' > "$here/glance-fa.jungle"
printf 'project.manifest = manifest.xml\nbase.sourcePath = source\nbase.excludeAnnotations = defaultFa;trace;realDay\n' > "$here/glance.jungle"
trap 'kill $sim 2>/dev/null || true; rm -f "${here:?}/shots.jungle" "${here:?}/shots-fa.jungle" "${here:?}/glance.jungle" "${here:?}/glance-fa.jungle"' EXIT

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
  local p=$device-$lang year=80
  # The year is on the right in English and on the left in Persian.
  [ "$lang" = fa ] && year=20
  : > "$outdir/$p-walk.txt"
  did page 0
  step "Today: weekday, Persian date, next occasion" "امروز: روز هفته، تاریخ شمسی، مناسبت بعدی"
  shot "$p-1-today"
  step "$(has_updown && echo Down || echo Swipe up): coming up" "$(has_updown && echo پایین || echo کشیدن به بالا): پیش رو"
  down; did page 1
  shot "$p-2-coming"
  step "$(has_updown && echo Down || echo Swipe up) again: convert a date" "$(has_updown && echo پایین || echo کشیدن به بالا)، دوباره: تبدیل تاریخ"
  down; did page convert
  shot "$p-3-dates"
  if has_updown; then
    step "Up, Up, Down: change the selected part" "بالا، بالا، پایین: تغییر بخش انتخاب‌شده"
    press up; did up; press up; did up; press down; did down
  fi
  step "Start: go to the next part" "شروع: رفتن به بخش بعدی"
  press enter; did start
  if has_updown; then
    step "Up: the next Persian month, and the Gregorian date follows" "بالا: ماه شمسی بعدی، تاریخ میلادی هم عوض می‌شود"
    press up; did up
  fi
  shot "$p-4-month"
  step "Start, Start: the year, in tens and in ones" "شروع، شروع: سال، ده‌تایی و یکی‌یکی"
  press enter; did start; press enter; did start
  step "Start: on to the Gregorian date" "شروع: رفتن به تاریخ میلادی"
  press enter; did start
  if has_touch; then
    step "Tap the Gregorian month" "لمس ماه میلادی"
    finger 50 68; did tap 5
    step "Move a finger up: later months" "کشیدن انگشت به بالا: ماه‌های بعد"
    finger 50 68 -28; did drag 5 up
    step "Tap the Persian month" "لمس ماه شمسی"
    finger 50 32; did tap 1
    step "Move a finger down over the year: earlier years" "کشیدن انگشت به پایین روی سال: سال‌های پیش"
    finger $year 60 28; did drag year down
  else
    step "Start, Down: the Gregorian month" "شروع، پایین: ماه میلادی"
    press enter; did start; press down; did down
  fi
  shot "$p-5-gregorian"
  if has_updown; then
    step "Hold Up: settings" "نگه داشتن بالا: تنظیمات"
  else
    step "Long press: settings" "لمس طولانی: تنظیمات"
  fi
  press menu; did menu
  shot "$p-6-settings"
  # The settings, with buttons and, on watches without Up and Down, by touch. With buttons
  # only the focus says which setting Start changes; a finger taps the row itself. The rows
  # are a quarter of the screen high under a title of a third (CustomMenu in Settings.mc):
  # the second one is around 70% down, and after a finger moved the list up as far as it
  # goes (a third of the screen), the third is around 59% and the last around 84%.
  # The app prints the settings after every change, and check-walk.py reads them.
  if has_updown; then
    step "Down, Start: occasions off" "پایین، شروع: مناسبت‌ها خاموش"
    press down; press enter
  else
    step "Tap Occasions: off" "لمس مناسبت‌ها: خاموش"
    finger 50 70
  fi
  did set occasions false
  step "Back, back: nothing coming up" "بازگشت، بازگشت: مناسبتی نیست"
  press esc; press esc; did page 1
  shot "$p-7-empty-coming"
  if has_updown; then
    step "Up: Today, without an occasion" "بالا: امروز، بدون مناسبت"
    press up
  else
    step "Swipe down: Today, without an occasion" "کشیدن به پایین: امروز، بدون مناسبت"
    finger 50 25 40
  fi
  did page 0
  shot "$p-8-empty-today"
  step "Occasions on again" "مناسبت‌ها دوباره روشن"
  press menu
  if has_updown; then
    press down; press enter; did set occasions true
    step "Down, Start: Afghan month names" "پایین، شروع: نام ماه‌های افغانستان"
    press down; press enter
  else
    finger 50 70; did set occasions true
    step "Move the list up, tap Afghan month names" "بالا بردن فهرست، لمس نام ماه‌های افغانستان"
    finger 50 75 -40; finger 50 59
  fi
  did set afghan true
  step "Back: Today, with the Afghan name of the month" "بازگشت: امروز، با نام ماه در افغانستان"
  press esc
  shot "$p-13-afghan"
  # The names as they were, then the last setting, and the app in the other language after it.
  if has_updown; then
    step "Hold Up: settings" "نگه داشتن بالا: تنظیمات"
    press menu
    step "Down, Down, Start: the names as before" "پایین، پایین، شروع: نام‌ها مثل قبل"
    press down; press down; press enter; did set afghan false
    step "Down to the last setting: language" "پایین تا آخرین تنظیم: زبان"
    press down
  else
    step "Long press: settings" "لمس طولانی: تنظیمات"
    press menu
    step "Move the list up, tap Afghan month names: as before" "بالا بردن فهرست، لمس نام ماه‌های افغانستان: مثل قبل"
    finger 50 75 -40; finger 50 59; did set afghan false
  fi
  shot "$p-10-settings-language"
  if has_updown; then
    step "Start: Persian" "شروع: انگلیسی"
    press enter
  else
    step "Tap the last setting, language: Persian" "لمس آخرین تنظیم، زبان: انگلیسی"
    finger 50 84
  fi
  did set lang "$([ "$lang" = fa ] && echo en || echo fa)"
  shot "$p-11-settings-switched"
  step "Back: Today in Persian" "بازگشت: امروز به انگلیسی"
  press esc
  shot "$p-12-switched"
  [ "$(face_of "$p-12-switched")" = "$(face_of "$p-1-today")" ] && switched=0
  sleep 1
}

midnight() {
  # Fires the wake-up of midnight, which the simulator has as Simulation > Background Events
  # (a temporal event), and looks for the app's answer in its log: it wakes, publishes the
  # date again and says so (Publish.trace in App.mc). Where the row of the menu and the button
  # of its window are is an estimate, from pictures of the menu bar and of the simulator's other
  # windows; so this only reports, in the log and in midnight.txt, and never fails the run.
  local w log=$outdir/$device-app-$lang.log before d dlg="" name why="" X=0 Y=0 WIDTH=0 HEIGHT=0
  w=$(win)
  before=$(grep -cE '^(Background: )?published=' "$log")
  step "The simulator fires the wake-up of midnight" "شبیه‌ساز بیدارباش نیمه‌شب را می‌فرستد"
  xdotool mousemove --window "$w" 150 12
  xdotool click 1
  sleep 1
  import -window root "$outdir/$device-$lang-midnight-menu.png"
  # The sixth row of the menu.
  xdotool mousemove --window "$w" 170 157
  xdotool click 1
  sleep 2
  for d in $(xdotool search --onlyvisible --name . 2>/dev/null); do
    name=$(xdotool getwindowname "$d" 2>/dev/null)
    # An open menu is a window too, by the name "simulator".
    case $name in *"CIQ Simulator"* | simulator) ;; *) dlg=$d; break ;; esac
  done
  if [ -z "$dlg" ]; then
    why="no window opened from the sixth row of the Simulation menu (see $device-$lang-midnight-menu.png)"
    # The menu may still be open: it takes the keys while it is.
    xdotool key Escape
  else
    import -window root "$outdir/$device-$lang-midnight-window.png"
    # The first event in its list is the temporal one; OK is at the bottom right.
    eval "$(xdotool getwindowgeometry --shell "$dlg" | grep -E '^(X|Y|WIDTH|HEIGHT)=[0-9]+$')"
    xdotool mousemove "$((X + WIDTH - 70))" "$((Y + HEIGHT - 35))"
    xdotool click 1
    sleep 6
    if grep -qE '^(Background: )?midnight=woke' "$log" && [ "$(grep -cE '^(Background: )?published=' "$log")" -gt "$before" ]; then
      :
    elif grep -qE '^(Background: )?midnight=woke' "$log"; then
      why="the app woke but did not publish the date again"
    else
      why="the app did not wake after OK in the window \"$name\" (see $device-$lang-midnight-window.png)"
    fi
    # A window that stayed open would be in the pictures after this.
    if xdotool search --onlyvisible --name . 2>/dev/null | grep -qx "$dlg"; then
      xdotool mousemove "$((X + WIDTH / 2))" "$((Y + 10))"
      xdotool key Escape
      sleep 1
      xdotool search --onlyvisible --name . 2>/dev/null | grep -qx "$dlg" && xdotool windowunmap "$dlg"
    fi
  fi
  if [ -z "$why" ]; then
    echo "midnight wake-up: fired and republished" | tee "$outdir/midnight.txt"
  else
    echo "midnight wake-up: could not be fired in the simulator: $why" | tee "$outdir/midnight.txt"
  fi
}

skipped() {
  # A watch without its pictures.
  echo "::error::$device $lang: $1"; failed=1
}
gave_up() {
  # What stops a walk-through before its pictures counts only on the last try: after the
  # first one this says so and fails, and the caller takes the walk-through again.
  if [ "$attempt" = 1 ]; then echo "$device $lang: $1, trying again"; return 1; fi
  skipped "$1"
}

reason() {
  # Why a walk-through is taken again. (check-walk.py prints its own reason.)
  if [ $cut = 1 ]; then echo "the date in the glance is cut"
  elif [ $crashed = 1 ]; then echo "the app crashed"
  elif [ $seen = 0 ]; then echo "no glance in its picture"
  elif [ "$n" -lt $pages ]; then echo "only $n of $pages distinct pages"
  elif [ $switched = 0 ]; then echo "the language did not change"
  else echo "a wrong answer to a press"; fi
}

for device in "$@"; do
  dir=$(mktemp -d)
  for lang in en fa; do
    # The simulator sometimes stops redrawing after the first page, so every page comes
    # out the same: then that watch and language are taken again, once. Whatever else goes
    # wrong on the first try is taken again too; only the last try can fail the run.
    for attempt in 1 2; do
      start_sim
      # Every run starts from a fresh install: nothing left by the previous one.
      find /tmp -path "*com.garmin.connectiq*" \( -ipath "*APPS/DATA*" -o -ipath "*APPS/SETTINGS*" \) -type f -delete 2>/dev/null
      glance=$here/glance.jungle app=$here/shots.jungle
      [ $lang = fa ] && glance=$here/glance-fa.jungle app=$here/shots-fa.jungle
      monkeyc -f "$glance" -d "$device" -y "$key" -w -o "$dir/glance-$lang.prg" || { gave_up "the glance did not compile" && continue 3; continue; }
      monkeyc -f "$app" -d "$device" -y "$key" -w -o "$dir/app-$lang.prg" || { gave_up "the app did not compile" && continue 3; continue; }
      run "$dir/glance-$lang.prg" "$device" "glance-$lang" || { gave_up "the simulator did not take the glance" && continue 3; continue; }
      sleep 10
      # One video per watch and language: the glance (launcher icon and date), then the app.
      record "$device-$lang"
      step "Glance list: Gahshomar icon and today's Persian date" "فهرست نگاه سریع: نماد گاه‌شمار و تاریخ شمسی امروز"
      sleep 2
      # The glance list opens with ours at the top. Down brings it to the middle; without
      # that button it stays there, since a swipe pushes it off the screen.
      if has_updown; then press down; fi
      sleep 1  # let the list finish scrolling (instinctcrossoveramoled was caught mid-scroll)
      shot "$device-$lang-0-glance"
      seen=1
      lit "$device-$lang-0-glance" || seen=0
      cut=0
      grep -q "the date is cut" "$outdir/$device-glance-$lang.log" && cut=1
      step "Opening Gahshomar" "باز کردن گاه‌شمار"
      run "$dir/app-$lang.prg" "$device" "app-$lang" || { stop "$device-$lang"; gave_up "the simulator did not take the app" && continue 3; continue; }
      sleep 8
      switched=1
      walk
      # Once is enough: the wake-up is the same on every watch. (Watch face sync is on from the start.)
      # What the walk did is checked from the log as it stands here: the clicks of the next
      # step are guesses, and one that lands on the watch must not count as a press.
      cp "$outdir/$device-app-$lang.log" "$outdir/$device-$lang-walk.log"
      if [ "$device" = fr965 ] && [ "$lang" = en ]; then midnight; fi
      if [ -f "$dir/face.prg" ] || monkeyc -f "$here/tools/complication-face/monkey.jungle" -d "$device" -y "$key" -w -o "$dir/face.prg"; then
        step "Watch face with the three Persian dates to choose from" "صفحه‌ساعت با سه تاریخ شمسی که می‌توان برگزید"
        run "$dir/face.prg" "$device" "face-$lang" && { sleep 6; shot "$device-$lang-9-complication"; sleep 2; }
      fi
      stop "$device-$lang"
      crashed=0
      grep -liE "app crash|watchdog" "$outdir/$device"-*-"$lang.log" && crashed=1
      # Every page of the walk-through looks different from all others.
      pages=12
      n=$(md5sum "$outdir/$device-$lang"-{[1-8],1[0-3]}-*.png 2>/dev/null | cut -c1-32 | sort -u | wc -l)
      [ $cut = 0 ] && [ $crashed = 0 ] && [ $seen = 1 ] && [ "$n" -ge $pages ] && [ $switched = 1 ] && python3 "$here/tools/check-walk.py" "$outdir/$device-$lang-walk.txt" "$outdir/$device-$lang-walk.log" && break
      if [ $attempt = 1 ]; then echo "$device $lang: $(reason), trying again"
      else echo "::error::$device $lang: $(reason), twice"; failed=1; fi
    done
  done
done
# The how-to films and the store pictures happen on 24 December 2026 (3 Dey 1405): with
# FILMS=DIR, the glance of that day goes there, for the watches they show. A folder of its
# own, because pictures made only for a film or a listing are not kept long on GitHub.
if [ -n "${FILMS:-}" ]; then
  shots=$outdir
  mkdir -p "$FILMS"
  build=$(mktemp -d)
  cp -r "$here/manifest.xml" "$here/glance.jungle" "$here/glance-fa.jungle" "$here/source" "$here"/resources* "$build"
  sed -i 's/fromGregorian(2026, 5, 21)/fromGregorian(2026, 12, 24)/' "$build/source/Cal.mc"
  grep -q 'fromGregorian(2026, 12, 24)' "$build/source/Cal.mc" || { echo "::error::the films' day is not in Cal.mc"; failed=1; }
  for device in "$@"; do
    case $device in fr965 | fenix9pro51mm) ;; *) continue ;; esac
    for lang in en fa; do
      glance=$build/glance.jungle
      [ $lang = fa ] && glance=$build/glance-fa.jungle
      p=$device-$lang-0-glance
      outdir=$shots
      may=$(face_of "$p")
      outdir=$FILMS
      for attempt in 1 2; do
        start_sim
        find /tmp -path "*com.garmin.connectiq*" \( -ipath "*APPS/DATA*" -o -ipath "*APPS/SETTINGS*" \) -type f -delete 2>/dev/null
        if monkeyc -f "$glance" -d "$device" -y "$key" -w -o "$build/$lang.prg" && run "$build/$lang.prg" "$device" "$lang"; then
          sleep 12
          press down
          sleep 1
          shot "$p-24-december"
          if grep -iE "the date is cut|app crash|watchdog" "$FILMS/$device-$lang.log"; then
            if [ $attempt = 1 ]; then echo "$device $lang: the glance of 24 December is cut or crashed, trying again"; continue; fi
            echo "::error::$device $lang: the glance of 24 December is cut or crashed"; failed=1
          fi
          # Another day than in the picture before.
          lit "$p-24-december" && [ "$(face_of "$p-24-december")" != "$may" ] && break
        fi
        [ $attempt = 2 ] && skipped "no glance of 24 December"
      done
    done
  done
  outdir=$shots
fi
find /tmp -maxdepth 7 -ipath "*connectiq*" 2>/dev/null | head -80 > "$outdir/simulator-files.txt"
ls "$outdir"
exit ${failed:-0}
