# 84 · P1 对齐文档旧口径、WGSL 页面命名与可选门禁复核

**Status:** ready-for-agent
**Settling:** 不存在 —— 本工单第一交付物：清理文档中已退役的旧文件名与旧分支表述、统一 WGSL 示例页命名，并完成 `knobs.json` 剩余 `off` 门禁复核

## 待清理项

1. **文档与单主干双格现实对齐**
   - 清理 [`README.md`](README.md)、[`README.zh.md`](README.zh.md)、[`README.de.md`](README.de.md)、[`DEPLOY.md`](DEPLOY.md)、[`maintaince.md`](maintaince.md) 与 `docs/agents/` 中残留的 `CONTEXT.md`、`HISTORY.md`、`HANDOFF.md`、`.scratch/open-questions/issues/`、`w64-base` 三格及三分支旧表述。
   - 清理 [`docs/embed-api.md`](docs/embed-api.md) 中的过时 `🔜` 标记。
2. **WGSL 示例页命名与加载器对齐**
   - 对齐 [`bridge/embed-wgsl.html`](bridge/embed-wgsl.html) 与 [`test/browser/probe-figures-geometry.mjs`](test/browser/probe-figures-geometry.mjs) / [`test/browser/manifest.json`](test/browser/manifest.json) 中查找的 `wgsl-demo.html` 命名与加载路径。
3. **复核 `knobs.json` 中剩余关闭门禁**
   - 评估是否在 [`knobs.json`](knobs.json) 中为现存 `build/upstream-lock.json`、`build/pins.json`、`build/doctor.json` 补齐 `REFLECT_LOCKS` / `REFLECT_PINS` / `REFLECT_DOCTOR` 并从 `REFLECT_OFF_GATES` 移出（若改动 `knobs.json` 需走 Trust v2 审批回执）。
