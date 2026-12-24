#!/usr/bin/env bash
# Boots a simulator for the tests (iPhone 16 when there is one; with argument `iPad`, an iPad Pro 13;
# `iPad11`, an 11-inch iPad Pro or Air; `small`, an iPhone SE or the smallest iPhone there is;
# `watch`, a 45 or 46 mm Apple Watch; `watch-small`, the smallest (40 mm) one; `small-oldest`, the iPhone SE on the oldest iOS installed;
# `newest`, a plain iPhone on the newest iOS installed, and `newest-ipad`, an iPad Pro 13 on it),
# sets the status bar to Apple's usual 9:41 with full bars, and prints its id.
set -euo pipefail
KIND="${1:-iPhone}"
ID=$(xcrun simctl list devices available -j | KIND="$KIND" python3 -c '
import json, os, sys
kind = os.environ["KIND"]
allrt = json.load(sys.stdin)["devices"].items()
if kind in ("small-oldest", "newest", "newest-ipad"):
    # Oldest runtime first, e.g. ...SimRuntime.iOS-18-5 before iOS-26-2.
    ver = lambda rt: [int(x) for x in rt.rsplit("iOS-", 1)[-1].split("-") if x.isdigit()]
    ios = sorted([(rt, ds) for rt, ds in allrt if "iOS" in rt and ds], key=lambda p: ver(p[0]))
    # Two runtimes can share a version: iOS 27.2 has one of its own for the folding iPhone.
    want = ver(ios[0][0]) if kind == "small-oldest" else ver(ios[-1][0])
    allrt = [(rt, ds) for rt, ds in ios if ver(rt)[:2] == want[:2]]
    kind = {"small-oldest": "small", "newest": "plain", "newest-ipad": "iPad"}[kind]
devs = [d for rt, ds in allrt if ("watchOS" if kind.startswith("watch") else "iOS") in rt for d in ds]
if kind == "watch":
    best = [d for d in devs if "46mm" in d["name"] or "45mm" in d["name"]] or devs
elif kind == "watch-small":
    best = [d for d in devs if "40mm" in d["name"]] or [d for d in devs if "41mm" in d["name"] or "42mm" in d["name"]] or devs
elif kind == "iPad11":
    pads = [d for d in devs if d["name"].startswith("iPad")]
    best = [d for d in pads if "Pro 11" in d["name"]] or [d for d in pads if "Air 11" in d["name"]] or pads
elif kind == "small":
    phones = [d for d in devs if d["name"].startswith("iPhone")]
    best = [d for d in phones if "SE" in d["name"]] or [d for d in phones if "mini" in d["name"]] or [d for d in phones if d["name"] == "iPhone 16"] or phones
elif kind == "plain":
    # iPhone 17, not a Pro, Air, e or folding one.
    phones = [d for d in devs if d["name"].startswith("iPhone")]
    best = [d for d in phones if d["name"].split()[-1].isdigit()] or phones
elif kind == "iPad":
    pads = [d for d in devs if d["name"].startswith("iPad")]
    best = [d for d in pads if "Pro 13" in d["name"]] or [d for d in pads if "Pro" in d["name"]] or pads
else:
    phones = [d for d in devs if d["name"].startswith("iPhone")]
    best = [d for d in phones if d["name"] == "iPhone 16"] or [d for d in phones if d["name"].startswith("iPhone 16")] or phones
print(best[-1]["udid"])')
xcrun simctl boot "$ID" >/dev/null 2>&1 || true
xcrun simctl bootstatus "$ID" -b >/dev/null
# The iPad shows the runner's date beside the clock, which is not the app's fixed day (18 Dec 2026).
xcrun simctl spawn "$ID" defaults write com.apple.UIKit StatusBarHidesDate 1 >&2 || true
# No first-use page over the keyboard ("Speed up your typing by sliding your finger").
xcrun simctl spawn "$ID" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction 1 >&2 || true
xcrun simctl status_bar "$ID" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 >&2 || true
echo "$ID"
