#!/usr/bin/env bash
# Film: the first start, on Xfce with nothing saved yet. Gahshomar opens in the
# desktop's language (LANG), the guided tour walks through every control (with the
# keyboard: Next has the focus), and afterwards one sample event on today shows how
# events work. Fails unless the tour ends marked as seen. See lib.sh for how to run it.
FIRST_RUN=1
. "$(dirname "$0")/lib.sh"
. "$(dirname "$0")/xfce-panel.inc"
PREFS=$XDG_CONFIG_HOME/gahshomar/prefs.json
[ ! -e "$PREFS" ] || { echo "FAIL: prefs already there"; exit 1; }
fa_num() { python3 -c 'import sys; print(sys.argv[1].translate(str.maketrans("0123456789", "۰۱۲۳۴۵۶۷۸۹")))' "$1"; }
film_x
sleep 0.5
step "First start: nothing saved yet; opening Gahshomar from the desktop" "نخستین اجرا: هنوز چیزی ذخیره نشده؛ باز کردن گاه‌شمار از میزکار"
sleep 1.5
bg gahshomar open
win_geom gahshomar >/dev/null
step "It opens in the desktop's language, and the guided tour starts" "به زبان میزکار باز می‌شود و راهنمای گام‌به‌گام آغاز می‌شود"
sleep 3.5
which_ui
still start
# The caption changes with the card, so it is set just before the key.
for i in $(seq 1 13); do
  step "Tour step $i: the ringed control is the one the card talks about" "راهنما، گام $(fa_num "$i"): کنترلی که دورش خط کشیده شده همان است که کارت دربارهٔ آن است"
  [ "$i" = 1 ] || key Return
  sleep 3
  [ "$i" = 1 ] && still tour-1
  [ "$i" = 7 ] && still tour-7
done
step "After the tour: one sample event on today shows how your own events look" "پس از راهنما: یک رویداد نمونه در امروز نشان می‌دهد رویدادهای شما چگونه دیده می‌شوند"
key Return
sleep 1
grep -q '"tourSeen": *true' "$PREFS" || { echo "FAIL: the tour did not end as seen: $(cat "$PREFS")"; exit 1; }
sleep 3
still after-tour
step "Closing it and opening it again: the tour does not come back" "بستن و دوباره باز کردن: راهنما دیگر نمی‌آید"
key ctrl+q
sleep 1
bg gahshomar open
win_geom gahshomar >/dev/null
sleep 3
still opened-again
stop_film
