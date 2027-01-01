#!/usr/bin/env bash
# On a running Wear OS emulator, with the watch's real clock: does the watch app turn to the new day by
# itself (rule wear-turns-at-midnight)? Open over midnight and not touched; in the background while the
# clock is moved past midnight; and open while the time zone is changed across the date line.
# The clock and the time zone are put back at the end, for the scripts that run after this one.
# Usage: watch-midnight.sh <watch APK> <out dir>
set -euo pipefail
apk=$1
out=$2
pkg=org.gahshomar.gahshomar
mkdir -p "$out"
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
adb_root

# Wear OS sets a changed clock back from the network within a second (its own setting, beside
# Android's): both off while this runs.
keys="auto_time auto_time_zone clockwork_auto_time clockwork_auto_time_zone"
declare -A was
for k in $keys; do was[$k]=$(adb shell settings get global "$k" | tr -d '\r'); done
zone=$(adb shell getprop persist.sys.timezone | tr -d '\r')
restore() {
  adb shell cmd alarm set-timezone "${zone:-UTC}" > /dev/null || true
  # The emulator runs on this machine: its own time is the right one.
  adb shell cmd alarm set-time "$(date +%s)000" > /dev/null || true
  for k in $keys; do
    if [ "${was[$k]}" = null ]; then adb shell settings delete global "$k" > /dev/null || true; else adb shell settings put global "$k" "${was[$k]}" || true; fi
  done
}
trap restore EXIT
adb shell settings put global auto_time 0
adb shell settings put global auto_time_zone 0
adb shell settings put global clockwork_auto_time 2
adb shell settings put global clockwork_auto_time_zone 2
adb shell cmd alarm set-timezone UTC > /dev/null

# Awake and on battery, as for the videos (record-flows.sh): a dimmed watch shows no app.
adb shell svc power stayon true
adb shell input keyevent KEYCODE_WAKEUP
adb shell dumpsys battery unplug
adb shell dumpsys battery set level 100
adb shell settings put system screen_off_timeout 600000

adb uninstall $pkg > /dev/null 2>&1 || true
adb install "$apk"
adb logcat -c || true

today=$(adb shell date -u +%F | tr -d '\r')
# at <day offset> <hh:mm:ss>: the clock's value then, in milliseconds.
at() { python3 -c "import datetime as d, sys; t = d.datetime.fromisoformat('$today ' + sys.argv[2]).replace(tzinfo=d.timezone.utc) + d.timedelta(days=int(sys.argv[1])); print(int(t.timestamp()) * 1000)" "$1" "$2"; }
clock() { adb shell cmd alarm set-time "$(at "$1" "$2")" > /dev/null; }
start() { adb shell am start -W -n $pkg/org.gahshomar.wear.WearActivity > /dev/null; }

# shows <name> <day offset>: the screen has that day's weekday and day of the Persian month (in
# English or Persian), and not the other day's weekday.
shows() {
  local tries
  for tries in 1 2 3 4 5; do
    adb shell uiautomator dump /sdcard/day.xml > /dev/null 2>&1 || true
    adb exec-out cat /sdcard/day.xml > "$out/$1.xml" || true
    adb exec-out screencap -p > "$out/$1.png" || true
    if python3 - "$out/$1.xml" "$today" "$2" << 'EOF'
import datetime as d, re, sys
texts = re.findall(r' text="([^"]+)"', open(sys.argv[1], encoding='utf-8').read())
day = d.date.fromisoformat(sys.argv[2]) + d.timedelta(days=int(sys.argv[3]))
other = day + d.timedelta(days=-1 if sys.argv[3] == '1' else 1)

def persian_day(g):
    gy, gm, gd = g.year, g.month, g.day
    gy2 = gy + 1 if gm > 2 else gy
    days = 355666 + 365 * gy + (gy2 + 3) // 4 - (gy2 + 99) // 100 + (gy2 + 399) // 400 + gd + [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334][gm - 1]
    days %= 12053
    days %= 1461
    if days > 365:
        days = (days - 1) % 365
    return 1 + days % 31 if days < 186 else 1 + (days - 186) % 30

EN = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday']
FA = ['دوشنبه', 'سه‌شنبه', 'چهارشنبه', 'پنجشنبه', 'جمعه', 'شنبه', 'یکشنبه']
n = str(persian_day(day))
numbers = (n + ' ', n.translate(str.maketrans('0123456789', '۰۱۲۳۴۵۶۷۸۹')) + ' ')
ok = (any(t in (EN[day.weekday()], FA[day.weekday()]) for t in texts)
      and not any(t in (EN[other.weekday()], FA[other.weekday()]) for t in texts)
      and any(t.startswith(numbers) for t in texts))
print(f'  {day}: on screen {texts}' + ('' if ok else f', expected {EN[day.weekday()]} and "{n} <month>"'))
sys.exit(0 if ok else 1)
EOF
    then return 0; fi
    sleep 2
  done
  echo "::error::$1: the watch app does not show the right day"
  return 1
}

# 1. Open over midnight, not touched: the app starts at 23:59:30 and is left alone.
adb shell am force-stop $pkg
clock 0 23:59:30
start
sleep 5
shows midnight-open-before 0
(adb shell screenrecord --time-limit 50 /sdcard/midnight.mp4 > /dev/null 2>&1 || true) &
until [ "$(adb shell date -u +%s | tr -d '\r')" -ge $(($(at 1 00:00:12) / 1000)) ]; do sleep 3; done
shows midnight-open-after 1

# 2. In the background while the clock passes midnight: home, the clock moved on, the app again.
clock 0 23:59:30
sleep 3
shows midnight-back-before 0
adb shell input keyevent KEYCODE_HOME
sleep 3
clock 1 00:00:30
sleep 2
start
sleep 3
shows midnight-back-after 1

# 3. Open while the time zone changes: at 00:01 UTC it is still yesterday in Honolulu, and the new day again in Kiritimati.
clock 1 00:01:00
sleep 2
adb shell cmd alarm set-timezone Pacific/Honolulu > /dev/null
sleep 3
shows zone-west 0
adb shell cmd alarm set-timezone Pacific/Kiritimati > /dev/null
sleep 3
shows zone-east 1

wait || true
adb pull /sdcard/midnight.mp4 "$out/watch-midnight.mp4" > /dev/null || true
adb logcat -d > "$out/midnight-logcat.txt" || true
bash scripts/no-crash.sh "$out/midnight-logcat.txt"
echo "watch over midnight: passed"
