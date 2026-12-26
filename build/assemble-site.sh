#!/usr/bin/env bash
# Assemble a self-contained static site directory (default: gitignored _site/)
# from the single-source directories: bridge/, assets/, vendor/, release/products/.
# Usage:
#   bash build/assemble-site.sh [out_dir]
#   bash build/assemble-site.sh --selftest
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"

if [ "${1:-}" = "--selftest" ]; then
  tmp="$(mktemp -d)"
  trap 'rm -rf "$tmp"' EXIT
  out="$tmp/site"
  bash "$0" "$out" >/dev/null
  bad=0; n=0
  chk() {
    n=$((n+1))
    if eval "$2"; then
      echo "PASS | $1"
    else
      echo "fail | $1"
      bad=$((bad+1))
    fi
  }
  chk "index.html & octave-core.js present" '[ -f "$out/index.html" ] && [ -f "$out/octave-core.js" ]'
  chk "wasm32 & wasm64 artifacts copied (no out-of-tree symlinks)" '[ -f "$out/octave.wasm" ] && [ ! -L "$out/octave.wasm" ] && [ -f "$out/wasm64/octave.wasm" ] && [ ! -L "$out/wasm64/octave.wasm" ]'
  chk "assets/manifest.json & vendor/*.m present" '[ -f "$out/assets/manifest.json" ] && [ -f "$out/vendor/asciiplot.m" ]'
  chk "lanes.js lists [wasm32,wasm64]" 'grep -q "\"wasm32\",\"wasm64\"" "$out/lanes.js"'
  chk "VERSION & matrix-android.html generated" '[ -f "$out/VERSION" ] && [ -f "$out/matrix-android.html" ]'
  chk "stale assets/meta.json absent" '[ ! -e "$out/assets/meta.json" ]'
  chk "omc/ placed at root when assets/omc exists" '[ ! -d "$REPO/assets/omc" ] || [ -f "$out/omc/OpenModelicaCompiler.js" ]'
  echo "=== assemble-site 自证：$((n-bad)) PASS / $bad fail ==="
  exit "$bad"
fi

OUT="${1:-$REPO/_site}"
mkdir -p "$OUT"
rm -rf "$OUT"
mkdir -p "$OUT/wasm64" "$OUT/vendor" "$OUT/assets"

# Verify required source directories exist (zero silent fallback)
for d in "$REPO/bridge" "$REPO/assets" "$REPO/vendor" "$REPO/release/products/wasm32" "$REPO/release/products/wasm64"; do
  [ -d "$d" ] || { echo "FATAL: missing required source directory: $d" >&2; exit 1; }
done

# 1. Hand-written browser glue & HTML (skip TS source and static default lanes.js)
for f in "$REPO/bridge/"*.html "$REPO/bridge/"*.js; do
  [ -f "$f" ] || continue
  bn="$(basename "$f")"
  [ "$bn" = "lanes.js" ] && continue
  cp -a "$f" "$OUT/$bn"
done

# 2. Vendored .m helpers flattened into vendor/
for sub in extra forge; do
  if [ -d "$REPO/vendor/$sub" ]; then
    for f in "$REPO/vendor/$sub/"*.m; do
      [ -f "$f" ] && cp -a "$f" "$OUT/vendor/"
    done
  fi
done

# 3. Assets (keep omc/ at site root where octave-omc-bridge.js expects it)
rsync -a --exclude='omc' --exclude='meta.json' "$REPO/assets/" "$OUT/assets/"
if [ -d "$REPO/assets/omc" ]; then
  cp -a "$REPO/assets/omc" "$OUT/omc"
fi

# 4. Authoritative wasm32 (root) & wasm64 (wasm64/) artifacts + probe .oct files
cp -a "$REPO/release/products/wasm32/." "$OUT/"
cp -a "$REPO/release/products/wasm64/." "$OUT/wasm64/"

# 5. Generated VERSION, matrix-android.html, and lanes.js
printf 'octave-11.3.0\n' > "$OUT/VERSION"
python3 "$REPO/build/113/gen-matrix-android.py" --out "$OUT/matrix-android.html" >/dev/null
bash "$REPO/build/gen-lanes.sh" "$OUT" >/dev/null

echo "Assembled self-contained site: $OUT"
