#!/usr/bin/env bash
# Run GNU Octave 11.3.0's official __run_test_suite__ against system octave or cabi (test_host).
# Usage: bash test/official/run-native.sh [octave|cabi] [all|subdir]
set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
TARGET="${1:-octave}"
FILTER="${2:-all}"
OCTAVE_VER="${OCTAVE_VERSION:-11.3.0}"
OUT_DIR="$REPO_ROOT/build/official-tests/$TARGET"
mkdir -p "$OUT_DIR"

run_octave_expr() {
  local expr="$1"
  case "$TARGET" in
    octave)
      command -v octave >/dev/null 2>&1 || { echo "FATAL: missing host octave" >&2; exit 1; }
      (cd "$OUT_DIR" && octave -qf --eval "$expr")
      ;;
    cabi)
      local host="$REPO_ROOT/build/native/out/test_host"
      local inst="$REPO_ROOT/build/native/out/install"
      [ -x "$host" ] || { echo "FATAL: missing $host (run bash cabi/build-octave.sh)" >&2; exit 1; }
      local script="$OUT_DIR/_run_official.m"
      printf '%s\n' "$expr" > "$script"
      (
        cd "$OUT_DIR"
        LD_LIBRARY_PATH="$inst/lib/octave/$OCTAVE_VER" \
        OCTAVE_HOME="$inst" \
        "$host" "$script"
      )
      ;;
    *)
      echo "FATAL: unknown target '$TARGET' (expected octave or cabi)" >&2
      exit 2
      ;;
  esac
}

if [ "$TARGET" = "octave" ]; then
  M_ROOT="/usr/share/octave/$OCTAVE_VER/m"
else
  M_ROOT="$REPO_ROOT/build/native/out/install/share/octave/$OCTAVE_VER/m"
fi
TST_ROOT="$REPO_ROOT/build/native/src/octave-$OCTAVE_VER/test"

[ -d "$M_ROOT" ] || { echo "FATAL: missing m root $M_ROOT" >&2; exit 1; }

if [ "$FILTER" = "all" ]; then
  FUND_EXPR="{'$M_ROOT'}"
  if [ -d "$TST_ROOT" ]; then
    TEST_EXPR="{'$TST_ROOT'}"
  else
    TEST_EXPR="{}"
  fi
else
  [ -d "$M_ROOT/$FILTER" ] || { echo "FATAL: missing subdir $M_ROOT/$FILTER" >&2; exit 1; }
  FUND_EXPR="{'$M_ROOT/$FILTER'}"
  TEST_EXPR="{}"
fi

LOG_FILE="$OUT_DIR/fntests.log"
rm -f "$LOG_FILE" "$OUT_DIR/summary.json"

EXPR="
more off;
warning ('off', 'Octave:gnuplot-graphics');
[dp, dn, dxf, dxb, dsk, drts, dreg] = __run_test_suite__ ($FUND_EXPR, $TEST_EXPR);
printf ('OFFICIAL_RESULT target=%s filter=%s pass=%d fail=%d xfail=%d xbug=%d skip=%d rts=%d reg=%d\n', '$TARGET', '$FILTER', dp, dn, dxf, dxb, dsk, drts, dreg);
"

echo "=== Running official Octave $OCTAVE_VER suite: target=$TARGET filter=$FILTER ==="
run_octave_expr "$EXPR" 2>&1 | tee "$OUT_DIR/stdout.log"

python3 - "$LOG_FILE" "$OUT_DIR/stdout.log" "$OUT_DIR/summary.json" "$TARGET" "$FILTER" <<'PY'
import json, pathlib, re, sys

log_path, out_log_path, out_path, target, flt = sys.argv[1:]
text = pathlib.Path(out_log_path).read_text(encoding="utf-8", errors="replace") if pathlib.Path(out_log_path).is_file() else ""
flog = pathlib.Path(log_path).read_text(encoding="utf-8", errors="replace") if pathlib.Path(log_path).is_file() else ""
sum_idx = text.rfind("\nSummary:")
sum_block = text[sum_idx:] if sum_idx >= 0 else text
m_res = re.search(
    r"OFFICIAL_RESULT\s+target=\S+\s+filter=\S+\s+pass=(\d+)\s+fail=(\d+)\s+xfail=(\d+)\s+xbug=(\d+)\s+skip=(\d+)\s+rts=(\d+)\s+reg=(\d+)",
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
    "target": target,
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
