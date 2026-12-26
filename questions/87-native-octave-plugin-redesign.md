```json
{
  "status": "ready-for-agent",
  "settling": {
    "kind": "none",
    "first_deliverable": "经维护者确认设计方案后，按原生 Octave pkg 语义重新设计插件与构建/运行期分层，并清除 make-lane-manifest.py 与 stage-oct-by-manifest.py 中的遗留 w64/threads 默认值"
  }
}
```

# 87 · 对齐原生 Octave 的插件体系重设计

不与 `questions/80-wasi-pure-c-abi-engine.md`（单线程 `wasm32-wasip1` 无头引擎）重复；本单专责插件与运行期装载分层重设计。

## 范围与待决点

1. **对齐原生 Octave `pkg`**：抛弃历史拼装式插件设计，重新定义构建期组件与运行期 `pkg` 包的边界（涵盖 `wasm32` 与 `wasm64` 两条纯净线；若后续接入 `wasi32`/`wasi64`/`nshm` 无头目标，按工单 `80` 另行衔接）。
2. **清理遗留默认值**：改造或替换 `build/113/make-lane-manifest.py`（当前默认 `lane_name="w64"`）与 `build/113/stage-oct-by-manifest.py`（当前默认 `lane="w64"`、`lane_name = "threads"`）。
3. **归档条目收口**：新方案获维护者批准后，决定 `build/plugins.json` 中 `status: "archived"`（`rust-sort`）与 `status: "optional"`（`e2-openblas`）的最终去留；`build/113/rust/` 与 `build-rustsort*.sh` 暂按维护者要求保留作历史参考。
