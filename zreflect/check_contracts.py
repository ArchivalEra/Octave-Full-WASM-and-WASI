#!/usr/bin/env python3
"""Pluggable call-site contract and cross-file indirection gate (`Opengrep` / `ast-grep`)."""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gate  # noqa: E402
import knobs  # noqa: E402
from gate import fatal, finish, main_selftest_or, meta, off  # noqa: E402
from i18n import M  # noqa: E402

_KNOB_CFG = "REFLECT_CONTRACTS"
_KNOB_ENG = "REFLECT_CONTRACTS_ENGINE"
_VALID_ENGINES = ("auto", "opengrep", "ast-grep")
_SKIP_ENTRY_PREFIXES = ("test_", "_", "__")


def _select_engine(requested):
    req = (requested or "auto").strip().lower()
    if req not in _VALID_ENGINES:
        return None, req
    candidates = ("opengrep", "ast-grep") if req == "auto" else (req,)
    for name in candidates:
        exe = shutil.which(name)
        if exe:
            return (name, exe), None
    return None, None


def _build_argv(engine, exe, conf, files):
    if engine == "opengrep":
        return [exe, "scan", "--config", conf, "--json", "--error", *files]
    args = [exe, "scan"]
    if os.path.isfile(conf):
        args += ["--config", conf]
    else:
        args += ["--rule", conf] if conf.endswith((".yml", ".yaml")) else []
    args += ["--json", *files]
    return args


def _format_json_items(items):
    out = []
    for item in items:
        if not isinstance(item, dict):
            continue
        path = item.get("path") or item.get("file") or ""
        start = item.get("start") or (item.get("range") or {}).get("start") or {}
        line = start.get("line") if isinstance(start, dict) else ""
        rid = item.get("check_id") or item.get("ruleId") or ""
        msg = (item.get("extra") or {}).get("message") or item.get("message") or rid
        out.append(M("contracts.finding", path=path, line=str(line), rule=rid, message=str(msg)[:140]))
    return out


def problems(out, rc, engine=""):
    """Parse `opengrep`/`ast-grep` JSON output + rc into structured messages."""
    text = (out or "").strip()
    if text.startswith(("{", "[")):
        try:
            data = json.loads(text)
            items = data.get("results", []) if isinstance(data, dict) else data
            if isinstance(items, list):
                found = _format_json_items(items)
                if found:
                    return found
                return [] if rc == 0 else [M("contracts.no_output", engine=engine, return_code=rc, detail="empty results")]
        except ValueError:
            pass
    if rc == 0:
        return []
    lines = [ln.strip() for ln in text.splitlines() if ln.strip()]
    detail = lines[-1][:160] if lines else ""
    return [M("contracts.no_output", engine=engine, return_code=rc, detail=detail)]


def indegree_findings(graph, max_indegree=1, ignore_prefixes=_SKIP_ENTRY_PREFIXES):
    """Flag defined functions in an interfile call-graph JSON with in-degree <= `max_indegree`."""
    nodes = graph.get("nodes") if isinstance(graph, dict) else None
    edges = graph.get("edges") if isinstance(graph, dict) else None
    if not isinstance(nodes, list) or not isinstance(edges, list):
        return []
    counts = {n["id"]: 0 for n in nodes if isinstance(n, dict) and n.get("id")}
    for edge in edges:
        if isinstance(edge, dict) and edge.get("to") in counts:
            counts[edge["to"]] += 1
    out = []
    for node in nodes:
        if not isinstance(node, dict) or not node.get("id"):
            continue
        name = str(node.get("name") or node["id"])
        if any(name.startswith(p) for p in ignore_prefixes):
            continue
        deg = counts.get(node["id"], 0)
        if deg <= max_indegree:
            out.append(M("contracts.low_indegree", symbol=name, degree=deg, path=str(node.get("path") or "")))
    return out


def _target_files(argv):
    if "--files" in argv:
        idx = argv.index("--files")
        return [a for a in argv[idx + 1:] if not a.startswith("-")]
    if "--affected" in argv:
        import impact  # noqa: PLC0415
        changed = impact.git_changed_files()
        if changed is not None:
            return [p for p in changed if p.endswith(".py") and os.path.isfile(os.path.join(gate.GATE_REPO, p))]
    return ["."]


def _resolve_config():
    cfg_raw = (knobs.raw(_KNOB_CFG) or "").strip()
    if cfg_raw:
        return cfg_raw, True
    for candidate in ("sgconfig.yml", "contracts"):
        if os.path.exists(os.path.join(gate.GATE_REPO, candidate)):
            return candidate, False
    return "", False


def _exec_ast_grep_dir(exe, conf, files):
    rule_files = sorted(
        os.path.join(conf, fn) for fn in os.listdir(conf) if fn.endswith((".yml", ".yaml"))
    )
    if not rule_files:
        return 2, "no rule files in directory"
    merged: list[dict] = []
    last_rc = 0
    for rf in rule_files:
        p = subprocess.run([exe, "scan", "--rule", rf, "--json", *files], cwd=gate.GATE_REPO,
                           capture_output=True, text=True, timeout=300,
                           encoding="utf-8", errors="replace")
        if p.returncode not in (0, 1):
            return p.returncode, (p.stdout or "") + (p.stderr or "")
        if p.stdout.strip().startswith("["):
            merged.extend(json.loads(p.stdout))
        last_rc = max(last_rc, p.returncode)
    return last_rc, json.dumps(merged)


def _run_contract_engine(engine, exe, conf, files):
    if engine == "ast-grep" and os.path.isdir(conf):
        return _exec_ast_grep_dir(exe, conf, files)
    p = subprocess.run(_build_argv(engine, exe, conf, files), cwd=gate.GATE_REPO,
                       capture_output=True, text=True, timeout=300,
                       encoding="utf-8", errors="replace")
    return p.returncode, (p.stdout or "") + (p.stderr or "")


def run(argv=None):
    argv = list(sys.argv[1:] if argv is None else argv)
    cfg, explicit = _resolve_config()
    if not cfg:
        return off(M("contracts.off_config"))
    conf = cfg if os.path.isabs(cfg) else os.path.join(gate.GATE_REPO, cfg)
    if not os.path.exists(conf):
        return fatal(M("contracts.config_missing", path=cfg)) if explicit else off(M("contracts.off_config"))
    chosen, bad_eng = _select_engine(knobs.get(_KNOB_ENG))
    if bad_eng is not None:
        return fatal(M("contracts.bad_engine", value=bad_eng, valid=", ".join(_VALID_ENGINES)))
    if chosen is None:
        return off(M("contracts.off_tool", engine=knobs.get(_KNOB_ENG) or "opengrep/ast-grep"))
    engine, exe = chosen
    files = _target_files(argv)
    if not files:
        return off(M("contracts.off_no_targets"))
    try:
        rc, out = _run_contract_engine(engine, exe, conf, files)
    except (OSError, subprocess.SubprocessError, ValueError) as exc:
        return fatal(M("contracts.tool_broken", engine=engine, error=exc))
    probs = problems(out, rc, engine=engine)
    if rc not in (0, 1) and all(m.code == "contracts.no_output" for m in probs):
        return fatal(M("contracts.config_broken", path=cfg, engine=engine, detail=probs[0].params.get("detail", "")))
    return finish(M("contracts.title"), probs, M("contracts.ok", engine=engine, config=cfg))


def _env_case(cfg_val, eng_val, want_rc):
    import tempfile  # noqa: PLC0415
    saved_repo = gate.GATE_REPO
    saved_cfg, saved_eng = os.environ.get(_KNOB_CFG), os.environ.get(_KNOB_ENG)
    with tempfile.TemporaryDirectory() as d:
        gate.GATE_REPO = d
        if cfg_val is None:
            os.environ.pop(_KNOB_CFG, None)
        else:
            os.environ[_KNOB_CFG] = cfg_val
        if eng_val is None:
            os.environ.pop(_KNOB_ENG, None)
        else:
            os.environ[_KNOB_ENG] = eng_val
        try:
            return run([]) == want_rc
        finally:
            gate.GATE_REPO = saved_repo
            for k, v in ((_KNOB_CFG, saved_cfg), (_KNOB_ENG, saved_eng)):
                if v is None:
                    os.environ.pop(k, None)
                else:
                    os.environ[k] = v


def _rule_targets_timeout_case():
    sg_hit = json.dumps([{
        "ruleId": "forbid-run-steps-timeout",
        "file": "zreflect/check_facts_replay.py",
        "range": {"start": {"line": 63}},
        "message": "do not pass explicit timeout=",
    }])
    probs = problems(sg_hit, 1, "ast-grep")
    if len(probs) != 1 or probs[0].code != "contracts.finding":
        return False
    path = os.path.join(gate.tool_repo(), "contracts", "forbid-run-steps-timeout.yml")
    if not os.path.isfile(path):
        return True
    text = open(path, encoding="utf-8").read()
    return "run_steps" in text and "timeout" in text and "forbid-run-steps-timeout" in text


def _cases():
    og_hit = json.dumps({
        "results": [{
            "check_id": "forbid-run-steps-timeout",
            "path": "zreflect/check_facts_replay.py",
            "start": {"line": 64},
            "extra": {"message": "do not pass explicit timeout="},
        }],
    })
    graph = {
        "nodes": [
            {"id": "a.py:dead", "name": "dead", "path": "a.py"},
            {"id": "a.py:once", "name": "once", "path": "a.py"},
            {"id": "a.py:shared", "name": "shared", "path": "a.py"},
            {"id": "a.py:test_ok", "name": "test_ok", "path": "a.py"},
        ],
        "edges": [
            {"from": "b.py:main", "to": "a.py:once"},
            {"from": "b.py:main", "to": "a.py:shared"},
            {"from": "c.py:run", "to": "a.py:shared"},
        ],
    }
    return [
        ("contracts.clean_is_clean", lambda: problems('{"results": []}', 0, "opengrep") == []),
        ("★ contracts.json_finding_reported",
         lambda: [p.code for p in problems(og_hit, 1, "opengrep")] == ["contracts.finding"]),
        ("★ contracts.silent_failure_is_loud",
         lambda: [p.code for p in problems("boom", 2, "opengrep")] == ["contracts.no_output"]),
        ("★ contracts.indegree_flags_zero_and_one",
         lambda: [p.params["symbol"] for p in indegree_findings(graph)] == ["dead", "once"]),
        ("contracts.unset_is_off", lambda: _env_case(None, None, 0)),
        ("★ contracts.missing_explicit_config_fatals", lambda: _env_case("missing_contracts", None, 2)),
        ("★ contracts.bad_engine_fatals",
         lambda: _env_case(os.path.join(gate.tool_repo(), "contracts"), "bogus", 2)),
        ("★ contracts.timeout_rule_present", _rule_targets_timeout_case),
    ]


GATE = meta(
    "Contract gate",
    "pluggable Opengrep/ast-grep check: call-site parameter contracts, thin wrappers, interfile in-degree 0/1",
    knobs=("REFLECT_CONTRACTS", "REFLECT_CONTRACTS_ENGINE"),
    scopes=("*.py",),
    off_reason="neither opengrep nor ast-grep installed, or REFLECT_CONTRACTS unset => explicitly off (pluggable)",
)

if __name__ == "__main__":
    sys.exit(main_selftest_or(sys.argv[1:], M("gate.title.contracts"), _cases, run))
