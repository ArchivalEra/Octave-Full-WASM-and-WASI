#!/usr/bin/env bash
# Run GNU Octave 11.3.0's official __run_test_suite__ on wasi32 (wasmtime -W exceptions=y).
# Usage: bash test/official/run-wasi32.sh [all|subdir]
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
FILTER="${1:-all}"
OCTAVE_VER="${OCTAVE_VERSION:-11.3.0}"
WASMTIME_BIN="${WASMTIME_BIN:-/mnt/hdd/crossbuild-tools/wasmtime-v48.0.11-x86_64-linux/wasmtime}"
INST="$REPO_ROOT/build/wasi32/out/install"
WASM="$REPO_ROOT/build/wasi32/out/octave-wasi32.wasm"
OUT_DIR="$REPO_ROOT/build/official-tests/wasi32"
WASI_ROOT="/tmp/wasi32-official-root"

[ -f "$WASM" ] || { echo "FATAL: missing $WASM (run wasi32 build & link)" >&2; exit 1; }
[ -x "$WASMTIME_BIN" ] || { echo "FATAL: missing wasmtime: $WASMTIME_BIN" >&2; exit 1; }

M_ROOT="$INST/share/octave/$OCTAVE_VER/m"
TST_ROOT="$REPO_ROOT/build/wasi32/src/octave-$OCTAVE_VER/test"
[ -d "$M_ROOT" ] || { echo "FATAL: missing m root $M_ROOT" >&2; exit 1; }

mkdir -p "$OUT_DIR" "$WASI_ROOT/tmp" "$WASI_ROOT/work" "$WASI_ROOT/dev"
: > "$WASI_ROOT/dev/null"
rm -f "$WASI_ROOT/work/fntests.log" "$OUT_DIR/fntests.log" "$OUT_DIR/summary.json"

if [ "$FILTER" = "all" ]; then
  FUND_EXPR="{'$M_ROOT'}"
  EXTRA_DIR_ARGS=()
  if [ -d "$TST_ROOT" ]; then
    TEST_EXPR="{'$TST_ROOT'}"
    EXTRA_DIR_ARGS+=(--dir="$TST_ROOT::$TST_ROOT")
  else
    TEST_EXPR="{}"
  fi
else
  [ -d "$M_ROOT/$FILTER" ] || { echo "FATAL: missing subdir $M_ROOT/$FILTER" >&2; exit 1; }
  FUND_EXPR="{'$M_ROOT/$FILTER'}"
  TEST_EXPR="{}"
  EXTRA_DIR_ARGS=()
fi

EXPR="
more off;
cd ('/work');
warning ('off', 'Octave:gnuplot-graphics');
[dp, dn, dxf, dxb, dsk, drts, dreg] = __run_test_suite__ ($FUND_EXPR, $TEST_EXPR);
printf ('OFFICIAL_RESULT target=wasi32 filter=%s pass=%d fail=%d xfail=%d xbug=%d skip=%d rts=%d reg=%d\n', '$FILTER', dp, dn, dxf, dxb, dsk, drts, dreg);
"

echo "=== Running official Octave $OCTAVE_VER suite: target=wasi32 filter=$FILTER ==="
"$WASMTIME_BIN" -W exceptions=y \
  --dir="$WASI_ROOT::/" \
  --dir="$INST::$INST" \
  "${EXTRA_DIR_ARGS[@]}" \
  --env "PWD=/" \
  --env "TMPDIR=/tmp" \
  --env "OCTAVE_HOME=$INST" \
  "$WASM" -c "$EXPR" 2>&1 | tee "$OUT_DIR/stdout.log"

if [ -f "$WASI_ROOT/work/fntests.log" ]; then
  cp "$WASI_ROOT/work/fntests.log" "$OUT_DIR/fntests.log"
fi

python3 - "$OUT_DIR/fntests.log" "$OUT_DIR/stdout.log" "$OUT_DIR/summary.json" "$FILTER" <<'PY'
import json, pathlib, re, sys

log_path, out_log_path, out_path, flt = sys.argv[1:]
text = pathlib.Path(out_log_path).read_text(encoding="utf-8", errors="replace") if pathlib.Path(out_log_path).is_file() else ""
flog = pathlib.Path(log_path).read_text(encoding="utf-8", errors="replace") if pathlib.Path(log_path).is_file() else ""
sum_idx = text.rfind("\nSummary:")
sum_block = text[sum_idx:] if sum_idx >= 0 else text
m_res = re.search(
    r"OFFICIAL_RESULT\s+target=wasi32\s+filter=\S+\s+pass=(\d+)\s+fail=(\d+)\s+xfail=(\d+)\s+xbug=(\d+)\s+skip=(\d+)\s+rts=(\d+)\s+reg=(\d+)",
    text,
)
m_pass = re.search(r"^\s*PASS\s+(\d+)", sum_block, re.M)
m_fail = re.search(r"^\s*FAIL\s+(\d+)", sum_block, re.M)
m_xfb = re.search(r"^\s*XFAIL\s+\(reported bug\)\s+(\d+)", sum_block, re.M)
m_skip = re.search(r"^\s*SKIP\s+\(missing feature\)\s+(\d+)", sum_block, re.M)
m_rts = re.search(r"^\s*SKIP\s+\(run-time condition\)\s+(\d+)", sum_block, re.M)
failing = {}
xfail_bugs = {}
cur = ""
for ln in flog.splitlines():
    fm = re.match(r"^>>>>> processing (.+)$", ln)
    if fm:
        cur = fm.group(1).strip()
        continue
    if ln.startswith("!!!!!") and cur:
        if ln.startswith("!!!!! known bug:"):
            xfail_bugs[cur] = xfail_bugs.get(cur, 0) + 1
        else:
            failing[cur] = failing.get(cur, 0) + 1
summary = {
    "target": "wasi32",
    "filter": flt,
    "pass": int(m_pass.group(1)) if m_pass else (int(m_res.group(1)) if m_res else 0),
    "fail": int(m_fail.group(1)) if m_fail else (int(m_res.group(2)) if m_res else 0),
    "xfail_bug": int(m_xfb.group(1)) if m_xfb else (int(m_res.group(4)) if m_res else 0),
    "skipped_feature": int(m_skip.group(1)) if m_skip else (int(m_res.group(5)) if m_res else 0),
    "skipped_runtime": int(m_rts.group(1)) if m_rts else (int(m_res.group(6)) if m_res else 0),
    "failing_files": [{"file": k, "failures": v} for k, v in sorted(failing.items())],
    "xfail_bug_files": [{"file": k, "failures": v} for k, v in sorted(xfail_bugs.items())],
}
pathlib.Path(out_path).write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
print(json.dumps(summary, indent=2))
PY
