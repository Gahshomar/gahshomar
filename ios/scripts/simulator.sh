#!/usr/bin/env bash
# Boots a simulator for the tests (iPhone 16 when there is one; with argument `iPad`, an iPad Pro 13;
# `iPad11`, an 11-inch iPad Pro or Air; `small`, an iPhone SE or the smallest iPhone there is),
# sets the status bar to Apple's usual 9:41 with full bars, and prints its id.
set -euo pipefail
KIND="${1:-iPhone}"
ID=$(xcrun simctl list devices available -j | KIND="$KIND" python3 -c '
import json, os, sys
devs = [d for rt, ds in json.load(sys.stdin)["devices"].items() if "iOS" in rt for d in ds]
kind = os.environ["KIND"]
if kind == "iPad11":
    pads = [d for d in devs if d["name"].startswith("iPad")]
    best = [d for d in pads if "Pro 11" in d["name"]] or [d for d in pads if "Air 11" in d["name"]] or pads
elif kind == "small":
    phones = [d for d in devs if d["name"].startswith("iPhone")]
    best = [d for d in phones if "SE" in d["name"]] or [d for d in phones if "mini" in d["name"]] or [d for d in phones if d["name"] == "iPhone 16"] or phones
elif kind == "iPad":
    pads = [d for d in devs if d["name"].startswith("iPad")]
    best = [d for d in pads if "Pro 13" in d["name"]] or [d for d in pads if "Pro" in d["name"]] or pads
else:
    phones = [d for d in devs if d["name"].startswith("iPhone")]
    best = [d for d in phones if d["name"] == "iPhone 16"] or [d for d in phones if d["name"].startswith("iPhone 16")] or phones
print(best[-1]["udid"])')
xcrun simctl boot "$ID" >/dev/null 2>&1 || true
xcrun simctl bootstatus "$ID" -b >/dev/null
xcrun simctl status_bar "$ID" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 >&2 || true
echo "$ID"
