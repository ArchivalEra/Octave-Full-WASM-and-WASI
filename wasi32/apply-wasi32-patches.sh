#!/usr/bin/env bash
# Idempotently patch an isolated Octave 11.3.0 source tree for wasm32-wasip1.
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="${1:-$REPO_ROOT/build/wasi32/src/octave-11.3.0}"
PATCH="$REPO_ROOT/wasi32/patches/wasi32-octave-11.3.0.patch"

[ -d "$SRC" ] && [ -f "$SRC/configure" ] || {
  echo "FATAL: missing Octave source tree: $SRC" >&2
  exit 1
}
[ -f "$PATCH" ] || {
  echo "FATAL: missing patch file: $PATCH" >&2
  exit 1
}

# 1. Shared platform patches (e.g. getlocalename_l-unsafe.c) and odepack f2c arity
if [ -x "$REPO_ROOT/build/113/apply-platform-patches.sh" ] || [ -f "$REPO_ROOT/build/113/apply-platform-patches.sh" ]; then
  bash "$REPO_ROOT/build/113/apply-platform-patches.sh" "$SRC"
fi
if [ -f "$REPO_ROOT/build/113/patch-odepack-callback-arity.sh" ]; then
  bash "$REPO_ROOT/build/113/patch-odepack-callback-arity.sh" "$SRC"
fi

# 2. Apply WASI-specific source patch idempotently
if patch -d "$SRC" -p1 --dry-run --reverse --silent < "$PATCH" >/dev/null 2>&1; then
  echo "wasi32 patch already applied: $PATCH"
else
  patch -d "$SRC" -p1 --forward < "$PATCH"
fi

# 3. Adjust configure for static-only wasm32-wasip1 + standard wasm exceptions
python3 - "$SRC/configure" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
orig = s
s = s.replace("postdeps_CXX=\n", "postdeps_CXX=''\n", 1)
s = s.replace('  as_fn_error $? "Building shared libraries is required!" "$LINENO" 5\n', "")
s = s.replace("-fexceptions", "-fwasm-exceptions")
if s != orig:
    p.write_text(s)
    print(f"Patched {p}")
else:
    print(f"Already patched {p}")
PY
