#!/usr/bin/env bash
# Check the files from the same directory layout users get after extraction.
set -euo pipefail

package="kosmo-${1:?expected linux or freebsd}-${2:?expected amd64 or arm64}"
archive="dist/$package.tar.gz"
stage=build/release
case "$2" in
  amd64) arch='ELF 64-bit.*x86-64' ;;
  arm64) arch='ELF 64-bit.*ARM aarch64' ;;
  *) exit 1 ;;
esac
binaries=(kosmo kosmo-remote libmerenda_nimkit.so)
for file in "${binaries[@]}"; do
  file -b "$stage/$file" | grep -E "$arch"
  libraries=$(ldd "$stage/$file")
  if [[ $file == kosmo-remote ]] && grep -Eq 'libmerenda_nimkit|libbacktrace\.so' <<< "$libraries"; then
    echo "kosmo-remote requires an unexpected shared library: $libraries" >&2
    exit 1
  fi
  if grep -qi 'not found' <<< "$libraries"; then
    echo "$libraries" >&2
    exit 1
  fi
done
scratch=$(mktemp -d)
trap 'rm -rf "$scratch"' EXIT
binutils=""
if [[ $1 == freebsd ]]; then
  # The base system has no objdump. Use both tools from the binutils package.
  binutils=/usr/local/bin/
fi
# shellcheck source=.github/scripts/split-debug-symbols.sh
source .github/scripts/split-debug-symbols.sh
split_debug_symbols "$binutils" "$scratch/symbols" "$stage/kosmo"
tar -czf "dist/$package-symbols.tar.gz" -C "$scratch/symbols" kosmo.debug
nm "$stage/kosmo" |
  awk '$NF == "backtrace_create_state" { found = 1 } END { exit !found }'
tar -czf "$archive" -C "$stage" \
  "${binaries[@]}" LICENSE \
  FONT-LICENSES.md font-licenses text-library-licenses

smoke="$scratch/extracted"
mkdir "$smoke"
tar -xzf "$archive" -C "$smoke"
test "$("$smoke/kosmo" --version)" = "${KOSMO_RELEASE_VERSION#v}"
"$smoke/kosmo" --help
bash .github/scripts/test-remote-install.sh "$archive" "$stage/kosmo-remote"
