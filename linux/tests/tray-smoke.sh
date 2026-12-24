#!/usr/bin/env bash
# `gahshomar tray` on a private session bus, in English and Persian: its title
# (the Persian date only), tooltip, menu, and the day-number icon at every size,
# saved as PNGs to OUT_DIR for the picture review.
#   linux/tests/tray-smoke.sh [path/to/gahshomar] OUT_DIR
set -euo pipefail
BIN=$(realpath "${1:-target/debug/gahshomar}")
OUT=$(realpath -m "${2:?output dir}")
if [ -z "${TRAY_INNER:-}" ]; then
  exec env TRAY_INNER=1 dbus-run-session -- "$0" "$BIN" "$OUT"
fi
mkdir -p "$OUT"
rm -f "$OUT"/*.png   # no pictures left from an earlier run
# The real date (fixed for the run), so the pictures agree with the desktop's clock.
export LANG=C.UTF-8 LC_ALL=C.UTF-8 GAHSHOMAR_TODAY=${GAHSHOMAR_TODAY:-$(date +%F)} GAHSHOMAR_HOME=$(mktemp -d)
J=$("$BIN" --lang en panel --format json)
jq_() { python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(eval(sys.argv[2], {}, d))' "$J" "$1"; }
TEXT=$(jq_ text) LONG=$(jq_ long) OTHER=$(jq_ other) PM=$(jq_ "persian['m']") PD=$(jq_ "persian['d']")
FA_TEXT=$("$BIN" --lang fa panel --style date) FA_LONG=$("$BIN" --lang fa panel --style weekday)
trap 'kill $(jobs -p) 2>/dev/null || true; rm -rf "$GAHSHOMAR_HOME"' EXIT
cat > "$GAHSHOMAR_HOME/events.json" <<JSON
{"app":"gahshomar","v":2,"events":[{"id":"sara","title":"Sara's birthday","cal":"persian","m":$PM,"d":$PD,"y":1371,"alarm":1,"note":""}]}
JSON
FAILS=0
# A copy of the program with a stand-in app beside it, which notes how it was opened.
mkdir "$GAHSHOMAR_HOME/bin"
cp "$BIN" "$GAHSHOMAR_HOME/bin/gahshomar"; BIN="$GAHSHOMAR_HOME/bin/gahshomar"
printf '#!/bin/sh\necho "opened $*" > "%s/opened"\n' "$GAHSHOMAR_HOME" > "$GAHSHOMAR_HOME/bin/gahshomar-gtk"
chmod +x "$GAHSHOMAR_HOME/bin/gahshomar-gtk"
opened() { # opened NAME ARGS LABEL-IN-THE-MENU
  local id; rm -f "$GAHSHOMAR_HOME/opened"
  id=$(python3 -c 'import re,sys; print(re.findall(r"\((\d+), \{[^}]*" + re.escape(sys.argv[2]), sys.argv[1])[0])' "$menu" "$3")
  gdbus call --session -d "$N" -o /MenuBar -m com.canonical.dbusmenu.Event "$id" clicked '<"">' 0 >/dev/null
  for _ in $(seq 50); do [ -s "$GAHSHOMAR_HOME/opened" ] && break; sleep 0.1; done
  check "$1" "$(cat "$GAHSHOMAR_HOME/opened" 2>&1)" "opened $2"
}
check() { if [ "$2" = "$3" ]; then echo "ok: $1"; else echo "FAIL $1: got [$2], want [$3]"; FAILS=$((FAILS+1)); fi; }
has() { case "$2" in *"$3"*) echo "ok: $1" ;; *) echo "FAIL $1: [$3] not in [$2]"; FAILS=$((FAILS+1)) ;; esac; }

for lang in en fa; do
  echo "{\"lang\":\"$lang\"}" > "$GAHSHOMAR_HOME/prefs.json"
  "$BIN" tray & P=$!
  N=org.kde.StatusNotifierItem-$P-1
  for _ in $(seq 50); do gdbus introspect --session -d "$N" -o /StatusNotifierItem >/dev/null 2>&1 && break; sleep 0.1; done
  get() { gdbus call --session -d "$N" -o /StatusNotifierItem -m org.freedesktop.DBus.Properties.Get org.kde.StatusNotifierItem "$1"; }
  menu=$(gdbus call --session -d "$N" -o /MenuBar -m com.canonical.dbusmenu.GetLayout 0 -- -1 '["label"]')
  if [ $lang = en ]; then
    check "en title is the Persian date only" "$(get Title)" "(<'$TEXT'>,)"
    has "en tooltip title" "$(get ToolTip)" "$LONG"
    has "en tooltip has the Gregorian date" "$(get ToolTip)" "$OTHER"
    has "en menu shows the event" "$menu" "Sara's birthday"
    opened "en menu opens the app" "" "Open Gahshomar"
    opened "en menu opens an event's day" "$GAHSHOMAR_TODAY" "Sara's birthday"
  else
    check "fa title is the Persian date only" "$(get Title)" "(<'$FA_TEXT'>,)"
    # GVariant prints the zero-width non-joiner in سه‌شنبه as a Unicode escape.
    tooltip=$(get ToolTip)
    has "fa tooltip title" "${tooltip//\\u200c/$'\u200c'}" "$FA_LONG"
    has "fa menu shows the event" "$menu" "Sara's birthday"
    check "fa menu is right to left" "$(gdbus call --session -d "$N" -o /MenuBar -m org.freedesktop.DBus.Properties.Get com.canonical.dbusmenu TextDirection)" "(<'rtl'>,)"
  fi
  get IconPixmap | python3 -c '
import re, sys, struct, zlib
raw = sys.stdin.read(); out, lang = sys.argv[1], sys.argv[2]
icons = re.findall(r"\((\d+), (\d+), \[(?:byte )?([^\]]*)\]\)", raw)
assert icons, "no icon pixmaps"
def png(w, h, argb):
    rows = b"".join(b"\0" + bytes(sum(([p[1], p[2], p[3], p[0]] for p in (argb[(y*w+x)*4:(y*w+x)*4+4] for x in range(w))), [])) for y in range(h))
    chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")
for w, h, data in icons:
    w, h = int(w), int(h)
    argb = bytes(int(b, 16) for b in data.split(", "))
    assert len(argb) == w * h * 4, (w, h, len(argb))
    # A narrow 1 or ۱ covers very little area. Check the vertical extent of
    # contrasting strokes inside the white page, excluding its border and header.
    rows = 0
    for y in range(h * 3 // 8, h * 7 // 8):
        for x in range(w // 4, w - w // 4):
            i = 4 * (y * w + x)
            if argb[i] > 200 and max(argb[i+1:i+4]) < 160:
                rows += 1
                break
    assert rows >= h // 4, f"no day number at {w}px ({rows} ink rows)"
    open(f"{out}/tray-{lang}-{w}.png", "wb").write(png(w, h, argb))
print(f"ok: {lang} icons drawn at", ", ".join(w for w, _, _ in icons), "px")
' "$OUT" "$lang" || FAILS=$((FAILS+1))
  kill $P; wait $P 2>/dev/null || true
done
echo "$FAILS problem(s)"
[ "$FAILS" = 0 ]
