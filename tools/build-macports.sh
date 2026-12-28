#!/bin/bash
#
# Build WSJT-Z with a direct Elecraft K4 connection, using MacPorts.
#
#   1. Put this script and wsjtz-k4-direct.patch in the same folder.
#   2. bash build-wsjtz-k4-macports.sh
#
# In a copy of the source that already has the K4 connection, run
# "bash tools/build-macports.sh" instead: no patch is needed, and it works in
# ./build-macports at the top of the source.
#
# Otherwise it works in ./wsjtz-k4 beside the script. It never installs or uses
# Homebrew, and it does not touch any WSJT-Z you already have.
#
# Options (environment variables):
#   GCC_VERSION=14          MacPorts GCC version that supplies gfortran
#   SKIP_PORTS=1            don't run "sudo port install"
#   JOBS=4                  parallel compile jobs (default: all cores)
#   DMG=file.dmg            also pack the app in a disk image

set -euo pipefail

MP="${MACPORTS_PREFIX:-/opt/local}"
GCC_VERSION="${GCC_VERSION:-14}"
WSJTZ_REPO="https://github.com/sq9fve/wsjt-z.git"
WSJTZ_COMMIT="250aadecd611a09c715adee6e84a4d23e6ad85e6"          # WSJT-Z 2.0.23

HERE="$(cd "$(dirname "$0")" && pwd)"
PATCH="$HERE/wsjtz-k4-direct.patch"
WORK="$HERE/wsjtz-k4"
SRC="$WORK/src"
BUILD="$WORK/build"
IN_TREE=""
if [ -f "$HERE/../Transceiver/K4RemoteTransceiver.cpp" ]; then
  IN_TREE=1
  SRC="$(cd "$HERE/.." && pwd)"
  WORK="$SRC/build-macports"
  BUILD="$WORK/build"
fi
STAGE="$WORK/app"
APP="$STAGE/wsjtz.app"
LOG="$WORK/build.log"

say ()  { printf '\n==> %s\n' "$*"; }
die ()  { printf '\nERROR: %s\n' "$*" >&2; exit 1; }

[ "$(uname -s)" = Darwin ] || die "This script is for macOS."
[ -n "$IN_TREE" ] || [ -f "$PATCH" ] || die "wsjtz-k4-direct.patch must be in the same folder as this script."
[ -x "$MP/bin/port" ] || die "MacPorts was not found at $MP."
xcode-select -p >/dev/null 2>&1 || die "Install Apple's command line tools first: xcode-select --install"
case "$WORK" in *' '*) die "Move this folder to a path without spaces: $HERE" ;; esac

# MacPorts and Apple tools only, so that a Homebrew install can't be picked up
export PATH="$MP/bin:$MP/sbin:/usr/bin:/bin:/usr/sbin:/sbin"
export PKG_CONFIG_PATH="$MP/lib/pkgconfig"
unset CPATH LIBRARY_PATH CFLAGS CXXFLAGS LDFLAGS || true

PORTS="cmake ninja pkgconfig gcc${GCC_VERSION} boost fftw-3 fftw-3-single \
hamlib libusb libopus qt5-qtbase qt5-qtmultimedia qt5-qtserialport \
qt5-qtwebsockets qt5-sqlite-plugin"

if [ -z "${SKIP_PORTS:-}" ]; then
  say "Installing MacPorts packages (asks for your password)"
  echo "    $PORTS"
  # shellcheck disable=SC2086
  sudo "$MP/bin/port" -N install $PORTS
fi

GFORTRAN="$MP/bin/gfortran-mp-$GCC_VERSION"
QT="$MP/libexec/qt5"
[ -x "$GFORTRAN" ] || die "$GFORTRAN not found. Is the gcc$GCC_VERSION port active?"
[ -f "$QT/lib/cmake/Qt5/Qt5Config.cmake" ] || die "MacPorts Qt 5 not found under $QT."
[ -f "$QT/plugins/sqldrivers/libqsqlite.dylib" ] || die "The qt5-sqlite-plugin port is missing."
BOOST_DIR=""
for d in "$MP"/lib/cmake/Boost-*; do
  if [ -f "$d/BoostConfig.cmake" ]; then BOOST_DIR="$d"; fi
done
[ -n "$BOOST_DIR" ] || die "The MacPorts boost port is missing or inactive."

mkdir -p "$WORK"

# The Qt translation tools come in the qt5-qttools port. Another program in
# that port needs all of clang-19, which takes hours to compile whenever
# MacPorts has no ready-made copy for this Mac. So unless the port is already
# installed, take just these tools from MacPorts' own ready-made package.
LINGUIST="$QT/lib/cmake/Qt5LinguistTools"
get_linguist () {
  local ver rev arch url dir="$WORK/qttools" tool macros
  ver="$("$MP/bin/port" -q info --version qt5-qttools | sed 's/^version: *//')"
  rev="$("$MP/bin/port" -q info --revision qt5-qttools | sed 's/^revision: *//')"
  arch="$(uname -m)"
  url="https://packages.macports.org/qt5-qttools/qt5-qttools-${ver}_${rev}.darwin_$(uname -r | cut -d. -f1).$arch.tbz2"
  echo "    $url"
  rm -rf "$dir"
  mkdir -p "$dir/files" "$dir/cmake"
  curl -fsSL --retry 3 -o "$dir/qttools.tbz2" "$url" || return 1
  tar -xjf "$dir/qttools.tbz2" -C "$dir/files" || return 1
  macros="$(find "$dir/files" -name Qt5LinguistToolsMacros.cmake -type f | head -1)"
  [ -n "$macros" ] || return 1
  {
    for tool in lrelease lupdate lconvert; do
      tool="$(find "$dir/files" -path "*/bin/$tool" -type f | head -1)"
      [ -x "$tool" ] || return 1
      echo "if (NOT TARGET Qt5::${tool##*/})"
      echo "  add_executable (Qt5::${tool##*/} IMPORTED)"
      echo "  set_target_properties (Qt5::${tool##*/} PROPERTIES IMPORTED_LOCATION \"$tool\")"
      echo "endif ()"
    done
    echo 'set (Qt5_LRELEASE_EXECUTABLE Qt5::lrelease)'
    echo 'set (Qt5_LUPDATE_EXECUTABLE Qt5::lupdate)'
    echo "include (\"$macros\")"
  } >"$dir/cmake/Qt5LinguistToolsConfig.cmake"
  printf 'set (PACKAGE_VERSION "%s")\nset (PACKAGE_VERSION_COMPATIBLE TRUE)\nset (PACKAGE_VERSION_EXACT TRUE)\n' \
    "$ver" >"$dir/cmake/Qt5LinguistToolsConfigVersion.cmake"
  "$(find "$dir/files" -path '*/bin/lrelease' -type f | head -1)" -version || return 1
  LINGUIST="$dir/cmake"
}
if [ ! -f "$LINGUIST/Qt5LinguistToolsConfig.cmake" ]; then
  say "Getting the Qt translation tools"
  if ! get_linguist; then
    [ -z "${CI:-}" ] || die "No ready-made qt5-qttools for this macOS version."
    say "No ready-made copy: installing the qt5-qttools port, which can take hours"
    sudo "$MP/bin/port" -N install qt5-qttools
  fi
fi
if [ -n "$IN_TREE" ]; then
  say "Using the source in $SRC"
else
  STAMP="$WORK/patch.sha256"
  NEW_SUM="$(shasum -a 256 "$PATCH" | cut -d' ' -f1)"
  if [ ! -d "$SRC/.git" ]; then
    say "Downloading WSJT-Z 2.0.23"
    rm -rf "$WORK/src.partial"
    git init -q "$WORK/src.partial"
    git -C "$WORK/src.partial" config core.autocrlf false
    git -C "$WORK/src.partial" remote add origin "$WSJTZ_REPO"
    git -C "$WORK/src.partial" fetch -q --depth 1 origin "$WSJTZ_COMMIT"
    git -C "$WORK/src.partial" checkout -q FETCH_HEAD
    mv "$WORK/src.partial" "$SRC"
    rm -f "$STAMP"
  fi
  if [ "$(cat "$STAMP" 2>/dev/null || true)" != "$NEW_SUM" ]; then
    # new or changed patch: go back to the original source, keeping a copy of
    # what was there, then apply it
    git -C "$SRC" add -A
    git -C "$SRC" diff --cached --binary HEAD >"$WORK/previous-changes.patch"
    git -C "$SRC" reset -q --hard HEAD
    say "Applying the K4 patch"
    git -C "$SRC" apply --whitespace=nowarn "$PATCH" || die "The patch did not apply."
    echo "$NEW_SUM" >"$STAMP"
  else
    say "Using the patched source already in $SRC"
  fi
fi

say "Configuring"
# build for the macOS you are on, as the MacPorts libraries are
TARGET="$(sw_vers -productVersion | cut -d. -f1).0"
# an earlier build remembers the app by its old name
if grep -qs 'wsjtx\.app' "$BUILD/CMakeCache.txt"; then rm "$BUILD/CMakeCache.txt"; fi
cmake -S "$SRC" -B "$BUILD" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DCMAKE_OSX_ARCHITECTURES="$(uname -m)" \
  -DCMAKE_OSX_DEPLOYMENT_TARGET="$TARGET" \
  -DCMAKE_C_COMPILER=/usr/bin/clang \
  -DCMAKE_CXX_COMPILER=/usr/bin/clang++ \
  -DCMAKE_Fortran_COMPILER="$GFORTRAN" \
  -DCMAKE_PREFIX_PATH="$QT;$MP" \
  -DCMAKE_IGNORE_PREFIX_PATH="/opt/homebrew;/usr/local" \
  -DQt5_DIR="$QT/lib/cmake/Qt5" \
  -DQt5LinguistTools_DIR="$LINGUIST" \
  -DBoost_DIR="$BOOST_DIR" \
  -DWSJT_SKIP_MANPAGES=ON \
  -DWSJT_GENERATE_DOCS=OFF \
  -DCMAKE_INSTALL_PREFIX="$STAGE" 2>&1 | tee "$LOG"

say "Building (log: $LOG)"
cmake --build "$BUILD" -j "${JOBS:-$(sysctl -n hw.ncpu)}" 2>&1 | tee -a "$LOG"

say "Assembling the app"
rm -rf "$APP" "$STAGE/wsjtx.app"    # the second is its name in earlier builds
if ! cmake --install "$BUILD" 2>&1 | tee -a "$LOG"; then
  rm -rf "$APP"             # half finished: it can start, but not work right
  die "The app could not be put together. See the messages above, or $LOG"
fi
[ -x "$APP/Contents/MacOS/wsjtz" ] || die "The app was not assembled. See $LOG"

# Opus is loaded at run time, so the bundling step above can't see it
mkdir -p "$APP/Contents/Frameworks"
cp -f "$MP/lib/libopus.0.dylib" "$APP/Contents/Frameworks/"
chmod u+w "$APP/Contents/Frameworks/libopus.0.dylib"
install_name_tool -id "@executable_path/../Frameworks/libopus.0.dylib" \
  "$APP/Contents/Frameworks/libopus.0.dylib"

say "Signing for use on this Mac"
# Sign Opus first: the app can't be signed while something in it is not, and
# MacPorts doesn't sign its Intel libraries. The rest was signed as it was
# bundled, and is signed again here with the app.
codesign --force --sign - "$APP/Contents/Frameworks/libopus.0.dylib" 2>&1 | tee -a "$LOG" ||
  die "Could not sign the Opus library."
codesign --force --deep --sign - --timestamp=none \
  --entitlements "$SRC/Darwin/entitlements.plist" "$APP" 2>&1 | tee -a "$LOG" ||
  die "Could not sign the app."
codesign --verify --deep --verbose=2 "$APP" 2>&1 | tee -a "$LOG" ||
  die "The app signature did not verify."
# this one uses the bundled Qt and needs no screen
"$APP/Contents/MacOS/wsjtx_app_version" -v || die "The programs in the app don't start."

if [ -n "${DMG:-}" ]; then
  say "Making the disk image"
  rm -rf "$WORK/dmg"
  mkdir "$WORK/dmg"
  cp -R "$APP" "$WORK/dmg/WSJT-Z K4.app"
  cp "$STAGE/com.wsjtx.sysctl.plist" "$SRC/docs/MAC_INSTALL.txt" "$WORK/dmg/"
  ln -s /Applications "$WORK/dmg/Applications"
  # now and then this fails with "Resource busy", so try again
  for try in 1 2 3; do
    hdiutil create -volname "WSJT-Z K4" -srcfolder "$WORK/dmg" -ov -format UDZO "$DMG" && break
    [ "$try" -lt 3 ] || die "Could not make the disk image."
    sleep 10
  done
fi

SHMMAX="$(sysctl -n kern.sysv.shmmax)"
SHMALL="$(sysctl -n kern.sysv.shmall)"
if [ "$SHMMAX" -lt 52428800 ] || [ "$SHMALL" -lt 25600 ]; then
  say "Shared memory is too small for WSJT-Z. This fixes it for good:"
  echo "    sudo cp '$STAGE/com.wsjtx.sysctl.plist' /Library/LaunchDaemons/"
  echo "    sudo chown root:wheel /Library/LaunchDaemons/com.wsjtx.sysctl.plist"
  echo "    then restart the Mac"
fi

say "Done: $APP"
cat <<EOF

Start it with its own settings, separate from your present WSJT-Z:

    open -n "$APP" --args --rig-name K4

macOS will ask to let it find devices on your local network: click Allow.
In Settings > Radio, choose "Elecraft K4 Remote".
EOF
