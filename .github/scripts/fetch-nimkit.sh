#!/usr/bin/env bash
# Install the prebuilt NimKit library and bindings from the Merenda release that
# Atlas resolved. The archive must come from the same Merenda commit and Nim
# version, because the bindings mirror that build's types and layouts.
set -euo pipefail

merenda=deps/merenda
version=$(awk -F'"' '$1 ~ /^version[[:space:]]*=/ { print $2; exit }' "$merenda/merenda.nimble")
test -n "$version"

cpu=${MERENDA_MACOS_ARCH:-$(uname -m)}
case $cpu in
  x86_64|amd64) cpu=amd64 ;;
  arm64|aarch64) cpu=arm64 ;;
  *) echo "Unsupported architecture: $cpu" >&2; exit 1 ;;
esac
if [[ ${KOSMO_WINDOWS_BUILD:-} == true ]]; then
  platform=windows format=zip
else
  case $(uname -s) in
    Linux) platform=linux format=tar.gz ;;
    FreeBSD) platform=freebsd format=tar.gz ;;
    Darwin) platform=macos format=zip ;;
    *) echo "Unsupported platform: $(uname -s)" >&2; exit 1 ;;
  esac
fi
archive="nimkit-$platform-$cpu.$format"
url="https://github.com/elcritch/merenda/releases/download/v$version"

scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
for file in "$archive" NIMKIT-SHA256SUMS.txt; do
  curl -fsSL --retry 3 -o "$scratch/$file" "$url/$file"
done
expected=$(awk -v name="$archive" '$2 == name || $2 == "*" name { print $1 }' \
  "$scratch/NIMKIT-SHA256SUMS.txt")
if command -v sha256sum >/dev/null; then
  actual=$(sha256sum "$scratch/$archive" | awk '{ print $1 }')
elif command -v shasum >/dev/null; then
  actual=$(shasum -a 256 "$scratch/$archive" | awk '{ print $1 }')
else
  actual=$(sha256 -q "$scratch/$archive")
fi
if [[ -z $expected || $actual != "$expected" ]]; then
  echo "Checksum mismatch for $archive from Merenda v$version." >&2
  exit 1
fi

extracted="$scratch/nimkit"
mkdir -p "$extracted"
if [[ $format == zip ]]; then
  unzip -q "$scratch/$archive" -d "$extracted"
else
  tar -xzf "$scratch/$archive" -C "$extracted"
fi
# FreeBSD runs these steps in a VM whose synced files belong to another user.
revision=$(git -c safe.directory='*' -C "$merenda" rev-parse HEAD)
if [[ $(cat "$extracted/merenda-revision") != "$revision" ]]; then
  echo "$archive was built from Merenda $(cat "$extracted/merenda-revision")," \
    "but Atlas resolved $revision." >&2
  exit 1
fi
if [[ -n ${NIM_VERSION:-} && $(cat "$extracted/nim-version") != "$NIM_VERSION" ]]; then
  echo "$archive was built with Nim $(cat "$extracted/nim-version"), not $NIM_VERSION." >&2
  exit 1
fi

build="$merenda/build"
mkdir -p "$build"
rm -rf "$build"/libmerenda_nimkit.* "$build/libmerenda_nimkit_bindings"
cp "$extracted"/libmerenda_nimkit.* "$build/"
cp -R "$extracted/libmerenda_nimkit_bindings" "$build/"
test -s "$build/libmerenda_nimkit_bindings/merenda_nimkit_terminal.nim"
echo "Installed $archive from Merenda v$version ($revision)"
