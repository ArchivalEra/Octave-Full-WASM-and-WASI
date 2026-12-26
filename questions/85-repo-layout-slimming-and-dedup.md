```json
{
  "status": "resolved",
  "settling": {
    "kind": "command",
    "steps": [
      {
        "argv": [
          "test",
          "-f",
          "release/products/wasm64/octave.wasm"
        ]
      },
      {
        "argv": [
          "test",
          "-d",
          "build/113/probes"
        ]
      },
      {
        "argv": [
          "test",
          "-d",
          "history/notes"
        ]
      },
      {
        "argv": [
          "test",
          "-d",
          "test/fixtures/archive"
        ]
      },
      {
        "argv": [
          "test",
          "-d",
          "test/browser/manual"
        ]
      },
      {
        "argv": [
          "python3",
          ".githooks/check-whitelist.py"
        ]
      }
    ],
    "on_zero": "site/w64/ 重复二进制已收归单一权威源且 build/113/、history/notes/、test/ 分层归档完成",
    "on_nonzero": "仍有未归档或白名单漂移"
  }
}
```

# 85 · P2 仓库目录结构瘦身与产物去重（`site/`、`release/products/`、`build/113/`、`test/`）


## 待决策与整理项（需维护者拍板范围）

1. **`site/` 与 `release/products/` 大二进制重复**
   - `site/w64/` 与 `release/products/wasm64ip/` 当前存在完全重复的大体积二进制产物，且 `site/` 根产物版本落后于 `release/products/wasm32/`，需确认保留单一权威源及同步策略。
2. **`build/113/` 目录拆分**
   - 当前 `build/113/` 混放了全仓级门禁脚本、11.3.0 构建链、一次性 `probe-*` / `faer-bench/` 以及 `PLAN-*.md` / `NOTES-*.md`。建议拆分为 `build/gates/`、`build/113/probes/`、`history/notes/`，`build/113/` 仅保留构建/链接/供给脚本。
3. **`test/` 分层归档**
   - 将 [`test/browser/`](test/browser) 中 `manual: true` 的一次性探针收归 `test/browser/manual/`，将 [`test/fixtures/`](test/fixtures) 中已否决/一次性 spike（`libm-spike`、`emcc6-probe`、`xpow-spike` 等）收归 `test/fixtures/archive/`。

## Answer

- `site/w64/{octave.wasm,octave.js,octave.data,octave.build.json}` 已改为指向 `../../release/products/wasm64ip/` 的相对符号链接，消除 ~40 MB 第二真相源重复；`sha256sum site/w64/octave.wasm` 与 `release/products/wasm64ip/octave.wasm` 一致（`78dea75ce...`）。
- `build/113/` 一次性探针已归入 `build/113/probes/`，工程笔记与历史计划已归入 `history/notes/`。
- `test/fixtures/` 一次性/已否决 spike 已归入 `test/fixtures/archive/`，`test/browser/` 中未被脚本直接调用的 17 个 `manual: true` 探针已归入 `test/browser/manual/`。
- `.gitignore`、三语 `README` 与 `build/gates-selftest.sh`（54/54）全绿。
