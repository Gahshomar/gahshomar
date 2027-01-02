#!/usr/bin/env bash
# The computer's clock and time zone for e2e/real-clock.ts (the last test of web.yml), and how they get right again.
# It changes the whole computer, so it does nothing but on a machine that GitHub lends for one job.
#
# usage: real-clock.sh now            the right time, in seconds since 1970, also while the clock is set to another
#        real-clock.sh set TIME ZONE  e.g. 2026-12-29T23:59:00Z Etc/UTC; the first time it also stops network time
#        real-clock.sh zone ZONE      the time zone alone, as for a traveller
#        real-clock.sh restore        everything as it was; nothing to do when nothing was set
set -euo pipefail
if [ "${GITHUB_ACTIONS:-}" != true ] || [ "${RUNNER_ENVIRONMENT:-}" != github-hosted ]; then
  echo "real-clock.sh sets the computer's clock: it runs only on GitHub's own runners" >&2
  exit 2
fi
STATE=$RUNNER_TEMP/gahshomar-real-clock

# The right time, from the time at the start and the time since the computer's start, which a changed clock does not move.
# Times to the millisecond; `read` splits at the spaces.
right() {
  local real up rest now
  read -r real up rest < "$STATE"
  read -r now rest < /proc/uptime
  awk -v real="$real" -v up="$up" -v now="$now" 'BEGIN { printf "%.3f\n", real + now - up }'
}

case ${1:-} in
  now)
    if [ -f "$STATE" ]; then right; else date +%s.%3N; fi ;;
  set)
    if [ ! -f "$STATE" ]; then
      read -r up _ < /proc/uptime
      echo "$(date +%s.%3N) $up $(timedatectl show -p Timezone --value) $(timedatectl show -p NTP --value)" > "$STATE"
      sudo timedatectl set-ntp false || echo "::warning title=NEW DAY: network time::It could not be switched off and may correct the clock during the test"
    fi
    sudo timedatectl set-timezone "$3"
    sudo date -u -s "$2" ;;
  zone)
    sudo timedatectl set-timezone "$2" ;;
  restore)
    if [ ! -f "$STATE" ]; then echo "Nothing to do: the clock was not changed: $(date)"; exit 0; fi
    # Each for itself: one that fails must not keep the next from running.
    read -r _ _ zone ntp < "$STATE"
    failed=0
    sudo date -u -s "@$(right)" || failed=1
    sudo timedatectl set-timezone "$zone" || failed=1
    if [ "$ntp" = yes ]; then sudo timedatectl set-ntp true || failed=1; fi
    if [ "$failed" = 0 ]; then rm -f "$STATE"; else echo "::error title=NEW DAY: the clock is not right::See this step's log"; fi
    echo "The clock again: $(date)"
    exit "$failed" ;;
  *)
    echo "usage: real-clock.sh now | set TIME ZONE | zone ZONE | restore" >&2
    exit 2 ;;
esac
