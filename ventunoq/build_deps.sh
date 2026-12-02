#!/usr/bin/env bash
# Build minimal dependencies not packaged (or too old) in Ubuntu 24.04 for ARMSX2 on Ventuno Q:
#   libbacktrace, PlutoVG, PlutoSVG, SDL3, and Qt 6.11.2 (minimal modules).
set -euo pipefail

INSTALLDIR="${1:-$HOME/armsx2-deps}"
WORKDIR="${DEPS_BUILD_DIR:-$HOME/.cache/armsx2-deps-build}"
NPROCS="$(nproc)"
mkdir -p "$INSTALLDIR" "$WORKDIR"
cd "$WORKDIR"

QT=6.11.2
LIBBACKTRACE=ad106d5fdd5d960bd33fae1c48a351af567fd075
SDL=SDL3-3.4.16
PLUTOVG=1.3.3
PLUTOSVG=0.0.8

export PKG_CONFIG_PATH="$INSTALLDIR/lib/pkgconfig:${PKG_CONFIG_PATH:-}"
export CFLAGS="-O2 -mcpu=cortex-a78"
export CXXFLAGS="-O2 -mcpu=cortex-a78"

cat > SHASUMS <<EOF
96e5c2d7f2c482a60d5804da48a2eb9a0db0719b2c65dcc169fbfdcf37f3a45d  libbacktrace-$LIBBACKTRACE.tar.gz
7322236cd12090c3eb40b9728be4d49c76f66ad17d04369584d4ecad5cf77c68  $SDL.tar.gz
2b0d17a6e016f47b86f9c00e2cb82600041b1ea1f7d2a00c2d46ae542cbfed3c  plutovg-$PLUTOVG.tar.gz
49d5cfe772d3aa10cd4879f2f6e189f5083c08e4c8ea01bf3d5b87c97dfca7d2  plutosvg-$PLUTOSVG.tar.gz
5b2e00eccaf5a4d8c14134ffa0ea8dfd0a35ae1ffc7f8d87fa4305a1ed23cf22  qtbase-everywhere-src-$QT.tar.xz
d594337feca84c26fb67fe87b85e6a5c12fda404b611d905f9d138210c311876  qtsvg-everywhere-src-$QT.tar.xz
cecd8900f34b6550076309bc94f62f828008b633a4239e0a08c86788f41001f8  qtimageformats-everywhere-src-$QT.tar.xz
8eb7615e39332a10f506e8dd70f02d5954bb5949ff54f6dcbf8bd6168222f9df  qtwayland-everywhere-src-$QT.tar.xz
9ea75af35c512f7e09e61c8c3af3997f13b4d43bb099cf43fcec470126b4041e  qttools-everywhere-src-$QT.tar.xz
EOF

download_if_missing() {
    local url="$1"
    local file="$2"
    if [[ ! -f "$file" ]]; then
        echo ">>> Downloading $file..."
        curl -fL --retry 3 -o "$file" "$url"
    fi
}

download_if_missing "https://github.com/ianlancetaylor/libbacktrace/archive/$LIBBACKTRACE/libbacktrace-$LIBBACKTRACE.tar.gz" "libbacktrace-$LIBBACKTRACE.tar.gz"
download_if_missing "https://libsdl.org/release/$SDL.tar.gz" "$SDL.tar.gz"
download_if_missing "https://github.com/sammycage/plutovg/archive/v$PLUTOVG/plutovg-$PLUTOVG.tar.gz" "plutovg-$PLUTOVG.tar.gz"
download_if_missing "https://github.com/sammycage/plutosvg/archive/v$PLUTOSVG/plutosvg-$PLUTOSVG.tar.gz" "plutosvg-$PLUTOSVG.tar.gz"
download_if_missing "https://download.qt.io/official_releases/qt/${QT%.*}/$QT/submodules/qtbase-everywhere-src-$QT.tar.xz" "qtbase-everywhere-src-$QT.tar.xz"
download_if_missing "https://download.qt.io/official_releases/qt/${QT%.*}/$QT/submodules/qtsvg-everywhere-src-$QT.tar.xz" "qtsvg-everywhere-src-$QT.tar.xz"
download_if_missing "https://download.qt.io/official_releases/qt/${QT%.*}/$QT/submodules/qtimageformats-everywhere-src-$QT.tar.xz" "qtimageformats-everywhere-src-$QT.tar.xz"
download_if_missing "https://download.qt.io/official_releases/qt/${QT%.*}/$QT/submodules/qtwayland-everywhere-src-$QT.tar.xz" "qtwayland-everywhere-src-$QT.tar.xz"
download_if_missing "https://download.qt.io/official_releases/qt/${QT%.*}/$QT/submodules/qttools-everywhere-src-$QT.tar.xz" "qttools-everywhere-src-$QT.tar.xz"

shasum -a 256 --check --strict SHASUMS

if [[ ! -f "$INSTALLDIR/lib/libbacktrace.a" ]]; then
    echo ">>> [1/9] Building libbacktrace..."
    rm -rf "libbacktrace-$LIBBACKTRACE"
    tar xf "libbacktrace-$LIBBACKTRACE.tar.gz"
    (cd "libbacktrace-$LIBBACKTRACE" && ./configure --prefix="$INSTALLDIR" --with-pic && make -j"$NPROCS" && make install)
    rm -rf "libbacktrace-$LIBBACKTRACE"
fi

if [[ ! -f "$INSTALLDIR/lib/libplutovg.so" ]]; then
    echo ">>> [2/9] Building PlutoVG..."
    rm -rf "plutovg-$PLUTOVG"
    tar xf "plutovg-$PLUTOVG.tar.gz"
    (cd "plutovg-$PLUTOVG" && cmake -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH="$INSTALLDIR" -DCMAKE_INSTALL_PREFIX="$INSTALLDIR" -DBUILD_SHARED_LIBS=ON -DPLUTOVG_BUILD_EXAMPLES=OFF && cmake --build build --parallel && ninja -C build install)
    rm -rf "plutovg-$PLUTOVG"
fi

if [[ ! -f "$INSTALLDIR/lib/libplutosvg.so" ]]; then
    echo ">>> [3/9] Building PlutoSVG..."
    rm -rf "plutosvg-$PLUTOSVG"
    tar xf "plutosvg-$PLUTOSVG.tar.gz"
    (cd "plutosvg-$PLUTOSVG" && cmake -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH="$INSTALLDIR" -DCMAKE_INSTALL_PREFIX="$INSTALLDIR" -DBUILD_SHARED_LIBS=ON -DPLUTOSVG_ENABLE_FREETYPE=OFF -DPLUTOSVG_BUILD_EXAMPLES=OFF && cmake --build build --parallel && ninja -C build install)
    rm -rf "plutosvg-$PLUTOSVG"
fi

if [[ ! -f "$INSTALLDIR/lib/libSDL3.so" ]]; then
    echo ">>> [4/9] Building SDL3..."
    rm -rf "$SDL"
    tar xf "$SDL.tar.gz"
    (cd "$SDL" && cmake -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DCMAKE_PREFIX_PATH="$INSTALLDIR" -DCMAKE_INSTALL_PREFIX="$INSTALLDIR" -DBUILD_SHARED_LIBS=ON -DSDL_SHARED=ON -DSDL_STATIC=OFF -DSDL_VIDEO=OFF -DSDL_POWER=OFF -DSDL_SENSOR=OFF -DSDL_DIALOG=OFF -DSDL_TRAY=OFF -DSDL_TEST_LIBRARY=OFF -DSDL_UNIX_CONSOLE_BUILD=ON && cmake --build build --parallel && ninja -C build install)
    rm -rf "$SDL"
fi

if [[ ! -f "$INSTALLDIR/bin/qt-configure-module" ]]; then
    echo ">>> [5/9] Building Qt Base $QT..."
    rm -rf "qtbase-everywhere-src-$QT"
    tar xf "qtbase-everywhere-src-$QT.tar.xz"
    (cd "qtbase-everywhere-src-$QT" && mkdir build && cd build && \
      ../configure -prefix "$INSTALLDIR" -release -dbus-linked -gui -widgets -fontconfig -qt-doubleconversion -ssl -openssl-runtime -opengl desktop -qpa xcb,wayland -xkbcommon -xcb -nomake examples -nomake tests -- \
      -DCMAKE_PREFIX_PATH="$INSTALLDIR" \
      -DFEATURE_dbus=ON -DFEATURE_icu=OFF -DFEATURE_printsupport=OFF -DFEATURE_sql=OFF \
      -DFEATURE_system_png=ON -DFEATURE_system_jpeg=ON -DFEATURE_system_zlib=ON \
      -DFEATURE_system_freetype=ON -DFEATURE_system_harfbuzz=ON -DFEATURE_gtk3=OFF && \
      cmake --build . --parallel && ninja install)
    rm -rf "qtbase-everywhere-src-$QT"
fi

if [[ ! -f "$INSTALLDIR/lib/libQt6Svg.so" ]]; then
    echo ">>> [6/9] Building Qt SVG $QT..."
    rm -rf "qtsvg-everywhere-src-$QT"
    tar xf "qtsvg-everywhere-src-$QT.tar.xz"
    (cd "qtsvg-everywhere-src-$QT" && mkdir build && cd build && \
      "$INSTALLDIR/bin/qt-configure-module" .. -- -DCMAKE_PREFIX_PATH="$INSTALLDIR" && \
      cmake --build . --parallel && ninja install)
    rm -rf "qtsvg-everywhere-src-$QT"
fi

if [[ ! -f "$INSTALLDIR/plugins/imageformats/libqwebp.so" ]]; then
    echo ">>> [7/9] Building Qt Image Formats $QT..."
    rm -rf "qtimageformats-everywhere-src-$QT"
    tar xf "qtimageformats-everywhere-src-$QT.tar.xz"
    (cd "qtimageformats-everywhere-src-$QT" && mkdir build && cd build && \
      "$INSTALLDIR/bin/qt-configure-module" .. -- -DCMAKE_PREFIX_PATH="$INSTALLDIR" -DFEATURE_system_webp=ON && \
      cmake --build . --parallel && ninja install)
    rm -rf "qtimageformats-everywhere-src-$QT"
fi

if [[ ! -f "$INSTALLDIR/lib/libQt6WaylandClient.so" ]]; then
    echo ">>> [8/9] Building Qt Wayland $QT..."
    rm -rf "qtwayland-everywhere-src-$QT"
    tar xf "qtwayland-everywhere-src-$QT.tar.xz"
    (cd "qtwayland-everywhere-src-$QT" && mkdir build && cd build && \
      "$INSTALLDIR/bin/qt-configure-module" .. -- -DCMAKE_PREFIX_PATH="$INSTALLDIR" && \
      cmake --build . --parallel && ninja install)
    rm -rf "qtwayland-everywhere-src-$QT"
fi

if [[ ! -f "$INSTALLDIR/lib/cmake/Qt6LinguistTools/Qt6LinguistToolsConfig.cmake" ]]; then
    echo ">>> [9/9] Building Qt Tools $QT..."
    rm -rf "qttools-everywhere-src-$QT"
    tar xf "qttools-everywhere-src-$QT.tar.xz"
    (cd "qttools-everywhere-src-$QT" && mkdir build && cd build && \
      "$INSTALLDIR/bin/qt-configure-module" .. -- -DCMAKE_PREFIX_PATH="$INSTALLDIR" \
      -DFEATURE_assistant=OFF -DFEATURE_clang=OFF -DFEATURE_designer=OFF -DFEATURE_kmap2qmap=OFF \
      -DFEATURE_pixeltool=OFF -DFEATURE_pkg_config=OFF -DFEATURE_qev=OFF \
      -DFEATURE_qtattributionsscanner=OFF -DFEATURE_qtdiag=OFF -DFEATURE_qtplugininfo=OFF && \
      cmake --build . --parallel && ninja install)
    rm -rf "qttools-everywhere-src-$QT"
fi

echo "=== ALL DEPS BUILT SUCCESSFULLY IN $INSTALLDIR ==="
