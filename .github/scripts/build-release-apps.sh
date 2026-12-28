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
    if [[ ${KOSMO_WINDOWS_BUILD:-} == true ]]; then
      # Merenda 0.40.2's prebuilt DLL comes from Nim's incremental backend, which
      # loads vulkan-1.dll at startup. Kosmo then exits on PCs without Vulkan
      # instead of using OpenGL, so build the DLL with the C backend.
      "${compiler[@]}" -d:merenda.nimkitBackend=c buildDynlib
    else
      # Kosmo links the prebuilt library from the Merenda release Atlas resolved.
      bash .github/scripts/fetch-nimkit.sh
    fi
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
