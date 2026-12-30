#!/usr/bin/env bash
# Downloads Apple's device bezels (Apple Design Resources) and keeps only the four pictures the website
# uses. They are not kept in the repository: Apple allows them only around apps for Apple devices.
#   site/tools/fetch-apple-bezels.sh <folder>   (then: APPLE_BEZELS=<folder> python3 site/tools/run.py ...)
set -euo pipefail
out=${1:?folder}
mkdir -p "$out"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
if ! command -v 7zz >/dev/null; then
  curl -sSfL --retry 3 --max-time 120 -o "$tmp/7z.tar.xz" https://github.com/ip7z/7zip/releases/download/25.01/7z2501-linux-x64.tar.xz
  # A program that is downloaded and then run: only the file that was there when this was written
  # (its SHA-256, as GitHub lists it for the release). Another version has another, to be put here.
  echo "4ca3b7c6f2f67866b92622818b58233dc70367be2f36b498eb0bdeaaa44b53f4  $tmp/7z.tar.xz" | sha256sum -c --quiet - \
    || { echo "::error::The 7-Zip download is not the file it was (SHA-256): not unpacked, and not run"; exit 1; }
  tar xf "$tmp/7z.tar.xz" -C "$tmp" 7zz
  PATH="$tmp:$PATH"
fi
get() { # dmg name, picture inside it
  [ -f "$out/$1/$2" ] && return
  curl -sSfL --retry 3 --max-time 900 -o "$tmp/b.dmg" "https://devimages-cdn.apple.com/design/resources/download/$1.dmg"
  7zz x -y -o"$out" "$tmp/b.dmg" "$1/$2" >/dev/null
  rm -f "$tmp/b.dmg"
  [ -f "$out/$1/$2" ] || { echo "::error::$1: $2 not found in the download"; exit 1; }
}
get 'Bezel-iPhone-18' 'PNG/iPhone 18 Pro/iPhone 18 Pro - Black - Portrait.png'
get 'Bezel-iPad-Pro-(M5)' 'PNG/iPad Pro (M5) 13" - Space Black - Landscape.png'
get 'Bezel-Apple-Watch-Series-11-2025' 'PNG/Sport Band/Apple Watch S11 - 46mm - Aluminum Jet Black + Sport Band Black.png'
get 'Bezel-MacBook-Air-M5' 'PNG/MacBook Air M5 13-inch Midnight.png'
echo "Apple bezels in $out"
