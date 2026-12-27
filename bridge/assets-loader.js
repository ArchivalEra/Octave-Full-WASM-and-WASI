// Octave-Full-Wasm — 资产懒加载器（按需把 .oct / .m 注入 wasm 文件系统）
// Copyright (C) 2026 ArchivalEra
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// 设计要点：
//   * 首包只带 loader + manifest（几 KB），能力资产用到哪个才 fetch 哪个；
//   * `.oct` 是二进制 side module → 写进 FS 后由 addpath + 首次调用触发 dlopen；
//   * 大批 .m（Forge 包）打成**单个 JS 包**，避免几百个碎请求，
//     也免掉在 JS 里实现 tar 解析——包的形态由生成器决定。
//
// 资产清单格式（assets/manifest.json）：
//   { "version": 1, "assets": [
//       { "name": "ode15s", "kind": "oct", "url": "assets/oct/__ode15__.oct",
//         "sha256": "…", "mount": "/usr/src/octave/m/oct/__ode15__.oct",
//         "addpath": "/usr/src/octave/m/oct", "deps": [], "note": "…" },
//       { "name": "statistics-1.7.7", "kind": "js", "url": "assets/pkg/statistics-1.7.7.js",
//         "sha256": "…", "deps": [], "note": "…" } ] }
//
// JS 包的形态（生成器产出，见 build/gen-asset-manifest.py）：
//   window.__OCT_ASSETS__['<name>'] = { files: { "<绝对路径>": "<内容>" },
//                                       addpath: ["<目录>", …] };
//
// 用法：
//   await OctaveAssets.init();              // 读 manifest
//   await OctaveAssets.load('ode15s');      // 含依赖自动解析
//   OctaveAssets.list();                    // 可用资产
//
// ── C6（2026-09-26）：**每实例一份** ─────────────────────────────────────────
// 以前 manifest/loaded/inflight 是模块级单例 ⇒ 同页第二个实例的 load() 直接命中
// 缓存，**文件永远进不了第二个实例的 FS**。现在全部状态收进 `createOctaveAssets()`
// 工厂；`window.OctaveAssets` 是**默认实例**的别名（26 个验收套件 + boot 链 +
// `pkg.m` 的裸名调用读的都是它，语义不变）。
// ⚠️ `OCTAVE_M` 这个字面量被 `.githooks/check-consistency.py` 逐字比对（assets.py
//    与 loader 必须同值）——别改写法。

(function (global) {
  'use strict';

  // ⚠️ 清单 URL 的注入点**已经存在**（下面的 `init(url)`，实现见 `fetchJSON(url || MANIFEST_URL)`）
  //    —— B6 多档复用它（w64 传 `assets/manifest.w64.json`）：**别再加法子**，
  //    两套机制必然分叉（本仓的老教训）。
  let MANIFEST_URL = 'assets/manifest.json';
  let OCTAVE_M = '/usr/src/octave/m';

  // module：实例的 Module 对象；传 **null** = 惰性绑 `global.Module`（默认实例语义，
  // 与旧版逐字节一致）。base：全部 fetch/script URL 的前缀。isReady：实例就绪谓词。
  function createOctaveAssets (module, base, isReady) {
    base = base || '';
    let readyFn = isReady || function () { return global.__octaveReady === true; };

    let manifest = null;
    let byName = {};
    let loaded = {};       // name -> {files: n, addpath: [...]}
    let inflight = {};     // name -> Promise
    let listeners = [];

    function log(msg) { if (global.console) console.log('[assets] ' + msg); }

    // ── 结构化错误码（UI mail/028 Q1，2026-10-17）───────────────────────────────
    // 为什么：报错的 `message` 是给人读的中文（本仓工作语言）；但 UI 的国际化层需要
    // **机器可读的稳定代码**来选语言文案（`t('errors.' + err.code)`），AI/WebMCP Agent
    // 也靠它做确定性决策——**正则匹配中文消息是脆弱契约**（消息改一个字，分类就错）。
    // ⇒ 每个 throw 都带 `err.code`（稳定、闭集、与 `__verdict__.cause` 同词表扩展）；
    // `message` 保持中文（人读不变）。⚠️ code 是**追加**字段：旧消费者读 message 照旧。
    function errCode(code, message) {
      let e = new Error(message);
      e.code = code;                       // 机器可读（UI/AiM/Agent 契约）
      return e;
    }

    // ── 宿主架构（单一产地；install 的架构界与 statusOf 的 compatible 都用它）────────
    // 判据 = **选档结果**（`octaveLaneState.lane`，`w64*` ⇒ wasm64），与 `bridge/lane.js` 同源
    // —— 不新增第二处判据。老宿主/测试（不传 lane）⇒ ''（不表态 ⇒ 不拦，向后兼容）。
    function hostArchOf(opts) {
      let lane = '';
      let st = (typeof window !== 'undefined' && window.octaveLaneState)
             || (typeof self !== 'undefined' && self.octaveLaneState);
      if (st && st.lane) lane = st.lane;
      if (!lane && opts && opts.lane && opts.lane.lane) lane = opts.lane.lane;
      if (!lane) throw errCode('LANE_UNKNOWN', '无法判定宿主车道（octaveLaneState 与 opts.lane 均为空）');
      if (lane === 'wasm64' || lane === 'wasm32') return lane;
      throw errCode('LANE_UNKNOWN', '非法或已退役宿主车道：' + JSON.stringify(lane));
    }

    function fs() {
      let M = module || global.Module;
      if (!M || !M.FS) throw errCode('FS_NOT_READY', 'Module.FS 尚未就绪（Octave 还没起来？）');
      return M.FS;
    }
    function M() {
      let m = module || global.Module;
      if (!m) throw errCode('MODULE_NOT_READY', 'Module 尚未就绪');
      return m;
    }
    function withBase(u) { return base + u; }

    function isExistErr(e) {
      return !!(e && (e.errno === 17 || e.errno === 20 || /EEXIST|File exists/i.test(String(e.message || e))));
    }

    function mkdirp(path) {
      let parts = path.split('/').filter(Boolean);
      let cur = '';
      for (let i = 0; i < parts.length; i++) {
        cur += '/' + parts[i];
        try { fs().mkdir(cur); }
        catch (e) { if (!isExistErr(e)) throw e; }
      }
    }

    function sha256Hex(buf) {
      if (!global.crypto || !global.crypto.subtle) return Promise.resolve(null);
      return global.crypto.subtle.digest('SHA-256', buf).then(function (d) {
        return Array.prototype.map.call(new Uint8Array(d), function (b) {
          return ('0' + b.toString(16)).slice(-2);
        }).join('');
      });
    }

    function fetchBinary(url) {
      return fetch(withBase(url)).then(function (r) {
        if (!r.ok) throw errCode('ASSET_FETCH_FAILED', '取资产失败 ' + withBase(url) + ' → HTTP ' + r.status);
        return r.arrayBuffer();
      });
    }

    function fetchJSON(url) {
      return fetch(withBase(url)).then(function (r) {
        if (!r.ok) throw errCode('MANIFEST_FETCH_FAILED', '取清单失败 ' + withBase(url) + ' → HTTP ' + r.status);
        return r.json();
      });
    }

    function loadScript(url) {
      // ⚠️ C3/B5（2026-09-26）：Forge 包（kind:'js'）在页面上靠 <script> 注入，
      //    在 DedicatedWorker 里必须改用 importScripts。判定用**显式标记**
      //    `__octaveWorker`，**不用 `!document`** —— worker 宿主为了 toolkit 的 EM_ASM
      //    装了 document shim，按 document 判断会误走 <script> 路径（空操作、promise 永不
      //    settle，实测：plotbridge 静默装不上）。页面路径逐字节不变。
      if (global.__octaveWorker && typeof global.importScripts === 'function') {
        return new Promise(function (resolve, reject) {
          try { global.importScripts(withBase(url)); resolve(); }
          catch (e) { reject(new Error('importScripts 失败 ' + withBase(url) + '：' + e)); }
        });
      }
      return new Promise(function (resolve, reject) {
        let s = global.document.createElement('script');
        s.src = withBase(url);
        s.onload = function () { resolve(); };
        s.onerror = function () { reject(new Error('加载 JS 包失败 ' + withBase(url))); };
        global.document.head.appendChild(s);
      });
    }

    function writeFiles(files) {
      let n = 0;
      for (let p in files) {
        if (!Object.prototype.hasOwnProperty.call(files, p)) continue;
        mkdirp(p.replace(/\/[^/]*$/, ''));
        fs().writeFile(p, files[p]);
        n++;
      }
      return n;
    }

    // Chrome 禁止在**主线程同步编译**大于 8MB 的 wasm 模块：
    //     RangeError: WebAssembly.Compile is disallowed on the main thread,
    //     if the buffer size is larger than 8MB.
    // 而 Octave 的 dlopen 是**同步**的（emscripten 的 `__dlopen_js` 恒传 loadAsync:false），
    // 所以超过这个尺寸的 `.oct` 必须**由这一侧先异步预加载**：
    // `loadDynamicLibrary()` 开头就查 `LDSO.loadedLibsByName[libName]`，命中直接返回，
    // 于是 Octave 之后同步 dlopen 时不会再编译一次。
    // （`Module.loadDynamicLibrary` 由 `build/post.js` 暴露。实测边界：SLICOT 模块
    //   8.1MB 能过、P5 的 OSMesa toolkit 10.8MB 不行。）
    let SYNC_COMPILE_LIMIT = 8 * 1024 * 1024;

    // 尺寸超限就先异步预加载。**失败不算致命** —— 交给 Octave 自己的 dlopen 报错，
    // 那条信息（"could not load dynamic lib"）比这里更贴切；但必须用 console.warn
    // 显式记录上下文（不得吞掉错误或静默降级）。
    function preloadIfHuge(name, mount, buf) {
      if (buf.byteLength <= SYNC_COMPILE_LIMIT) return Promise.resolve();
      let M = Msafe();
      if (!M || typeof M.loadDynamicLibrary !== 'function') {
        let msg = name + ' 超过 8MB（' + buf.byteLength + ' 字节）但 Module.loadDynamicLibrary 不可用（post.js 没烘进去？）';
        if (global.console && console.warn) console.warn('[assets] ' + msg);
        return Promise.resolve();
      }
      return M.loadDynamicLibrary(mount, { loadAsync: true, global: true, nodelete: true })
        .then(function () {
          log(name + ' 异步预加载完成（' + buf.byteLength + ' 字节 > 8MB，绕开主线程同步编译限制）');
        }, function (e) {
          let detail = e && e.message ? e.message : String(e);
          if (global.console && console.warn) {
            console.warn('[assets] ' + name + '（' + mount + '，' + buf.byteLength + ' 字节）异步预加载失败，交给 dlopen 报错: ' + detail, e);
          }
        });
    }

    function Msafe() { return module || global.Module; }

    function addPaths(dirs) {
      let M = Msafe();
      if (!dirs || !dirs.length || !M || !M.eval_string) return;
      let expr = dirs.map(function (d) {
        return 'addpath("' + d.replace(/"/g, '\\"') + '");';
      }).join('');
      M.eval_string(expr);
    }

    function evalSafe(expr) {
      let M = Msafe();
      if (!M || !M.eval_string) {
        throw errCode('ENGINE_NOT_READY', 'evalSafe: Module.eval_string 不可用');
      }
      let rc = M.eval_string(expr);
      if (rc !== 0 && global.console) {
        console.warn('[assets] eval_string 非零退出（rc=' + rc + '）: ' + expr.slice(0, 120));
      }
      return rc;
    }

    // ── 能力层装载器（接缝 §5④）──────────────────────────────────────────────
    //   两种可能的形态：① Pyodide（起一个 Python 运行时，供 symbolic 用）；
    //   ② 未来的其他能力层（按 name 分派，别在调用点硬编码）。
    //   ⚠️ 诚实边界：本函数**只负责把运行时备好 + 记账**；"Octave 的 symbolic 包怎么跟它说话"
    //      是 IPC 缝的事（`.m` 侧 python_ipc_* 那条）—— 那是下一批（本批 §5④ 的判据只是
    //      "install('symbolic') 能把能力层拉进来且不报错"，见验收套件）。
    let layers = {};        // name → { ready:true, kind, base, info }
    function installLayer(p) {
      if (p.name === 'pyodide') {
        // 站点上资产在 <base>/assets/pyodide/pyodide/（provision-pyodide.sh 装配）
        // ⚠️ **别写 `var base = base + …`**：`var` 提升会让右边那个 `base` 也是本地的 ⇒
        //    `undefinedassets/pyodide/`（实测抓到）。用局部名 `pBase`。
        let pBase = withBase('assets/pyodide/pyodide/');
        if (layers.pyodide && layers.pyodide.ready) return Promise.resolve(layers.pyodide);
        // ★ 真起运行时（2026-10-15，IPC 缝的前提）：symbolic 的 `.m` 经 `__web_run_js__`
        //   → `__octaveRunPython`（octave-core.js）**同步**调 Pyodide ⇒ 运行时必须
        //   **已经**起好并挂在 `global.pyodide`（同步调用点等不了 Promise）。
        //   起实例是异步的 ⇒ 在本函数里 await 掉（install 本来就是 Promise 语义）。
        //   ⚠️ 失败必须响亮（不静默降级成"层就位"）。
        return fetchJSON(pBase + 'pyodide-lock.json').then(function () {
          if (global.pyodide && typeof global.pyodide.runPython === 'function') {
            layers.pyodide = { ready: true, kind: 'python', base: pBase,
                               version: p.version, bytes: p.size };
            return layers.pyodide;
          }
          // ⚠️ 动态 import() 收**模块说明符**，浏览器要求它可解析为 URL —— 相对串会被拒
          //   （实测：`Failed to resolve module specifier 'assets/...'`）。用基于当前文档的绝对 URL。
          let pyUrl = new URL(pBase + 'pyodide.mjs', global.location.href).href;
          return import(pyUrl).then(function (mod) {
            return mod.loadPyodide({ indexURL: pBase });
          }).then(function (py) {
            // sympy 是 symbolic 的硬依赖（纯 Python）⇒ 装它是"能力层就绪"的一部分
            return py.loadPackage(['sympy']).then(function () { return py; });
          }).then(function (py) {
            global.pyodide = py;             // ← 桥函数按名找它（同步调用点）
            layers.pyodide = { ready: true, kind: 'python', base: pBase,
                               version: py.version, bytes: p.size };
            log('能力层就绪：pyodide ' + py.version + '（含 sympy）');
            return layers.pyodide;
          });
        }, function (e) {
          throw errCode('LAYER_UNREACHABLE', '能力层 pyodide 不可达（assets/pyodide/ 没装？跑 provision-pyodide.sh）：'
                          + (e && e.message ? e.message : e));
        });
      }
      if (p.role === 'toolchain') {
        return Promise.reject(errCode('NOT_INSTALLABLE',
          p.name + ' 是编译工具链（role:toolchain），不走装载。'));
      }
      return Promise.reject(errCode('LAYER_NOT_IMPLEMENTED',
        '该能力层的装载尚未实现：' + p.name + '（当前已实现：pyodide 语言桥）'));
    }

    function loadOne(name, seen) {
      if (loaded[name]) return Promise.resolve(loaded[name]);
      if (inflight[name]) return inflight[name];
      let a = byName[name];
      if (!a) return Promise.reject(new Error('清单里没有资产: ' + name));

      seen = seen || {};
      if (seen[name]) return Promise.reject(new Error('资产依赖成环: ' + name));
      seen[name] = true;

      let deps = (a.deps || []).reduce(function (chain, d) {
        return chain.then(function () { return loadOne(d, seen); });
      }, Promise.resolve());

      let p = deps.then(function () {
        log('加载 ' + name + ' …');
        if (a.kind === 'oct') {
          return fetchBinary(a.url).then(function (buf) {
            return sha256Hex(buf).then(function (hex) {
              if (a.sha256 && hex && hex !== a.sha256) {
                throw errCode('SHA_MISMATCH', '资产校验失败 ' + name + '（期望 ' + a.sha256.slice(0, 12) + '… 实得 ' + hex.slice(0, 12) + '…）');
              }
              let mount = a.mount || (OCTAVE_M + '/oct/' + name + '.oct');
              mkdirp(mount.replace(/\/[^/]*$/, ''));
              fs().writeFile(mount, new Uint8Array(buf));
              // 超 8MB 的模块先异步预加载，再做原来的收尾（别名/加路径/登记）
              return preloadIfHuge(name, mount, buf).then(function () {
                let dir = mount.replace(/\/[^/]*$/, '');
                // Octave 按**文件名**找 .oct 模块：一个模块导出的函数若与文件名不同名，
                // 必须像桌面版那样给每个函数名建符号链接（例如 bzip2.oct -> gzip.oct）。
                // 否则 exist()/which() 都找不到——这是 webio.oct 六个内建第一次全失联的原因。
                //
                // ★ alias_dir（2026-10-27，accept-requirements R8 实测逼出来的）：
                //   别名可以建到**另一个目录**，且该目录**不进 path**（addpath:null）。
                //   为什么必要：audiodevinfo.oct 的 38 个 __player_*/  __recorder_* 是
                //   "无 webaudio 时响亮报错"的桩，而 webaudio 的 .m 是同名的真实现。
                //   两者都建在 m/oct/ 且 m/oct 被每个 oct 条目反复 addpath（addpath 是
                //   **前置**语义）⇒ 装了任何 oct 资产之后 m/oct 就顶到 m/webaudio 前面
                //   ⇒ which 退回 .oct ⇒ audioplayer 抛 PortAudio disabled
                //   （实测序列：装 webaudio 后 which=.m ✓，装 webnet(→webnet-oct) 后
                //    which=.oct ✗）。⇒ 桩别名落 alias_dir + 不进 path：真实现永远赢，
                //   只有真实现缺席时 Octave 才按 .oct 的默认查找找到桩（响亮报错）。
                let aliasDirs = [];
                (a.aliases || []).forEach(function (fn) {
                  let ad = a.alias_dir || dir;
                  if (ad !== dir) {
                    if (aliasDirs.indexOf(ad) < 0) { aliasDirs.push(ad); mkdirp(ad); }
                  }
                  let link = ad + '/' + fn + '.oct';
                  try { fs().symlink(mount, link); }
                  catch (e) { if (!isExistErr(e)) throw e; }
                });
                let dirs = [];
                if (a.addpath === false) {
                  dirs = [];                      // 显式"不进 path"（桩目录按 end 语义另加）
                } else if (a.addpath) {
                  dirs = [a.addpath];
                } else {
                  dirs = [dir];
                }
                if (dirs.length) addPaths(dirs);
                // ★ 桩目录**追加到末尾**（addpath(d, '-end')）：语义 = "真实现优先，桩兜底"。
                //   这是 accept-audio/t7 的"未加载 webaudio ⇒ 桩可见并响亮报错"与
                //   accept-requirements R8 的"装了 webaudio ⇒ 真实现赢"两端同时成立的条件：
                //   · 前置（默认 addpath）⇒ 桩永远压真实现（R8 那次 22 红）；
                //   · 不进 path ⇒ 桩完全不可达（audio 48/2、t7 38/2 退化）；
                //   · 末尾 ⇒ 真实现有就用真的，没有就落桩（两端都对）。
                aliasDirs.forEach(function (ad) {
                  let M = Msafe();
                  if (!M || !M.eval_string) {
                    throw errCode('ENGINE_NOT_READY', '无法追加路径 ' + ad + '：eval_string 不可用');
                  }
                  let rc = M.eval_string('addpath("' + ad.replace(/"/g, '\\"') + '", "-end");');
                  if (rc !== 0) {
                    throw errCode('ADDPATH_FAILED', 'addpath(' + ad + ') 失败：rc=' + rc);
                  }
                });
                loaded[name] = { files: 1, addpath: dirs, aliasDirs: aliasDirs };
                log(name + ' 就绪（' + buf.byteLength + ' 字节 → ' + mount + '）');
                return loaded[name];
              });
            });
          });
        }
        if (a.kind === 'octdir') {
          let dir = a.mount_dir || (OCTAVE_M + '/forge/' + name + '/oct');
          mkdirp(dir);
          let b = a.base_url || a.url;
          return Promise.all((a.files || []).map(function (f) {
            return fetchBinary(b + '/' + f).then(function (buf) {
              fs().writeFile(dir + '/' + f, new Uint8Array(buf));
              return f;
            });
          })).then(function (names) {
            // aliases：模块文件名与它导出的函数名不同时，Octave 按**文件名**
            // 找不到那个函数（见 §4.11）。control 包的 lti_input_idx.oct 导出
            // __lti_input_idx__，就是这种情况。
            // 值可以是字符串（函数名与文件名只差下划线包裹）或 {file, names}。
            (a.aliases || []).forEach(function (al) {
              let file, fns;
              if (typeof al === 'string') {
                file = al;
                fns = [al.indexOf('__') === 0 ? al : '__' + al + '__'];
              } else {
                file = al.file; fns = al.names || [];
              }
              fns.forEach(function (fn) {
                try { fs().symlink(dir + '/' + file + '.oct', dir + '/' + fn + '.oct'); }
                catch (e) { if (!isExistErr(e)) throw e; }
              });
            });
            addPaths([dir]);
            loaded[name] = { files: names.length, addpath: [dir] };
            log(name + ' 就绪（' + names.length + ' 个 .oct → ' + dir + '）');
            return loaded[name];
          });
        }
        // kind=file：把一份**数据文件**放到指定 mount 路径，不 addpath。
        // 用来补 Octave 运行时需要、但构建时没打进 octave.data 的文件
        // （最典型的是 doc-cache：没有它，disp(函数对象)/help 会去调
        // makeinfo 子进程，而本构建无 shell，于是清晰报错）。
        if (a.kind === 'file') {
          return fetchBinary(a.url).then(function (buf) {
            return sha256Hex(buf).then(function (hex) {
              if (a.sha256 && hex && hex !== a.sha256) {
                throw errCode('SHA_MISMATCH', '资产校验失败 ' + name + '（期望 ' + a.sha256.slice(0, 12) + '… 实得 ' + hex.slice(0, 12) + '…）');
              }
              let mount = a.mount;
              if (!mount) throw errCode('ASSET_NO_MOUNT', '资产 ' + name + ' 缺少 mount 路径');
              mkdirp(mount.replace(/\/[^/]*$/, ''));
              fs().writeFile(mount, new Uint8Array(buf));
              loaded[name] = { files: 1, mount: mount };
              log(name + ' 就绪（' + buf.byteLength + ' 字节 → ' + mount + '）');
              return loaded[name];
            });
          });
        }

        if (a.kind === 'js') {
          return loadScript(a.url).then(function () {
            let bundle = (global.__OCT_ASSETS__ || {})[name];
            if (!bundle) throw errCode('JS_BUNDLE_NO_META', 'JS 包 ' + a.url + ' 没声明 __OCT_ASSETS__["' + name + '"]');
            let n = writeFiles(bundle.files || {});
            addPaths(bundle.addpath || []);
            // 注意：**不要**在这里手动 run PKG_ADD —— Octave 在 addpath 时会自己执行
            // 目录里的 PKG_ADD。手动再来一次会让幂等性差的注册（如 imformats("add")）
            // 重复执行，典型症状是 `imformats("png")` 返回两条、imwrite 报
            // "a cs-list cannot be further indexed"。
            loaded[name] = { files: n, addpath: bundle.addpath || [] };
            log(name + ' 就绪（' + n + ' 个文件）');
            return loaded[name];
          });
        }
        throw errCode('UNKNOWN_ASSET_KIND', '未知资产类型: ' + a.kind);
      });

      inflight[name] = p.then(function (r) {
        delete inflight[name];
        listeners.forEach(function (f) {
          try { f(name, r); }
          catch (e) {
            if (global.console && console.error) {
              console.error('[assets] listener 执行失败（资产=' + name + '）:', e);
            }
          }
        });
        return r;
      }, function (e) {
        delete inflight[name];
        if (global.console) console.error('[assets] ' + name + ' 失败: ' + e.message);
        throw e;
      });
      return inflight[name];
    }

    // ── 最小原生 `pkg` 导入辅助：dylink.0 架构判据（与 build/113/oct-arch.py 同源）───
    function readUleb(bytes, pos) {
      let val = 0, shift = 0;
      while (pos < bytes.length) {
        let b = bytes[pos++];
        val |= (b & 0x7f) << shift;
        if (!(b & 0x80)) return { val: val, pos: pos };
        shift += 7;
      }
      throw errCode('UNPACK_FAILED', 'dylink.0 LEB128 截断');
    }

    function octArchOfBytes(bytes) {
      if (bytes.length < 8 || bytes[0] !== 0x00 || bytes[1] !== 0x61 || bytes[2] !== 0x73 || bytes[3] !== 0x6d) {
        return 'unknown';
      }
      let p = 8;
      while (p < bytes.length) {
        let sid = bytes[p++];
        let sz = readUleb(bytes, p);
        p = sz.pos;
        let end = p + sz.val;
        if (sid === 0) {
          let nlen = readUleb(bytes, p);
          let name = new TextDecoder().decode(bytes.subarray(nlen.pos, nlen.pos + nlen.val));
          let q = nlen.pos + nlen.val;
          if (name === 'dylink.0') {
            while (q < end) {
              let sub = bytes[q++];
              let ssz = readUleb(bytes, q);
              q = ssz.pos;
              let payEnd = q + ssz.val;
              if (sub === 6) { // TARGET_FEATURES
                let k = q;
                while (k < payEnd) {
                  let flen = readUleb(bytes, k);
                  let feat = new TextDecoder().decode(bytes.subarray(flen.pos, flen.pos + flen.val));
                  k = flen.pos + flen.val;
                  if (feat === 'wasm64') return 'wasm64';
                }
              }
              q = payEnd;
            }
            return 'wasm32';
          }
        }
        p = end;
      }
      return 'unknown';
    }

    function readOctEntriesFromTar(tarBytes) {
      let entries = [];
      let p = 0;
      let pendingLong = '';
      let dec = new TextDecoder();
      while (p + 512 <= tarBytes.length) {
        let allZero = true;
        for (let i = 0; i < 512; i++) {
          if (tarBytes[p + i] !== 0) { allZero = false; break; }
        }
        if (allZero) break;
        let nameRaw = tarBytes.subarray(p, p + 100);
        let nameEnd = nameRaw.indexOf(0);
        let name = dec.decode(nameEnd >= 0 ? nameRaw.subarray(0, nameEnd) : nameRaw);
        let prefRaw = tarBytes.subarray(p + 345, p + 500);
        let prefEnd = prefRaw.indexOf(0);
        let prefix = dec.decode(prefEnd >= 0 ? prefRaw.subarray(0, prefEnd) : prefRaw);
        if (prefix) name = prefix + '/' + name;
        let sizeRaw = tarBytes.subarray(p + 124, p + 136);
        let sizeStr = dec.decode(sizeRaw).replace(/\0/g, '').trim();
        let size = sizeStr ? parseInt(sizeStr, 8) : 0;
        let typeflag = String.fromCharCode(tarBytes[p + 156]);
        p += 512;
        if (typeflag === 'L') {
          pendingLong = dec.decode(tarBytes.subarray(p, p + size)).replace(/\0+$/, '');
          p += Math.ceil(size / 512) * 512;
          continue;
        }
        if (pendingLong) { name = pendingLong; pendingLong = ''; }
        if ((typeflag === '0' || typeflag === '\0' || typeflag === '7') && /\.oct$/i.test(name)) {
          entries.push({ name: name, bytes: tarBytes.subarray(p, p + size) });
        }
        p += Math.ceil(size / 512) * 512;
      }
      return entries;
    }

    function gunzipForScan(u8) {
      if (u8.length < 2 || u8[0] !== 0x1f || u8[1] !== 0x8b) return Promise.resolve(u8);
      if (typeof global.DecompressionStream !== 'function') {
        throw errCode('UNPACK_FAILED', '浏览器缺少 DecompressionStream("gzip")，无法预检压缩包架构');
      }
      let stream = new Response(u8).body.pipeThrough(new global.DecompressionStream('gzip'));
      return new Response(stream).arrayBuffer().then(function (ab) { return new Uint8Array(ab); });
    }

    function verifyTarballArch(u8, hostArch) {
      return gunzipForScan(u8).then(function (tarBytes) {
        let octs = readOctEntriesFromTar(tarBytes);
        for (let i = 0; i < octs.length; i++) {
          let e = octs[i];
          let dirMatch = e.name.match(/(?:^|\/)(wasm32|wasm64)-unknown-emscripten-api-v\d+\//);
          if (dirMatch && dirMatch[1] !== hostArch) {
            throw errCode('ARCH_MISMATCH', '包内目录架构不匹配：' + e.name + '（宿主 ' + hostArch + '）');
          }
          let gotArch = octArchOfBytes(e.bytes);
          if (gotArch !== hostArch) {
            throw errCode('ARCH_MISMATCH', '包内 .oct 架构不匹配：' + e.name + ' 是 ' + gotArch + '（宿主 ' + hostArch + '）');
          }
        }
        return octs.length;
      });
    }

    function inputToBytes(input, opts) {
      if (typeof input === 'string') {
        let nameHint = (opts && opts.filename) || input.split('/').pop().split('?')[0] || 'package.tar.gz';
        return fetch(input).then(function (r) {
          if (!r.ok) throw errCode('ASSET_FETCH_FAILED', '取包失败 ' + input + ' → HTTP ' + r.status);
          return r.arrayBuffer().then(function (ab) { return { bytes: new Uint8Array(ab), filename: nameHint }; });
        });
      }
      if (input instanceof Uint8Array) {
        return Promise.resolve({ bytes: input, filename: (opts && opts.filename) || 'package.tar.gz' });
      }
      if (input instanceof ArrayBuffer) {
        return Promise.resolve({ bytes: new Uint8Array(input), filename: (opts && opts.filename) || 'package.tar.gz' });
      }
      if (input && typeof input.arrayBuffer === 'function') {
        let fn = (opts && opts.filename) || input.name || 'package.tar.gz';
        return input.arrayBuffer().then(function (ab) { return { bytes: new Uint8Array(ab), filename: fn }; });
      }
      return Promise.reject(errCode('NOT_INSTALLABLE', 'installPackage 仅支持 URL / File / Blob / ArrayBuffer / Uint8Array'));
    }

    let API = {
      OCTAVE_M: OCTAVE_M,
      init: function (url) {
        url = url || (global.octaveLanePlan && global.octaveLanePlan.manifest) || url;
        if (manifest) return Promise.resolve(manifest);
        return fetchJSON(url || MANIFEST_URL).then(function (m) {
          manifest = m;
          (m.assets || []).forEach(function (a) { byName[a.name] = a; });
          log('清单就绪：' + Object.keys(byName).length + ' 个资产');
          return manifest;
        });
      },
      list: function () { return Object.keys(byName); },
      describe: function (name) { return byName[name] || null; },
      isLoaded: function (name) { return !!loaded[name]; },
      loaded: function () { return Object.keys(loaded); },
      layers: function () { return layers; },
      ensureLayer: function (name) { return installLayer({ name: name }); },
      onLoad: function (f) { listeners.push(f); },
      load: function (names) {
        let list = Array.isArray(names) ? names : [names];
        return API.init().then(function () {
          return list.reduce(function (chain, n) {
            return chain.then(function (acc) {
              return loadOne(n).then(function () { acc.push(n); return acc; });
            });
          }, Promise.resolve([]));
        });
      },
      eval: function (expr) { return Msafe().eval_string(expr); },

      // 原生 GNU Octave pkg 唯一导入桥：字节 → dylink.0 架构强校验 → /tmp/*.tar.gz → pkg('install', '-local', ...) → unlink + webSync。
      installPackage: function (input, opts) {
        opts = opts || {};
        let hostArch = hostArchOf(opts);
        let M = Msafe();
        if (!M || !M.eval_string) {
          return Promise.reject(errCode('ENGINE_NOT_READY', '引擎尚未就绪，不能安装包'));
        }
        return inputToBytes(input, opts).then(function (pkg) {
          let checkP = (opts.checkArch === false)
            ? Promise.resolve(0)
            : verifyTarballArch(pkg.bytes, hostArch);
          return checkP.then(function (nOct) {
            return API.load(['webio', 'webshell', 'webfile', 'webshims']).then(function () {
              let safeName = String(pkg.filename || 'package.tar.gz').replace(/[^A-Za-z0-9._-]/g, '_');
              if (!/\.(tar\.gz|tgz|tar|zip)$/i.test(safeName)) safeName += '.tar.gz';
              let tmpPath = '/tmp/' + safeName;
              mkdirp('/tmp');
              fs().writeFile(tmpPath, pkg.bytes);
              try {
                let scope = opts.global ? "'-global'" : "'-local'";
                let rc = M.eval_string("pkg ('install', " + scope + ", '" + tmpPath.replace(/'/g, "''") + "');");
                if (rc !== 0) {
                  let msg = (typeof M.last_error_message === 'function' ? M.last_error_message() : '') || '';
                  throw errCode('UNPACK_FAILED', 'pkg install 失败（rc=' + rc + '）：' + msg);
                }
                if (typeof M.webSync === 'function') M.webSync();
                return { ok: true, filename: safeName, octCount: nOct, arch: hostArch };
              } finally {
                try { fs().unlink(tmpPath); } catch (e) {
                  if (!(e && (e.errno === 44 || e.errno === 2))) {
                    if (global.console && console.warn) console.warn('[assets] 清理临时包失败 ' + tmpPath, e);
                  }
                }
              }
            });
          });
        });
      }
    };
    return API;
  }

  global.createOctaveAssets = createOctaveAssets;
  global.OctaveAssets = createOctaveAssets(null, '', function () { return global.__octaveReady === true; });
})(typeof window !== 'undefined' ? window : globalThis);
