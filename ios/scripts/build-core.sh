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
# of GahshomarKit on the Mac, and the Mac app).
for t in aarch64-apple-ios aarch64-apple-ios-sim; do
  IPHONEOS_DEPLOYMENT_TARGET=17.0 MACOSX_DEPLOYMENT_TARGET=14.0 \
    cargo build -p gahshomar-ffi $FLAG --target "$t" --lib
done
# Apple Watch (64-bit, Series 9 and later / Ultra 2; and its simulator).
for t in aarch64-apple-watchos aarch64-apple-watchos-sim; do
  WATCHOS_DEPLOYMENT_TARGET=10.0 cargo build -p gahshomar-ffi $FLAG --target "$t" --lib
done
# The Mac slice: the host build, made universal (Apple silicon + Intel) when the Intel target is
# installed (the Mac app's CI installs it; the iPhone CI only needs the host slice for `swift test`).
MACLIB=target/$PROFILE/libgahshomar_ffi.a
if rustup target list --installed 2>/dev/null | grep -q '^x86_64-apple-darwin$' && [ "$(uname -m)" = arm64 ]; then
  MACOSX_DEPLOYMENT_TARGET=14.0 cargo build -p gahshomar-ffi $FLAG --target x86_64-apple-darwin --lib
  mkdir -p target/universal-macos
  lipo -create "$MACLIB" target/x86_64-apple-darwin/$PROFILE/libgahshomar_ffi.a \
    -output target/universal-macos/libgahshomar_ffi.a
  MACLIB=target/universal-macos/libgahshomar_ffi.a
fi
WATCHLIB=target/aarch64-apple-watchos/$PROFILE/libgahshomar_ffi.a
# For the App Store (ios-release.yml), WATCH_ARM64_32=1 adds the older watches' arm64_32 slice
# (Series 4 to 8, SE). Rust has no prebuilt standard library for it, so it takes nightly Rust with
# rust-src and builds std itself.
if [ "${WATCH_ARM64_32:-}" = 1 ]; then
  WATCHOS_DEPLOYMENT_TARGET=10.0 cargo +nightly build -Z build-std=std,panic_abort \
    -p gahshomar-ffi $FLAG --target arm64_32-apple-watchos --lib
  mkdir -p target/watchos-fat
  lipo -create "$WATCHLIB" target/arm64_32-apple-watchos/$PROFILE/libgahshomar_ffi.a \
    -output target/watchos-fat/libgahshomar_ffi.a
  WATCHLIB=target/watchos-fat/libgahshomar_ffi.a
fi
rm -rf "$OUT/GahshomarFFI.xcframework"
xcodebuild -create-xcframework \
  -library target/aarch64-apple-ios/$PROFILE/libgahshomar_ffi.a -headers "$INC" \
  -library target/aarch64-apple-ios-sim/$PROFILE/libgahshomar_ffi.a -headers "$INC" \
  -library "$WATCHLIB" -headers "$INC" \
  -library target/aarch64-apple-watchos-sim/$PROFILE/libgahshomar_ffi.a -headers "$INC" \
  -library "$MACLIB" -headers "$INC" \
  -output "$OUT/GahshomarFFI.xcframework"
echo "Built $OUT/GahshomarFFI.xcframework"
