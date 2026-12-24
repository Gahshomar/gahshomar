#!/usr/bin/env bash
# Events saved on an iPhone reach the Apple Watch app, on a pair of simulators: one is added, changed
# and deleted on the iPhone, and each time the watch app, closed meanwhile, is opened and must show it.
# The change is also made once while the watch app is open (picture watch-sync-open.png).
# Usage: watch-sync-test.sh <derived data> <out dir>   (both schemes built for testing)
set -euo pipefail
DATA=$1
out=$2
mkdir -p "$out"
products=$DATA/Build/Products
phone_app=org.gahshomar.Gahshomar
watch_app=$phone_app.watchkitapp

xcrun simctl shutdown all || true
P=$(ios/scripts/simulator.sh)
W=$(ios/scripts/simulator.sh watch)
xcrun simctl shutdown all || true
pair=$(xcrun simctl pair "$W" "$P" 2>&1) || { echo "simctl pair: $pair"; }
xcrun simctl list pairs
P=$(ios/scripts/simulator.sh)
W=$(ios/scripts/simulator.sh watch)
# The two find each other some time after both have started.
for _ in $(seq 60); do
  xcrun simctl list pairs | grep -q "(active, connected)" && break
  sleep 3
done
xcrun simctl list pairs
xcrun simctl install "$P" "$products/Debug-iphonesimulator/Gahshomar.app"
xcrun simctl install "$W" "$products/Debug-watchsimulator/GahshomarWatch.app"
# Once, so that both know each other's app; and nothing left from the other tests on the watch.
xcrun simctl launch "$W" $watch_app -GahshomarReset YES
sleep 5
xcrun simctl terminate "$W" $watch_app || true

on_phone() {
  TEST_RUNNER_SYNC=$1 TEST_RUNNER_SCREENSHOT_DIR=$out xcodebuild test-without-building \
    -project ios/Gahshomar.xcodeproj -scheme Gahshomar -destination "platform=iOS Simulator,id=$P" \
    -derivedDataPath "$DATA" -only-testing:GahshomarUITests/GahshomarUITests/testWatchSync
  # What the app says about the watch when it sends.
  xcrun simctl spawn "$P" log show --last 5m --style compact --predicate 'subsystem == "org.gahshomar.Gahshomar" AND category == "watch"' || true
}
on_watch() {
  TEST_RUNNER_SYNC=$1 TEST_RUNNER_SCREENSHOT_DIR=$out xcodebuild test-without-building \
    -project ios/Gahshomar.xcodeproj -scheme GahshomarWatch -destination "platform=watchOS Simulator,id=$W" \
    -derivedDataPath "$DATA" -only-testing:GahshomarWatchUITests/WatchUITests/testSync
  xcrun simctl terminate "$W" $watch_app || true
}

on_phone add
on_watch add
xcrun simctl launch "$W" $watch_app -GahshomarToday 2026-12-18
on_phone change
sleep 5
xcrun simctl io "$W" screenshot "$out/watch-sync-open.png"
xcrun simctl terminate "$W" $watch_app || true
on_watch change
on_phone delete
on_watch delete
