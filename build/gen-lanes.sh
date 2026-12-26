#!/bin/sh
# Octave-Full-Wasm — 生成站点清单 `lanes.js`（一线一名：wasm32 / wasm64）
# Copyright (C) 2026 ArchivalEra
# SPDX-License-Identifier: AGPL-3.0-or-later
#
# ⚠️ 生成物，不要手改。判定完全来自磁盘：
#   wasm32  ⇐ 根目录有 octave.js + octave.wasm + octave.data
#   wasm64  ⇐ wasm64/ 目录里有那三件
#
# 用法：sh build/gen-lanes.sh <站点目录>   ⇒ 写 <站点>/lanes.js 并打印清单
set -eu
if [ "${1:-}" = "--selftest" ]; then
  bad=0; n=0; tmp="$(mktemp -d)"
  mk () { mkdir -p "$1"; for f in octave.js octave.wasm octave.data; do : > "$1/$f"; done; }
  n=$((n+1)); mk "$tmp/s1"
  if sh "$0" "$tmp/s1" >/dev/null 2>&1 && grep -q '__octaveLanes = \["wasm32"\]' "$tmp/s1/lanes.js"; then
    echo "PASS | gen-lanes/只有 wasm32 ⇒ 清单 [\"wasm32\"]"; else echo "fail | gen-lanes/只有 wasm32 竟然红"; bad=1; fi
  n=$((n+1)); mk "$tmp/s2"; mk "$tmp/s2/wasm64"; mk "$tmp/s2/w64"; mk "$tmp/s2/w64-base"; mk "$tmp/s2/threads"
  if sh "$0" "$tmp/s2" >/dev/null 2>&1 && grep -q '"wasm64"' "$tmp/s2/lanes.js" && ! grep -q '"w64"' "$tmp/s2/lanes.js" && ! grep -q 'w64-base' "$tmp/s2/lanes.js" && ! grep -q 'threads' "$tmp/s2/lanes.js"; then
    echo "PASS | gen-lanes/双线齐 ⇒ 清单只含 wasm32/wasm64（死档残留不进清单）"; else echo "fail | gen-lanes/双线清单不对"; bad=1; fi
  n=$((n+1)); mkdir -p "$tmp/s3"
  if sh "$0" "$tmp/s3" >/dev/null 2>&1; then
    echo "fail | ★ gen-lanes/缺 wasm32 竟然绿"; bad=1; else echo "PASS | ★ gen-lanes/缺 wasm32 ⇒ 必红"; fi
  n=$((n+1)); mkdir -p "$tmp/s4"; : > "$tmp/s4/octave.js"
  if sh "$0" "$tmp/s4" >/dev/null 2>&1; then
    echo "fail | ★ gen-lanes/半残档竟然绿"; bad=1; else echo "PASS | ★ gen-lanes/半残档 ⇒ 必红"; fi
  rm -rf "$tmp"
  echo "=== gen-lanes 自证：$((n-bad)) PASS / $bad fail ==="
  [ "$bad" = 0 ]
  exit $?
fi

SITE="${1:-}"
[ -n "$SITE" ] && [ -d "$SITE" ] || { echo "FATAL: 站点目录不存在：${SITE:-<空>}" >&2; exit 2; }

has3 () {
  local d="$SITE${1:+/$1}"
  [ -f "$d/octave.js" ] && [ -f "$d/octave.wasm" ] && [ -f "$d/octave.data" ]
}

LANES=""
add () { LANES="${LANES:+$LANES,}\"$1\""; }

has3 ""       && add wasm32
has3 wasm64   && add wasm64

has3 "" || { echo "FATAL: $SITE 里没有基础档三大件（wasm32 是红线，任何站点都必须有）" >&2; exit 1; }

cat > "$SITE/lanes.js" <<EOF
// ⚠️ 生成物，不要手改 —— 由 build/gen-lanes.sh 按磁盘上真实存在的档写出。
// 改了它 = 选档器会挑一个不存在的档并 404；要加档请部署那一档再重新生成。
(function (g) { g.__octaveLanes = [$LANES]; })(typeof window !== 'undefined' ? window : self);
EOF

echo "✅ $SITE/lanes.js：[$(printf '%s' "$LANES" | tr -d '"')]"
