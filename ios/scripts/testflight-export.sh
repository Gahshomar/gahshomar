#!/usr/bin/env bash
# Signs an archive for the App Store with the certificate and profiles that `asc-sign.py prepare`
# made, in a keychain of its own, and puts the .ipa (or the Mac app's .pkg) in <folder>/export. For
# GitHub's Macs, which are thrown away after the job.
#
# Usage: ios/scripts/testflight-export.sh <archive.xcarchive> <folder>
set -euo pipefail
archive="$1"
folder="$2"
keychain="$folder/signing.keychain-db"
password="$(cat "$folder/p12-password")"

security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 3600 "$keychain"
security unlock-keychain -p "$password" "$keychain"
# The certificate that signs Apple's distribution certificates; codesign needs the whole chain.
curl -sSf --retry 3 -o "$folder/AppleWWDRCAG3.cer" https://www.apple.com/certificateauthority/AppleWWDRCAG3.cer
security import "$folder/AppleWWDRCAG3.cer" -k "$keychain" > /dev/null
security import "$folder/signing.p12" -k "$keychain" -P "$password" -T /usr/bin/codesign -T /usr/bin/security > /dev/null
if [ -f "$folder/installer.p12" ]; then  # the Mac app: its .pkg is signed with a second certificate
  issuer="$(openssl x509 -in "$folder/installer.pem" -noout -issuer | sed -n 's/.*OU *= *\(G[0-9]\).*/\1/p')"
  if [ -n "$issuer" ] && [ "$issuer" != G3 ]; then
    curl -sSf --retry 3 -o "$folder/AppleWWDRCA$issuer.cer" "https://www.apple.com/certificateauthority/AppleWWDRCA$issuer.cer"
    security import "$folder/AppleWWDRCA$issuer.cer" -k "$keychain" > /dev/null
  fi
  security import "$folder/installer.p12" -k "$keychain" -P "$password" -T /usr/bin/productbuild -T /usr/bin/productsign \
    -T /usr/bin/pkgbuild -T /usr/bin/security > /dev/null
fi
# Lets codesign use the key without a dialog.
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" > /dev/null
others=()
while IFS= read -r k; do others+=("$k"); done < <(security list-keychains -d user | sed 's/^ *"//; s/"$//')
security list-keychains -d user -s "$keychain" ${others[@]+"${others[@]}"}
if ! security find-identity -v -p codesigning "$keychain" | grep -q "1 valid identities found"; then
  echo "::error::The new certificate cannot be used for signing on this Mac."
  exit 1
fi
if [ -f "$folder/installer.p12" ] && ! security find-identity -v "$keychain" | grep -q "2 valid identities found"; then
  echo "::error::The new installer certificate cannot be used on this Mac."
  exit 1
fi
profiles="$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles"
mkdir -p "$profiles"
cp "$folder"/profiles/* "$profiles/"

if ! xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$folder/ExportOptions.plist" \
    -exportPath "$folder/export" 2>&1 | tee "$folder/export.log"; then
  # Xcode's short message rarely says why; its own log does.
  logs="$(sed -n 's/.*Created bundle at path "\(.*\)".*/\1/p' "$folder/export.log" | head -1)"
  if [ -d "$logs" ]; then
    echo "== From Xcode's log"
    cat "$logs"/*.log | grep -i "error\|fail\|denied" | grep -vi "authorization\|bearer\|token" | cut -c1-500 | sort -u | head -60 || true
  fi
  exit 1
fi
compgen -G "$folder/export/*.ipa" || compgen -G "$folder/export/*.pkg"
