#!/usr/bin/env bash
# Arduino Ventuno Q (QCS8300) CPU/GPU performance governor toggle & thermal monitor.
# Usage:
#   sudo ./boost_ventunoq.sh on      # Lock CPU (2.36/2.11/1.96 GHz) & Adreno 623 (877 MHz)
#   sudo ./boost_ventunoq.sh off     # Restore default governors
#   ./boost_ventunoq.sh status       # Show clocks, governors, and temperatures
set -euo pipefail

cmd="${1:-status}"

summary_line() {
    local p0 p2 p4 gpu
    p0="$(cat /sys/devices/system/cpu/cpufreq/policy0/scaling_governor 2>/dev/null || echo '?')@$(awk '{printf "%.0f", $1/1000}' /sys/devices/system/cpu/cpufreq/policy0/scaling_cur_freq 2>/dev/null || echo '?')MHz"
    p2="$(cat /sys/devices/system/cpu/cpufreq/policy2/scaling_governor 2>/dev/null || echo '?')@$(awk '{printf "%.0f", $1/1000}' /sys/devices/system/cpu/cpufreq/policy2/scaling_cur_freq 2>/dev/null || echo '?')MHz"
    p4="$(cat /sys/devices/system/cpu/cpufreq/policy4/scaling_governor 2>/dev/null || echo '?')@$(awk '{printf "%.0f", $1/1000}' /sys/devices/system/cpu/cpufreq/policy4/scaling_cur_freq 2>/dev/null || echo '?')MHz"
    gpu="$(cat /sys/class/devfreq/3d00000.gpu/governor 2>/dev/null || echo '?')@$(awk '{printf "%.0f", $1/1000000}' /sys/class/devfreq/3d00000.gpu/cur_freq 2>/dev/null || echo '?')MHz"
    echo "CPU0-1=$p0 CPU2-3=$p2 CPU4-7=$p4 GPU=$gpu"
}

show_status() {
    echo "=== Ventuno Q CPU Clocks & Governors ==="
    for p in /sys/devices/system/cpu/cpufreq/policy*; do
        cpus=$(cat "$p/affected_cpus")
        gov=$(cat "$p/scaling_governor")
        cur=$(awk '{printf "%.0f", $1/1000}' "$p/scaling_cur_freq")
        max=$(awk '{printf "%.0f", $1/1000}' "$p/cpuinfo_max_freq")
        printf "  %-10s (CPU %-7s): %-12s %4s / %4s MHz\n" "$(basename "$p")" "$cpus" "$gov" "$cur" "$max"
    done
    echo "=== Adreno 623 GPU ==="
    local g="/sys/class/devfreq/3d00000.gpu"
    if [[ -d "$g" ]]; then
        gov=$(cat "$g/governor")
        cur=$(awk '{printf "%.0f", $1/1000000}' "$g/cur_freq")
        max=$(awk '{printf "%.0f", $1/1000000}' "$g/max_freq")
        printf "  3d00000.gpu          : %-16s %4s / %4s MHz\n" "$gov" "$cur" "$max"
    fi
    echo "=== Thermals ==="
    local count=0
    for z in /sys/class/thermal/thermal_zone*; do
        t=$(cat "$z/type" 2>/dev/null || continue)
        v=$(cat "$z/temp" 2>/dev/null || continue)
        case "$t" in
            *cpu*|*gpu*|*gpuss*|*cpuss*|*ddr*)
                printf "  %-24s: %.1f C\n" "$t" "$(awk -v v="$v" 'BEGIN{printf "%.1f", v/1000}')"
                count=$((count + 1))
                [[ $count -ge 10 ]] && break
                ;;
        esac
    done
}

case "$cmd" in
    on|ON)
        for p in /sys/devices/system/cpu/cpufreq/policy*; do
            echo performance > "$p/scaling_governor"
        done
        if [[ -w /sys/class/devfreq/3d00000.gpu/governor ]]; then
            echo performance > /sys/class/devfreq/3d00000.gpu/governor
        fi
        echo "[Ventuno Q Boost] ON  ($(summary_line))"
        ;;
    off|OFF)
        echo schedutil > /sys/devices/system/cpu/cpufreq/policy0/scaling_governor 2>/dev/null || true
        echo ondemand  > /sys/devices/system/cpu/cpufreq/policy2/scaling_governor 2>/dev/null || true
        echo schedutil > /sys/devices/system/cpu/cpufreq/policy4/scaling_governor 2>/dev/null || true
        echo simple_ondemand > /sys/class/devfreq/3d00000.gpu/governor 2>/dev/null || true
        echo "[Ventuno Q Boost] OFF ($(summary_line))"
        ;;
    summary)
        summary_line
        ;;
    status)
        show_status
        ;;
    *)
        echo "Usage: $0 [on|off|status|summary]"
        exit 1
        ;;
esac
