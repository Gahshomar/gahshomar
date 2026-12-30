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
# The watch app has to come the way it does for people: inside the iPhone app, which iOS then installs on
# the watch. Put on the watch by simctl, the iPhone is told that its watch does not have the app
# (isWatchAppInstalled) and sends nothing. So the copy of the earlier tests goes first.
# The simulators' iOS does not bring the app over by itself: in all four runs looked at on 2026-12-30
# (ios.yml 51920699566, 52725719787, 52742943537 and one before) it was still missing after six tries,
# 4 to 5 minutes, and came only when it was put there by hand, with the iPhone's copy installed anew
# after it. So that is done right after the first try, in the same order as before: the iPhone app
# installed and opened once, then the watch app out of the iPhone app, then the iPhone app again.
log_of_phone() {
  xcrun simctl spawn "$P" log show --last "$1" --style compact --predicate 'subsystem == "org.gahshomar.Gahshomar" AND category == "watch"' || true
}
xcrun simctl uninstall "$W" $watch_app || true
xcrun simctl uninstall "$P" $phone_app || true
xcrun simctl install "$P" "$products/Debug-iphonesimulator/Gahshomar.app"
known=
for i in $(seq 18); do
  xcrun simctl launch --terminate-running-process "$P" $phone_app -GahshomarNoTour YES > /dev/null || true
  sleep 10
  if log_of_phone 1m | grep -q "app on the watch true"; then known=1; break; fi
  # Not brought over by itself: put there by hand, and the iPhone's copy anew after it. Once more at
  # the sixth try, where it was done until 2026-12-30, should the iPhone still not know of it then.
  if { [ "$i" = 1 ] && ! xcrun simctl get_app_container "$W" $watch_app > /dev/null 2>&1; } || [ "$i" = 6 ]; then
    echo "iOS did not install the watch app (try $i): installing it, then the iPhone app again"
    xcrun simctl install "$W" "$products/Debug-iphonesimulator/Gahshomar.app/Watch/GahshomarWatch.app"
    xcrun simctl install "$P" "$products/Debug-iphonesimulator/Gahshomar.app"
  fi
done
xcrun simctl get_app_container "$W" $watch_app || echo "the watch app is not on the watch"
echo "The iPhone knows the app on its watch: ${known:-no}"
log_of_phone 5m
xcrun simctl terminate "$P" $phone_app || true
# Once, so that nothing from the other tests is left on the watch.
xcrun simctl launch "$W" $watch_app -GahshomarReset YES
sleep 5
xcrun simctl terminate "$W" $watch_app || true

on_phone() {
  TEST_RUNNER_SYNC=$1 TEST_RUNNER_SCREENSHOT_DIR=$out xcodebuild test-without-building \
    -project ios/Gahshomar.xcodeproj -scheme Gahshomar -destination "platform=iOS Simulator,id=$P" \
    -derivedDataPath "$DATA" -only-testing:GahshomarUITests/GahshomarUITests/testWatchSync
  # What the app says about the watch when it sends.
  log_of_phone 5m
  # xcodebuild installs the iPhone app again for each test. The simulator then sometimes says for a while
  # that the watch does not have the app, and nothing is sent until that is over.
  local i
  for i in $(seq 12); do
    if ! log_of_phone 5m | grep "app on the watch" | tail -1 | grep -q "false"; then return 0; fi
    echo "After $1 the iPhone thinks its watch does not have the app: opening it again, try $i"
    xcrun simctl launch --terminate-running-process "$P" $phone_app -GahshomarNoTour YES > /dev/null || true
    sleep 10
  done
  echo "The iPhone still thinks its watch does not have the app"
}
# What the watch app says it got from the iPhone, and what the two simulators say of each other. On
# 2026-12-30 (ios.yml 52854191661) the iPhone said "sent 3 values" with the app on its watch, and the
# watch test, started 46 s after that, did not show the event in 20 s (the whole test took 30 s);
# nothing told whether it never came or came and was not shown. Both apps log the size of the events,
# so a delivery on the watch can be matched with what the iPhone sent.
log_of_watch() {
  xcrun simctl spawn "$W" log show --last "$1" --style compact --predicate 'subsystem == "org.gahshomar.Gahshomar" AND category == "watch"' || true
  xcrun simctl list pairs || true
}
on_watch() {
  local failed=0
  TEST_RUNNER_SYNC=$1 TEST_RUNNER_SCREENSHOT_DIR=$out xcodebuild test-without-building \
    -project ios/Gahshomar.xcodeproj -scheme GahshomarWatch -destination "platform=watchOS Simulator,id=$W" \
    -derivedDataPath "$DATA" -only-testing:GahshomarWatchUITests/WatchUITests/testSync || failed=$?
  # Also after a failed test, which is not run again: the script ends with its failure.
  log_of_watch 5m
  if [ "$failed" != 0 ]; then log_of_phone 5m; exit "$failed"; fi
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
