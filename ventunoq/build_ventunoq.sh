#!/usr/bin/env bash
# Configure and compile ARMSX2 natively for Arduino Ventuno Q (QCS8300 + Adreno 623 Turnip).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
DEPS_DIR="${DEPS_DIR:-$HOME/armsx2-deps}"
BUILD_DIR="${BUILD_DIR:-$REPO_ROOT/build-ventunoq}"
NPROCS="$(nproc)"

cd "$REPO_ROOT"

if [[ ! -d "$DEPS_DIR/lib" ]]; then
    echo "[ERROR] Dependencies not found in $DEPS_DIR. Run ./ventunoq/build_deps.sh first." >&2
    exit 1
fi

if [[ ! -f bin/resources/patches.zip ]]; then
    echo ">>> Downloading latest PS2 patches.zip..."
    curl -fL --retry 2 -o bin/resources/patches.zip \
        "https://github.com/isztldav/pcsx2_patches/releases/latest/download/patches.zip" || true
fi

SHADERC_ARGS=()
if [[ -f /usr/lib/aarch64-linux-gnu/libshaderc.so ]]; then
    SHADERC_ARGS+=("-DSHADERC_LIBRARY=/usr/lib/aarch64-linux-gnu/libshaderc.so")
fi

CCACHE_ARGS=()
if command -v ccache >/dev/null 2>&1; then
    CCACHE_ARGS+=("-DCMAKE_C_COMPILER_LAUNCHER=ccache" "-DCMAKE_CXX_COMPILER_LAUNCHER=ccache")
fi

VENTUNO_FLAGS="-mcpu=cortex-a78 -march=armv8.2-a+crypto+dotprod+fp16+rcpc+lse -O3"

cmake -B "$BUILD_DIR" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DVENTUNO_Q_NATIVE=ON \
    -DCMAKE_INTERPROCEDURAL_OPTIMIZATION=ON \
    -DCMAKE_PREFIX_PATH="$DEPS_DIR" \
    -DCMAKE_BUILD_RPATH="$DEPS_DIR/lib" \
    -DCMAKE_INSTALL_RPATH="$DEPS_DIR/lib" \
    -DCMAKE_C_COMPILER=clang \
    -DCMAKE_CXX_COMPILER=clang++ \
    -DCMAKE_C_FLAGS="$VENTUNO_FLAGS" \
    -DCMAKE_CXX_FLAGS="$VENTUNO_FLAGS" \
    -DCMAKE_EXE_LINKER_FLAGS_INIT="-fuse-ld=lld -Wl,-rpath,$DEPS_DIR/lib" \
    -DCMAKE_MODULE_LINKER_FLAGS_INIT="-fuse-ld=lld -Wl,-rpath,$DEPS_DIR/lib" \
    -DCMAKE_SHARED_LINKER_FLAGS_INIT="-fuse-ld=lld -Wl,-rpath,$DEPS_DIR/lib" \
    "${CCACHE_ARGS[@]}" \
    "${SHADERC_ARGS[@]}" \
    -DENABLE_TESTS=OFF \
    -DENABLE_RECOMPILER_TEST_HOOKS=OFF \
    -DENABLE_GS_DEBUG_LABELS=OFF \
    -DENABLE_QT_DEBUGGER=OFF \
    -DENABLE_MOBILE_GAMEDB_OVERLAY=ON \
    -DENABLE_SETCAP=OFF \
    -DUSE_VULKAN=ON \
    -DUSE_OPENGL=ON \
    -DX11_API=OFF \
    -DWAYLAND_API=ON \
    -DUSE_BACKTRACE=ON

ninja -C "$BUILD_DIR" -j"$NPROCS" all armsx2-driverdiag
echo "=== Ventuno Q ARMSX2 build complete: $BUILD_DIR/bin/armsx2-qt ==="
