#!/usr/bin/env bash
# The new day on a real clock for apps in a container (job `new-day` of linux.yml and kde.yml):
#   linux/tests/new-day.sh CONTAINER OUT COMMAND...
# runs COMMAND (linux/tests/new-day.py ...) in the running CONTAINER, whose /out is the folder OUT, and sets this
# computer's clock each time it asks for that. A container has the computer's clock but may not set it, and cannot
# stop network time either, which would put it right again. It refuses anywhere but on GitHub's own runners, as
# web/e2e/real-clock.sh does, and leaves the clock wrong: the next step is `web/e2e/real-clock.sh restore`.
set -euo pipefail
CONTAINER=${1:?container} OUT=$(realpath "${2:?folder}")
shift 2
CLOCK=$(cd "$(dirname "$0")/../.." && pwd)/web/e2e/real-clock.sh
"$CLOCK" now >/dev/null   # refuses here, before anything is started
mkdir -p "$OUT/clock"
rm -f "$OUT"/clock/*
docker exec "$CONTAINER" "$@" & TEST=$!
while kill -0 "$TEST" 2>/dev/null; do
  if [ -f "$OUT/clock/ask" ]; then
    time=$(cat "$OUT/clock/ask")
    rm -f "$OUT/clock/ask"
    "$CLOCK" set "$time" Etc/UTC >/dev/null
    touch "$OUT/clock/done"
  fi
  sleep 0.05
done
code=0
wait "$TEST" || code=$?
if [ -s "$OUT/new-day.txt" ]; then
  { echo '### The new day on a real clock'; sed 's/^/- /' "$OUT/new-day.txt"; } >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
fi
exit "$code"
