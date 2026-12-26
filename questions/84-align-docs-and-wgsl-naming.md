```json
{
  "status": "resolved",
  "settling": {
    "kind": "command",
    "steps": [
      {
        "argv": [
          "grep",
          "-q",
          "embed-wgsl.html",
          "test/browser/probe-figures-geometry.mjs"
        ]
      },
      {
        "argv": [
          "grep",
          "-q",
          "embed-wgsl.html",
          "test/browser/manifest.json"
        ]
      },
      {
        "argv": [
          "grep",
          "-q",
          "🔜",
          "docs/embed-api.md"
        ],
        "rc": 1
      },
      {
        "argv": [
          "grep",
          "-q",
          "双格站点",
          "DEPLOY.md"
        ]
      }
    ],
    "on_zero": "文档旧口径与 WGSL 示例页命名已对齐",
    "on_nonzero": "仍有残留旧口径或命名分叉"
  }
}
```

# 84 · P1 对齐文档旧口径、WGSL 页面命名与可选门禁复核


## 待清理项

1. **文档与单主干双格现实对齐**
   - 清理 [`README.md`](README.md)、[`README.zh.md`](README.zh.md)、[`README.de.md`](README.de.md)、[`DEPLOY.md`](DEPLOY.md)、[`maintaince.md`](maintaince.md) 与 `docs/agents/` 中残留的 `CONTEXT.md`、`HISTORY.md`、`HANDOFF.md`、`.scratch/open-questions/issues/`、`w64-base` 三格及三分支旧表述。
   - 清理 [`docs/embed-api.md`](docs/embed-api.md) 中的过时 `🔜` 标记。
2. **WGSL 示例页命名与加载器对齐**
   - 对齐 [`bridge/embed-wgsl.html`](bridge/embed-wgsl.html) 与 [`test/browser/probe-figures-geometry.mjs`](test/browser/probe-figures-geometry.mjs) / [`test/browser/manifest.json`](test/browser/manifest.json) 中查找的 `wgsl-demo.html` 命名与加载路径。
3. **复核 `knobs.json` 中剩余关闭门禁**
   - 评估是否在 [`knobs.json`](knobs.json) 中为现存 `build/upstream-lock.json`、`build/pins.json`、`build/doctor.json` 补齐 `REFLECT_LOCKS` / `REFLECT_PINS` / `REFLECT_DOCTOR` 并从 `REFLECT_OFF_GATES` 移出（若改动 `knobs.json` 需走 Trust v2 审批回执）。

## Answer

- 已对齐 `README.md`、`README.zh.md`、`README.de.md`、`DEPLOY.md`、`maintaince.md`、`docs/manual-test-checklist.md` 与 `docs/agents/{issue-tracker,fact-system,memory}.md` 中的旧口径（单主干 `master` + `base`/`w64` 双格、`history/`、`questions/`、`STATE.md`），并清理 `docs/embed-api.md` 中的过时 `🔜` 标记。
- 已将 `test/browser/probe-figures-geometry.mjs` 与 `test/browser/manifest.json` 中的 `wgsl-demo.html` 对齐为仓库现役 `embed-wgsl.html`。
- 已复核 `knobs.json` 中 `REFLECT_OFF_GATES` 剩余项：`check_locks.py` 因 `build/upstream-lock.json` 含 `optional: true` 暂不适用，`check_pins.py` 依赖容器命令 `sudo -E docker exec o113`，`doctor.py` 已由开工预检显式调用（`REFLECT_DOCTOR=build/doctor.json python3 zreflect/doctor.py`），故保持 `knobs.json` 现状不动。
- 已同步清理 `README*.md` 性能段残留 `HISTORY.md §5.96` 引用及 `docs/agents/domain.md` 过期 `CONTEXT.md`/`retractions.json` 口径。
