#!/usr/bin/env bash
# Screenshots of every Apple Watch app page in Persian and English, for the visual review.
# Usage: watch-pages.sh <watch simulator id> <out dir>   (GahshomarWatch.app must be installed)
set -euo pipefail
W=$1
out=$2
mkdir -p "$out"
for lang in fa en; do
  locale=$([ $lang = fa ] && echo fa_IR || echo en_US)
  for page in today coming month months complications; do
    xcrun simctl launch --terminate-running-process "$W" org.gahshomar.Gahshomar.watchkitapp \
      -AppleLanguages "($lang)" -AppleLocale $locale -GahshomarReset YES -GahshomarDemo YES \
      -GahshomarToday 2026-12-18 -GahshomarPage $page
    sleep 5
    xcrun simctl io "$W" screenshot "$out/watch-$page-$lang.png"
  done
done
