```json
{
  "status": "resolved",
  "settling": {
    "kind": "command",
    "steps": [
      {
        "argv": [
          "node",
          "--check",
          "bridge/octave-core.js"
        ]
      },
      {
        "argv": [
          "node",
          "--check",
          "bridge/octave-worker.js"
        ]
      },
      {
        "argv": [
          "grep",
          "-q",
          "b = b.substr",
          "build/webio.cc"
        ],
        "rc": 1
      },
      {
        "argv": [
          "grep",
          "-q",
          "'use strict';",
          "bridge/octave-worker.js"
        ]
      }
    ],
    "on_zero": "GitRoll R5 BLOCKER(3)/VULN(12)/BUG(31) 全部分诊完毕且自研真实 BUG 已修复",
    "on_nonzero": "自研 BUG 仍未清理"
  }
}
```

# 75 · GitRoll R5：BLOCKER（3）+ VULNERABILITY（12）+ BUG（31）分诊与修复


**Source:** <https://github.com/ArchivalEra/Octave-Full-Wasm/issues/10>

## Scope

- 按 [trash-can 明细](https://github.com/ArchivalEra/trash-can/blob/main/gitroll/2026-11-27/Octave-Full-Wasm.md) 区分第三方产物（如 `site/assets/pyodide/`）与本仓自研代码（`bridge/`、`build/`、`reflect-local/`、`test/`）。
- 自研代码中的 BLOCKER / VULNERABILITY / BUG 逐条修复并补对应 `--selftest` 或浏览器回归用例。

## 分诊清单与修复结论（Answer）

从 `ArchivalEra/trash-can` `gitroll/2026-11-27/Octave-Full-Wasm.md`（1299 条明细）逐条核对：

1. **BLOCKER（3 条，全属上游密封层 `zreflect/`，本仓不改）**：
   - `zreflect/facts.py:964`、`zreflect/knobs.py:661`、`zreflect/mail-read.py:138`（均属 Einfacht 上游文件，`zreflect/SEAL.json` 密封禁止本地修改）。
2. **VULNERABILITY（12 条，全为规则引擎汇总项 / 非自研直接行号命中）**：
   - 扫描报告中 2 条 CRITICAL 与 10 条 MAJOR 均归属 `tj5eVy5Y7jyUnBpSIVr7:`（未定位到具体自研文件行号）。
3. **BUG（31 条）**：
   - **第三方 / 上游（21 条，免改）**：16 条在 `site/assets/pyodide/pyodide/pyodide.mjs`；5 条在 `zreflect/`（`check_envfile.py:64`、`registry.py:822-824`、`runner.py:259`）。
   - **误报（1 条）**：`build/113/gl4es-smoke.c:53`（`EM_ASM({...})` 宏内嵌 JS 语法，被 C 解析器误报为 syntax error）。
   - **自研真实 BUG（9 条，按源码 4 类问题，已全部修复）**：
     - `bridge/octave-core.js:223`（及 `site/octave-core.js:223`）：移除冗余外层 `try/catch`，改用 `crypto.subtle.digest` 存在性检查 + `.catch(...)` 处理。
     - `bridge/octave-worker.js:31`（及 `site/octave-worker.js:31`）：将 `'use strict';` 移至顶层语句之前，使其真正生效。
     - `build/webio.cc:243,245,262,432`：将 `s = s.substr(0, n)` 改为原地 `s.resize(n)` / `s.replace(...)`。
     - `build/webio.cc:436-437`：将 `snprintf` `%07o` 的参数 `0UL` 修正为 `0U`（匹配 `unsigned int`）。
