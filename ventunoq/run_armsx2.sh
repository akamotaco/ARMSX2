#!/usr/bin/env bash
# Native Wayland + Adreno 623 Turnip launcher for ARMSX2 on Arduino Ventuno Q.
#
# Usage:
#   ./ventunoq/run_armsx2.sh [ARMSX2 args...]
#   ./ventunoq/run_armsx2.sh --boost [ARMSX2 args...]
#
# Options:
#   --boost   Lock CPU (2.36/2.11/1.96 GHz) & Adreno 623 GPU (877 MHz) to performance
#             governor via sudo/pkexec before launch, and automatically restore default
#             governors on exit. Recommended if frames stutter due to GPU clock drops.
#             All boost events are logged to ~/.config/ARMSX2/logs/ventunoq_boost.log.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
BIN="${ARMSX2_BIN:-$REPO_ROOT/build-ventunoq/bin/armsx2-qt}"
DEPS_DIR="${DEPS_DIR:-$HOME/armsx2-deps}"
BOOST_SCRIPT="$SCRIPT_DIR/boost_ventunoq.sh"
BOOST_LOG="${VENTUNOQ_BOOST_LOG:-$HOME/.config/ARMSX2/logs/ventunoq_boost.log}"

WANT_BOOST=0
BOOST_ACTIVE=0
BOOST_ELEVATOR=""
PASS_ARGS=()

for arg in "$@"; do
    case "$arg" in
        --boost)
            WANT_BOOST=1
            ;;
        --no-boost)
            WANT_BOOST=0
            ;;
        *)
            PASS_ARGS+=("$arg")
            ;;
    esac
done

if [[ ! -x "$BIN" ]]; then
    echo "[ERROR] ARMSX2 binary not found at: $BIN" >&2
    echo "        Build it first with: $SCRIPT_DIR/build_ventunoq.sh" >&2
    exit 1
fi

mkdir -p "$(dirname "$BOOST_LOG")"

log_boost() {
    local msg="[$(date '+%Y-%m-%d %H:%M:%S')] $*"
    echo "$msg" >&2
    echo "$msg" >> "$BOOST_LOG"
}

run_boost_cmd() {
    local action="$1"
    local out=""
    case "$BOOST_ELEVATOR" in
        direct) out="$("$BOOST_SCRIPT" "$action" 2>&1)" ;;
        sudo)   out="$(sudo "$BOOST_SCRIPT" "$action" 2>&1)" ;;
        pkexec) out="$(pkexec "$BOOST_SCRIPT" "$action" 2>&1)" ;;
        *)      return 1 ;;
    esac
    log_boost "$out"
}

enable_boost() {
    if [[ "$WANT_BOOST" -eq 0 ]]; then
        local cur
        cur="$("$BOOST_SCRIPT" summary 2>/dev/null || echo 'unknown')"
        log_boost "[Ventuno Q Boost] OFF ($cur). If frames stutter, re-run with --boost (requires sudo)."
        return 0
    fi

    if [[ -w /sys/class/devfreq/3d00000.gpu/governor ]]; then
        BOOST_ELEVATOR="direct"
    elif [[ -t 0 ]] && command -v sudo >/dev/null 2>&1; then
        BOOST_ELEVATOR="sudo"
        echo "[Ventuno Q Boost] Requesting sudo to lock CPU/GPU clocks (ARMSX2 itself runs as $USER)..." >&2
    elif command -v pkexec >/dev/null 2>&1; then
        BOOST_ELEVATOR="pkexec"
    elif command -v sudo >/dev/null 2>&1; then
        BOOST_ELEVATOR="sudo"
    fi

    if [[ -n "$BOOST_ELEVATOR" ]] && run_boost_cmd on; then
        BOOST_ACTIVE=1
    else
        log_boost "[Ventuno Q Boost] WARN: failed to enable performance boost; continuing with default governors."
    fi
}

restore_boost() {
    local rc=$?
    if [[ "$BOOST_ACTIVE" -eq 1 ]]; then
        BOOST_ACTIVE=0
        if run_boost_cmd off; then
            log_boost "[Ventuno Q Boost] Restored cleanly after ARMSX2 exit (code=$rc)."
        else
            log_boost "[Ventuno Q Boost] WARN: failed to restore default governors on exit (code=$rc). Run: sudo $BOOST_SCRIPT off"
        fi
    fi
}

trap restore_boost EXIT INT TERM

# Ensure no stale external Vulkan layers interfere
unset VK_INSTANCE_LAYERS || true
unset VK_LAYER_PATH || true

export QT_QPA_PLATFORM="${QT_QPA_PLATFORM:-wayland}"
export QT_PLUGIN_PATH="$DEPS_DIR/plugins"
export MESA_SHADER_CACHE_MAX_SIZE="${MESA_SHADER_CACHE_MAX_SIZE:-2G}"

enable_boost

"$BIN" "${PASS_ARGS[@]}"
