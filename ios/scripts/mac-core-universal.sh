#!/usr/bin/env bash
# Makes the Mac app's core library for Apple silicon and Intel on an Intel Mac, after build-core.sh,
# which makes it there for Intel alone. The Mac app needs no other platform's library, so the
# framework is made again with just the Mac one. Needs the Rust target aarch64-apple-darwin.
set -euo pipefail
cd "$(dirname "$0")/../.."
MACOSX_DEPLOYMENT_TARGET=14.0 cargo build -p gahshomar-ffi --release --target aarch64-apple-darwin --lib
mkdir -p target/universal-macos
lipo -create target/release/libgahshomar_ffi.a target/aarch64-apple-darwin/release/libgahshomar_ffi.a \
  -output target/universal-macos/libgahshomar_ffi.a
lipo target/universal-macos/libgahshomar_ffi.a -verify_arch arm64 x86_64
framework=ios/GahshomarKit/Frameworks/GahshomarFFI.xcframework
rm -rf "$framework"
xcodebuild -create-xcframework -library target/universal-macos/libgahshomar_ffi.a \
  -headers ios/GahshomarKit/Sources/gahshomar_ffiFFI -output "$framework"
