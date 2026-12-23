#!/usr/bin/env bash
# Installs XcodeGen from its own release (made for Apple silicon and Intel) and puts it on the PATH of
# the job's next steps. Homebrew has no ready-made XcodeGen for Intel Macs, which the uploads run on.
#
# Usage: ios/scripts/install-xcodegen.sh   (in GitHub Actions; needs RUNNER_TEMP and GITHUB_PATH)
set -euo pipefail
VERSION=2.49.1
SHA256=85a9fc411a8d0c1679093b9cd56f6cc4d6b360758eb8a0819cc730e10730f63b
cd "$RUNNER_TEMP"
curl -fsSL --retry 3 -o xcodegen.zip "https://github.com/yonaskolb/XcodeGen/releases/download/$VERSION/xcodegen.zip"
echo "$SHA256  xcodegen.zip" | shasum -a 256 -c -
unzip -qo xcodegen.zip
echo "$RUNNER_TEMP/xcodegen/bin" >> "$GITHUB_PATH"
