# ARMSX2 — Arduino Ventuno Q (QCS8300 + Adreno 623) Optimized Build

Native ARM64 build configuration, patches, and runtime scripts tailored specifically for the **Arduino Ventuno Q** board:

- **SoC**: Qualcomm QCS8300 (`qcom,monaco-monza` / `arduino,monza`)
- **CPU**: 8-core 3-cluster ARMv8.2-A (`2x Cortex-A78C @ 2.36 GHz` + `2x Cortex-A78C @ 2.11 GHz` + `4x Cortex-A55 @ 1.96 GHz`)
- **GPU**: Adreno 623 @ 877 MHz (Mesa Turnip Vulkan 1.3)
- **RAM / OS**: 16 GB RAM, Ubuntu 24.04 LTS (4 KB kernel pages, native Wayland)

## Ventuno Q Optimizations Included

1. **Adreno 623 GPU Profile & Declared Feedback Loop** (`pcsx2/GS/Renderers/Common/GSGPUProfileAdreno.cpp`, `GSGPUDriverProfile.cpp`):
   - Registers Adreno 623 (`0x06020300`) explicitly instead of falling back to the constrained low-RAM Adreno 6xx profile (`T(96, 8, 6)`).
   - Enables `prefer_new_textures = true`, `constrained = false`, and 160-entry target/texture pools to prevent unnecessary Vulkan render-pass restarts on Adreno TBDR.
   - Enables `PrefersDeclaredLoopWithBarriers` on Adreno 623 + Mesa Turnip 25.2.8 so self-read draws run in-pass with per-draw barriers instead of cloning render targets on GSB.
2. **Native Cortex-A78C ISA + Inline LSE + ThinLTO**:
   - Compiles with `-mcpu=cortex-a78 -march=armv8.2-a+crypto+dotprod+fp16+rcpc+lse -O3` and Clang 18 + LLD ThinLTO.
   - Emits inline LSE atomics (`casal`, `ldaddal`), FP16, DotProd, and LRCPC (all supported across every core on QCS8300), replacing the generic ARMv8.0-A `-moutline-atomics` AppImage baseline.
3. **Compile-Time 4 KB Page & 64 B Cache-Line Constants** (`-DVENTUNO_Q_NATIVE=ON`):
   - Constant-folds `__pagesize` (`0x1000`), `__pagemask`, `__pageshift`, and `__cachelinesize` (`64`) on Ventuno Q's 4 KB kernel.
4. **Native Wayland & Lean Release Configuration**:
   - Pure Wayland build (`-DX11_API=OFF -DWAYLAND_API=ON`, `VK_PRESENT_MODE_MAILBOX_KHR`), `ENABLE_GS_DEBUG_LABELS=OFF`, `ENABLE_RECOMPILER_TEST_HOOKS=OFF`, and `ENABLE_MOBILE_GAMEDB_OVERLAY=ON`.
5. **3-Cluster Core Pinning, Pipelined GS Split & Clock Control**:
   - Uses kernel `cpu_capacity` (`CPU 2–3: 1024`, `CPU 0–1: 915`, `CPU 4–7: 446`) and unified L3 cache (`CPU 0–3`) to place **EE on CPU 2 (2.36 GHz)**, **GS Back (GSB) on CPU 3 (2.36 GHz)**, **GS Front on CPU 0 (2.11 GHz)**, **VU1 (MTVU) on CPU 1 (2.11 GHz)**, and **IOP/background tasks on A55 (CPU 4–7)**.
   - Updates `IopThread::GsSplitFits` so Ventuno Q's 4 Cortex-A78C cores + 4 A55 cores allow pipelined GS multi-threading (`GSBackThreadMode = 1`).
   - Includes `boost_ventunoq.sh` for optional `performance` governor lock on CPU (2.36 GHz) and Adreno 623 GPU (877 MHz).

## Quick Build Guide (Ubuntu 24.04 on Ventuno Q)

### 1. Install system build packages
> Note: `libasound2-dev` is intentionally omitted because Ventuno Q ships an Arduino backported `libasound2t64` (`1.2.16.1`). Audio runs natively via PipeWire / PulseAudio (`cubeb`).

```bash
sudo apt update && sudo apt install -y \
  ccache clang lld llvm ninja-build pkg-config extra-cmake-modules patchelf \
  libaio-dev libcurl4-openssl-dev libdbus-1-dev libdecor-0-dev \
  libegl-dev libevdev-dev libfontconfig-dev libfreetype-dev libgudev-1.0-dev \
  libharfbuzz-dev libinput-dev libjpeg-dev liblz4-dev libopengl-dev libopus-dev \
  libpcap-dev libpipewire-0.3-dev libpng-dev libpulse-dev libshaderc-dev \
  libssl-dev libudev-dev libva-dev libvulkan-dev libwayland-dev libwebp-dev \
  libx11-dev libx11-xcb-dev libx264-dev libxcb1-dev libxcb-composite0-dev \
  libxcb-cursor-dev libxcb-damage0-dev libxcb-glx0-dev libxcb-icccm4-dev \
  libxcb-image0-dev libxcb-keysyms1-dev libxcb-present-dev libxcb-randr0-dev \
  libxcb-render0-dev libxcb-render-util0-dev libxcb-shape0-dev libxcb-shm0-dev \
  libxcb-sync-dev libxcb-util-dev libxcb-xfixes0-dev libxcb-xinput-dev \
  libxcb-xkb-dev libxext-dev libxkbcommon-x11-dev libxrandr-dev libzstd-dev \
  zlib1g-dev vulkan-tools
```

### 2. Build minimal dependencies (SDL3, PlutoVG/SVG, libbacktrace, Qt 6.11.2)
```bash
./ventunoq/build_deps.sh
```
Installs into `$HOME/armsx2-deps` by default (override with `./ventunoq/build_deps.sh /custom/path`).

### 3. Build ARMSX2 natively for Ventuno Q
Standard ThinLTO build:
```bash
./ventunoq/build_ventunoq.sh
```
Outputs `build-ventunoq/bin/armsx2-qt` and `build-ventunoq/bin/armsx2-driverdiag`.

Optional **PGO + ThinLTO** build (for maximum Cortex-A78C instruction cache & branch optimization across all PS2 games):
```bash
# Stage 1: build instrumented binary
./ventunoq/build_ventunoq.sh --pgo-gen

# Collect profile by playing 1–3 minutes of representative PS2 gameplay, then exit cleanly:
LLVM_PROFILE_FILE="$PWD/pgo-profiles/ventunoq_%p_%m.profraw" \
  ARMSX2_BIN="$PWD/build-pgo-gen/bin/armsx2-qt" \
  ./ventunoq/run_armsx2.sh /path/to/game.chd

# Merge profile and build Stage 2 (PGO + ThinLTO):
llvm-profdata merge -output=pgo-profiles/ventunoq.profdata pgo-profiles/*.profraw
./ventunoq/build_ventunoq.sh --pgo-use=pgo-profiles/ventunoq.profdata
```

### 4. Run & Optional Auto-Boost
```bash
./ventunoq/run_armsx2.sh                           # Open ARMSX2 GUI (default governors)
./ventunoq/run_armsx2.sh /path/to/game.chd         # Launch a game directly
./ventunoq/run_armsx2.sh --boost /path/to/game.chd # Auto-boost ON -> OFF on exit (uses sudo)
./ventunoq/run_armsx2.sh --boost -fullscreen /path/to/game.chd
```

> **Tip (if frames stutter):** Ventuno Q's default Adreno 623 `simple_ondemand` governor frequently drops between `877 MHz` and `479 MHz`. Passing `--boost` prompts for `sudo` (or `pkexec` in GUI) to lock CPU (`2.36/2.11/1.96 GHz`) + GPU (`877 MHz`) before launch, runs ARMSX2 itself as your normal user, automatically restores default governors on exit, and logs all state changes to `~/.config/ARMSX2/logs/ventunoq_boost.log`.

Manual boost / thermal status check:
```bash
sudo ./ventunoq/boost_ventunoq.sh on
sudo ./ventunoq/boost_ventunoq.sh off
./ventunoq/boost_ventunoq.sh status
```

Recommended `~/.config/ARMSX2/inis/PCSX2.ini` settings for Ventuno Q:
```ini
[EmuCore]
EnableThreadPinning = true

[EmuCore/GS]
Renderer = 14
GSBackThreadMode = 1
HWDownloadMode = 2
accurate_blending_unit = 0
TexturePreloading = 2
VsyncQueueSize = 2

[EmuCore/Speedhacks]
vuThread = true
vu1Instant = true
IntcStat = true
WaitLoop = true
iopThread = true

[SPU2/Output]
Backend = SDL
BufferMS = 60
OutputLatencyMS = 30
StretchUseQuickSeek = true
```

## License

This repository is a fork of [ARMSX2](https://github.com/ARMSX2/ARMSX2) and remains licensed under **GPL-3.0-or-later** (see `COPYING.GPLv3`). No BIOS or game ROM files are included.
