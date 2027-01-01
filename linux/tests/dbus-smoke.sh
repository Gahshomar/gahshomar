#!/usr/bin/env bash
# Starts `gahshomar service` on a private session bus and checks every method,
# the signals and the published introspection XML. Run: dbus-run-session -- linux/tests/dbus-smoke.sh [path/to/gahshomar]
set -euo pipefail
export LC_ALL=C.UTF-8
BIN=${1:-target/debug/gahshomar}
HERE=$(cd "$(dirname "$0")" && pwd)
export GAHSHOMAR_HOME=$(mktemp -d) GAHSHOMAR_TODAY=2026-12-18
cat > "$GAHSHOMAR_HOME/events.json" <<'JSON'
{"app":"gahshomar","v":2,"events":[{"id":"sara","title":"Sara's birthday","cal":"persian","m":9,"d":28,"y":1371,"alarm":1,"note":""}]}
JSON
# A copy, so that it can disappear below as in an update.
mkdir "$GAHSHOMAR_HOME/bin"
cp "$BIN" "$GAHSHOMAR_HOME/bin/service"
PATH="$GAHSHOMAR_HOME/bin:$PATH" "$GAHSHOMAR_HOME/bin/service" service & PID=$!
trap 'kill $PID 2>/dev/null || true' EXIT
for _ in $(seq 50); do gdbus introspect --session -d org.gahshomar.Gahshomar.Service -o /org/gahshomar/Gahshomar/Service >/dev/null 2>&1 && break; sleep 0.1; done
call() { gdbus call --session -d org.gahshomar.Gahshomar.Service -o /org/gahshomar/Gahshomar/Service -m "org.gahshomar.Gahshomar.Service1.$1" "${@:2}"; }
# gdbus prints ('json',): take the string out with Python's literal parser.
json() { python3 -c 'import ast,sys,json; print(json.dumps(json.loads(ast.literal_eval(sys.stdin.read())[0])))'; }
check() { python3 -c "import json,sys; d=json.loads(sys.stdin.read()); assert $1, d; print('ok:', '''$1''')"; }

call Today en | json | check 'd["text"] == "27 Azar" and d["month"] == "Azar" and d["day"] == "27" and d["other"] == "December 18, 2026"'
call Today fa | json | check 'd["text"] == "۲۷ آذر"'
call MonthGrid persian 1405 9 en | json | check 'd["title"] == "Azar 1405" and len(d["days"]) % 7 == 0 and [c for c in d["days"] if c["today"]][0]["label"] == "27" and [c for c in d["days"] if c["iso"] == "2026-12-19"][0]["events"] == 1'
call Day 2026-12-21 gregorian en | json | check 'd["other"] == "30 Azar 1405" and d["items"][0]["title"] == "Yalda night"'
call ComingUp 30 en | json | check 'd[0]["title"] == "Sara'"'"'s birthday" and d[0]["inText"] == "Tomorrow" and d[0]["yearsText"] == "34 years"'
call Labels fa | json | check 'd["rtl"] and d["comingUp"] == "پیش رو" and d["openApp"]'
# No settings saved yet: the defaults of this desktop's language (C.UTF-8: English).
call Settings | json | check 'd == {"lang": "en", "calendar": "gregorian", "weekStart": "monday", "monthNames": "iranian", "occasions": True, "panelStyle": "short"}'
if call MonthGrid persian 1405 13 en 2>/dev/null; then echo "month 13 should fail"; exit 1; fi
echo ok: bad month refused

# GNOME's Activities search, as the shell asks it.
search() { gdbus call --session -d org.gahshomar.Gahshomar.Service -o /org/gahshomar/Gahshomar/SearchProvider -m "org.gnome.Shell.SearchProvider2.$1" "${@:2}"; }
expect() { [[ "$2" == *"$3"* ]] || { echo "FAIL: $1: $2"; exit 1; }; echo "ok: $1"; }
R=$(search GetInitialResultSet "['yalda']")
expect "search finds an occasion" "$R" "(['occasion/2026-12-21/yalda'],)"
expect "a narrower search" "$(search GetSubsearchResultSet "['occasion/2026-12-21/yalda']" "['yalda', 'night']")" "(['occasion/2026-12-21/yalda'],)"
expect "search finds an event" "$(search GetInitialResultSet "['sara']")" "(['event/2026-12-19/sara'],)"
M=$(search GetResultMetas "['event/2026-12-19/sara', 'gone']")
expect "its text" "$M" "Sat 28 Azar 1405 · Tomorrow"
expect "its icon" "$M" "'icon-data': <(48, 48, 192, true, 8, 4,"

# The same over a pipe, for panels that cannot call D-Bus themselves: an answer for each line,
# also to a wrong one, and a line when the settings change. It ends with its input.
mkfifo "$GAHSHOMAR_HOME/ask"
"$BIN" applet < "$GAHSHOMAR_HOME/ask" > "$GAHSHOMAR_HOME/answers" & APPLET=$!
exec 7> "$GAHSHOMAR_HOME/ask"
echo '{"id":1,"call":"Today","args":[""]}' >&7
echo '{"id":2,"call":"Nonsense","args":[]}' >&7
echo 'not json' >&7
echo '{"id":3,"call":"ComingUp","args":[60,""]}' >&7
answered() { for _ in $(seq 50); do grep -q "$1" "$GAHSHOMAR_HOME/answers" && { echo "ok: applet: $1"; return; }; sleep 0.1; done; echo "FAIL: applet: no $1 in"; cat "$GAHSHOMAR_HOME/answers"; exit 1; }
answered 'Sara.*"id":3'
answered '27 Azar.*"id":1'
answered '"error".*"id":2'
before=$(grep -c '"changed"' "$GAHSHOMAR_HOME/answers" || true)
echo '{"lang":"en","style":"short"}' > "$GAHSHOMAR_HOME/prefs.json"
for _ in $(seq 60); do [ "$(grep -c '"changed"' "$GAHSHOMAR_HOME/answers" || true)" -gt "$before" ] && break; sleep 0.1; done
[ "$(grep -c '"changed"' "$GAHSHOMAR_HOME/answers")" -gt "$before" ] || { echo "FAIL: applet: no word of the change"; exit 1; }
echo ok: applet says that the settings changed
exec 7>&-
for _ in $(seq 30); do kill -0 $APPLET 2>/dev/null || break; sleep 0.1; done
if kill -0 $APPLET 2>/dev/null; then echo "FAIL: applet outlives its input"; exit 1; fi
echo ok: applet ends with its input

# Signals: changing the settings file emits EventsChanged and SettingsChanged, and Lang changes.
timeout 8 gdbus monitor --session -d org.gahshomar.Gahshomar.Service > "$GAHSHOMAR_HOME/mon.txt" & MON=$!
sleep 1
echo '{"lang":"fa"}' > "$GAHSHOMAR_HOME/prefs.json"
for _ in $(seq 60); do grep -q SettingsChanged "$GAHSHOMAR_HOME/mon.txt" && break; sleep 0.1; done
kill $MON 2>/dev/null || true
grep -q EventsChanged "$GAHSHOMAR_HOME/mon.txt" || { echo "FAIL: no EventsChanged"; exit 1; }
echo ok: EventsChanged
grep -q SettingsChanged "$GAHSHOMAR_HOME/mon.txt" || { echo "FAIL: no SettingsChanged"; exit 1; }
echo ok: SettingsChanged
call Settings | json | check 'd["lang"] == "fa" and d["calendar"] == "persian" and d["weekStart"] == "saturday"'
# Changed events, or a setting no panel uses (a pane's width), are no change of the settings.
timeout 6 gdbus monitor --session -d org.gahshomar.Gahshomar.Service > "$GAHSHOMAR_HOME/mon2.txt" & MON=$!
sleep 1
echo '{"lang":"fa","side":400}' > "$GAHSHOMAR_HOME/prefs.json"
for _ in $(seq 60); do grep -q EventsChanged "$GAHSHOMAR_HOME/mon2.txt" && break; sleep 0.1; done
sleep 0.3
kill $MON 2>/dev/null || true
grep -q EventsChanged "$GAHSHOMAR_HOME/mon2.txt" || { echo "FAIL: no EventsChanged for a pane's width"; exit 1; }
if grep -q SettingsChanged "$GAHSHOMAR_HOME/mon2.txt"; then echo "FAIL: SettingsChanged for a pane's width"; exit 1; fi
echo ok: no SettingsChanged for a setting no panel uses
gdbus call --session -d org.gahshomar.Gahshomar.Service -o /org/gahshomar/Gahshomar/Service -m org.freedesktop.DBus.Properties.Get org.gahshomar.Gahshomar.Service1 Lang | grep -q "'fa'" || { echo "FAIL: Lang property did not follow the settings"; exit 1; }
echo ok: Lang property

# OpenApp after an update removed the running program: the new one on PATH opens
# the day; with none there it says so, and the GNOME extension starts the app.
rm "$GAHSHOMAR_HOME/bin/service"
if command -v gahshomar >/dev/null; then echo "skipped: OpenApp without the program (gahshomar is installed here)"
elif call OpenApp 2026-12-21 2>/dev/null; then echo "FAIL: OpenApp hides that nothing started"; exit 1
else echo ok: OpenApp reports a failed start; fi
printf '#!/bin/sh\necho "$@" > "%s/opened"\n' "$GAHSHOMAR_HOME" > "$GAHSHOMAR_HOME/bin/gahshomar"
chmod +x "$GAHSHOMAR_HOME/bin/gahshomar"
opened() { for _ in $(seq 50); do [ -s "$GAHSHOMAR_HOME/opened" ] && break; sleep 0.1; done; expect "$1" "$(cat "$GAHSHOMAR_HOME/opened" 2>&1)" "$2"; rm -f "$GAHSHOMAR_HOME/opened"; }
call OpenApp 2026-12-21 >/dev/null
opened "OpenApp opens the day" "open 2026-12-21"
call OpenApp "'--settings'" >/dev/null
opened "OpenApp opens the settings" "open --settings"
call OpenApp "'--new=2026-12-21'" >/dev/null
opened "OpenApp opens a new event on a day" "open 2026-12-21 --new"
search ActivateResult event/2026-12-19/sara "['sara']" 0 >/dev/null
opened "a search result opens its day" "open 2026-12-19"

# The published interface matches the service.
gdbus introspect --session -d org.gahshomar.Gahshomar.Service -o /org/gahshomar/Gahshomar/Service --xml > "$GAHSHOMAR_HOME/intro.xml"
python3 - "$GAHSHOMAR_HOME/intro.xml" "$HERE/../dbus/org.gahshomar.Gahshomar.Service1.xml" <<'PY'
import re, sys
import xml.etree.ElementTree as ET
# Plasma reads each method's arguments from this XML: two dashes in a comment broke it.
for m in ET.parse(sys.argv[1]).iter("method"):
    if m.get("name") == "OpenApp":
        assert [a.get("type") for a in m.iter("arg")] == ["s"]
        print("ok: introspection XML is well formed")
grab = lambda p: re.search(r'<interface name="org.gahshomar.Gahshomar.Service1">.*?</interface>', open(p).read(), re.S).group(0)
a, b = grab(sys.argv[1]), grab(sys.argv[2])
if a.split() != b.split():
    sys.exit("linux/dbus/org.gahshomar.Gahshomar.Service1.xml is out of date: regenerate it from gdbus introspect")
print("ok: introspection XML is current")
PY
