#!/usr/bin/env bash
# Octave-Full-Wasm — **一线一名双产品**结算件（2026-12-26 彻底消融：只留 wasm32 / wasm64）
# Copyright (C) 2026 ArchivalEra · SPDX-License-Identifier: AGPL-3.0-or-later
#
#   | 唯一名字 | 架构   | MALLOC   | WITH_THREADS | RUST_SORT |
#   |----------|--------|----------|--------------|-----------|
#   | `wasm32` | wasm32 | （空）   | 0            | 0         |
#   | `wasm64` | wasm64 | mimalloc | 1            | 0         |
set -uo pipefail

REPO="$(cd "$(dirname "$0")/../.." && pwd)"
cd "$REPO"

RELINK="build/113/relink.sh"
MODES="wasm32 wasm64"

say () { printf "%s\n" "$1"; }

params () {
  bash "$RELINK" explain "$1" 2>/dev/null | grep -E '^[A-Z_][A-Z_0-9]* ' | LC_ALL=C sort
}

val () {
  params "$1" | awk -v k="$2" '$1==k {print $2}'
}

is_empty_val () {
  case "$1" in ""|"（空）"|"(空)"|"empty") return 0 ;; *) return 1 ;; esac
}

run_assertions () {
  local bad=0

  for m in $MODES; do
    local p; p="$(params "$m")"
    if [ -z "$p" ]; then
      printf "  ✗ ① 模式 %s 的 explain 为空\n" "$m" >&2; bad=$((bad+1))
    fi
  done

  local pa pb
  pa="$(params wasm32)"; pb="$(params wasm64)"
  if [ "$pa" = "$pb" ]; then
    printf "  ✗ ② 模式 wasm32 与 wasm64 的参数组完全相同\n" >&2
    bad=$((bad+1))
  fi

  local m64p m64w mallp mallw wtp wtw rsp rsw
  m64p="$(val wasm32 MEMORY64)";     m64w="$(val wasm64 MEMORY64)"
  mallp="$(val wasm32 MALLOC)";      mallw="$(val wasm64 MALLOC)"
  wtp="$(val wasm32 WITH_THREADS)";  wtw="$(val wasm64 WITH_THREADS)"
  rsp="$(val wasm32 RUST_SORT)";     rsw="$(val wasm64 RUST_SORT)"

  [ "$m64p" = "0" ] && [ "$m64w" = "1" ] || {
    printf "  ✗ ③ MEMORY64 不是 wasm32=0 / wasm64=1（实得 %s / %s）\n" "$m64p" "$m64w" >&2
    bad=$((bad+1)); }
  if is_empty_val "$mallp" && [ "$mallw" = "mimalloc" ]; then :; else
    printf "  ✗ ③ MALLOC 不是 wasm32=空 / wasm64=mimalloc（实得 %s / %s）\n" "$mallp" "$mallw" >&2
    bad=$((bad+1)); fi
  [ "$wtp" = "0" ] && [ "$wtw" = "1" ] || {
    printf "  ✗ ③ WITH_THREADS 不是 wasm32=0 / wasm64=1（实得 %s / %s）\n" "$wtp" "$wtw" >&2
    bad=$((bad+1)); }

  [ "$rsp" = "0" ] || {
    printf "  ✗ ④ wasm32 默认 RUST_SORT=%s，必须 0\n" "$rsp" >&2
    bad=$((bad+1)); }
  [ "$rsw" = "0" ] || {
    printf "  ✗ ④ wasm64 默认 RUST_SORT=%s，必须 0（零 Rust FFI）\n" "$rsw" >&2
    bad=$((bad+1)); }

  for old in product base w64 w64-std w64-threads wasm32-final master IllegalPerformance wasm64ip wasm64std; do
    if bash "$RELINK" exports "$old" >/dev/null 2>&1; then
      printf "  ✗ ⑤ 旧别名 %s 仍被识别（一线一名未彻底消融）\n" "$old" >&2
      bad=$((bad+1))
    fi
  done

  return $bad
}

if [ "${1:-}" = "--selftest" ]; then
  T="$(mktemp -d)"; bad=0; n=0

  n=$((n+1))
  if OUT="$(run_assertions 2>&1)"; then
    say "PASS | 真仓：双线参数组可区分 + 零 Rust FFI + 全部旧别名已拒"
  else
    say "fail | 真仓五条断言不成立"; printf '%s\n' "$OUT" | sed 's/^/    /'; bad=$((bad+1))
  fi

  n=$((n+1))
  cat > "$T/same.sh" <<'STUB'
#!/usr/bin/env bash
case "$2" in wasm32|wasm64) printf 'MEMORY64 0\nMALLOC \nWITH_THREADS 0\nRUST_SORT 0\n' ;; esac
exit 1
STUB
  chmod +x "$T/same.sh"
  export RELINK="$T/same.sh"
  if run_assertions >/dev/null 2>&1; then
    say "fail | ★ 双线参数相同 ⇒ 断言仍全过（无区分力）"; bad=$((bad+1))
  else
    say "PASS | ★ 双线参数相同 ⇒ ②/③ 必红（有区分力）"
  fi
  export RELINK="build/113/relink.sh"

  n=$((n+1))
  cat > "$T/ruston.sh" <<'STUB'
#!/usr/bin/env bash
case "$2" in
  wasm32) printf 'MEMORY64 0\nMALLOC \nWITH_THREADS 0\nRUST_SORT 0\n' ;;
  wasm64) printf 'MEMORY64 1\nMALLOC mimalloc\nWITH_THREADS 1\nRUST_SORT 1\n' ;;
  *) exit 1 ;;
esac
STUB
  chmod +x "$T/ruston.sh"
  export RELINK="$T/ruston.sh"
  if run_assertions >/dev/null 2>&1; then
    say "fail | ★ wasm64 默认 RUST_SORT=1 ⇒ 断言仍全过（零 Rust 边界失守）"; bad=$((bad+1))
  else
    say "PASS | ★ wasm64 默认 RUST_SORT=1 ⇒ ④ 必红（零 Rust 边界有牙齿）"
  fi
  export RELINK="build/113/relink.sh"

  n=$((n+1))
  cat > "$T/aliasok.sh" <<'STUB'
#!/usr/bin/env bash
case "$2" in
  wasm32) printf 'MEMORY64 0\nMALLOC \nWITH_THREADS 0\nRUST_SORT 0\n' ;;
  wasm64) printf 'MEMORY64 1\nMALLOC mimalloc\nWITH_THREADS 1\nRUST_SORT 0\n' ;;
  w64)    exit 0 ;;
  *)      exit 1 ;;
esac
STUB
  chmod +x "$T/aliasok.sh"
  export RELINK="$T/aliasok.sh"
  if run_assertions >/dev/null 2>&1; then
    say "fail | ★ 旧别名 w64 仍被接受 ⇒ 断言仍全过（⑤ 无区分力）"; bad=$((bad+1))
  else
    say "PASS | ★ 旧别名 w64 仍被接受 ⇒ ⑤ 必红（一线一名有牙齿）"
  fi
  export RELINK="build/113/relink.sh"

  n=$((n+1))
  EMPTY="$T/empty.sh"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$EMPTY"; chmod +x "$EMPTY"
  export RELINK="$EMPTY"
  if run_assertions >/dev/null 2>&1; then
    say "fail | ★ explain 空输出 ⇒ 断言仍全过（零值守卫失效）"; bad=$((bad+1))
  else
    say "PASS | ★ explain 空输出 ⇒ ① 必红（零值守卫成立）"
  fi
  export RELINK="build/113/relink.sh"

  rm -rf "$T"
  echo "=== check-one-line-two-products 自证：$((n-bad)) PASS / $bad fail ==="
  [ "$bad" = 0 ]
  exit $?
fi

say "查「一线一名双产品」…"
[ -f "$RELINK" ] || { say "FATAL: 读不到 $RELINK" >&2; exit 2; }

run_assertions; RC=$?
if [ "$RC" = 0 ]; then
  say ""
  say "两个模式的参数差异："
  python3 build/113/explain-diff.py "$RELINK" wasm32 wasm64
  say ""
  say "ok（一线一名：wasm32 / wasm64，默认零 Rust FFI，全部旧别名已退役）"
  exit 0
fi
say "FAILED：$RC 组断言不成立（见上）" >&2
exit 1
