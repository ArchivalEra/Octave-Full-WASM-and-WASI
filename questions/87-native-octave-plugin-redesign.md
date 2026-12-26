```json
{
  "status": "ready-for-agent",
  "settling": {
    "kind": "none",
    "first_deliverable": "按 GNU Octave 11.3.0 官方 pkg + Octave Forge 边界（零浏览器内 LLVM）改造 build-pkg-oct.sh 产出标准二进制包（<arch>-api-v61/*.oct），在真实浏览器 wasm32/wasm64 双线走通原生 pkg install/load 且互拒错档 .oct，随后拆除旧影子包管"
  }
}
```

# 87 · 对齐原生 Octave 与 Forge 的插件体系（零浏览器内 LLVM）

不与 `questions/80-wasi-pure-c-abi-engine.md`（单线程 `wasm32-wasip1` 无头引擎）重复；本单专责运行期插件与构建期特性的官方兼容重构。

## 已拍板终态（2026-12-26）

1. **边界 = GNU Octave 官方 + Octave Forge**：不适配浏览器内 LLVM / `clang` / `lld` / `octinc` 编译管道（已剥离 `site/assets/llvm/`、`site/assets/octinc/`、`compile-worker.mjs`、`multi-tu.mjs`、`pkg-module-table.json`、`compileExtension` 与 `accept-compile-extension.mjs`）。
2. **包格式唯一**：
   - 纯 `.m` 包：直接使用原版 Octave Forge `.tar.gz`（`site/assets/forge/`）。
   - 含 C++ 包：预编标准 GNU Octave 二进制 `.tar.gz`（自带 `packinfo/{DESCRIPTION,INDEX,COPYING,NEWS}` + `.m` + `<arch>-api-v61/*.oct`，`<arch>` 取唯一名 `wasm32` / `wasm64`；注意 `o113` 现有 `wasm64` 安装树 `lib/octave/11.3.0/oct/` 仍为 autotools 产物 `wasm32-unknown-emscripten`，不可直接照搬）。
3. **装载与门禁唯一**：统一走原生 `pkg install` / `pkg load` / `pkg unload` / `pkg uninstall` / `pkg list` / `pkg describe` / `pkg rebuild`；浏览器侧仅保留"同源 fetch `.tar.gz` 写入 MEMFS `/tmp/` 后交原生 `pkg install`"的薄桥。`.oct` 架构强校验复用 `build/113/oct-arch.py`（`dylink.0`），ABI 校验交还原生 `OCTAVE_API_VERSION`（`api-v61`），严禁静默回退。
4. **核心 `dldfcn` 与 Forge 包分家**：17 个内建 `dldfcn`（`gzip`、`audioread`、`__ode15__`、`__init_web__` 等）归产品本体随 `wasm32` / `wasm64` 各自落位；`build/plugins.json` 仅登记构建期引擎特性（`mimalloc`）。

## 后续步骤（阶段 2–3 + 残余收口）

1. **预编标准二进制包 & 浏览器双线验真**：改造 `build/113/build-pkg-oct.sh` 产出 `<pkg>-<ver>-{wasm32,wasm64}-api-v61.tar.gz`，在真实浏览器里双线跑通纯 `.m` 包与 C++ 包的原生 `pkg install` + `pkg load` 及错档 `.oct` 拒载。
2. **拆除旧影子包管**：删除 `site/assets/pkg/*.js`、`site/assets/octdir/`、`site/assets/octdir-w64/`、`build/pkgfix/`、`site/assets/data/installed_packages.m`、`/tmp/webassets.json`、`build/113/make-lane-manifest.py`、`build/113/stage-oct-by-manifest.py`（含遗留 `w64` / `threads` 默认值），消除 `oct-w64` / `manifest.w64.json`。
3. **LLVM 残余台账与登记表收口**：同步清理 `FACTS.json` / `reflect-local/measure_octave.py` 中的 `octave_headers_count` 键（当前仍读外部未晋升的 `/mnt/hdd/octave-wasm-build/site/assets/octinc/`）；明确 `build/plugins.json` 中 `rust-sort`（`archived`）与 `e2-openblas`（`optional`）去留（`build/113/rust/` 与 `build-rustsort*.sh` 暂按约定留作历史参考）；与 `Octave-Extra-Content` seam（`build/extra-content/`、`build/upstream-lock.json`、`site/assets/forge-catalog.json`）保持契约同步。
