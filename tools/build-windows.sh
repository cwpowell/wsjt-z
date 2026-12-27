#!/usr/bin/env bash
#
# Build the Windows installer of this WSJT-Z, on Ubuntu 24.04.
#
#   bash tools/build-windows.sh            everything
#   bash tools/build-windows.sh deps       only the libraries, which are slow
#
# The libraries are built from Ubuntu's own sources with its Windows compiler,
# so there is nothing to choose or keep up to date by hand. Hamlib is its
# official Windows package. Everything is kept in ./build-windows, and a second
# run continues from there.
#
# Left out: OmniRig (building it needs a Windows with OmniRig installed) and
# MAP65. Hamlib, TCI and the direct K4 connection are in.
#
# Settings, all optional:
#   JOBS=4          parallel compile jobs (default: all cores)
#   OUT=dir         where to put the installer (default: build-windows)

set -euo pipefail

HAMLIB=4.7.2
HAMLIB_SHA256=8553bc6c5c6032e8debf99c017e98f58fed7e07e7c25d04815dc3e8bbe3304c7
H=x86_64-w64-mingw32
SRC="$(cd "$(dirname "$0")/.." && pwd)"
W="$SRC/build-windows"
P="$W/prefix"
B="$W/libs"
OUT="${OUT:-$W}"
JOBS="${JOBS:-$(nproc)}"

say () { printf '\n==> %s\n' "$*"; }
die () { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

for tool in $H-gcc-posix $H-gfortran-posix dpkg-source cmake ninja tclsh makensis lrelease b2; do
  command -v "$tool" >/dev/null || die "$tool is missing. See the packages in .github/workflows/release.yml"
done
mkdir -p "$P" "$B" "$OUT"
export CC=$H-gcc-posix CXX=$H-g++-posix FC=$H-gfortran-posix

# library NAME UBUNTU-SOURCE BUILD-FUNCTION: once only, in its own directory
library () {
  local name="$1" source="$2" log="$B/$1.log"
  if [ -e "$B/$name.done" ]; then return; fi
  say "Building $name"
  rm -rf "${B:?}/$name"
  mkdir -p "$B/$name"
  ( cd "$B/$name" && apt-get source --download-only "$source" >/dev/null &&
    dpkg-source --no-check -x ./*.dsc src >/dev/null ) >"$log" 2>&1 || { tail -20 "$log"; die "No source of $name"; }
  # in the background, because bash ignores "set -e" inside a condition
  ( set -e; cd "$B/$name/src"; "$3" ) >>"$log" 2>&1 &
  if ! wait $!; then
    grep -nE 'error|Error' "$log" | tail -20
    tail -20 "$log"
    die "$name did not build. See $log"
  fi
  # the sources are big, and only the result is needed
  rm -rf "${B:?}/$name"
  touch "$B/$name.done"
}
autotools () {
  [ -x configure ] || autoreconf -fi
  ./configure --host=$H --prefix="$P" --enable-shared --disable-static "$@"
  make -j"$JOBS"
  make install
}
build_fftw ()   { autotools --enable-float --enable-sse2 --enable-threads --with-combined-threads --with-our-malloc --disable-doc; }
build_usb ()    { autotools; }
build_opus ()   { autotools --disable-doc --disable-extra-programs; }
build_openssl () {
  # Ubuntu patches it for Linux only: no-asm avoids its assembler code, and
  # Windows has no secure_getenv
  env -u CC -u CXX ./Configure mingw64 shared no-tests no-asm \
    -Dsecure_getenv=getenv --cross-compile-prefix=$H- --prefix="$P" --libdir=lib
  make -j"$JOBS" build_sw
  make install_sw
}
build_sqlite () {       # Ubuntu's Qt sources come without it
  env -u CC -u CXX ./configure --disable-tcl --disable-readline
  make sqlite3.c
  $CC -O2 -shared -DSQLITE_ENABLE_COLUMN_METADATA -o "$P/bin/sqlite3.dll" sqlite3.c \
    -Wl,--out-implib,"$P/lib/libsqlite3.dll.a"
  cp sqlite3.h "$P/include/"
}
build_boost () {
  echo "using gcc : mingw : $H-g++-posix ;" >user-config.jam
  b2 -j"$JOBS" -d1 --user-config=user-config.jam toolset=gcc-mingw target-os=windows \
    threadapi=win32 address-model=64 architecture=x86 abi=ms binary-format=pe \
    variant=release link=shared threading=multi --layout=system --with-log \
    --with-thread --with-filesystem --with-regex --with-chrono --with-atomic \
    --with-date_time --prefix="$P" install
}
build_qtbase () {
  # two header files that Ubuntu leaves out
  mkdir -p src/3rdparty/wintab
  ( cd src/3rdparty/wintab
    for f in wintab.h pktdef.h; do
      curl -fsSLO --retry 3 "https://raw.githubusercontent.com/qt/qtbase/v5.15.2/src/3rdparty/wintab/$f"
    done
    printf '%s  %s\n' 27a8d66f8c9db27e7de52b233e3d13ee5b8cf92bed800f21491fdd229a31c0da wintab.h \
      11f53ac5568c0efcf06e1aaa18e9ac16cfe1b51060d063762c8ba809bbb894df pktdef.h | sha256sum -c - )
  mkdir ../build
  cd ../build
  env -u CC -u CXX OPENSSL_LIBS="-lssl -lcrypto" ../src/configure -opensource -confirm-license \
    -release -shared -xplatform win32-g++ -device-option CROSS_COMPILE=$H- \
    -prefix "$P/qt" -nomake examples -nomake tests -opengl desktop \
    -openssl-linked -I "$P/include" -L "$P/lib" -qt-zlib -qt-pcre -qt-libpng \
    -qt-libjpeg -qt-freetype -qt-harfbuzz -system-sqlite -no-icu -no-pch \
    -no-sql-odbc -no-dbus
  make -j"$JOBS"
  make install
}
qt_module () {
  "$P/qt/bin/qmake"
  make -j"$JOBS"
  make install
}

library fftw fftw3 build_fftw
library usb libusb-1.0 build_usb
library opus opus build_opus
library openssl openssl build_openssl
library sqlite sqlite3 build_sqlite
library boost boost1.83 build_boost
library qtbase qtbase-opensource-src build_qtbase
library qtmultimedia qtmultimedia-opensource-src qt_module
library qtserialport qtserialport-opensource-src qt_module
library qtwebsockets qtwebsockets-opensource-src qt_module

HL="$W/hamlib-w64-$HAMLIB"
if [ ! -d "$HL" ]; then
  say "Getting Hamlib $HAMLIB"
  curl -fsSL --retry 3 -o "$W/hamlib.zip" \
    "https://github.com/Hamlib/Hamlib/releases/download/$HAMLIB/hamlib-w64-$HAMLIB.zip"
  echo "$HAMLIB_SHA256  $W/hamlib.zip" | sha256sum -c -
  unzip -q "$W/hamlib.zip" -d "$W"
fi
if [ "${1:-}" = deps ]; then say "Libraries are ready"; exit; fi

BUILD="$W/build"
say "Configuring WSJT-Z"
cat >"$W/toolchain.cmake" <<EOF
set (CMAKE_SYSTEM_NAME Windows)
set (CMAKE_SYSTEM_PROCESSOR x86_64)
set (CMAKE_C_COMPILER $H-gcc-posix)
set (CMAKE_CXX_COMPILER $H-g++-posix)
set (CMAKE_Fortran_COMPILER $H-gfortran-posix)
set (CMAKE_RC_COMPILER $H-windres)
set (CMAKE_FIND_ROOT_PATH "$P/qt" "$P" "$HL" /usr/$H)
set (CMAKE_FIND_ROOT_PATH_MODE_PROGRAM NEVER)
set (CMAKE_FIND_ROOT_PATH_MODE_LIBRARY ONLY)
set (CMAKE_FIND_ROOT_PATH_MODE_INCLUDE ONLY)
set (CMAKE_FIND_ROOT_PATH_MODE_PACKAGE ONLY)
EOF
unset CC CXX FC
# the translation tools are Ubuntu's: they run here, not on Windows
PKG_CONFIG_LIBDIR="$P/lib/pkgconfig" cmake -S "$SRC" -B "$BUILD" -G Ninja \
  -DCMAKE_TOOLCHAIN_FILE="$W/toolchain.cmake" -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_INSTALL_PREFIX="$W/app" -DWSJT_OMNIRIG=OFF -DWSJT_MAP65=OFF \
  -DWSJT_SKIP_MANPAGES=ON -DWSJT_GENERATE_DOCS=OFF \
  -DQt5LinguistTools_DIR="/usr/lib/$(gcc -print-multiarch)/cmake/Qt5LinguistTools" \
  -DHamlib_INCLUDE_DIR="$HL/include" -DHamlib_LIBRARY="$HL/lib/gcc/libhamlib.dll.a" \
  -DRIGCTL_EXE="$HL/bin/rigctl.exe" -DRIGCTLD_EXE="$HL/bin/rigctld.exe" \
  -DRIGCTLCOM_EXE="$HL/bin/rigctlcom.exe"

say "Building WSJT-Z"
cmake --build "$BUILD" -j "$JOBS"

say "Assembling"
rm -rf "$W/app"
cmake --install "$BUILD"
cp "$P/bin/libopus-0.dll" "$W/app/bin/"       # loaded at run time: K4 EM2 and EM3

# Bring in every library that something in the app needs. What isn't found has
# to be a part of Windows, which the compiler then has an import library for.
gcc_dir="$(dirname "$($H-gcc-posix -print-file-name=libgcc_s_seh-1.dll)")"
sources=("$P/qt/bin" "$P/bin" "$P/lib" "$HL/bin" "$gcc_dir" "/usr/$H/lib")
added=1
while [ "$added" = 1 ]; do
  added=0
  while IFS= read -r dll; do
    if [ -e "$W/app/bin/$dll" ]; then continue; fi
    for d in "${sources[@]}"; do
      if [ -f "$d/$dll" ]; then cp -L "$d/$dll" "$W/app/bin/"; added=1; continue 2; fi
    done
    name="$(echo "${dll%.*}" | tr '[:upper:]' '[:lower:]')"
    case "$name" in api-ms-win-*) continue ;; esac
    [ -e "/usr/$H/lib/lib$name.a" ] || die "Nothing provides $dll"
  done < <(find "$W/app" \( -name '*.exe' -o -name '*.dll' \) -exec $H-objdump -p {} + |
           sed -n 's/^\s*DLL Name: //p' | sort -u)
done
find "$W/app" -name '*.exe' -exec $H-strip {} +
cp "$SRC/COPYING" "$SRC/docs/QUICKSTART.md" "$W/app/"
echo "    $(find "$W/app" -type f | wc -l) files, $(du -sh "$W/app" | cut -f1)"

say "Making the installer"
VERSION="$(sed -n 's/^set (VERSION_Z "\(.*\)")$/\1/p' "$SRC/CMakeLists.txt")"
makensis -V2 -DAPP="$W/app" -DICON="$SRC/icons/windows-icons/wsjtx.ico" \
  -DVERSION="${VERSION:-beta}" -DOUT="$OUT/wsjtz-k4-windows-x64.exe" \
  "$SRC/tools/windows-installer.nsi"
say "Done: $OUT/wsjtz-k4-windows-x64.exe"
