# PRINCIPLES · Octave-Full-Wasm

> Architecture principles enforced by `zreflect/doc.py` and `reflect-local/principles.json`, rendered via `python3 zreflect/facts.py --render-doc`.

<!-- AUTO:RULES -->
> This block is rendered by `zreflect/facts.py --render-doc` from the `RULES` table in `zreflect/doc.py` (plus optional `reflect-local/principles.json`); **do not hand-edit**.
> Display-only summary; `check_facts_replay` executes structured `Rule.steps` directly at every commit.

| id | principle | judging command |
|---|---|---|
| `client_side_only` | client-side execution only: bridge/ ships static HTML, JS, and wasm artifacts with zero server-side execution endpoints | `python3 -c "import os,sys;ok=os.path.isfile('bridge/index.html') and os.path.isfile('bridge/octave-core.js');print('client_side_only=ok' if ok else 'missing');sys.exit(0 if ok else 1)"` |
| `declared_not_globbed` | predicates are declarations, not filenames: the execution surface reads registry --run <phase> | `python3 zreflect/registry.py --gates` |
| `exec_position_is_a_command` | every execution position (Settling / evidence) must hold a runnable command | `python3 -c "import sys;sys.path.insert(0,'zreflect');import doc;bad=doc.all_exec_position_problems();[print(p) for p in bad] or print('prose_positions=0');sys.exit(1 if bad else 0)"` |
| `falsifiable` | claims must be falsifiable: every declared gate carries a runnable --selftest | `python3 zreflect/registry.py --all-runnable` |
| `gate_and_module_disjoint` | each core file declares at most one of `GATE` or `MODULE`, never both | `python3 -c "import sys;sys.path.insert(0,'zreflect');import doc;bad=doc.boundary_problems('gate_and_module_disjoint');[print(x) for x in bad] or print('gate_and_module_disjoint=ok');sys.exit(1 if bad else 0)"` |
| `hard_needs_criterion` | a rule is hard only if it has a machine criterion; without one it does not enter the table at all | `python3 -c "import sys;sys.path.insert(0,'zreflect');import doc;p=doc._cmd_shape_problems();print('shape_problems=%d' % len(p));sys.exit(1 if p else 0)"` |
| `hook_not_a_gate` | `reflect-local/hook.py` is a hook adapter, never declaring `GATE = meta(...)` | `python3 -c "import sys;sys.path.insert(0,'zreflect');import doc;bad=doc.boundary_problems('hook_not_a_gate');[print(x) for x in bad] or print('hook_not_a_gate=ok');sys.exit(1 if bad else 0)"` |
| `host_agnostic` | the suite's source recognizes no host's directory names or config formats | `python3 -c "import os,sys;w=['.'+chr(122)+chr(99)+chr(111)+chr(100)+chr(101)+'/','ZCODE_'+'PROJECT_DIR','hook'+'SpecificOutput'];bad=[(d,f) for d in ('zreflect','reflect-local') for r,_,fs in os.walk(d) for f in fs if f.endswith('.py') and any(k in open(os.path.join(r,f),encoding='utf-8',errors='replace').read() for k in w)];print('host_coupled=%d' % len(bad));sys.exit(1 if bad else 0)"` |
| `lane_purity` | two canonical lanes only (wasm32 and wasm64): architecture must match host/.oct/site assets and retired aliases must never reappear | `python3 build/113/check-lane-purity.py --selftest` |
| `legacy_channels_retired` | legacy mail inbox, legacy hook wrapper directory, root facts wrapper, and root selftest shim remain retired after Trust v2 upgrade | `python3 -c "import os,sys;bad=[p for p in ('mail','reflect-'+'hooks','build/'+'facts.py','gates-selftest.sh') if os.path.exists(p)];print('legacy_channels_retired=ok' if not bad else 'bad='+','.join(bad));sys.exit(1 if bad else 0)"` |
| `module_boundaries` | declarative import boundary matrix: pure `knobs.py`/`gate.py` (no `ast`), no non-`check_*` (incl. `doctor.py`) importing `check_*`, and one-way `_LAYER_RANK` DAG | `python3 -c "import sys;sys.path.insert(0,'zreflect');import doc;bad=doc.boundary_problems('module_boundaries');[print(x) for x in bad] or print('module_boundaries=ok');sys.exit(1 if bad else 0)"` |
| `only_measured` | numbers/behavior trust measurement only; every fact must carry a re-run command | `python3 -c "import json,sys;sys.path.insert(0,'zreflect');import knobs;d=json.load(open(knobs.repo_path('REFLECT_FACTS'),encoding='utf-8'))['facts'];bad=[k for k,v in d.items() if not (isinstance(v,dict) and ((isinstance(v.get('steps'),list) and bool(v['steps'])) or str(v.get('cmd','')).strip()))];print('facts_without_cmd=%d' % len(bad));sys.exit(1 if bad else 0)"` |
| `plugin_registry_clean` | plugin registry keys match wasm32/wasm64 only, inactive entries stay explicitly marked archived/optional, and release/products/ matches declared plugins | `python3 build/113/plugin-check.py --selftest && python3 build/113/plugin-check.py --site release/products` |
| `selfcert_harness` | every declared module must have a --selftest entry | `python3 -c "import sys;sys.path.insert(0,'zreflect');import registry;u=registry.selftest_modules()[1];print('missing_selftest=%d' % len(u));sys.exit(1 if u else 0)"` |
| `single_name_per_line` | one line has exactly one canonical name (wasm32 or wasm64) across lanes.json, plugins.json, relink.sh, release/products, site/, and bridge/lane.js with zero default Rust FFI | `python3 build/113/check-lanes-single-source.py && python3 build/113/check-lanes-single-source.py --selftest && bash build/113/check-one-line-two-products.sh && bash build/113/check-one-line-two-products.sh --selftest` |
| `zero_silent_fallback` | no silent fallback in lane selection: invalid/missing __octaveLanes, unknown/retired ?lane=, unknown filesFor(), undeployed lanes, and unrunnable environments must throw loudly | `node build/113/lane-pick-selftest.mjs` |

16 principles -- each with a judging command that **really runs**.
<!-- /AUTO:RULES -->
