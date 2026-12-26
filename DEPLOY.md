# DEPLOY · 可部署站点（`site/` 目录）

> **仓库不再入库重复的 `site/` 或 `dist/` 镜像。** 单一源是 `bridge/` + `assets/` + `vendor/` + `release/products/{wasm32,wasm64}/`；部署或本地起站前运行 `bash build/assemble-site.sh _site` 组装自包含目录 `_site/`（已 gitignore）。

## 这个目录是什么

| 文件/目录 | 说明 |
|---|---|
| `octave.wasm` / `octave.js` / `octave.data` | 主产物（Octave 11.3.0 + JSPI 交互线） |
| `w64/` | **wasm64 多线程档**（同名文件、子目录区分；`threads` 与 `w64-base` 已删；选档表见下节与 `bridge/lane.js`） |
| `lanes.js` | **档清单**（生成物）：这个站点**真的**部署了哪几档，页面同步读它 —— 别手改，要改跑 `build/gen-lanes.sh` |
| `octave.build.json` | **产物身份证**（A1/A2）：只记**量到的事实**（`simd.v128` / `jspi_entry` / gl4es 命中 / 8 个字体 / IDBFS / fontconfig / 三件套 sha / BLAS 归档 sha / 导出条目数），`verdict=="ok"` 表示它被某个模式的声明核对过。页面开机读它填 `Capabilities`（缺了不致命） |
| `octave-core.js` | **内核**（A2）：页面与 worker 共用的那一份；`index.html` 与 `octave-worker.js` 都依赖它 |
| `matrix-android.html` | 矩阵自测页，**由 `build/113/gen-matrix-android.py` 生成**（= 当前 index.html + 尾块）—— 别手改 |
| `index.html` + `assets-loader.js` + `queue.js` + `p5canvas.js` + `web*.js` | 页面与桥 |
| `assets/` | 清单 + 懒加载资产（Forge 包、`.oct`、`.m` bundle、help 数据…） |

| `dldprobe.oct` / `minioct.oct` | 历史诊断用 side module（保留，不影响运行） |

来源与构建配方：**唯一入口 `bash build/113/relink.sh link product`**（2026-09-26 批次 A1 起；
模式决定全部环境变量（条数见 `FACTS.json` 的 `env_vars`；★ 曾写 22 是**错的** —— A1 加了
`BUILD_MODE` 标签变量；另有 `P5_OBJS` 是脚本内数组不算），`relink.sh explain product` 打出来就是口径 —— **别照抄文档拼命令**，
漏一个变量会**静默**做出非现役形态的产物而构建/链接/自检全绿）。底层是 `build/113/link-web.sh`；
链接末尾写出 `octave.build.json`（只记量到的事实），**`verdict=="ok"` 才可部署**。
现役 `octave.wasm` 的 sha 与 `measured.simd.v128` 见 `FACTS.json` 的 `wasm_sha` / `wasm_v128`（手查：
`llvm-objdump -d octave.wasm | grep -c v128`）。

## ★ 双格站点（`base` / `w64`；`threads` 与 `w64-base` 已删）：同名文件、按目录分档 + **宿主发 COI 头才吃到多线程/64 位**

本站点带**双格产物**（`base` 与 `w64`），文件名逐字相同，只有**目录**不同（选档表在 `bridge/lane.js` 的 `FILES`）。
~~`threads/`~~（wasm32+atomics 多线程）与 ~~`w64-base/`~~ 已删除 ——
宿主未发 COI 或引擎无 memory64 的浏览器落 **base**（wasm32 线 = 单线程，全兼容）：

| 档 | 文件 | 什么时候用 | 硬前提 |
|---|---|---|---|
| `base` | 根目录 `octave.{wasm,js,data}` | **任何**静态托管的底线（页面默认回落到它）；wasm32 线的全部 | 无 |
| `w64` | `w64/octave.{wasm,js,data}` | 宿主发了 COI 头 **且** 引擎支持 memory64（memory64 + pthread + **线程版 OpenBLAS -O3**，2026-10-02；**最快交付形态**，BLAS 重负载见台账 `w64_ob_matmul500_speedup` / `w64_ob_matmul500_s`；**wasm 上限 8GB、实测存活 7.45 GiB** —— 台账 `mem_live_ceiling_gib` / `w64_big_heap`） | COI + `SharedArrayBuffer` + memory64 |

**选档判据是同步的**（加载胶水**之前**就得定档）：`crossOriginIsolated === true` 且
`SharedArrayBuffer` 可用（轴 1）× `WebAssembly.Memory({address:'i64'})` 可用（轴 2）×
**这个站点到底部署了哪几档**（轴 3 = `lanes.js`，由 `build/gen-lanes.sh` 按磁盘生成）。
轴 3 存在的原因：只按能力选档会在"只部署了 base"的站点上挑 `w64` 并 **404**
（实测代价见工单 23）。显式覆盖：`?lane=base|w64`（`threads` / `w64-base` 已不是合法覆盖名——输入会被忽略并落自动选档）。

- ⚠️ **覆盖不改物理前提**：在没有 COI 的页面上强选 `w64` 会**响亮地失败**
  （不是静默降级）—— 这是有意的可证伪档（`test/browser/probe-lane.mjs` 的 Cell 6/7）。
- ⚠️ **无 memory64 的引擎必须落 `base`**（不许选 `w64`）：真 Chromium 125（`mem64=false`）
  实测过这一格（`w64-logs/floor-8761-old-chromium.log`；threads 档删除后该格落 base）。

要**吃到多线程 / 64 位档**，宿主必须对**整站**发这两个头（缺一个都不行）：

```
Cross-Origin-Opener-Policy: same-origin
Cross-Origin-Embedder-Policy: require-corp
```

- 本地参考实现（两条，口径相同）：
  · 仓库里：`python3 build/serve-coi.py --dir <站点目录> --port 8761`；
  · **交付包自带**：`python3 serve.py [端口] [目录]` —— B6 起它**默认就发这两个头**，
    加 `--no-coi` 才是"不发头"的那一侧（那条路径正是"宿主不发 ⇒ 页面落 `base`"的本地复现）。
  **别用 `python3 -m http.server` 测多线程档** —— 它发不了这两个头，页面会**静默**落回基础档
  （不报错，只是没线程、也没有 64 位地址空间）。
- GitHub Pages **发不了**这两个头 ⇒ 在线版本跑的是 `base`（其余两档在那儿等于闲置，
  不影响任何功能）。要多线程/64 位就得用能改响应头的托管（Cloudflare Pages / 自己的 nginx 等）。
- ⚠️ **已知边界**：① worker 宿主（`?worker=1` 或手搓 `new Worker('octave-worker.js')`）
  **自动落基础档** —— 线程产物在 DedicatedWorker 里当主宿主未验证；② 同页多实例**支持**，
  但每个实例都必须拿到页面的选档计划（页面内部已处理）。细节见 `build/113/NOTES-threads.md`。
- ⚠️ **BLAS 现状**（threads 档删除后）：w64 档带 OpenBLAS（E2 配方，见台账 `w64_ob_*` 键组）；
  ~~threads/ 那份单线程 OpenBLAS~~ 已随档删除（原 `threads_blas_dir` 键已掉档，HISTORY §5.108）。
- ⚠️ **`w64` 的两个"想当然"**（2026-10-01 实测，工单 31 / 翻案 R-013）—— **第一条已被 2026-10-02 的
  换产物部分推翻，第二条仍然成立**：
  · ~~不比 wasm32 快~~ ⇒ **w64 已换成线程版 OpenBLAS**（`E2_LANE=w64` 配方，sha 见台账
    `w64_wasm_sha`）：matmul 500² 相对旧 w64（refblas）快 **6.6×**（台账 `w64_ob_matmul500_speedup`），
    （比已删除的 threads 档更快）⇒ **最快交付形态**。R-013 当年测的
    "refblas w64 比 wasm32 慢 1.17–1.72×" 作为**历史**仍成立（i64 指针有代价），只是被
    OpenBLAS 的收益盖过了；解释器标量循环仍无优化目标（Q4=a，见 `history/perf-max/`）。
  · ~~也没有更大的堆~~ ⇒ **2026-10-02 已兑现**：`MAXIMUM_MEMORY=8GB` 进 relink 受管辖模式表
    （`w64`），wasm 内存上限 2 GiB → **8GB**，逐块分配实测存活 **7.45 GiB**
    （台账 `mem_live_ceiling_gib` / `w64_big_heap`）。空载占用**不变**（wasm 初始 128MB 按需增长，
    上限是虚顶不预占；JS 堆 ~28 MB —— 8GB 版与 2GB 版实测同价）。wasm 内存**只涨不缩**：
    跑过大题后 buffer 停在峰值直到刷新页面。perf-max 票 03。
  · 复跑：`test/browser/bench-lanes.mjs`（四档竞速）与 `test/browser/probe-heap-ceiling.mjs`（堆上限）。

## 怎么部署（GitHub Pages）

1. 仓库 Settings → Pages → **Source 选 "GitHub Actions"**（一次性手工步骤）。
2. 用本仓库自带的 `.github/workflows/pages-deploy.yml`
   （**只在手动触发时运行**，不会在 push 时自动部署）。
3. 部署后：`https://<user>.github.io/<repo>/` 即为本目录的镜像。
   Pages 对 `.wasm` 会以 `application/wasm` 提供 ✓（本站无需任何服务端逻辑，
   纯客户端计算 —— 红线之一）。

## 部署前自检

```sh
node test/browser/probe-artifact-sha.mjs <URL> [sha]     # 页面实例化字节的自证
```

## 更新流程

直接运行组装脚本并起站（旧多站 `promote-*.sh`、`site/` 镜像、`dist/` 与空壳 `wasi/` 已于 2026-12-26 全部清理）：

```sh
bash build/assemble-site.sh _site
python3 build/serve-coi.py --dir _site --port <p64>          # wasm64 (COI)
python3 build/serve-coi.py --dir _site --port <p32> --no-coi # wasm32 (no COI)
```
