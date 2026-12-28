#!/usr/bin/env bash
# Build a Windows test runner with the Windows compiler under Wine. Run
# setup-windows-release.sh and fetch-nimkit.sh first. The program and its NimKit
# DLL go to build/windows-tests/, and run-windows-tests.ps1 runs them on a
# Windows machine.
set -euo pipefail

name=${1:?expected a test runner: tkosmo or tintegrations}
output=build/windows-tests

# Tests embed source paths. A short checkout path on Wine's Z: drive keeps object
# names within Windows limits, and the Windows runner can map the same path.
ln -sfn "$PWD" /tmp/k
mkdir -p "$output"
/usr/lib/wine/wine64 cmd.exe /c "Z: && cd \\tmp\\k && nim.exe c --cc:gcc --opt:none --hints:off \
-d:merenda.nimkitDynlib -d:nativeLibrary=libmerenda_nimkit.dll \
--nimcache:deps/.nimcache/windows/$name --out:$output/$name.exe tests/$name.nim"
test -s "$output/$name.exe"
cp deps/merenda/build/libmerenda_nimkit.dll "$output/"
