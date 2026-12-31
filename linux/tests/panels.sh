#!/usr/bin/env bash
# The month popup of the Xfce, MATE and Budgie panels, and of LXQt's when its headers are
# there (linux/panels), under a virtual
# X screen with the real D-Bus service: in Persian and English, light and dark, in
# MATE's theme, and Persian on an English desktop too. Checks every step and saves pictures.
#   linux/tests/panels.sh OUT_DIR path/to/gahshomar
# Needs a C compiler, meson, the GTK 3 and json-glib headers, dbus-run-session and Xvfb.
set -euo pipefail
OUT=$(realpath -m "${1:?output dir}")
CLI=$(realpath "${2:?path to the gahshomar CLI}")
HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$OUT"
T=$(mktemp -d)
{ meson setup "$T/build" "$HERE/../panels" -Dwerror=true && meson compile -C "$T/build" \
  && meson compile -C "$T/build" popup-test \
  && { [ ! -d "$T/build/lxqt" ] || meson compile -C "$T/build" month-test; }; } >"$T/build.log" 2>&1 || { cat "$T/build.log"; exit 1; }

one() { # one LANG THEME LOCALE SCREEN [DATE]; the lxqt themes run LXQt's popup
  local name=$1-$2 h=$T/$1-$2 ok=0 x
  mkdir -p "$h/bin" "$h/share/dbus-1/services"
  Xvfb ":$4" -screen 0 500x800x24 -nolisten tcp >/dev/null 2>&1 & x=$!
  # D-Bus starts the service, as when Gahshomar is installed; opening the app is only noted.
  cat > "$h/bin/service" <<SH
#!/bin/sh
echo \$\$ > "$h/service.pid"
exec "$CLI" service
SH
  printf '#!/bin/sh\nkill $(cat "%s/service.pid")\n' "$h" > "$h/stop-service"
  printf '#!/bin/sh\necho "$@" > "%s/opened"\n' "$h" > "$h/bin/gahshomar"
  chmod +x "$h/bin/service" "$h/bin/gahshomar" "$h/stop-service"
  printf '[D-BUS Service]\nName=org.gahshomar.Gahshomar.Service\nExec=%s\n' "$h/bin/service" \
    > "$h/share/dbus-1/services/org.gahshomar.Gahshomar.Service.service"
  echo "{\"lang\":\"$1\"}" > "$h/prefs.json"
  local sara="Sara's birthday" long="Grandfather's and grandmother's wedding anniversary, with the whole family"
  if [ "$1" = fa ]; then sara="تولد سارا" long="سالگرد ازدواج پدربزرگ و مادربزرگ، همراه با همهٔ خانواده"; fi
  cat > "$h/events.json" <<JSON
{"app":"gahshomar","v":2,"events":[{"id":"sara","title":"$sara","cal":"persian","m":9,"d":28,"y":1371,"alarm":1,"note":""},
{"id":"long","title":"$long","cal":"persian","m":10,"d":3,"alarm":1,"note":""}]}
JSON
  for _ in $(seq 50); do [ -e "/tmp/.X11-unix/X$4" ] && break; sleep 0.1; done
  local theme=Adwaita; case $2 in mate*) theme=TraditionalOk ;; dark*) theme=Adwaita:dark ;; esac
  local test=popup-test; case $2 in lxqt*) test=lxqt/month-test ;; esac
  env DISPLAY=":$4" TEST_LANG="$1" LC_ALL="$3" GTK_THEME="$theme" NO_AT_BRIDGE=1 GAHSHOMAR_HOME="$h" GAHSHOMAR_TODAY="${5:-2026-12-18}" \
    PATH="$h/bin:$PATH" XDG_DATA_DIRS="$h/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" \
    timeout 60 dbus-run-session -- "$T/build/$test" "$OUT" "$name" > "$OUT/$name.log" 2>&1 || ok=1
  kill "$x"
  if grep -qE -- "-(WARNING|CRITICAL)" "$OUT/$name.log"; then ok=1; fi
  grep -E "^(ok|FAIL|cut|[0-9]+ prob)|[a-zA-Z]-(WARNING|CRITICAL)" "$OUT/$name.log" || true
  return $ok
}
# All at once; each has its own bus, screen and home.
one en light C.UTF-8 91 & P1=$!
one en dark C.UTF-8 92 & P2=$!
one fa light C.UTF-8 93 & P3=$!
one fa dark fa_IR.UTF-8 94 & P4=$!
one en mate C.UTF-8 95 & P5=$!
# Thursday 31 Ordibehesht 1405, the longest date.
one en light-long C.UTF-8 101 2026-05-21 & P8=$!
one fa dark-long fa_IR.UTF-8 102 2026-05-21 & P9=$!
P6= P7= P10= P11=
if [ -x "$T/build/lxqt/month-test" ]; then
  one en lxqt-light C.UTF-8 96 & P6=$!
  one fa lxqt-dark fa_IR.UTF-8 97 & P7=$!
  one en lxqt-light-long C.UTF-8 103 2026-05-21 & P10=$!
  one fa lxqt-dark-long fa_IR.UTF-8 104 2026-05-21 & P11=$!
fi
FAILS=0
for p in $P1 $P2 $P3 $P4 $P5 $P6 $P7 $P8 $P9 $P10 $P11; do wait "$p" || FAILS=$((FAILS + 1)); done
echo "$FAILS run(s) with problems"
[ "$FAILS" = 0 ]
