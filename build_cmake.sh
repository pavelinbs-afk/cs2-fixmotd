#!/bin/bash
# Build FixMotd with CMake for CS2 linuxsteamrt64.
#
# Usage:
#   cd cs2-fixmotd && bash build_cmake.sh
#   FIXMOTD_NATIVE=1 bash build_cmake.sh
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_ROOT="$(cd "$ROOT/.." && pwd)"
DEPS="${DEPS_ROOT:-$WORK_ROOT/deps}"

if [[ "$ROOT" == /mnt/* ]]; then
  BUILD="${FIXMOTD_BUILD_DIR:-$HOME/.cache/fixmotd/build}"
else
  BUILD="$ROOT/build_cmake"
fi

if [ "${FIXMOTD_NATIVE:-0}" != "1" ]; then
  if [ -f /etc/os-release ]; then
    . /etc/os-release
    case "${VERSION_ID:-}" in
      20.04|22.04) FIXMOTD_NATIVE=1 ;;
    esac
  fi
fi

if [ "${FIXMOTD_NATIVE:-0}" != "1" ]; then
  echo "ERROR: build FixMotd on Ubuntu 20.04/22.04 or set FIXMOTD_NATIVE=1" >&2
  exit 1
fi

mkdir -p "$DEPS"

if [ "$BUILD" != "$ROOT/build_cmake" ]; then
  echo "==> Build dir (Linux fs): $BUILD"
fi

chmod +x "$DEPS/s2sdk-cs2/devtools/bin/linux/protoc" 2>/dev/null || true

cmake -S "$ROOT" -B "$BUILD" \
  -DCMAKE_BUILD_TYPE=Release \
  -DHL2SDK_PATH="$DEPS/s2sdk-cs2" \
  -DMMS_PATH="$DEPS/metamod-source"

cmake --build "$BUILD" -j"$(nproc)"

SO="$BUILD/addons/FixMotd/FixMotd.so"
if [ -f "$SO" ] && command -v objdump >/dev/null 2>&1; then
  MAX_GLIBC="$(objdump -T "$SO" 2>/dev/null | grep -oE 'GLIBC_[0-9.]+' | sort -u -V | tail -1 || true)"
  if [ -n "$MAX_GLIBC" ]; then
    echo "==> Max GLIBC symbol required: $MAX_GLIBC"
  fi
fi

echo "=== BUILD OK ==="
find "$BUILD/addons" -type f
if [ "$BUILD" != "$ROOT/build_cmake" ] && [ -d "$BUILD/addons" ]; then
  mkdir -p "$ROOT/build_cmake"
  rm -rf "$ROOT/build_cmake/addons"
  cp -a "$BUILD/addons" "$ROOT/build_cmake/"
  echo "==> Copied addons -> $ROOT/build_cmake/addons"
fi
