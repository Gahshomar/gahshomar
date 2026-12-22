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
sleep 2.5
bg gahshomar open
win_geom gahshomar >/dev/null
step "It opens in the desktop's language, and the guided tour starts" "به زبان میزکار باز می‌شود و راهنمای گام‌به‌گام آغاز می‌شود"
sleep 3.5
which_ui
still start
for i in $(seq 1 13); do
  step "Tour step $i: the ringed control is the one the card talks about" "راهنما، گام $(fa_num "$i"): کنترلی که دورش خط کشیده شده همان است که کارت دربارهٔ آن است"
  sleep 3
  [ "$i" = 1 ] && still tour-1
  [ "$i" = 7 ] && still tour-7
  key Return
  sleep 0.3
done
sleep 1
grep -q '"tourSeen": *true' "$PREFS" || { echo "FAIL: the tour did not end as seen: $(cat "$PREFS")"; exit 1; }
step "After the tour: one sample event on today shows how your own events look" "پس از راهنما: یک رویداد نمونه در امروز نشان می‌دهد رویدادهای شما چگونه دیده می‌شوند"
sleep 4
still after-tour
key ctrl+q
sleep 1
step "First start done: the language and 'tour seen' are remembered" "نخستین اجرا تمام شد: زبان و دیده‌شدن راهنما به خاطر سپرده می‌شوند"
sleep 2.5
stop_film
