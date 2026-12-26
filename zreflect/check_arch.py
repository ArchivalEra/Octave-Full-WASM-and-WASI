#!/usr/bin/env python3
"""Pluggable architecture-layer gate wrapping `import-linter` (`grimp`)."""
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

_KNOB = "REFLECT_ARCH_CONFIG"
_BROKEN_RE = re.compile(r"\bBROKEN\b")
_SUMMARY_RE = re.compile(r"\bContracts:\s+\d+\s+kept,\s+\d+\s+broken\b", re.I)


def _has_contract_report(out):
    text = out or ""
    return bool(_SUMMARY_RE.search(text) or _BROKEN_RE.search(text))


def problems(out, rc):
    """Parse `lint-imports` output + rc into structured messages."""
    if rc == 0:
        return []
    lines = [ln.strip() for ln in (out or "").splitlines() if ln.strip()]
    hits = [ln for ln in lines if _BROKEN_RE.search(ln) or "->" in ln]
    if not hits:
        detail = lines[-1][:160] if lines else ""
        return [M("arch.no_output", return_code=rc, detail=detail)]
    return [M("arch.finding", text=ln[:180]) for ln in hits[:20]]


def _resolve_config():
    cfg_raw = (knobs.raw(_KNOB) or "").strip()
    if cfg_raw:
        return cfg_raw, True
    for candidate in (".importlinter", "setup.cfg"):
        if os.path.isfile(os.path.join(gate.GATE_REPO, candidate)):
            if candidate == ".importlinter":
                return candidate, False
            text = open(os.path.join(gate.GATE_REPO, candidate), encoding="utf-8", errors="replace").read()
            if "[importlinter]" in text:
                return candidate, False
    return "", False


def _probe_tool():
    exe = shutil.which("lint-imports")
    return [exe] if exe else None


def run(argv=None):
    _ = argv
    cfg, explicit = _resolve_config()
    if not cfg:
        return off(M("arch.off_config"))
    conf = cfg if os.path.isabs(cfg) else os.path.join(gate.GATE_REPO, cfg)
    if not os.path.isfile(conf):
        return fatal(M("arch.config_missing", path=cfg)) if explicit else off(M("arch.off_config"))
    tool = _probe_tool()
    if tool is None:
        return off(M("arch.off_tool", tool="lint-imports"))
    try:
        p = subprocess.run([*tool, "--config", conf], cwd=gate.GATE_REPO,
                           capture_output=True, text=True, timeout=300,
                           encoding="utf-8", errors="replace")
    except (OSError, subprocess.SubprocessError) as exc:
        return fatal(M("arch.tool_broken", error=exc))
    out = (p.stdout or "") + (p.stderr or "")
    if p.returncode != 0 and not _has_contract_report(out):
        detail = next((ln.strip() for ln in reversed(out.splitlines()) if ln.strip()), "")[:200]
        return fatal(M("arch.config_broken", path=cfg, detail=detail))
    return finish(M("arch.title"), problems(out, p.returncode), M("arch.ok", config=cfg))


def _missing_explicit_case():
    import tempfile  # noqa: PLC0415
    saved_repo = gate.GATE_REPO
    saved_env = os.environ.get(_KNOB)
    with tempfile.TemporaryDirectory() as d:
        gate.GATE_REPO = d
        os.environ[_KNOB] = "missing.importlinter"
        try:
            return run([]) == 2
        finally:
            gate.GATE_REPO = saved_repo
            if saved_env is None:
                os.environ.pop(_KNOB, None)
            else:
                os.environ[_KNOB] = saved_env


def _unset_off_case():
    import tempfile  # noqa: PLC0415
    saved_repo = gate.GATE_REPO
    saved_env = os.environ.pop(_KNOB, None)
    with tempfile.TemporaryDirectory() as d:
        gate.GATE_REPO = d
        try:
            return run([]) == 0
        finally:
            gate.GATE_REPO = saved_repo
            if saved_env is not None:
                os.environ[_KNOB] = saved_env


def _cases():
    sample_broken = (
        "Contracts\n"
        "---------\n"
        "Core must not import upper layers BROKEN\n"
        "mypkg.core -> mypkg.api\n"
        "Contracts: 0 kept, 1 broken.\n"
    )
    return [
        ("arch.clean_is_clean", lambda: problems("Contracts: 2 kept, 0 broken.\n", 0) == []),
        ("★ arch.broken_contract_reported",
         lambda: [p.code for p in problems(sample_broken, 1)] == ["arch.finding", "arch.finding"]
         and _has_contract_report(sample_broken)),
        ("★ arch.silent_failure_is_loud",
         lambda: [p.code for p in problems("usage error", 2)] == ["arch.no_output"]
         and not _has_contract_report("usage error")),
        ("arch.unset_is_off", _unset_off_case),
        ("★ arch.missing_explicit_config_fatals", _missing_explicit_case),
    ]


GATE = meta(
    "Architecture layer gate",
    "pluggable import-linter/grimp check: layers, forbidden imports, indirect chains, deferred imports",
    knobs=("REFLECT_ARCH_CONFIG",),
    scopes=("*.py", ".importlinter"),
    off_reason="import-linter not installed or REFLECT_ARCH_CONFIG unset => explicitly off (pluggable)",
)

if __name__ == "__main__":
    sys.exit(main_selftest_or(sys.argv[1:], M("gate.title.arch"), _cases, run))
