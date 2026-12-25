#!/usr/bin/env bash
# Gahshomar's results in the Walker launcher, asked of Elephant, its data provider:
#   linux/tests/walker.sh path/to/gahshomar
# Checks events, occasions and typed dates in English and Persian, their order, that long
# names wrap, that odd input is harmless, and that a chosen result opens the app on its day.
# Runs in the image of linux/tests/desktops/Dockerfile. The date is fixed: 2026-12-18.
set -euo pipefail
CLI=$(realpath "${1:?path to the gahshomar CLI}")
HERE=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d)
export HOME=$T XDG_RUNTIME_DIR=$T/run XDG_CONFIG_HOME=$T/config XDG_CACHE_HOME=$T/cache GAHSHOMAR_HOME=$T/gahshomar GAHSHOMAR_TODAY=2026-12-18 LC_ALL=C.UTF-8
mkdir -p "$T/run" "$T/bin" "$T/config/elephant/menus" "$T/gahshomar"
chmod 700 "$T/run"
cp "$HERE/../walker/gahshomar.lua" "$T/config/elephant/menus/"
# Opening the app is only noted.
printf '#!/bin/sh\n[ "$1" = open ] && { echo "$@" > "%s/opened"; exit; }\nexec "%s" "$@"\n' "$T" "$CLI" > "$T/bin/gahshomar"
chmod +x "$T/bin/gahshomar"
export PATH=$T/bin:$PATH
cat > "$GAHSHOMAR_HOME/events.json" <<'JSON'
{"app":"gahshomar","v":2,"events":[{"id":"sara","title":"Sara's birthday","cal":"persian","m":9,"d":28,"y":1371,"alarm":1,"note":""},
{"id":"long","title":"Grandfather's and grandmother's wedding anniversary, with the whole family","cal":"persian","m":10,"d":3,"alarm":1,"note":""}]}
JSON
elephant > "$T/elephant.log" 2>&1 & P=$!
trap 'kill $P 2>/dev/null || true' EXIT
for _ in $(seq 50); do grep -q "gahshomar.lua" "$T/elephant.log" && break; sleep 0.1; done
FAILS=0
# elephant prints one JSON object a line, and fails when there is nothing.
answers() { { elephant query --json "menus:gahshomar;$1;20;false" 2>/dev/null || true; } | grep '^{' || true; }
# On a busy machine it answers some time after it says that it read the menu.
for _ in $(seq 50); do [ -n "$(answers yalda)" ] && break; sleep 0.2; done
check() { # NAME QUERY EXPECTED: the results' texts, joined with |, their lines with /
  local got
  got=$(answers "$2" | python3 -c 'import json,sys; print("|".join(json.loads(l)["item"]["text"].replace("\n", "/") for l in sys.stdin))')
  if [ "$got" = "$3" ]; then echo "ok: $1"; else echo "FAIL $1: got [$got], want [$3]"; FAILS=$((FAILS + 1)); fi
}
# The same results in a terminal: a line each.
terminal() { # NAME QUERY EXPECTED
  local got; got=$(gahshomar search $2)
  if [ "$got" = "$3" ]; then echo "ok: gahshomar search $2: $got"; else echo "FAIL $1: got [$got], want [$3]"; FAILS=$((FAILS + 1)); fi
}
echo '{"lang":"en"}' > "$GAHSHOMAR_HOME/prefs.json"
terminal "an occasion in a terminal" yalda "Yalda night · 30 Azar · in 3 days"
terminal "an event in a terminal" sara "Sara's birthday · 28 Azar · Tomorrow"
check "an occasion" yalda "Yalda night · 30 Azar · in 3 days"
check "in the other language" یلدا "Yalda night · 30 Azar · in 3 days"
check "an event, whatever the case" "SARA's" "Sara's birthday · 28 Azar · Tomorrow"
check "a long name wraps" grandfather "Grandfather's and grandmother's wedding/anniversary, with the whole family/3 Dey · in 6 days"
check "a Persian date" 1405/9/30 "Monday December 21, 2026/30 Azar 1405 · in 3 days"
check "a Gregorian date" 2026-12-21 "Monday 30 Azar 1405/December 21, 2026 · in 3 days"
# Words that start with it before words that contain it, the next one first; Elephant alone would sort them by their letters.
check "in order" day "Saadi Day · 1 Ordibehesht · in 124 days|Ferdowsi Day · 25 Ordibehesht · in 148 days|Khayyam Day · 28 Ordibehesht · in 151 days|Rumi Day · 8 Mehr · in 286 days|Hafez Day · 20 Mehr · in 298 days|Sara's birthday · 28 Azar · Tomorrow"
check "nothing found" qwerty ""
check "odd input is only text" "'\$(touch $T/pwned)\`touch $T/pwned\`" ""
[ ! -e "$T/pwned" ] || { echo "FAIL: the query was run"; FAILS=$((FAILS + 1)); }
item=$(answers yalda)
icon=$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["item"]["icon"])' "$item")
if grep -q "<svg" "$icon" && [ "$(basename "$icon")" = 30.svg ]; then echo "ok: its day's page is the icon"; else echo "FAIL: icon $icon"; FAILS=$((FAILS + 1)); fi
id=$(python3 -c 'import json,sys; print(json.loads(sys.argv[1])["item"]["identifier"])' "$item")
elephant activate "menus:gahshomar;$id;menus:default;yalda;" >/dev/null 2>&1 || true
for _ in $(seq 30); do [ -s "$T/opened" ] && break; sleep 0.1; done
if [ "$(cat "$T/opened" 2>&1)" = "open 2026-12-21" ]; then echo "ok: it opens the app on the day"; else echo "FAIL: opened $(cat "$T/opened" 2>&1)"; FAILS=$((FAILS + 1)); fi
echo '{"lang":"fa"}' > "$GAHSHOMAR_HOME/prefs.json"
terminal "a date in a terminal, in Persian" 1405/9/30 "دوشنبه ۲۱ دسامبر ۲۰۲۶، ۳۰ آذر ۱۴۰۵، ۳ روز دیگر"
check "in Persian" یلدا "شب یلدا، ۳۰ آذر، ۳ روز دیگر"
check "a date in Persian digits" ۱۴۰۵/۹/۳۰ "دوشنبه ۲۱ دسامبر ۲۰۲۶/۳۰ آذر ۱۴۰۵، ۳ روز دیگر"
if grep -E "ERROR.*gahshomar" "$T/elephant.log"; then echo "FAIL: errors in Elephant's log"; FAILS=$((FAILS + 1)); fi
echo "$FAILS problem(s)"
[ "$FAILS" = 0 ]
