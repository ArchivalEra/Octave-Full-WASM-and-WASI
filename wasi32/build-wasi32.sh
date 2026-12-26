#!/usr/bin/env bash
# End-to-end single-threaded wasm32-wasip1 build pipeline for GNU Octave 11.3.0.
# Zero Emscripten, zero dlopen, zero pthread.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WASI_SDK_PATH="${WASI_SDK_PATH:-/mnt/hdd/crossbuild-tools/wasi-sdk-34.0-x86_64-linux}"
WASMTIME_BIN="${WASMTIME_BIN:-/mnt/hdd/crossbuild-tools/wasmtime-v48.0.11-x86_64-linux/wasmtime}"
OCTAVE_VER="${OCTAVE_VERSION:-11.3.0}"
OCTAVE_SRC="${OCTAVE_SRC:-$REPO_ROOT/build/native/src/octave-$OCTAVE_VER}"
WASI32_ROOT="${WASI32_ROOT:-$REPO_ROOT/build/wasi32}"
WASI32_DEPS="${WASI32_DEPS:-$WASI32_ROOT/deps}"
WORK="${WASI32_WORK:-$WASI32_ROOT/work}"
OBJ="${WASI32_OBJ:-$WASI32_ROOT/obj}"
OUT_DIR="${OUT_DIR:-$WASI32_ROOT/out}"
DEPS_SRC="${DEPS_SRC:-}"
JOBS="${JOBS:-$(nproc)}"

CC="$WASI_SDK_PATH/bin/wasm32-wasip1-clang"
CXX="$WASI_SDK_PATH/bin/wasm32-wasip1-clang++"
AR="$WASI_SDK_PATH/bin/llvm-ar"
RANLIB="$WASI_SDK_PATH/bin/llvm-ranlib"
NM="$WASI_SDK_PATH/bin/llvm-nm"

if command -v ccache >/dev/null 2>&1 && [ "${WASI32_NO_CCACHE:-0}" != "1" ]; then
  export CCACHE_DIR="${CCACHE_DIR:-$WASI32_ROOT/ccache}"
  export CCACHE_MAXSIZE="${CCACHE_MAXSIZE:-5G}"
  export CCACHE_COMPILERCHECK="${CCACHE_COMPILERCHECK:-content}"
  export CCACHE_SLOPPINESS="${CCACHE_SLOPPINESS:-time_macros}"
  mkdir -p "$CCACHE_DIR"
  WASI_CC_WRAP="ccache $CC"
  WASI_CXX_WRAP="ccache $CXX"
else
  WASI_CC_WRAP="$CC"
  WASI_CXX_WRAP="$CXX"
fi

WASI_DEFS="-D_WASI_EMULATED_GETPID -D_WASI_EMULATED_MMAN -D_WASI_EMULATED_PROCESS_CLOCKS -D_WASI_EMULATED_SIGNAL"
WASI_LIBS="-lwasi-emulated-getpid -lwasi-emulated-mman -lwasi-emulated-process-clocks -lwasi-emulated-signal"

say() { printf '\n=== %s ===\n' "$*"; }

check_prereqs() {
  local miss=0
  for bin in "$CC" "$CXX" "$AR" "$RANLIB" "$NM"; do
    [ -x "$bin" ] || { echo "FATAL: missing WASI SDK binary: $bin" >&2; miss=1; }
  done
  command -v f2c >/dev/null 2>&1 || { echo "FATAL: missing f2c on PATH (needed by wasi32/wasi32-f77)" >&2; miss=1; }
  [ -d "$OCTAVE_SRC" ] && [ -f "$OCTAVE_SRC/configure" ] || {
    echo "FATAL: missing Octave $OCTAVE_VER source tree at $OCTAVE_SRC" >&2
    miss=1
  }
  if [ "$miss" -ne 0 ]; then
    exit 1
  fi
}

build_deps() {
  [ -n "$DEPS_SRC" ] && [ -d "$DEPS_SRC" ] || {
    echo "FATAL: set DEPS_SRC to directory containing libf2c2-20130926/, lapack-3.4.2/, and pcre2-10.45.tar.gz" >&2
    exit 1
  }
  mkdir -p "$WASI32_DEPS/lib" "$WASI32_DEPS/include" "$WORK"

  export WASI_SDK_PATH WASI32_CC="$CC" WASI32_PREFIX="$WASI32_DEPS"
  local f77="$REPO_ROOT/wasi32/wasi32-f77"

  say "wasi32: libf2c.a"
  local fd="$WORK/libf2c2"
  rm -rf "$fd" && cp -r "$DEPS_SRC/libf2c2-20130926" "$fd"
  (
    cd "$fd"
    cp f2c.h0 f2c.h
    sed -i 's/defined(__ia64__)/defined(__ia64__) || defined(__wasm64__) || defined(__LP64__)/g' f2c.h
    cp signal1.h0 signal1.h
    cp sysdep1.h0 sysdep1.h
    cc -O2 -DNO_FPINIT arithchk.c -lm -o arithchk
    ./arithchk > arith.h
    local objs=() c
    for c in *.c; do
      case "$c" in
        main.c|arithchk.c|pow_qq.c|qbitbits.c|qbitshft.c|ftell64_.c) continue ;;
      esac
      "$CC" -O2 $WASI_DEFS -DIEEE_COMPLEX_DIVIDE -Wno-implicit-function-declaration -Wno-implicit-int \
        -DNON_UNIX_STDIO -I. -c "$c" -o "${c%.c}.o"
      objs+=("${c%.c}.o")
    done
    "$AR" rcs "$WASI32_DEPS/lib/libf2c.a" "${objs[@]}"
    cp f2c.h "$WASI32_DEPS/include/f2c.h"
  )

  say "wasi32: librefblas.a + liblapack.a"
  local ld="$WORK/lapack-3.4.2"
  rm -rf "$ld" && cp -r "$DEPS_SRC/lapack-3.4.2" "$ld"
  local skip=" xerbla.f xerbla_array.f cpstf2.f cpstrf.f dpstf2.f dpstrf.f spstf2.f spstrf.f zpstf2.f zpstrf.f "
  for pair in "BLAS/SRC:librefblas.a:10" "SRC:liblapack.a:30"; do
    IFS=':' read -r sub outlib maxfail <<< "$pair"
    local -a files=()
    while IFS= read -r f; do
      [[ "$skip" == *" $(basename "$f") "* ]] && continue
      files+=("$f")
    done < <(find "$ld/$sub" -maxdepth 1 -name '*.f' | sort)
    printf '%s\0' "${files[@]}" | xargs -0 -P "$JOBS" -I{} sh -c '
      f="$1"; o="${f%.f}.o"
      if ! "$2" -O2 -c "$f" -o "$o" >/dev/null 2>&1; then echo "$f"; fi
    ' _ {} "$f77" > "$WORK/failed-$outlib.txt" || true
    local failed
    failed="$(wc -l < "$WORK/failed-$outlib.txt")"
    [ "$failed" -le "$maxfail" ] || {
      echo "FATAL: $sub had $failed f2c failures (> $maxfail)" >&2
      head -10 "$WORK/failed-$outlib.txt" >&2
      exit 1
    }
    find "$ld/$sub" -maxdepth 1 -name '*.o' -print0 | xargs -0 "$AR" rcs "$WASI32_DEPS/lib/$outlib"
  done
  for f in dlamch slamch; do
    "$f77" -O2 -c "$ld/INSTALL/$f.f" -o "$ld/INSTALL/$f.o"
  done
  "$AR" rcs "$WASI32_DEPS/lib/liblapack.a" "$ld/INSTALL/dlamch.o" "$ld/INSTALL/slamch.o"

  say "wasi32: libpcre2-8.a"
  local pd="$WORK/pcre2"
  rm -rf "$pd" && mkdir -p "$pd"
  tar -xzf "$DEPS_SRC/pcre2-10.45.tar.gz" -C "$pd" --strip-components=1
  (
    cd "$pd"
    CC="$CC" AR="$AR" RANLIB="$RANLIB" CFLAGS="-O2" \
      ./configure --host=wasm32-wasip1 --prefix="$WASI32_DEPS" \
      --disable-shared --enable-static --disable-jit --disable-pcre2grep-callout
    make -j"$JOBS" libpcre2-8.la
    make install-libLTLIBRARIES install-nodist_includeHEADERS install-pkgconfigDATA
  )

  if [ -f "$WASI32_ROOT/fftw-3.3.10.tar.gz" ] || [ -f "$DEPS_SRC/fftw-3.3.10.tar.gz" ]; then
    local fftw_tb="$WASI32_ROOT/fftw-3.3.10.tar.gz"
    [ -f "$fftw_tb" ] || fftw_tb="$DEPS_SRC/fftw-3.3.10.tar.gz"
    for variant in double single; do
      local fd_w="$WORK/fftw3" extra=""
      if [ "$variant" = "single" ]; then
        fd_w="$WORK/fftw3f"
        extra="--enable-single"
      fi
      say "wasi32: fftw3 ($variant)"
      rm -rf "$fd_w" && mkdir -p "$fd_w"
      tar -xzf "$fftw_tb" -C "$fd_w" --strip-components=1
      cp "$OCTAVE_SRC/build-aux/config.sub" "$fd_w/config.sub"
      (
        cd "$fd_w"
        CC="$CC" AR="$AR" RANLIB="$RANLIB" CFLAGS="-O2" \
          ./configure --host=wasm32-wasip1 --prefix="$WASI32_DEPS" \
          --disable-shared --enable-static --disable-threads --disable-openmp \
          --disable-mpi --disable-fortran --disable-doc $extra
        make -j"$JOBS"
        make install
      )
    done
  fi

  if [ -f "$WASI32_ROOT/zlib-1.3.1.tar.gz" ] || [ -f "$DEPS_SRC/zlib-1.3.1.tar.gz" ]; then
    local z_tb="$WASI32_ROOT/zlib-1.3.1.tar.gz"
    [ -f "$z_tb" ] || z_tb="$DEPS_SRC/zlib-1.3.1.tar.gz"
    say "wasi32: libz.a"
    local zd="$WORK/zlib"
    rm -rf "$zd" && mkdir -p "$zd"
    tar -xzf "$z_tb" -C "$zd" --strip-components=1
    (
      cd "$zd"
      CC="$CC" AR="$AR" RANLIB="$RANLIB" CFLAGS="-O2" \
        ./configure --prefix="$WASI32_DEPS" --static
      make -j"$JOBS" libz.a
      make install
    )
  fi

  if [ -d "/usr/include/rapidjson" ]; then
    say "wasi32: rapidjson headers"
    rm -rf "$WASI32_DEPS/include/rapidjson"
    cp -r /usr/include/rapidjson "$WASI32_DEPS/include/"
  fi
}

build_octave() {
  for f in lib/libf2c.a lib/librefblas.a lib/liblapack.a lib/libpcre2-8.a lib/libfftw3.a lib/libfftw3f.a lib/libz.a lib/libglpk.a lib/libqhull_r.a lib/libarpack.a lib/libumfpack.a lib/libcholmod.a lib/libklu.a lib/libcxsparse.a include/f2c.h include/rapidjson/rapidjson.h include/glpk.h include/libqhull_r/libqhull_r.h include/umfpack.h; do
    [ -f "$WASI32_DEPS/$f" ] || { echo "FATAL: missing $WASI32_DEPS/$f" >&2; exit 1; }
  done
  bash "$REPO_ROOT/wasi32/apply-wasi32-patches.sh" "$OCTAVE_SRC"
  export WASI_SDK_PATH WASI32_CC="$CC" WASI32_PREFIX="$WASI32_DEPS"
  local f77="$REPO_ROOT/wasi32/wasi32-f77"

  say "wasi32: configure Octave $OCTAVE_VER"
  mkdir -p "$OBJ" "$OUT_DIR/install"
  (
    cd "$OBJ"
    CC="$WASI_CC_WRAP" CXX="$WASI_CXX_WRAP" AR="$AR" RANLIB="$RANLIB" NM="$NM" \
    F77="$f77" FC="$f77" F90="$f77" \
    FLIBS="-L$WASI32_DEPS/lib -lf2c" \
    BLAS_LIBS="-lrefblas -lf2c" \
    LAPACK_LIBS="-llapack" \
    CPPFLAGS="-I$WASI32_DEPS/include" \
    CFLAGS="-O2 -mllvm -wasm-enable-sjlj $WASI_DEFS" \
    CXXFLAGS="-O2 -std=c++17 -fwasm-exceptions -mllvm -wasm-use-legacy-eh=false -mllvm -wasm-enable-sjlj $WASI_DEFS" \
    LDFLAGS="-L$WASI32_DEPS/lib -L$WASI_SDK_PATH/share/wasi-sysroot/lib/wasm32-wasip1/eh -fwasm-exceptions $WASI_LIBS -lc++ -lc++abi -lunwind -lsetjmp" \
    gl_cv_func_nanosleep=yes \
    gl_cv_func_usleep_works=yes \
    gl_cv_func_svid_putenv=yes \
    octave_cv_lib_amd=yes \
    octave_cv_lib_camd=yes \
    octave_cv_lib_colamd=yes \
    octave_cv_lib_ccolamd=yes \
    octave_cv_lib_cholmod=yes \
    octave_cv_lib_arpack=yes \
    "$OCTAVE_SRC/configure" \
      --cache-file="$OBJ/config.cache" \
      --host=wasm32-wasip1 \
      --prefix="$OUT_DIR/install" \
      --enable-fortran-calling-convention=f2c \
      --with-pcre2=-lpcre2-8 \
      --disable-shared --enable-static \
      --disable-docs --disable-java --disable-openmp \
      --disable-readline --disable-fftw-threads \
      --without-qt --without-x --without-opengl --without-fltk \
      --without-wayland-client --without-freetype --without-fontconfig \
      --without-qscintilla --without-curl --without-hdf5 --without-glpk \
      --without-sndfile --without-portaudio --without-magick \
      --with-z-includedir="$WASI32_DEPS/include" \
      --with-z-libdir="$WASI32_DEPS/lib" \
      --with-fftw3-includedir="$WASI32_DEPS/include" \
      --with-fftw3-libdir="$WASI32_DEPS/lib" \
      --with-fftw3f-includedir="$WASI32_DEPS/include" \
      --with-fftw3f-libdir="$WASI32_DEPS/lib" \
      --with-glpk-includedir="$WASI32_DEPS/include" \
      --with-glpk-libdir="$WASI32_DEPS/lib" \
      --with-qhull_r-includedir="$WASI32_DEPS/include" \
      --with-qhull_r-libdir="$WASI32_DEPS/lib" \
      --with-arpack-includedir="$WASI32_DEPS/include" \
      --with-arpack-libdir="$WASI32_DEPS/lib" \
      --with-suitesparseconfig-includedir="$WASI32_DEPS/include" \
      --with-suitesparseconfig-libdir="$WASI32_DEPS/lib" \
      --with-amd-includedir="$WASI32_DEPS/include" \
      --with-amd-libdir="$WASI32_DEPS/lib" \
      --with-camd-includedir="$WASI32_DEPS/include" \
      --with-camd-libdir="$WASI32_DEPS/lib" \
      --with-colamd-includedir="$WASI32_DEPS/include" \
      --with-colamd-libdir="$WASI32_DEPS/lib" \
      --with-ccolamd-includedir="$WASI32_DEPS/include" \
      --with-ccolamd-libdir="$WASI32_DEPS/lib" \
      --with-cholmod-includedir="$WASI32_DEPS/include" \
      --with-cholmod-libdir="$WASI32_DEPS/lib" \
      --with-cxsparse-includedir="$WASI32_DEPS/include" \
      --with-cxsparse-libdir="$WASI32_DEPS/lib" \
      --with-umfpack-includedir="$WASI32_DEPS/include" \
      --with-umfpack-libdir="$WASI32_DEPS/lib" \
      --with-klu-includedir="$WASI32_DEPS/include" \
      --with-klu-libdir="$WASI32_DEPS/lib" \
      --without-bz2 --without-qrupdate \
      --without-spqr
    say "wasi32: build & install Octave $OCTAVE_VER"
    make -j"$JOBS"
    make install
  )
}

run_tests() {
  local wasm="$OUT_DIR/octave-wasi32.wasm"
  [ -f "$wasm" ] || { echo "FATAL: missing $wasm" >&2; exit 1; }
  [ -x "$WASMTIME_BIN" ] || { echo "FATAL: missing wasmtime: $WASMTIME_BIN" >&2; exit 1; }
  say "wasi32: running test/core/cases/*.m on wasmtime"
  "$WASMTIME_BIN" \
    --dir="$OUT_DIR/install::$OUT_DIR/install" \
    --dir="$REPO_ROOT/test/core/cases::/cases" \
    --env "OCTAVE_HOME=$OUT_DIR/install" \
    "$wasm" /cases/*.m
}

case "${1:-all}" in
  deps) check_prereqs; build_deps ;;
  octave) check_prereqs; build_octave ;;
  link) bash "$REPO_ROOT/wasi32/link-wasi32.sh" ;;
  test) run_tests ;;
  all) check_prereqs; build_deps; build_octave; bash "$REPO_ROOT/wasi32/link-wasi32.sh"; run_tests ;;
  *) echo "Usage: $0 [deps|octave|link|test|all]" >&2; exit 2 ;;
esac
