# Shared by the desktop films (linux/tests/desktops/*.sh), sourced at their top.
# Each film runs as root in a throwaway container (linux/tests/desktops/Dockerfile):
#   linux/tests/desktops/<desktop>.sh fa|en OUT_DIR [BIN_DIR]
# It installs Gahshomar the way a package does (linux/install.sh, PREFIX=/usr),
# starts the desktop on a virtual screen with the real date and time (so the
# desktop's clock and Gahshomar agree), uses it with the mouse while filming,
# and writes OUT_DIR/<desktop>-<lang>.raw.mkv plus <desktop>-<lang>.steps.json:
# one caption per step, in the film's language. qa/caption_video.py turns the
# two into the captioned <desktop>-<lang>.mp4 (run.sh does that).
set -euo pipefail
LANGC=${1:?fa or en}
OUT=$(realpath -m "${2:?output dir}")
BIN_DIR=$(realpath "${3:-target/release}")
ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)
DESK=$(basename "$0" .sh)
NAME=$DESK-$LANGC
mkdir -p "$OUT"
W=${SCREEN_W:-1280} H=${SCREEN_H:-800}

PREFIX=/usr "$ROOT/linux/install.sh" "$BIN_DIR" >/dev/null
# The panel plugins, on the desktops that have them (they need that desktop's headers).
case $DESK in xfce|mate|budgie|lxqt|firstrun)
  B=$(mktemp -d)
  { meson setup "$B" "$ROOT/linux/panels" --prefix=/usr && meson install -C "$B"; } >"$B/log" 2>&1 || { cat "$B/log"; exit 1; } ;;
esac
# What a package's install hook does: refresh the icon cache, or the app grid shows a stock icon.
for t in /usr/share/icons/hicolor /usr/share/icons/HighContrast; do
  gtk4-update-icon-cache -q -f -t "$t" 2>/dev/null || gtk-update-icon-cache -q -f -t "$t" 2>/dev/null || true
done
export HOME=$(mktemp -d) XDG_RUNTIME_DIR=$(mktemp -d)
chmod 700 "$XDG_RUNTIME_DIR"
export XDG_CONFIG_HOME=$HOME/.config XDG_DATA_HOME=$HOME/.local/share
mkdir -p "$XDG_CONFIG_HOME/gahshomar" "$XDG_DATA_HOME/gahshomar"
if [ "$LANGC" = fa ]; then export LANG=fa_IR.UTF-8; else export LANG=en_US.UTF-8; fi
export LC_ALL=$LANG GSK_RENDERER=cairo GTK_A11Y=none NO_AT_BRIDGE=1
# Light and dark: the Persian films run dark, the English ones light (THEME overrides),
# so each surface is seen in both. GTK 3 panels, bars and menus follow the user's GTK
# settings; the app (libadwaita) follows the colour scheme. (GTK_THEME would replace
# libadwaita's own style sheet, so it is not used.)
THEME=${THEME:-$([ "$LANGC" = fa ] && echo dark || echo light)}
mkdir -p "$XDG_CONFIG_HOME/gtk-3.0"
if [ "$THEME" = dark ]; then
  export ADW_DEBUG_COLOR_SCHEME=prefer-dark
  printf '[Settings]\ngtk-theme-name=Adwaita\ngtk-application-prefer-dark-theme=1\n' > "$XDG_CONFIG_HOME/gtk-3.0/settings.ini"
else
  export ADW_DEBUG_COLOR_SCHEME=prefer-light
  printf '[Settings]\ngtk-theme-name=Adwaita\n' > "$XDG_CONFIG_HOME/gtk-3.0/settings.ini"
fi
TODAY=$(gahshomar --lang en panel --format json)
jq_() { python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(eval(sys.argv[2], {}, d))' "$TODAY" "$1"; }
PM=$(jq_ "persian['m']") PD=$(jq_ "persian['d']")
# Unless the film is of the first start: the language chosen, the tour seen, and
# one event of the user's on today.
if [ -z "${FIRST_RUN:-}" ]; then
  echo "{\"lang\":\"$LANGC\",\"tourSeen\":true}" > "$XDG_CONFIG_HOME/gahshomar/prefs.json"
  if [ "$LANGC" = fa ]; then EV="تولد سارا"; else EV="Sara's birthday"; fi
  cat > "$XDG_DATA_HOME/gahshomar/events.json" <<JSON
{"app":"gahshomar","v":2,"events":[{"id":"sara","title":"$EV","cal":"persian","m":$PM,"d":$PD,"y":1371,"alarm":1,"note":""}]}
JSON
fi
PIDS=()
# A film that fails leaves the screen as it was then.
cleanup() {
  [ $? = 0 ] || [ -z "${DISPLAY:-}" ] || shot_root "$OUT/$NAME-failed.png" 2>/dev/null || true
  for p in "${PIDS[@]}"; do kill "$p" 2>/dev/null || true; done
}
trap cleanup EXIT
bg() { "$@" >>"$OUT/$NAME.log" 2>&1 & PIDS+=($!); }

# ---- an X screen (Xfce, i3) ----
start_x() {
  Xvfb :9 -screen 0 "${W}x${H}x24" -nolisten tcp >/dev/null 2>&1 & PIDS+=($!)
  for _ in $(seq 50); do [ -e /tmp/.X11-unix/X9 ] && break; sleep 0.1; done
  export DISPLAY=:9
  eval "$(dbus-launch --sh-syntax)"
  PIDS+=("$DBUS_SESSION_BUS_PID")
}
shot_root() { import -window root "$1"; }
click() { xdotool mousemove "$1" "$2"; sleep 0.4; xdotool click "${3:-1}"; }
hover() { xdotool mousemove "$1" "$2"; }
key() { xdotool key "$@"; }
# A window's place, as "x y w h".
geom() {
  local X Y WIDTH HEIGHT WINDOW SCREEN shell
  shell=$(xdotool getwindowgeometry --shell "$1") || { echo "FAIL: window $1 is gone" >&2; return 1; }
  eval "$shell"
  echo "$X $Y $WIDTH $HEIGHT"
}
# The month opened from a panel, as "x y w h", once it is there (waits up to 10 s).
popup_geom() {
  local w=
  for _ in $(seq 100); do
    w=$(xdotool search --onlyvisible --name '^Gahshomar Persian Calendar$' 2>/dev/null | tail -1) || true
    [ -n "$w" ] && break
    sleep 0.1
  done
  [ -n "$w" ] || { echo "FAIL: the month is not open: no such window within 10 s of the click" >&2; return 1; }
  sleep 0.5
  geom "$w"
}
# The window whose class matches, as "x y w h", once it is mapped.
win_geom() {
  local w
  for _ in $(seq 100); do
    w=$(xdotool search --onlyvisible --class "$1" 2>/dev/null | tail -1) && [ -n "$w" ] && break
    sleep 0.1
  done
  [ -n "$w" ] || { echo "no window $1" >&2; return 1; }
  geom "$w"
}

# Waits for the compositor just started; pictures and films then come from it.
on_wayland() {
  for _ in $(seq 100); do
    WAYLAND_DISPLAY=$(cd "$XDG_RUNTIME_DIR" && ls wayland-* 2>/dev/null | grep -v lock | head -1) && [ -n "$WAYLAND_DISPLAY" ] && break
    sleep 0.1
  done
  export WAYLAND_DISPLAY
  shot_root() { grim "$1"; }
  film_x() {
    wf-recorder -y -D -r 15 -c ffv1 -m matroska -f "$OUT/$NAME.raw.mkv" >>"$OUT/$NAME.log" 2>&1 & FILM=$!
    T0=$(date +%s.%N)
  }
}

# ---- Sway, in a window on the X screen ----
# Headless Sway has no pointer that clients see (a virtual one only lives while
# wlrctl runs), so Sway runs on the X screen instead, filling it, and xdotool's
# clicks reach it as a real mouse. Pictures and film come from Sway itself (grim).
start_sway() {
  start_x
  export WLR_BACKENDS=x11 WLR_RENDERER=pixman XDG_SESSION_TYPE=wayland
  # A copy: the packaged sway carries a file capability that containers refuse to run.
  local sway; sway=$(mktemp); cp "$(command -v sway)" "$sway"; chmod +x "$sway"
  "$sway" -c "$1" >>"$OUT/$NAME.log" 2>&1 & PIDS+=($!)
  on_wayland
  export SWAYSOCK=$(ls "$XDG_RUNTIME_DIR"/sway-ipc.* | head -1)
  win_geom() {
    for _ in $(seq 100); do
      swaymsg -t get_tree | grep -q "\"app_id\": \"[^\"]*$1" && { echo "0 0 $W $H"; return 0; }
      sleep 0.1
    done
    echo "no window $1" >&2; return 1
  }
}

# ---- filming and captions ----
T0=
STEPS=()
film_x() {
  rm -f "$OUT/$NAME.raw.mkv"
  ffmpeg -loglevel error -y -f x11grab -draw_mouse 1 -framerate 15 -video_size "${W}x${H}" -i "$DISPLAY" \
    -c:v ffv1 "$OUT/$NAME.raw.mkv" & FILM=$!
  # The film starts when ffmpeg has opened the screen and made its file.
  for _ in $(seq 100); do [ -e "$OUT/$NAME.raw.mkv" ] && break; sleep 0.02; done
  T0=$(date +%s.%N)
}
# step "English caption" "Persian caption": the caption from now until the next step.
step() {
  local text=$1
  [ "$LANGC" = fa ] && text=$2
  local t
  t=$(python3 -c "import sys; print(max(0.0, float(sys.argv[1]) - float(sys.argv[2])))" "$(date +%s.%N)" "$T0")
  STEPS+=("$(python3 -c 'import json,sys; print(json.dumps({"t": round(float(sys.argv[1]), 2), "text": sys.argv[2]}, ensure_ascii=False))' "$t" "$text")")
  echo "step $t: $text"
}
# A still for the review folder.
still() { shot_root "$OUT/$NAME-$1.png"; }
stop_film() {
  sleep 1.5
  kill -INT "$FILM" 2>/dev/null || true
  wait "$FILM" 2>/dev/null || true
  (IFS=,; echo "[${STEPS[*]}]") > "$OUT/$NAME.steps.json"
  echo "film: $OUT/$NAME.raw.mkv"
}

# The things drawn on a bar, left to right, as "x0 x1" pairs: columns of the
# strip from y0 to y1 that differ from the bar's own colour, joined when closer
# than GAP pixels. Used to find the tray icon and the date on bars whose items
# have no windows of their own.
bar_items() { # bar_items Y0 Y1 [GAP]
  local f; f=$(mktemp --suffix .png)
  shot_root "$f"
  mogrify -crop "${W}x$(($2 - $1))+0+$1" +repage "$f"
  python3 - "$f" "${3:-12}" <<'PY'
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert('L'); gap = int(sys.argv[2])
w, h = im.size; px = im.load()
bg = sorted(px[x, h // 2] for x in range(w))[w // 2]
cols = [any(abs(px[x, y] - bg) > 40 for y in range(2, h - 2)) for x in range(w)]
items, start, last = [], None, -99
for x, on in enumerate(cols):
    if on:
        if start is None or x - last > gap:
            if start is not None: items.append((start, last))
            start = x
        last = x
if start is not None: items.append((start, last))
print(' '.join(f'{a}:{b}' for a, b in items))
PY
  rm -f "$f"
}

# Where to click the date on a panel that has it beside the clock at its end (the right in English,
# the left in Persian), with nothing in the tray: 20 px in from the innermost thing drawn there in
# the rows Y0 to Y1. That is on the date in every month and at every hour, while the date's own
# place moves with the width of the clock and its own. Needs no more than 12 px of handle before it.
date_x() { # date_x Y0 Y1
  local f; f=$(mktemp --suffix .png)
  shot_root "$f"
  python3 - "$f" "$LANGC" "$1" "$2" <<'PY' || { rm -f "$f"; return 1; }
import sys
from PIL import Image
im = Image.open(sys.argv[1]).convert('L'); w, px = im.width, im.load()
fa = sys.argv[2] == 'fa'; end = range(w * 3 // 10) if fa else range(w * 7 // 10, w)
on = set()
for y in range(int(sys.argv[3]), int(sys.argv[4])):
    bg = sorted(px[x, y] for x in end)[len(end) // 2]
    on.update(x for x in end if abs(px[x, y] - bg) > 40)
if not on:
    sys.exit('FAIL: no date at the end of the panel')
print(max(on) - 20 if fa else min(on) + 20)
PY
  rm -f "$f"
}

# Records which app `gahshomar open` started (OUT/<name>.ui.txt); fails if not the GTK one.
which_ui() {
  local want=${1:-gahshomar-gtk} found=
  for c in /proc/[0-9]*/comm; do
    case "$(cat "$c" 2>/dev/null)" in gahshomar-gtk|gahshomar-kde) found="$found $(cat "$c")" ;; esac
  done
  echo "desktop $DESK (XDG_CURRENT_DESKTOP=${XDG_CURRENT_DESKTOP:-}): gahshomar open started:$found" | tee "$OUT/$NAME.ui.txt"
  case "$found" in *"$want"*) ;; *) echo "FAIL: expected $want"; exit 1 ;; esac
}
