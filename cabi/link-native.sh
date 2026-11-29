#!/usr/bin/env bash
set -euo pipefail

# Skeleton build script for native C-ABI static library (liboctave_embed.a).
# Usage: sh build/native/link-native.sh

OUT_DIR="${OUT_DIR:-build/native/out}"
mkdir -p "$OUT_DIR"
echo "Native C-ABI build space ready (OUT_DIR=$OUT_DIR)"
