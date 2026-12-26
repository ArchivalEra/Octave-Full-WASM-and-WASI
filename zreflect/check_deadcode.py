#!/usr/bin/env python3
"""Pluggable incremental dead-code gate wrapping `Skylos` (`done --base <ref>`)."""
from __future__ import annotations

import os
import re
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gate  # noqa: E402
import knobs  # noqa: E402
from gate import fatal, finish, main_selftest_or, meta, off  # noqa: E402
from i18n import M  # noqa: E402

_KNOB_ON = "REFLECT_DEADCODE"
_KNOB_BASE = "REFLECT_DEADCODE_BASE"
_LOC_RE = re.compile(r"\.py:\d+")


def problems(out, rc):
    """Parse `skylos` output + rc into structured messages."""
    if rc == 0:
        return []
    lines = [ln.strip() for ln in (out or "").splitlines() if ln.strip()]
    hits = [ln for ln in lines if _LOC_RE.search(ln)]
    if not hits:
        detail = lines[-1][:160] if lines else ""
        return [M("deadcode.no_output", return_code=rc, detail=detail)]
    return [M("deadcode.finding", text=ln[:180]) for ln in hits[:30]]


def _build_argv(exe, base_ref):
    if base_ref:
        return [exe, "done", "--base", base_ref]
    return [exe, "."]


def run(argv=None):
    _ = argv
    if knobs.flag(_KNOB_ON) is not True:
        return off(M("deadcode.off_unset"))
    exe = shutil.which("skylos")
    if not exe:
        return off(M("deadcode.off_tool", tool="skylos"))
    base_ref = (knobs.get(_KNOB_BASE) or "").strip()
    try:
        p = subprocess.run(_build_argv(exe, base_ref), cwd=gate.GATE_REPO,
                           capture_output=True, text=True, timeout=300,
                           encoding="utf-8", errors="replace")
    except (OSError, subprocess.SubprocessError) as exc:
        return fatal(M("deadcode.tool_broken", error=exc))
    out = (p.stdout or "") + (p.stderr or "")
    probs = problems(out, p.returncode)
    if p.returncode not in (0, 1) and all(m.code == "deadcode.no_output" for m in probs):
        return fatal(M("deadcode.tool_broken", error=probs[0].params.get("detail", "")))
    return finish(M("deadcode.title"), probs, M("deadcode.ok", base=base_ref or "full"))


def _unset_off_case():
    saved = os.environ.pop(_KNOB_ON, None)
    try:
        return run([]) == 0
    finally:
        if saved is not None:
            os.environ[_KNOB_ON] = saved


def _cases():
    return [
        ("deadcode.clean_is_clean", lambda: problems("", 0) == []),
        ("★ deadcode.finding_reported",
         lambda: [p.code for p in problems("src/app.py:42 unused function helper", 1)] == ["deadcode.finding"]),
        ("★ deadcode.silent_failure_is_loud",
         lambda: [p.code for p in problems("error: bad flag", 2)] == ["deadcode.no_output"]),
        ("deadcode.unset_is_off", _unset_off_case),
    ]


GATE = meta(
    "Dead-code gate",
    "pluggable Skylos incremental dead/test-only symbol check (`done --base <ref>`)",
    knobs=("REFLECT_DEADCODE", "REFLECT_DEADCODE_BASE"),
    scopes=("*.py",),
    off_reason="REFLECT_DEADCODE unset/off or skylos not installed => explicitly off (pluggable)",
)

if __name__ == "__main__":
    sys.exit(main_selftest_or(sys.argv[1:], M("gate.title.deadcode"), _cases, run))
