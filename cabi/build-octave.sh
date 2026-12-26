#!/usr/bin/env bash
set -euo pipefail

# In-repo native headless Octave 11.3.0 build + C-ABI embed + test/core runner.
# Usage: sh build/native/build-octave.sh

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
NATIVE_DIR="$ROOT_DIR/build/native"
SRC_CACHE="$NATIVE_DIR/src"
BUILD_DIR="$NATIVE_DIR/obj"
OUT_DIR="$NATIVE_DIR/out"
OCTAVE_VER="11.3.0"
TARBALL="$SRC_CACHE/octave-${OCTAVE_VER}.tar.xz"
SRC_DIR="$SRC_CACHE/octave-${OCTAVE_VER}"
URL="https://ftpmirror.gnu.org/octave/octave-${OCTAVE_VER}.tar.xz"
JOBS="${JOBS:-$(nproc)}"

mkdir -p "$SRC_CACHE" "$BUILD_DIR" "$OUT_DIR"

if [ ! -f "$TARBALL" ]; then
  echo "Downloading Octave ${OCTAVE_VER}..."
  curl -fL --retry 3 -o "$TARBALL" "$URL"
fi

if [ ! -d "$SRC_DIR" ]; then
  echo "Extracting Octave ${OCTAVE_VER}..."
  tar -xf "$TARBALL" -C "$SRC_CACHE"
fi

if [ ! -f "$BUILD_DIR/Makefile" ]; then
  echo "Configuring Octave ${OCTAVE_VER} (headless static)..."
  (
    cd "$BUILD_DIR"
    "$SRC_DIR/configure" \
      --prefix="$OUT_DIR/install" \
      --disable-docs \
      --without-x \
      --without-qt \
      --without-opengl \
      --without-fltk \
      --enable-static \
      --enable-shared \
      --disable-java
  )
fi

echo "Building Octave ${OCTAVE_VER}..."
make -C "$BUILD_DIR" -j"$JOBS"
make -C "$BUILD_DIR" install

echo "Building liboctave_embed.a and test_host..."
INC_FLAGS="-I$ROOT_DIR/embed -I$OUT_DIR/install/include/octave-${OCTAVE_VER}/octave -I$OUT_DIR/install/include/octave-${OCTAVE_VER}"
LIB_DIR="$OUT_DIR/install/lib/octave/${OCTAVE_VER}"

g++ -std=c++17 -O2 -fPIC -c "$ROOT_DIR/embed/oct_embed.cc" -o "$OUT_DIR/oct_embed.o" $INC_FLAGS
ar rcs "$OUT_DIR/liboctave_embed.a" "$OUT_DIR/oct_embed.o"

gcc -O2 -I"$ROOT_DIR/embed" "$ROOT_DIR/cabi/test_host.c" \
  "$OUT_DIR/liboctave_embed.a" \
  -L"$LIB_DIR" -Wl,-rpath,"$LIB_DIR" -loctinterp -loctave \
  -lopenblas -llapack -lpcre2-8 -lreadline -lfftw3 -lfftw3f -lz -lstdc++ -lm -ldl -lpthread \
  -o "$OUT_DIR/test_host"

echo "Running test/core/cases/*.m..."
OCTAVE_HOME="$OUT_DIR/install" "$OUT_DIR/test_host" "$ROOT_DIR"/test/core/cases/*.m
