#!/usr/bin/env bash
# Build a Windows test runner with the Windows compiler under Wine. Run
# setup-windows-release.sh first. The program goes to build/windows-tests/, and
# run-windows-tests.ps1 runs it on a Windows machine.
set -euo pipefail

name=${1:?expected a test runner: tkosmo or tintegrations}
output=build/windows-tests

# Tests embed source paths. A short checkout path on Wine's Z: drive keeps object
# names within Windows limits, and the Windows runner can map the same path.
ln -sfn "$PWD" /tmp/k
mkdir -p "$output"
/usr/lib/wine/wine64 cmd.exe /c "Z: && cd \\tmp\\k && nim.exe c --cc:gcc --opt:none --hints:off \
--nimcache:deps/.nimcache/windows/$name --out:$output/$name.exe tests/$name.nim"
test -s "$output/$name.exe"
