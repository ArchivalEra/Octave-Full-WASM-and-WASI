#!/usr/bin/env bash
set -euo pipefail

# Skeleton linker script for single-threaded wasm32-wasip1 Octave engine.
# Usage: WASI_SDK_PATH=/opt/wasi-sdk sh build/wasi/link-wasi.sh

WASI_SDK_PATH="${WASI_SDK_PATH:-/opt/wasi-sdk}"
OUT_DIR="${OUT_DIR:-build/wasi/out}"

if [ ! -d "$WASI_SDK_PATH" ]; then
  echo "ERROR: WASI_SDK_PATH not found: $WASI_SDK_PATH" >&2
  exit 1
fi

mkdir -p "$OUT_DIR"
echo "WASI build space ready (WASI_SDK_PATH=$WASI_SDK_PATH, OUT_DIR=$OUT_DIR)"
