#!/usr/bin/env bash
# Configure and compile ARMSX2 natively for Arduino Ventuno Q (QCS8300 + Adreno 623 Turnip).
#
# Usage:
#   ./ventunoq/build_ventunoq.sh                         # Standard ThinLTO native release build
#   ./ventunoq/build_ventunoq.sh --pgo-gen               # PGO Stage 1: instrumented build (build-pgo-gen)
#   ./ventunoq/build_ventunoq.sh --pgo-use=PATH.profdata # PGO Stage 2: PGO + ThinLTO release build
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
DEPS_DIR="${DEPS_DIR:-$HOME/armsx2-deps}"
NPROCS="$(nproc)"

PGO_MODE="off"
PGO_PROFDATA=""

for arg in "$@"; do
    case "$arg" in
        --pgo-gen)
            PGO_MODE="gen"
            ;;
        --pgo-use=*)
            PGO_MODE="use"
            PGO_PROFDATA="${arg#*=}"
            ;;
        --help|-h)
            echo "Usage: $0 [--pgo-gen | --pgo-use=/path/to/ventunoq.profdata]"
            exit 0
            ;;
        *)
            echo "[ERROR] Unknown argument: $arg" >&2
            exit 1
            ;;
    esac
done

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
EXTRA_LD_FLAGS=""
IPO_FLAG="ON"
TARGETS=(all armsx2-driverdiag)

if [[ "$PGO_MODE" == "gen" ]]; then
    BUILD_DIR="${BUILD_DIR:-$REPO_ROOT/build-pgo-gen}"
    PROF_DIR="$REPO_ROOT/pgo-profiles"
    mkdir -p "$PROF_DIR"
    VENTUNO_FLAGS="$VENTUNO_FLAGS -fprofile-generate=$PROF_DIR"
    EXTRA_LD_FLAGS="-fprofile-generate=$PROF_DIR"
    IPO_FLAG="OFF"
    TARGETS=(pcsx2-qt)
    echo ">>> PGO Stage 1 (Generate) -> $BUILD_DIR (profiles -> $PROF_DIR)"
elif [[ "$PGO_MODE" == "use" ]]; then
    PGO_PROFDATA="$(realpath "$PGO_PROFDATA")"
    if [[ ! -f "$PGO_PROFDATA" ]]; then
        echo "[ERROR] Profile data file not found: $PGO_PROFDATA" >&2
        exit 1
    fi
    BUILD_DIR="${BUILD_DIR:-$REPO_ROOT/build-ventunoq}"
    VENTUNO_FLAGS="$VENTUNO_FLAGS -fprofile-use=$PGO_PROFDATA -Wno-profile-instr-out-of-date -Wno-profile-instr-unprofiled"
    echo ">>> PGO Stage 2 (Optimize + ThinLTO) -> $BUILD_DIR (profile: $PGO_PROFDATA)"
else
    BUILD_DIR="${BUILD_DIR:-$REPO_ROOT/build-ventunoq}"
fi

cmake -B "$BUILD_DIR" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DVENTUNO_Q_NATIVE=ON \
    -DCMAKE_INTERPROCEDURAL_OPTIMIZATION="$IPO_FLAG" \
    -DCMAKE_PREFIX_PATH="$DEPS_DIR" \
    -DCMAKE_BUILD_RPATH="$DEPS_DIR/lib" \
    -DCMAKE_INSTALL_RPATH="$DEPS_DIR/lib" \
    -DCMAKE_C_COMPILER=clang \
    -DCMAKE_CXX_COMPILER=clang++ \
    -DCMAKE_C_FLAGS="$VENTUNO_FLAGS" \
    -DCMAKE_CXX_FLAGS="$VENTUNO_FLAGS" \
    -DCMAKE_EXE_LINKER_FLAGS_INIT="-fuse-ld=lld $EXTRA_LD_FLAGS -Wl,-rpath,$DEPS_DIR/lib" \
    -DCMAKE_MODULE_LINKER_FLAGS_INIT="-fuse-ld=lld $EXTRA_LD_FLAGS -Wl,-rpath,$DEPS_DIR/lib" \
    -DCMAKE_SHARED_LINKER_FLAGS_INIT="-fuse-ld=lld $EXTRA_LD_FLAGS -Wl,-rpath,$DEPS_DIR/lib" \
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

ninja -C "$BUILD_DIR" -j"$NPROCS" "${TARGETS[@]}"
echo "=== Ventuno Q ARMSX2 build complete: $BUILD_DIR/bin/armsx2-qt ==="
