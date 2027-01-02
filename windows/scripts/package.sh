#!/usr/bin/env bash
# Builds the MSIX packages of one version, from the same binaries (Git Bash on a fresh Windows
# runner, after build-core.sh release win-x64 win-arm64):
#   windows/store/Gahshomar_<version>.msixupload   x64 + ARM64, unsigned: what Partner Center takes
#                                                  (the Store signs it)
#   windows/AppPackages/Gahshomar_<version>_<cpu>.msix   signed with a test certificate, when a
#                                                  .pfx is given: what the tests install
#
#   windows/scripts/package.sh <version a.b.c.0> [test-certificate.pfx password]
set -euo pipefail
cd "$(dirname "$0")/.."
version=$1 pfx=${2:-} password=${3:-}
tool() { ls "/c/Program Files (x86)/Windows Kits/10/bin/"10.*/x64/"$1" | sort -V | tail -1; }
scripts/store-version.sh Gahshomar/Package.appxmanifest "$version"
mkdir -p store/in AppPackages
for cpu in x64 ARM64; do
  dotnet publish Gahshomar/Gahshomar.csproj -c Release -r "win-$(echo $cpu | tr A-Z a-z)" -p:Platform=$cpu \
    -p:GenerateAppxPackageOnBuild=true -p:AppxPackageDir="$PWD/build-$cpu/" -clp:ErrorsOnly -nologo
  mapfile -t built < <(find "build-$cpu" -name '*.msix' -not -path '*/Dependencies/*')
  test ${#built[@]} -eq 1
  cp "${built[0]}" "store/in/Gahshomar_${version}_$cpu.msix"
  if [ -n "$pfx" ]; then
    cp "${built[0]}" "AppPackages/Gahshomar_${version}_$cpu.msix"
    MSYS2_ARG_CONV_EXCL='*' "$(tool signtool.exe)" sign /q /fd SHA256 /f "$(cygpath -w "$pfx")" /p "$password" "AppPackages/Gahshomar_${version}_$cpu.msix"
  fi
done
"$(tool makeappx.exe)" bundle -o -d store/in -p "store/Gahshomar_${version}.msixbundle" -bv "$version"
# An .msixupload is a zip holding the bundle.
(cd store && 7z a -tzip "Gahshomar_${version}.msixupload" "Gahshomar_${version}.msixbundle" >/dev/null)
# Everything in both packages, also Microsoft's parts: a clean Windows has no Visual C++ runtime.
python scripts/needs_no_runtime.py "store/Gahshomar_${version}.msixupload"
ls -l store AppPackages
