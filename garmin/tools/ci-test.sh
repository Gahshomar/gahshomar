#!/usr/bin/env bash
# Runs the Monkey C unit tests in the Connect IQ simulator (headless, under Xvfb).
#   tools/ci-test.sh DEVICE KEY.der
set -euo pipefail
device=$1
key=$2
here=$(cd "$(dirname "$0")/.." && pwd)
out=$(mktemp -d)
monkeyc -f "$here/monkey.jungle" -d "$device" -y "$key" -t -w -o "$out/test.prg"
simulator >/tmp/simulator.log 2>&1 &
sim=$!
trap 'kill $sim 2>/dev/null || true' EXIT
sleep 8
log=$out/test.log
timeout 600 monkeydo "$out/test.prg" "$device" -t | tee "$log"
grep -q "PASSED" "$log" && ! grep -qE "FAILED|ERROR" "$log"
