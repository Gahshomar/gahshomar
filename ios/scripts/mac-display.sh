#!/bin/bash
# Makes the CI Mac's display as large as it allows (the runner starts at 1024 x 768), so the UI tests
# can open windows at the widths people use, up to 1920 points. Prints the display before and after.
set -uo pipefail
brew list displayplacer > /dev/null 2>&1 || brew install -q displayplacer > /dev/null 2>&1 || true
if ! command -v displayplacer > /dev/null; then echo "::warning::no displayplacer"; exit 0; fi
displayplacer list | sed -n '1,12p'
id=$(displayplacer list | sed -n 's/^Persistent screen id: //p' | head -1)
# The widest mode, at most 1920 wide.
best=$(displayplacer list | sed -n 's/.*mode [0-9]*: res:\([0-9]*\)x\([0-9]*\).*/\1 \2/p' | awk '$1<=1920' | sort -n -k1,1 -k2,2 | tail -1)
if [ -n "$id" ] && [ -n "$best" ]; then
  set -- $best
  displayplacer "id:$id res:${1}x${2} origin:(0,0) degree:0" || true
  sleep 3
fi
displayplacer list | grep -E "^Resolution|^Persistent" || true
exit 0
