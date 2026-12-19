#!/usr/bin/env bash
# Checks the KRunner runner over D-Bus as KRunner calls it, and saves the result icons.
# Run inside scripts/ui-env.sh: tests/krunner-smoke.sh <gahshomar-kde> <out dir>
set -euo pipefail
BIN=$1 OUT=$2
mkdir -p "$OUT" "$XDG_DATA_HOME/gahshomar" "$XDG_CONFIG_HOME/gahshomar"
cat > "$XDG_DATA_HOME/gahshomar/events.json" <<'JSON'
{"app":"gahshomar","v":2,"events":[{"id":"sara","title":"Sara’s birthday","cal":"persian","m":9,"d":28,"y":1371,"alarm":1,"note":""}]}
JSON
call() { gdbus call --session -d org.gahshomar.Gahshomar.KRunner -o /runner -m "org.kde.krunner1.$1" "${@:2}"; }
"$BIN" --krunner & PID=$!
trap 'kill $PID 2>/dev/null || true' EXIT
for _ in $(seq 50); do gdbus introspect --session -d org.gahshomar.Gahshomar.KRunner -o /runner >/dev/null 2>&1 && break; sleep 0.1; done
# gdbus prints GVariant text; python turns the results into (id, text, subtext) and the icon into a PNG.
check() { # lang query expected-title expected-subtext png
    echo "{\"lang\":\"$1\"}" > "$XDG_CONFIG_HOME/gahshomar/prefs.json"
    call Match "$2" | python3 -c '
import re, sys, struct, zlib
out, want_title, want_sub, png = sys.stdin.read(), sys.argv[1], sys.argv[2], sys.argv[3]
title = re.search(r"\(\x27([^\x27]*)\x27, \x27([^\x27]*)\x27", out)
assert title and title.group(2) == want_title, (title and title.group(2), want_title, out[:300])
sub = re.search(r"\x27subtext\x27: <\x27([^\x27]*)\x27>", out)
assert sub and sub.group(1) == want_sub, (sub and sub.group(1), want_sub)
img = re.search(r"\x27icon-data\x27: <\((\d+), (\d+), (\d+), (true|false), (\d+), (\d+), (?:\[byte )?(?:b\x27)?([^>]*?)\]?\)>", out)
assert img, "no icon-data"
w, h, stride = int(img.group(1)), int(img.group(2)), int(img.group(3))
data = bytes(int(x, 16) for x in re.findall(r"0x([0-9a-f]{2})", img.group(7)))
assert len(data) == stride * h, (len(data), stride * h)
raw = b"".join(b"\0" + data[y * stride:y * stride + w * 4] for y in range(h))
chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
open(png, "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))
print("ok:", want_title, "|", want_sub)
' "$3" "$4" "$5"
}
check en yalda "Yalda night" "Mon 30 Azar 1405 · in 2 days" "$OUT/krunner-en-yalda.png"
check fa yalda "شب یلدا" "دوشنبه ۳۰ آذر ۱۴۰۵، ۲ روز دیگر" "$OUT/krunner-fa-yalda.png"
check fa sara "Sara’s birthday" "شنبه ۲۸ آذر ۱۴۰۵، امروز" "$OUT/krunner-fa-sara.png"
check en 1405/1/1 "Saturday March 21, 2026" "1 Farvardin 1405 · 273 days earlier" "$OUT/krunner-en-date.png"
# Running a result opens the app on that day.
call Run 2026-12-21 '' >/dev/null
for _ in $(seq 50); do pgrep -f "gahshomar-kde 2026-12-21" >/dev/null && break; sleep 0.1; done
pgrep -f "gahshomar-kde 2026-12-21" >/dev/null && echo "ok: Run opens the app on the day"
# ...in a window: the runner draws off screen, the app must not inherit that.
if tr '\0' '\n' < "/proc/$(pgrep -f "gahshomar-kde 2026-12-21" | head -1)/environ" | grep -q '^QT_QPA_PLATFORM=offscreen'; then
    echo "FAIL: the app started from KRunner runs off screen"; pkill -f "gahshomar-kde 2026-12-21"; exit 1
fi
echo "ok: the app started from KRunner gets the session's display"
pkill -f "gahshomar-kde 2026-12-21"
