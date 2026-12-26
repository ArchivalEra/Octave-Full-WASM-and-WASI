#!/usr/bin/env bash
# fill spike（工单 63 / 候选②）：C++ 标量基线 vs Rust slice::fill。
# 宿主 rustc → wasm32 静态库；容器 emcc 链接（C++ 基线 + Rust 候选 + Rust 边界变异）；
# 宿主 node 差分 + 计时。变异 = 源码级边界变异（最后元素不写 ⇒ G2b）。
set -euo pipefail
REPO=${REPO:-$(cd "$(dirname "$0")/../../.." && pwd)}
FIX="$REPO/test/fixtures/rustfill-spike"
CTR=${CTR:-o113}
W=/tmp/rustfill-spike
mkdir -p /tmp/rustfill-build && cd /tmp/rustfill-build
cp "$FIX/fill.cpp" .
# Rust 候选
rustc --target wasm32-unknown-emscripten -O --crate-type staticlib -C panic=abort "$FIX/fill.rs" -o libfill.a
# Rust 边界变异（G2b：s[..n-1] —— 最后元素不写）
sed 's|s.fill(v);|if n > 1 { s[..(n as usize - 1)].fill(v); }|' "$FIX/fill.rs" > fill-mut.rs
rustc --target wasm32-unknown-emscripten -O --crate-type staticlib -C panic=abort fill-mut.rs -o libfill-mut.a
sudo docker exec "$CTR" mkdir -p "$W"
for f in fill.cpp libfill.a libfill-mut.a; do sudo docker cp "/tmp/rustfill-build/$f" "$CTR:$W/$f"; done
EM5=/emsdk/upstream/emscripten/emcc
sudo docker exec "$CTR" bash -c "cd $W && \
  $EM5 -O2 -sENVIRONMENT=node -sMODULARIZE=1 -sEXPORT_NAME=createFill -sINITIAL_MEMORY=256MB \
    -sEXPORTED_RUNTIME_METHODS=HEAPF64 -sEXPORTED_FUNCTIONS=_malloc,_octave_fill_f64 fill.cpp -o base.js && \
  $EM5 -O2 -sENVIRONMENT=node -sMODULARIZE=1 -sEXPORT_NAME=createFill -sINITIAL_MEMORY=256MB \
    -sEXPORTED_RUNTIME_METHODS=HEAPF64 -sEXPORTED_FUNCTIONS=_malloc,_octave_fill_f64 --no-entry libfill.a -o cand.js && \
  $EM5 -O2 -sENVIRONMENT=node -sMODULARIZE=1 -sEXPORT_NAME=createFill -sINITIAL_MEMORY=256MB \
    -sEXPORTED_RUNTIME_METHODS=HEAPF64 -sEXPORTED_FUNCTIONS=_malloc,_octave_fill_f64 --no-entry libfill-mut.a -o mut.js" 
mkdir -p /tmp/rustfill-run
for f in base.js base.wasm cand.js cand.wasm mut.js mut.wasm driver.mjs; do
  sudo docker cp "$CTR:$W/$f" "/tmp/rustfill-run/$f" 2>/dev/null || cp "$FIX/driver.mjs" "/tmp/rustfill-run/driver.mjs"
done
cp "$FIX/driver.mjs" /tmp/rustfill-run/driver.mjs
sudo chown -R "$(id -u):$(id -g)" /tmp/rustfill-run
node /tmp/rustfill-run/driver.mjs /tmp/rustfill-run/base.js /tmp/rustfill-run/cand.js /tmp/rustfill-run/mut.js
