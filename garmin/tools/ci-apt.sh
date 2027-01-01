#!/usr/bin/env bash
# Installs Ubuntu packages on a CI runner, taken again when the package servers fail or hang.
#   tools/ci-apt.sh PACKAGE...
# (One all-models job sat 28 minutes in this on 2026-12-28; it is done in half a minute.)
set -uo pipefail
tries=3
get() {
  # get SECONDS apt-get-arguments: apt-get with a time limit, at most $tries times.
  # timeout runs under sudo: only root can stop root's apt-get.
  local limit=$1 attempt
  shift
  for attempt in $(seq $tries); do
    if [ "$1" = install ]; then
      sudo timeout "$limit" apt-get "$@" > /dev/null && return 0
    else
      sudo timeout "$limit" apt-get "$@" && return 0
    fi
    echo "apt-get $1 did not work (try $attempt of $tries)"
    [ "$attempt" = $tries ] && break
    sleep 15
    # A stopped install leaves packages half set up.
    sudo dpkg --configure -a > /dev/null || true
  done
  echo "::error::apt-get $1 did not work, $tries times"
  return 1
}
get 120 update -q || exit 1
get 300 install -y -q "$@" || exit 1
