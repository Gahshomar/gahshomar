#!/usr/bin/env bash
# Film: the Walker launcher as Omarchy 3 sets it up. Typing a name finds an event or an
# occasion, typing a date shows it in the other calendar; Enter opens the GTK app on the
# day. See lib.sh for how to run it.
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/sway-config.inc"
. "$(dirname "$0")/walker-config.inc"
export XDG_CURRENT_DESKTOP=sway
# On a Persian desktop the keys type Persian.
[ "$LANGC" = en ] || printf 'input * xkb_layout ir\n' >> "$C/sway/config"
start_sway "$C/sway/config"
sleep 3
bg elephant
bg walker --gapplication-service
sleep 3
# As omarchy-launch-walker.
launcher() { walker --width 644 --maxheight 300 --minheight 300 >>"$OUT/$NAME.log" 2>&1 & sleep 1.5; }
# Letter by letter; in Persian, the keys that have the letters.
types() { local text=$1; [ "$LANGC" = en ] || text=$2; xdotool type --delay 250 "$text"; }
clear_text() { xdotool key --repeat 12 --delay 40 BackSpace; sleep 0.7; }
film_x
sleep 0.5
step "Walker, the launcher of Omarchy 3: type part of a name" "Walker، لانچر Omarchy 3: بخشی از یک نام را بنویسید"
launcher
types nowruz k,v,c
sleep 3
still occasion
step "Your own yearly events come up too" "رویدادهای سالانهٔ خودتان هم پیدا می‌شوند"
clear_text
types sara shvh
sleep 3
still event
step "A date in one calendar is shown in the other" "تاریخ یک تقویم در تقویم دیگر نشان داده می‌شود"
clear_text
types 1405/12/29 1405/12/29
sleep 3.5
still date
step "Enter opens Gahshomar on that day" "با Enter، گاه‌شمار روی همان روز باز می‌شود"
key Return
win_geom gahshomar >/dev/null
sleep 3
which_ui
still app
sleep 2.5
swaymsg -q kill # on a Persian keyboard, Ctrl+Q is another letter
sleep 1
step "Walker: events, occasions and dates as you type" "Walker: رویدادها، مناسبت‌ها و تاریخ‌ها هنگام نوشتن"
sleep 2.5
stop_film
