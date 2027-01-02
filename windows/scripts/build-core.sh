#!/usr/bin/env bash
# Builds the Rust core for the Windows app and writes what GahshomarKit needs:
#   windows/GahshomarKit/Core/gahshomar_ffi.cs      (UniFFI C# bindings, generated)
#   windows/native/<rid>/gahshomar_ffi.dll           (the core, per CPU: win-x64, win-arm64)
#   windows/native/<rid>/gahshomar-cli.exe           (the `gahshomar` command, in the package too)
# On Linux (local checks only) it builds the host library and the bindings; the tests of
# GahshomarKit then load target/<profile>/libgahshomar_ffi.so.
#
# Usage: windows/scripts/build-core.sh [release|debug] [rid...]   (default: release, host CPU)
set -euo pipefail
cd "$(dirname "$0")/../.."
PROFILE="${1:-release}"
shift || true
FLAG=$([ "$PROFILE" = release ] && echo --release || true)
BINDGEN="${UNIFFI_BINDGEN_CS:-target/uniffi-bindgen-cs/target/release/uniffi-bindgen-cs}"

# The bindings generator: uniffi-bindgen-cs at a pinned commit, moved to UniFFI 0.33
# (windows/bindgen/README.md).
if [ ! -x "$BINDGEN" ] && [ ! -x "$BINDGEN.exe" ]; then
  SRC=target/uniffi-bindgen-cs
  rm -rf "$SRC"
  git clone -q https://github.com/NordSecurity/uniffi-bindgen-cs "$SRC"
  git -C "$SRC" checkout -q "$(cat windows/scripts/bindgen-commit.txt)"
  git -C "$SRC" apply "$PWD/windows/bindgen/uniffi-0.33.patch"
  cargo build --manifest-path "$SRC/Cargo.toml" --release --locked -p uniffi-bindgen-cs
fi

cargo build -p gahshomar-ffi $FLAG
case "$(uname -s)" in
  MINGW*|MSYS*|CYGWIN*|Windows_NT) HOSTLIB=target/$PROFILE/gahshomar_ffi.dll ;;
  Darwin) HOSTLIB=target/$PROFILE/libgahshomar_ffi.dylib ;;
  *)      HOSTLIB=target/$PROFILE/libgahshomar_ffi.so ;;
esac
GEN=$(mktemp -d)
"$BINDGEN" --library "$HOSTLIB" --out-dir "$GEN" --no-format
mkdir -p windows/GahshomarKit/Core
cp "$GEN/gahshomar_ffi.cs" windows/GahshomarKit/Core/gahshomar_ffi.cs

for rid in "$@"; do
  case "$rid" in
    win-x64)   triple=x86_64-pc-windows-msvc ;;
    win-arm64) triple=aarch64-pc-windows-msvc ;;
    *) echo "unknown rid $rid" >&2; exit 1 ;;
  esac
  cargo build -p gahshomar-ffi $FLAG --target "$triple" --lib
  cargo build -p gahshomar-cli $FLAG --target "$triple" --bin gahshomar
  mkdir -p "windows/native/$rid"
  cp "target/$triple/$PROFILE/gahshomar_ffi.dll" "windows/native/$rid/"
  # Not gahshomar.exe: the app is Gahshomar.exe and Windows ignores case. The package's
  # App Execution Alias makes it `gahshomar` in a terminal.
  cp "target/$triple/$PROFILE/gahshomar.exe" "windows/native/$rid/gahshomar-cli.exe"
  # .cargo/config.toml puts the C runtime into them; RUSTFLAGS in the environment would undo that.
  python windows/scripts/needs_no_runtime.py "windows/native/$rid/"*.dll "windows/native/$rid/"*.exe
done
echo "Built $HOSTLIB and the C# bindings${*:+ and the core for $*}."
