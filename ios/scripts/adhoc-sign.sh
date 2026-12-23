#!/usr/bin/env bash
# Signs an archived Gahshomar.app "to run locally" (no certificate), so that each bundle carries its
# entitlements: xcodebuild -exportArchive reads them from there when it signs for the App Store.
#
# Usage: ios/scripts/adhoc-sign.sh <path to Gahshomar.app>
set -euo pipefail
app="$1"
ios="$(cd "$(dirname "$0")/.." && pwd)"
sign() { # <bundle> [entitlements]
  codesign --force --sign - --timestamp=none ${2:+--entitlements "$2" --generate-entitlement-der} "$1"
}
# Inside out: a bundle's signature covers what is in it.
while IFS= read -r f; do sign "$f"; done < <(find "$app" -depth \( -name "*.framework" -o -name "*.dylib" \))
sign "$app/Watch/GahshomarWatch.app/PlugIns/GahshomarWatchWidgets.appex" "$ios/GahshomarWatchWidgets/GahshomarWatchWidgets.entitlements"
sign "$app/Watch/GahshomarWatch.app" "$ios/GahshomarWatch/GahshomarWatch.entitlements"
sign "$app/PlugIns/GahshomarWidgets.appex" "$ios/GahshomarWidgets/GahshomarWidgets.entitlements"
sign "$app" "$ios/Gahshomar/Gahshomar.entitlements"
