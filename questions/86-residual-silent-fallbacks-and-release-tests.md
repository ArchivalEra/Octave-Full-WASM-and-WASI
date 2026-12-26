```json
{
  "status": "resolved",
  "settling": {
    "kind": "command",
    "steps": [
      {
        "argv": [
          "python3",
          "build/make-release.py",
          "--selftest"
        ]
      },
      {
        "argv": [
          "bash",
          "build/113/relink.sh",
          "--selftest"
        ]
      },
      {
        "argv": [
          "python3",
          "build/113/check-lanes-single-source.py"
        ]
      }
    ],
    "on_zero": "残余静默兜底已清零、编码器负测与双线单源检查全绿",
    "on_nonzero": "仍有静默兜底、负测失败或单源检查失败"
  }
}
```

# 86 · 残余静默兜底、发布编码器负测与测试站复验

关联工单：`questions/76-gitroll-r5-exception-handling.md`（GitRoll 202 条全仓范围；本单只锁 2026-12-26 独立 code review 留下的具体残余项）。

## 待清理清单

1. [x] **`bridge/assets-loader.js`（已同步 `site/assets-loader.js`）**：`preloadIfHuge` 改用 `console.warn` 并附带资产名/挂载点/字节数与错误详情；`listeners` 改用 `console.error` 记录资产名与异常；`afterLoad` 移除 Octave 侧空 `catch` 并检查 `eval_string` 退出码、JS 侧改为 `console.warn`；`publish` 与 `browse` 静默 `catch` 改为带上下文的 `console.warn`。
2. [x] **`bridge/octave-core.js`（已同步 `site/octave-core.js`）**：消除 `opts.lane || { lane: 'wasm32', ... }` 默认兜底（缺失或非法直接抛出，`eval_async` 复用已校验 `lane.lane`）；`loadManifest` 仅对 HTTP 404 返回 `null`，其余非 ok/解析/发起异常均显式 `warn`；`mountHome` `mkdir` 仅放行 EEXIST；`instantiateWasm` 补 `!r.ok` 校验，JSPI/ginput 覆写/SHA 自证/`caps.sharedMemory` 均显式 `warn`；`__octaveRunPython` 中 `py.setStdout` 接管失败改为 `warn` 并 rethrow，还原与写回异常显式 `warn`；`_repairGfx` 仅忽略 ENOENT，删除/读取/还原/`rehash`/守卫异常均显式 `warn`；`CORE_DLDFCN`/`HELP_ASSETS`/`PKG_ASSETS` 失败改为抛出并记录 `st.bootError`，不再置 `st.ready = true`（注：仍需后续确认宿主侧 `bridge/octave-page.js` 与 `bridge/octave-worker.js` 的 `onReady(e)` 回调及 `site/matrix-android.html` 的 `lane` 传参）。
3. [x] **`bridge/octave-omc-bridge.js`（已同步 `site/octave-omc-bridge.js`）**：`setState` 增加对象判空并在写入失败时 `console.warn`；`bootOmc` 的 ESM import 与 `init()` 失败改为 `console.error` + `setState` + 显式 `throw`；`serveBridge` 的 `exists` 仅忽略 ENOENT、`writeFile` 仅忽略 EEXIST；`readyP.catch` / `memfsP.catch` 改为带 `state` 与错误详情的 `console.warn`（避免未 opt-in 场景 unhandledRejection 的同时不再静默吞错）。
4. [x] **`build/make-release.py`**：更新遗留“三产物”/“三个”/`product_lines` 注释为双产物 `wasm32`/`wasm64` 与 `lanes`；在 `selftest()` 增加 `_zstd_compress_fn=None` 与 `_br_compress_fn=None`（含 `BR_MIN_BYTES=0`）两项负向自证。
5. [x] **`build/113/relink.sh` & `build/113/check-lanes-single-source.py`**：`relink.sh` 清理过时 `w64`/`product`/`w64-std`/`master` 注释与列表描述，修复 `cmd_link` 缺失基线提示（区分 `wasm32`/`scalar`/`wasm64`）与 `$LINK_WEB` 引号，抽离 `validate_mode()` 去重死档 `case` 块（如后续重链需同步 `docker cp` 进容器 `o113`）；`check-lanes-single-source.py` 将 `_DECL`/`_LANEJS_OK`/`_GEN_OK`/`_PURITY_OK`/`_PLUGINS_OK` 与对应断言更新为 `wasm32`/`wasm64`，保留死档 `threads` 反向测试。
6. [x] **隔离测试站复验**：已同步最新 `bridge/*`（含 `octave-core.js` 对 `/usr/src/octave/m` 时间戳回拨 60s 消除 `optimization/PKG_ADD` 同秒竞态）至 `/mnt/hdd/octave-wasm-build/site-test-ablation/`；在 Chromium 1255（原生支持 `memory64`）上通过 `accept-full.mjs`（`wasm32` 20/0、`wasm64` 20/0）、`accept-plotv2.mjs`（92/0 × 2）、`accept-plot3d.mjs`（44/0 × 2），并跑完 36 类官方矩阵 `build/official-tests/wasm{32,64}-matrix-v3.json`（两线完全一致：10,623 PASS / 17 FAIL / 8 XFAIL / 173 skip_feature / 15 skip_runtime / 0 crash / 0 timeout / 0 error）。`gates-selftest.sh`（53/53）、`make-release.py --selftest`（31/0）、`relink.sh --selftest`（26/0）、`check-lanes-single-source.py`、`check-one-line-two-products.sh --selftest`（5/0）、`plugin-check.py --site site` 全绿。
