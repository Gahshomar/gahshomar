#!/usr/bin/env bash
# Builds the Rust core for the Apple platforms and writes what the Swift package needs:
#   ios/GahshomarKit/Frameworks/GahshomarFFI.xcframework        (static library + C header, per platform)
#   ios/GahshomarKit/Sources/GahshomarCore/gahshomar_ffi.swift (UniFFI Swift bindings)
#   ios/GahshomarKit/Sources/gahshomar_ffiFFI/                 (the C header and module map alone)
# On Linux (local checks only) it builds the host library and the bindings, no xcframework.
#
# Usage: ios/scripts/build-core.sh [release|debug]   (default: release)
set -euo pipefail
cd "$(dirname "$0")/../.."
PROFILE="${1:-release}"
FLAG=$([ "$PROFILE" = release ] && echo --release || true)
KIT=ios/GahshomarKit
OUT=$KIT/Frameworks
INC=$KIT/Sources/gahshomar_ffiFFI
SWIFT_OUT=$KIT/Sources/GahshomarCore
mkdir -p "$OUT" "$INC" "$SWIFT_OUT"

# Host build: the library the bindings generator reads (and the one Linux/macOS tests link).
MACOSX_DEPLOYMENT_TARGET=14.0 cargo build -p gahshomar-ffi $FLAG
case "$(uname)" in
  Darwin) HOSTLIB=target/$PROFILE/libgahshomar_ffi.dylib ;;
  *)      HOSTLIB=target/$PROFILE/libgahshomar_ffi.so ;;
esac
GEN=$(mktemp -d)
cargo run -q -p gahshomar-ffi --features cli --bin uniffi-bindgen -- \
  generate --library "$HOSTLIB" --language swift --out-dir "$GEN" --no-format
cp "$GEN/gahshomar_ffi.swift" "$SWIFT_OUT/gahshomar_ffi.swift"
cp "$GEN/gahshomar_ffiFFI.h" "$INC/"
# SwiftPM and Xcode look for module.modulemap in a header directory.
cp "$GEN/gahshomar_ffiFFI.modulemap" "$INC/module.modulemap"

if [ "$(uname)" != Darwin ]; then
  echo "Built $HOSTLIB and the Swift bindings (no xcframework off macOS)."
  exit 0
fi

# Device and simulator (Apple silicon); the host build above is the macOS slice (for `swift test`
# of GahshomarKit on the Mac).
for t in aarch64-apple-ios aarch64-apple-ios-sim; do
  IPHONEOS_DEPLOYMENT_TARGET=17.0 MACOSX_DEPLOYMENT_TARGET=14.0 \
    cargo build -p gahshomar-ffi $FLAG --target "$t" --lib
done
# Apple Watch (64-bit, Series 9 and later / Ultra 2; and its simulator).
for t in aarch64-apple-watchos aarch64-apple-watchos-sim; do
  WATCHOS_DEPLOYMENT_TARGET=10.0 cargo build -p gahshomar-ffi $FLAG --target "$t" --lib
done
rm -rf "$OUT/GahshomarFFI.xcframework"
xcodebuild -create-xcframework \
  -library target/aarch64-apple-ios/$PROFILE/libgahshomar_ffi.a -headers "$INC" \
  -library target/aarch64-apple-ios-sim/$PROFILE/libgahshomar_ffi.a -headers "$INC" \
  -library target/aarch64-apple-watchos/$PROFILE/libgahshomar_ffi.a -headers "$INC" \
  -library target/aarch64-apple-watchos-sim/$PROFILE/libgahshomar_ffi.a -headers "$INC" \
  -library target/$PROFILE/libgahshomar_ffi.a -headers "$INC" \
  -output "$OUT/GahshomarFFI.xcframework"
echo "Built $OUT/GahshomarFFI.xcframework"
