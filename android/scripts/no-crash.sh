#!/usr/bin/env bash
# Fails when the saved phone log says that Gahshomar crashed, in Kotlin or in the Rust core. Other apps on
# the emulator crash too (Google's video app on Android 8), and that is not ours to answer for.
# Usage: no-crash.sh <logcat file>
set -euo pipefail
if grep -A30 -E 'AndroidRuntime: Process: org\.gahshomar\.|>>> org\.gahshomar\.[a-z.]+ <<<' "$1"; then
  echo "::error::Gahshomar crashed"
  exit 1
fi
