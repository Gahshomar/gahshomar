#!/usr/bin/env bash
# Screenshots of every Apple Watch app page in Persian and English, for the visual review.
# Usage: watch-pages.sh <watch simulator id> <out dir>   (GahshomarWatch.app must be installed)
set -euo pipefail
W=$1
out=$2
mkdir -p "$out"
# The first start on a fresh simulator is slow: the picture once showed only the app's icon.
first=25
# 21 May 2026 is 31 Ordibehesht 1405, the longest date: its pictures end in -longest.
for day in 2026-12-18 2026-05-21; do for lang in fa en; do
  end=$([ $day = 2026-05-21 ] && echo -longest || true)
  locale=$([ $lang = fa ] && echo fa_IR || echo en_US)
  for page in today coming convert complications stack; do
    xcrun simctl launch --terminate-running-process "$W" org.gahshomar.Gahshomar.watchkitapp \
      -AppleLanguages "($lang)" -AppleLocale $locale -GahshomarReset YES -GahshomarDemo YES \
      -GahshomarToday $day -GahshomarPage $page
    sleep $((5 + first)); first=0
    xcrun simctl io "$W" screenshot "$out/watch-$page-$lang$end.png"
  done
done; done
