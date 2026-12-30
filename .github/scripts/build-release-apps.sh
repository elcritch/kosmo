#!/usr/bin/env bash
# Prepare one release component with the same compiler as its library.
set -euo pipefail

compiler=(nim)
if [[ ${KOSMO_WINDOWS_BUILD:-} == true ]]; then
  compiler=(/usr/lib/wine/wine64 nim.exe)
elif [[ $(uname -s) == FreeBSD && -n ${NIM_VERSION:-} ]]; then
  export PATH="$PWD/deps/nim-$NIM_VERSION/bin:/usr/local/bin:$PATH"
  export PKG_CONFIG_PATH="/usr/local/libdata/pkgconfig:/usr/local/share/pkgconfig:${PKG_CONFIG_PATH:-}"
fi

case ${1:?expected nimkit or kosmo} in
  nimkit)
    mkdir -p build/release dist
    # Only PRs testing a Merenda branch lack a matching release archive.
    if [[ ${GITHUB_EVENT_NAME:-} != pull_request ]] || ! grep -Fq 'gh:elcritch/merenda#' kosmo.nimble; then
      exec bash .github/scripts/fetch-nimkit.sh
    fi
    if [[ ${KOSMO_WINDOWS_BUILD:-} == true ]]; then
      # Use the same short path as build-windows-tests.sh under Wine.
      ln -sfn "$PWD" /tmp/k
      /usr/lib/wine/wine64 cmd.exe /c 'Z: && cd \tmp\k && nim.exe buildDynlib'
    else
      if [[ -n ${MERENDA_MACOS_ARCH:-} ]]; then
        # Binny compiles runtime.c directly, outside Nim's target flags.
        test -s "${MERENDA_LAYOUT_LIBRARY:?}"
        shim=$(mktemp -d)
        trap 'rm -rf "$shim"' EXIT
        cat > "$shim/clang" <<'CLANG'
#!/bin/bash
if [[ $1 == -c && $2 == -fPIC && $3 == */runtime.c ]]; then
  exec /usr/bin/clang -arch "$MERENDA_MACOS_ARCH" "$@"
fi
exec /usr/bin/clang "$@"
CLANG
        chmod +x "$shim/clang"
        export PATH="$shim:$PATH"
      fi
      "${compiler[@]}" buildDynlib
    fi
    test -s deps/merenda/build/libmerenda_nimkit_bindings/merenda_nimkit_terminal.nim
    ;;
  kosmo)
    "${compiler[@]}" c -r --skipParentCfg --hints:off \
      --nimcache:deps/.nimcache/release-apps --out:build/install_local \
      packaging/install_local.nim release
    ;;
  *)
    echo "Unknown release component: $1" >&2
    exit 1
    ;;
esac
