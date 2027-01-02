#!/bin/bash
# xcodebuild ... 2>&1 | sample-stalls.sh <folder>
# Passes the UI tests' output on. When XCTest says that the app is not idle after its minute, it writes what
# each thread of the app is doing into <folder>/stall-<n>.txt, while the app still stands still (XCTest ends
# it soon after), and prints the beginning. At most three times. It changes nothing about the tests' result.
# Why: testAddEditDeleteEvent, runs 51718335011 and 53325556152 of ios.yml, where the log did not say it.
set -uo pipefail
out=$1 n=0
look() {
  local pid
  mkdir -p "$out"
  pid=$(pgrep -n -x Gahshomar) || { echo "stall $1: the app does not run"; return; }
  sample "$pid" 3 -mayDie -file "$out/stall-$1.txt" > /dev/null 2>&1 || echo "stall $1: sample failed"
  [ ! -f "$out/stall-$1.txt" ] || { echo "stall $1: what the app's threads were doing"; head -n 300 "$out/stall-$1.txt"; }
}
while IFS= read -r line || [ -n "$line" ]; do
  printf '%s\n' "$line"
  if [[ $line == *"App event loop idle notification not received"* ]] && ((n < 3)); then
    n=$((n + 1))
    look "$n" < /dev/null &
  fi
done
wait
