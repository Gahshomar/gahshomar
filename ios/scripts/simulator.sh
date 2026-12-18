#!/usr/bin/env bash
# Boots an iPhone simulator for the tests (iPhone 16 when there is one), sets the status bar to
# Apple's usual 9:41 with full bars, and prints its id.
set -euo pipefail
ID=$(xcrun simctl list devices available -j | python3 -c '
import json, sys
devs = [d for rt, ds in json.load(sys.stdin)["devices"].items() if "iOS" in rt for d in ds]
phones = [d for d in devs if d["name"].startswith("iPhone")]
best = [d for d in phones if d["name"] == "iPhone 16"] or [d for d in phones if d["name"].startswith("iPhone 16")] or phones
print(best[-1]["udid"])')
xcrun simctl boot "$ID" >/dev/null 2>&1 || true
xcrun simctl bootstatus "$ID" -b >/dev/null
xcrun simctl status_bar "$ID" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 >&2 || true
echo "$ID"
