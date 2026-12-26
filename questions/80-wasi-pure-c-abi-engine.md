```json
{
  "status": "ready-for-agent",
  "settling": {
    "kind": "none",
    "first_deliverable": "产出一份脱离浏览器 DOM 与 Emscripten JS 胶水的单线程 wasm32 WASI .wasm / 纯 C-ABI 静态库产物，并通过纯 C 宿主最小嵌入自证（init/eval/eval_json/on_stdout/interrupt/VFS/几何导出）"
  }
}
```

# 80 · WASI / 纯 C-ABI 无头计算引擎产物（剥离浏览器 DOM 与 Emscripten JS 胶水）


## 4 条硬要求

1. **剥离浏览器与 Emscripten JS 运行时依赖**
   - 不依赖 `octave.js`、`em-pthread` WebWorkers、`SharedArrayBuffer`、`loadDynamicLibrary` 与 DOM 挂点（`#octave-raw-output`、`p5canvas`）。
   - 提供纯 WASI `.wasm` 或纯 C-ABI 静态库目标，由宿主（`wasmtime`/`wasmi` 或原生 C FFI）直接装载驱动。
2. **最小纯值嵌入接口（对应 `OctaveEmbed` 语义，纯 C）**
   - 生命周期：`init()` / `shutdown()`
   - 求值通道：`eval(code)`、`eval_json(expr)`（返回结构化 JSON 结果与错误码）
   - 流与控制：`on_stdout` / `on_stderr` 回调、协作式 `interrupt()`、stdin 注入
   - 工作区与 VFS：`workspace()`（`whos` 结构化）、`pwd()` / `cd()`、宿主可挂载虚拟文件系统回调（用于加载 `octave.data` 标准库、`.m` 脚本与 Forge 包）
3. **图形输出纯数据化（延续 `__oct_geometry_export__` 路线）**
   - 不走 `drawnow`/GL/DOM `<canvas>` 注入；统一导出结构化几何数据（`xlim`、`ylim`、`title`、`line`/`text` 对象树）或纯像素帧。
4. **单线程 `wasm32` / 纯 C-ABI 基线（不依赖 Rust）**
   - 不依赖 `memory64 + pthreads + SharedArrayBuffer`，面向移动端（尤其 iOS）与非浏览器沙盒提供单线程可运行基线。

## 一期收敛决策（2026-11-27）

- **目标**：不做 C-ABI 多端原生分发，统一走单线程 `wasm32-wasip1`。
- **一期裁剪**：砍掉 `dlopen` 与 `pthread`（全静态链接，单线程运行）。
- **一期暴露面**：仅暴露 `eval` / `eval_json` / `stdout` / `interrupt` 与标准 WASI 目录挂载（preopened dirs）。

## 2026-12-26 实测进展（`c-abi` 与 `wasi32` 全链路打通）

- **`c-abi`（`build/native/out/test_host` + `liboctave_embed.a`）**：
  - 全量官方 `__run_test_suite__`：**14,071 PASS / 4 FAIL / 19 XFAIL / 193 skip_feature / 12 skip_runtime**（对比宿主原生 Octave 11.3.0 的 14,169 PASS / 5 FAIL / 19 XFAIL / 97 skip_feature / 9 skip_runtime，零行为回归；4 个 FAIL 与原生完全一致为未构建的 `test/mex/*.mex`）。
- **`wasi32`（`wasm32-wasip1`，WASI SDK 34.0 + `wasmtime v48.0.11` + `Node v26.15.1`）**：
  - 静态产物：`build/wasi32/out/octave-wasi32.wasm`（42,310,890 B，标准 `exnref` + `-mllvm -wasm-enable-sjlj` + `-lsetjmp`、8 MB 栈、`-DIEEE_COMPLEX_DIVIDE`）。
  - 14 个特性全启：`AMD`/`ARPACK`/`CAMD`/`CCOLAMD`/`CHOLMOD`/`COLAMD`/`CXSparse`/`FFTW`/`GLPK`/`KLU`/`Qhull`/`RapidJSON`/`UMFPACK`/`zlib` 全为 `1`；静态注册 7 个 `dldfcn`（`wasi32/wasi32_builtins.cc`：`__glpk__`、`convhulln`、`__delaunayn__`、`__voronoi__`、`fftw`、`gzip`、`bzip2`）。
  - 补丁与缓存已固化：`wasi32/patches/wasi32-octave-11.3.0.patch`（543 行）、`wasi32/apply-wasi32-patches.sh`、`wasi32/build-wasi32.sh`（独立 `build/wasi32/ccache` + `config.cache`）、`wasi32/link-wasi32.sh`、`test/official/run-wasi32.sh`（含 `$WASI_ROOT/dev/null`）。
  - 关键修复：绕过 gnulib `rpl_getcwd`（`liboctave/wrappers/unistd-wrappers.c`）与 `rpl_opendir`（`liboctave/wrappers/dirent-wrappers.c`）；单线程 `single_thread_mutex`（`liboctave/util/oct-mutex.cc`）；修复上游 GNU Octave 11.3.0 `base_stream`/`tstdiostream`/`fstream` 析构 UAF（`clear_converter_stream()`，`test/io.tst` 0 崩溃 171/176）；`mkoctfile` `popen` 显式报错。
  - 核心与数值对等：`sparse` **486/0/0 skip**、`geometry` **158/0/0 skip**、`optimization` **146/0/0 skip**、`linear-algebra` **540/0/0 skip**、`ode` **162/0/88 skip**（与 `wasm32`/`wasm64` 逐项完全一致）；`Node v26.15.1` `node:wasi` 实测 `NODE_WASI_PARITY_OK eigs=-3.91899 lu_err=0 convhull=4 glpk=2 fft=0`。
  - 官方套件：36 类 `m/*` **10,256 PASS / 306 FAIL / 44 REG / 7 XBUG / 182 skip_feature / 11 skip_runtime**（skip_feature 从 419 降至 182，仅比 `wasm32`/`wasm64` 的 173 多 9 条）；合计（含 `test/` 与 `io.tst`，不含 2 个依赖图形 toolkit 的 `jupyter-notebook`/`publish`）**13,673 PASS**。
  - 明确剩余边界（均已显式记录于 `build/official-tests/wasi32/parity-summary.json`）：无图形 toolkit（`plot`/`gui`/`image`/`jupyter-notebook`/`publish`/`colormaps`）、无 `dlopen`/子进程（`help`/`miscellaneous`/`mex`）、`general/logspace` 2（`HAVE_LLVM_LIBCXX` 未定义）。
