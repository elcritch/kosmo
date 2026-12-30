#!/usr/bin/env bash
# Start Kosmo from each finished macOS archive, away from the build tree. Apple
# silicon runs the Intel app under Rosetta. Intel cannot run the arm64 app.
set -euo pipefail

archives=${1:?Usage: verify-macos-archives.sh ARCHIVE_DIRECTORY VERSION}
version=${2:?Usage: verify-macos-archives.sh ARCHIVE_DIRECTORY VERSION}
version=${version#v}

scratch=$(mktemp -d)
nimkit=deps/merenda/build
restore() {
  if [[ -d "$scratch/nimkit-build" ]]; then
    mv "$scratch/nimkit-build" "$nimkit"
  fi
  rm -rf "$scratch"
}
trap restore EXIT
# Kosmo must load the library inside its own bundle, not the one it was built with.
if [[ -d $nimkit ]]; then
  mv "$nimkit" "$scratch/nimkit-build"
fi

host=$(uname -m)
for arch in arm64 amd64; do
  archive="$archives/kosmo-macos-$arch.zip"
  test -s "$archive"
  if unzip -Z1 "$archive" | grep '\.dSYM/' >&2; then
    echo "$archive must not contain debug symbols." >&2
    exit 1
  fi
  machine=${arch/amd64/x86_64}
  if [[ $machine == arm64 && $host != arm64 ]]; then
    echo "::notice::Did not start the arm64 app because this runner is Intel."
    continue
  fi
  if [[ $machine != "$host" ]] && ! arch -x86_64 /usr/bin/true 2>/dev/null; then
    sudo softwareupdate --install-rosetta --agree-to-license
  fi
  ditto -x -k "$archive" "$scratch/$arch"
  kosmo="$scratch/$arch/Kosmo.app/Contents/MacOS/kosmo"
  actual=$(arch "-$machine" "$kosmo" --version)
  if [[ $actual != "$version" ]]; then
    echo "The $arch app reports version $actual, not $version." >&2
    exit 1
  fi
  arch "-$machine" "$kosmo" --help >/dev/null
  echo "The $arch app starts and reports $actual"
done
