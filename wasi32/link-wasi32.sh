#!/usr/bin/env bash
# Link single-threaded wasm32-wasip1 Octave engine (no Emscripten, no dlopen, no pthread).
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WASI_SDK_PATH="${WASI_SDK_PATH:-/mnt/hdd/crossbuild-tools/wasi-sdk-34.0-x86_64-linux}"
WASI32_ROOT="${WASI32_ROOT:-$REPO_ROOT/build/wasi32}"
WASI32_DEPS="${WASI32_DEPS:-$WASI32_ROOT/deps}"
OUT_DIR="${OUT_DIR:-$WASI32_ROOT/out}"
OCTAVE_VER="${OCTAVE_VERSION:-11.3.0}"
INSTALL_DIR="$OUT_DIR/install"
LIB_DIR="$INSTALL_DIR/lib/octave/$OCTAVE_VER"
INC_DIR="$INSTALL_DIR/include/octave-$OCTAVE_VER"
OUT_WASM="$OUT_DIR/octave-wasi32.wasm"

CC="$WASI_SDK_PATH/bin/wasm32-wasip1-clang"
CXX="$WASI_SDK_PATH/bin/wasm32-wasip1-clang++"
AR="$WASI_SDK_PATH/bin/llvm-ar"

[ -x "$CC" ] && [ -x "$CXX" ] && [ -x "$AR" ] || {
  echo "FATAL: WASI_SDK_PATH missing wasm32-wasip1 toolchain: $WASI_SDK_PATH" >&2
  exit 1
}

for f in \
  "$LIB_DIR/liboctinterp.a" \
  "$LIB_DIR/liboctave.a" \
  "$WASI32_DEPS/lib/libf2c.a" \
  "$WASI32_DEPS/lib/librefblas.a" \
  "$WASI32_DEPS/lib/liblapack.a" \
  "$WASI32_DEPS/lib/libfftw3.a" \
  "$WASI32_DEPS/lib/libfftw3f.a" \
  "$WASI32_DEPS/lib/libz.a" \
  "$WASI32_DEPS/lib/libglpk.a" \
  "$WASI32_DEPS/lib/libqhull_r.a" \
  "$WASI32_DEPS/lib/libarpack.a" \
  "$WASI32_DEPS/lib/libumfpack.a" \
  "$WASI32_DEPS/lib/libcholmod.a" \
  "$WASI32_DEPS/lib/libklu.a" \
  "$WASI32_DEPS/lib/libbtf.a" \
  "$WASI32_DEPS/lib/libcxsparse.a" \
  "$WASI32_DEPS/lib/libamd.a" \
  "$WASI32_DEPS/lib/libcamd.a" \
  "$WASI32_DEPS/lib/libcolamd.a" \
  "$WASI32_DEPS/lib/libccolamd.a" \
  "$WASI32_DEPS/lib/libsuitesparseconfig.a" \
  "$WASI32_DEPS/lib/libpcre2-8.a"; do
  [ -f "$f" ] || {
    echo "FATAL: missing required wasi32 archive: $f (run bash wasi32/build-wasi32.sh)" >&2
    exit 1
  }
done

DLDFCN_DIR="$WASI32_ROOT/obj/libinterp/dldfcn/.libs"
DLDFCN_ARCHIVES=(
  "$DLDFCN_DIR/lib__glpk__.a"
  "$DLDFCN_DIR/libconvhulln.a"
  "$DLDFCN_DIR/lib__delaunayn__.a"
  "$DLDFCN_DIR/lib__voronoi__.a"
  "$DLDFCN_DIR/libfftw.a"
  "$DLDFCN_DIR/libgzip.a"
)
for f in "${DLDFCN_ARCHIVES[@]}"; do
  [ -f "$f" ] || {
    echo "FATAL: missing static dldfcn archive: $f" >&2
    exit 1
  }
done

mkdir -p "$OUT_DIR"

WASI_DEFS=(-D_WASI_EMULATED_GETPID -D_WASI_EMULATED_MMAN -D_WASI_EMULATED_PROCESS_CLOCKS -D_WASI_EMULATED_SIGNAL)
WASI_LIBS=(-lwasi-emulated-getpid -lwasi-emulated-mman -lwasi-emulated-process-clocks -lwasi-emulated-signal)

"$CXX" -std=c++17 -O2 -fwasm-exceptions -mllvm -wasm-use-legacy-eh=false -mllvm -wasm-enable-sjlj -DWASI32_STATIC_DLDFCN "${WASI_DEFS[@]}" \
  -I"$REPO_ROOT/embed" -I"$INC_DIR/octave" -I"$INC_DIR" \
  -c "$REPO_ROOT/embed/oct_embed.cc" -o "$OUT_DIR/oct_embed.o"
"$CXX" -std=c++17 -O2 -fwasm-exceptions -mllvm -wasm-use-legacy-eh=false -mllvm -wasm-enable-sjlj "${WASI_DEFS[@]}" \
  -I"$INC_DIR/octave" -I"$INC_DIR" -I"$WASI32_DEPS/include" \
  -c "$REPO_ROOT/wasi32/wasi32_builtins.cc" -o "$OUT_DIR/wasi32_builtins.o"
"$AR" rcs "$OUT_DIR/liboctave_embed.a" "$OUT_DIR/oct_embed.o" "$OUT_DIR/wasi32_builtins.o"

"$CC" -O2 "${WASI_DEFS[@]}" -I"$REPO_ROOT/embed" \
  -c "$REPO_ROOT/wasi32/wasi32_main.c" -o "$OUT_DIR/wasi32_main.o"

"$CC" -O2 "${WASI_DEFS[@]}" \
  -c "$REPO_ROOT/wasi32/wasi32_stubs.c" -o "$OUT_DIR/wasi32_stubs.o"

EH_LIBDIR="$WASI_SDK_PATH/share/wasi-sysroot/lib/wasm32-wasip1/eh"

"$CXX" -O2 -fwasm-exceptions -mllvm -wasm-use-legacy-eh=false -mllvm -wasm-enable-sjlj -fexceptions \
  -Wl,--allow-multiple-definition -Wl,-z,stack-size=8388608 \
  "$OUT_DIR/wasi32_main.o" "$OUT_DIR/wasi32_stubs.o" "$OUT_DIR/liboctave_embed.a" \
  "${DLDFCN_ARCHIVES[@]}" \
  -L"$LIB_DIR" -loctinterp -loctave \
  -L"$WASI32_DEPS/lib" \
  -lumfpack -lcholmod -lklu -lbtf -lcxsparse -lcamd -lccolamd -lcolamd -lamd -lsuitesparseconfig \
  -larpack -lqhull_r -lglpk \
  -llapack -lrefblas -lf2c -lfftw3 -lfftw3f -lz -lpcre2-8 \
  -L"$EH_LIBDIR" -lc++ -lc++abi -lunwind -lsetjmp \
  "${WASI_LIBS[@]}" \
  -o "$OUT_WASM"

echo "Linked wasi32 artifact: $OUT_WASM ($(stat -c%s "$OUT_WASM") bytes)"
