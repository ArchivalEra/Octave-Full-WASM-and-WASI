```json
{
  "status": "ready-for-agent",
  "settling": {
    "kind": "none",
    "first_deliverable": "清零 bridge/{assets-loader,octave-core,octave-omc-bridge}.js 中剩余静默 catch、补齐 build/make-release.py 编码器缺失负测、清理 relink.sh 与 check-lanes-single-source.py 残余旧别名注释/夹具，并在刷新后的隔离测试站重跑 wasm32/wasm64 浏览器验收（含 accept-full.mjs）"
  }
}
```

# 86 · 残余静默兜底、发布编码器负测与测试站复验

关联工单：`questions/76-gitroll-r5-exception-handling.md`（GitRoll 202 条全仓范围；本单只锁 2026-12-26 独立 code review 留下的具体残余项）。

## 待清理清单

1. **`bridge/assets-loader.js`**：复查 `afterLoad`、`publish`、`listeners`、`preloadIfHuge` 中的静默 `catch`，改为显式错误或带理由日志。
2. **`bridge/octave-core.js`**：复查 `loadManifest`、`instantiateWasm` 点击覆写、SHA 自证、`py.setStdout`、`_repairGfx`；确认 `CORE_DLDFCN`/`HELP_ASSETS`/`PKG_ASSETS` 返回 `null` 时不会继续置 `st.ready = true`；消除 `opts.lane || { lane: 'wasm32' }` 默认兜底。
3. **`bridge/octave-omc-bridge.js`**：复查 `setState` node catch、`readyP.catch(()=>{})`、`memfsP.catch(()=>{})`、`bootOmc` ESM import catch。
4. **`build/make-release.py`**：更新遗留"三产物"/"三个"/"product_lines"注释，并增加 `_zstd_compress_fn`/`_br_compress_fn` 为 `None` 时的负向自证用例。
5. **`build/113/relink.sh` & `build/113/check-lanes-single-source.py`**：清理 `relink.sh` 中残余 `w64`/`product`/`w64-std` 注释、`cmd_link` baseline 提示与重复死档 `case` 块；更新 `check-lanes-single-source.py` 的 `_DECL`/`_LANEJS_OK` 夹具以移除退役名。
6. **隔离测试站复验**：同步最新 `bridge/*` 至 `/mnt/hdd/octave-wasm-build/site-test-ablation/`，在支持 `memory64` 的 Chromium 上重跑 `wasm32` 与 `wasm64` 全套验收（含修正后的 `test/browser/accept-full.mjs`）。
