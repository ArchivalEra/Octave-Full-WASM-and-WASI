# Octave-Full-Wasm

[English](README.md) · [中文](README.zh.md) · [Deutsch](README.de.md)

把 GNU Octave 11.3.0 塞进 WebAssembly，让它完全跑在你自己的机器上——浏览器里、
WASI 上，或者躲在一个很薄的 C ABI 后面。没有任何服务器会替你执行代码；要是你的
特征值计算把笔记本风扇吹起飞了，那是你和你的浏览器标签页之间的私事。

在被 **Einfacht** 连续三个月逐字审查"你敢在正文里写的每一个数字"之后，我们终于
想通了：这份 README 不再假装自己是规格书，也不再手抄跑分、文件数和战报日记。
把它当成一张稍微有点嘴贫的**邀请函**——请进，随便试，真事实请移步下面那些老实
干活的载体去拿。

## 这里有什么

同一个解释器的五种跑法，每条线只许有一个名字：

| 线名 | 跑在哪 | 需要什么 | 性格 |
|---|---|---|---|
| `wasm32` | 任意现代浏览器 | 不要 COI 头，单线程 | 安静、好说话、哪儿都能跑 |
| `wasm64` | 支持 `memory64` 的现代浏览器 | COI 头 + 多线程（`mimalloc`） | 胃口更大，缺条件会当场叫唤 |
| `wasi32` | `wasmtime` / `node:wasi` | 标准 WASI Preview 1 | 无头、无图形、看见 `.oct` 直接摆手 |
| `cabi` | 原生宿主（`liboctave_embed`） | 一个 C 链接器 | 最像桌面版 Octave |
| `nshm` | Rust 宿主 | `nsh-core` | 同款引擎，少点段错误借口 |

各线之间**零静默回退**：宿主给不了你要的环境，它会直接报错，而不是装作没事发生。

## 跑起来看看

把站点目录现场拼出来并起本地服务：

```sh
bash build/assemble-site.sh _site
python3 build/serve-coi.py --dir _site --port 8080          # wasm64（带 COI）
python3 build/serve-coi.py --dir _site --port 8081 --no-coi # wasm32（无 COI）
```

别随手用 `python3 -m http.server`——它既发不出 COI 头，也没有 `ETag` + `no-cache`，
刷新一次就能把整个解释器再拖一遍。想看 `wasi32`、`cabi`、`nshm`，直接推开
[`wasi32/`](wasi32/)、[`cabi/`](cabi/) 和 [`nshm/`](nshm/) 的门就行。

## 包管理（这次是真的）

我们把自造的包市场、影子数据库和浏览器内编译器都清场了。现在包管理就是上游原生
GNU Octave `pkg`：

- 纯 `.m` 的 Octave Forge `.tar.gz` 原封不动直接装。
- `wasm32` 与 `wasm64` 上的 C++ 包使用预编的 `<pkg>-<ver>-<arch>-api-v61.tar.gz`（按 `dylink.0` 校验架构，拿错档位在门口就被拦下）。
- 静态 `wasi32` 没有 `dlopen`，遇到 `.oct`、`.mex`、`src/` 会礼貌但响亮地拒载。

物理边界也坦白摆在桌上：没子进程、没 shell、没 JVM/Qt/PortAudio/Magick。与其用
转圈动画糊弄人，不如直接把门框画清楚。

## 真正的事实住在这里

别信任何人（包括这份 README）的记忆，直接去翻 Einfacht 的受控载体与仓内台账：

| 文件 | 什么时候打开它 |
|---|---|
| [`STATE.md`](STATE.md) | 由台账机器渲染的当前状态 |
| [`FACTS.json`](FACTS.json) | 每条实测值，自带复跑命令 |
| [`PRINCIPLES.md`](PRINCIPLES.md) | 仓库死守的可执行原则 |
| [`AGENTS.md`](AGENTS.md) | 你（或你的 Agent）打算动手改代码前的操作契约 |
| [`questions/`](questions/) | 还挂着的工单与没吵完的问题 |
| [`history/`](history/) | 一路怎么走到今天的只增归档 |
| [`build/official-tests/four-line-comparison.json`](build/official-tests/four-line-comparison.json) | 各线最新官方测试集对照结果 |
| [`DEPLOY.md`](DEPLOY.md) · [`docs/embed-api.md`](docs/embed-api.md) | 托管与嵌入说明 |

<!-- AUTO:FILES -->
```
group                           files        bytes
assets/                            83     120.6 MB
release/                           13      76.8 MB
history/                          147       2.1 MB
build/                            367       1.9 MB
test/                             162     981.2 KB
zreflect/                          26     807.7 KB
upstream-patches/                  20     435.1 KB
bridge/                            18     227.6 KB
(root)                             14     193.9 KB
vendor/                            21     123.5 KB
reflect-local/                      3      96.7 KB
wasi32/                             8      64.2 KB
.githooks/                          6      55.9 KB
questions/                         16      41.1 KB
docs/                               6      31.6 KB
.github/                            3      19.3 KB
nshm/                               4       9.4 KB
embed/                              2       5.1 KB
upstream/                          18       4.1 KB
cabi/                               4       3.4 KB
.zcode/                             1        252 B
(total)                           942     204.4 MB
```

逐文件清单：`git ls-files` —— 本块是摘要，README 因此保持可读。
复跑：`python3 .githooks/update-readme.py --check`
<!-- /AUTO -->

## 许可

构建胶水、浏览器宿主与分叉修改采用 AGPL-3.0-or-later；GNU Octave 本体为
GPL-3.0-or-later；随附数值库各自保留原许可。由于部分组件为 GPL-2.0-only，整体
组合按 AGPL-3.0-or-later 分发。完整清单见
[`THIRD-PARTY-NOTICES.md`](THIRD-PARTY-NOTICES.md)；按 AGPL-3.0 第 13 条，本仓库
即对应源码。
