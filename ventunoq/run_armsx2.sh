#!/usr/bin/env bash
# Native Wayland + Adreno 623 Turnip launcher for ARMSX2 on Arduino Ventuno Q.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
BIN="${ARMSX2_BIN:-$REPO_ROOT/build-ventunoq/bin/armsx2-qt}"
DEPS_DIR="${DEPS_DIR:-$HOME/armsx2-deps}"

if [[ ! -x "$BIN" ]]; then
    echo "[ERROR] ARMSX2 binary not found at: $BIN" >&2
    echo "        Build it first with: $SCRIPT_DIR/build_ventunoq.sh" >&2
    exit 1
fi

export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-wayland}"
export QT_PLUGIN_PATH="$DEPS_DIR/plugins"
export MESA_SHADER_CACHE_MAX_SIZE="${MESA_SHADER_CACHE_MAX_SIZE:-2G}"

exec "$BIN" "$@"
