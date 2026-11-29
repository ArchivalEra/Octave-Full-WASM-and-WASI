# 85 · P2 仓库目录结构瘦身与产物去重（`site/`、`release/products/`、`build/113/`、`test/`）

**Status:** ready-for-human
**Settling:** 不存在 —— 本工单第一交付物：由维护者确认拆分边界后，消除 `site/` 与 `release/products/` 重复二进制并完成 `build/113/` 与 `test/` 分层

## 待决策与整理项（需维护者拍板范围）

1. **`site/` 与 `release/products/` 大二进制重复**
   - `site/w64/` 与 `release/products/wasm64ip/` 当前存在完全重复的大体积二进制产物，且 `site/` 根产物版本落后于 `release/products/wasm32/`，需确认保留单一权威源及同步策略。
2. **`build/113/` 目录拆分**
   - 当前 `build/113/` 混放了全仓级门禁脚本、11.3.0 构建链、一次性 `probe-*` / `faer-bench/` 以及 `PLAN-*.md` / `NOTES-*.md`。建议拆分为 `build/gates/`、`build/113/probes/`、`history/notes/`，`build/113/` 仅保留构建/链接/供给脚本。
3. **`test/` 分层归档**
   - 将 [`test/browser/`](test/browser) 中 `manual: true` 的一次性探针收归 `test/browser/manual/`，将 [`test/fixtures/`](test/fixtures) 中已否决/一次性 spike（`libm-spike`、`emcc6-probe`、`xpow-spike` 等）收归 `test/fixtures/archive/`。
