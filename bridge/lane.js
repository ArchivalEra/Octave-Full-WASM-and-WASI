// Octave-Full-Wasm — 唯一选档器（一线一名：wasm32 / wasm64；零 silent fallback）
// Copyright (C) 2026 ArchivalEra
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// 纪律：
//   - 缺少/损坏的 lanes.js（global.__octaveLanes）直接抛错，拒绝静默回退；
//   - 非法或已退役的 ?lane=... 直接抛错，拒绝静默忽略；
//   - 未知 lane 调 filesFor() 直接抛错，拒绝静默回落 wasm32；
//   - memory64 探测失败时记录具体错误原因（不吞异常）。
(function (global) {
  'use strict';

  let FILES = {
    wasm64: { lane: 'wasm64', dir: 'wasm64/',
              js: 'wasm64/octave.js', wasm: 'wasm64/octave.wasm', data: 'wasm64/octave.data',
              manifest: 'assets/manifest.w64.json' },
    wasm32: { lane: 'wasm32', dir: '',
              js: 'octave.js', wasm: 'octave.wasm', data: 'octave.data',
              manifest: 'assets/manifest.json' }
  };

  function isValidLane(name) {
    return typeof name === 'string' && Object.prototype.hasOwnProperty.call(FILES, name);
  }

  // 站点清单：必须由 build/gen-lanes.sh 生成并加载（global.__octaveLanes）
  function declaredLanes(env) {
    let inv = env && env.__octaveLanes;
    if (Object.prototype.toString.call(inv) !== '[object Array]' || !inv.length) {
      throw new Error('bridge/lane.js: 缺少或空的站点清单 global.__octaveLanes（lanes.js 缺失或损坏）');
    }
    for (let i = 0; i < inv.length; i++) {
      if (!isValidLane(inv[i])) {
        throw new Error('bridge/lane.js: global.__octaveLanes 含非法或已退役车道名 ' + JSON.stringify(inv[i]));
      }
    }
    return inv;
  }

  function probeMemory64(env) {
    if (env && typeof env.memory64 === 'boolean') {
      return { ok: env.memory64, reason: env.memory64 ? '' : 'env.memory64=false' };
    }
    let WA = (env && env.WebAssembly) || (typeof WebAssembly !== 'undefined' ? WebAssembly : null);
    if (!WA || typeof WA.Memory !== 'function') {
      return { ok: false, reason: 'WebAssembly.Memory 不可用' };
    }
    try {
      let m = new WA.Memory({ initial: 1n, address: 'i64' });
      return { ok: m instanceof WA.Memory, reason: m instanceof WA.Memory ? '' : '返回对象非 WebAssembly.Memory' };
    } catch (e) {
      return { ok: false, reason: String((e && e.message) || e) };
    }
  }

  function searchOf(env) {
    return (env && env.location && typeof env.location.search === 'string') ? env.location.search : '';
  }

  // 显式覆盖：仅接受 ?lane=wasm64 或 ?lane=wasm32；其余值直接抛错。
  function override(env) {
    let q = searchOf(env);
    let m = /[?&]lane=([^&]*)(?:&|$)/.exec(q);
    if (!m) return null;
    let val;
    try {
      val = decodeURIComponent(m[1]);
    } catch (e) {
      throw new Error('bridge/lane.js: 非法的 URL 编码 ?lane=' + JSON.stringify(m[1]) + '（' + e.message + '）');
    }
    if (!isValidLane(val)) {
      throw new Error('bridge/lane.js: 非法或已退役的 ?lane=' + JSON.stringify(val) + '（仅允许 wasm32 / wasm64）');
    }
    return val;
  }

  // 纯函数：给一份“环境事实”返回该选哪一档（零 silent fallback）
  function pickFrom(env) {
    env = env || {};
    let coi = env.crossOriginIsolated === true;
    let sab = typeof env.SharedArrayBuffer === 'function';
    let m64Probe = probeMemory64(env);
    let m64 = m64Probe.ok;

    let inv = declaredLanes(env);
    let ov = override(env);
    if (ov && inv.indexOf(ov) < 0) {
      throw new Error('bridge/lane.js: 显式请求的 ?lane=' + ov + ' 未在站点清单中部署（可用：' + inv.join('/') + '）');
    }

    let auto;
    if (m64 && coi && sab) {
      auto = { lane: 'wasm64', why: '跨源隔离 + SharedArrayBuffer + memory64 可用（目标 wasm64）' };
    } else {
      let reasons = [];
      if (!coi) reasons.push('无跨源隔离');
      if (!sab) reasons.push('无 SharedArrayBuffer');
      if (!m64) reasons.push('无 memory64（' + m64Probe.reason + '）');
      auto = { lane: 'wasm32', why: reasons.join(' / ') + ' ⇒ 用 wasm32 单线程' };
    }

    let whyInv = '站点清单声明 ' + inv.join('/');
    if (inv.indexOf(auto.lane) < 0) {
      let order = ['wasm64', 'wasm32'];
      let chosen = null;
      for (let i = 0; i < order.length; i++) {
        let cand = order[i];
        if (inv.indexOf(cand) >= 0) {
          let okCap = (cand === 'wasm32') || (cand === 'wasm64' && coi && sab && m64);
          if (okCap) { chosen = cand; break; }
        }
      }
      if (!chosen) {
        throw new Error('bridge/lane.js: ' + whyInv + '，且没有当前环境可运行的车道（coi=' + coi + ' sab=' + sab + ' memory64=' + m64 + '）');
      }
      auto = { lane: chosen, why: '能力本选 ' + auto.lane + '，但' + whyInv + ' ⇒ 选 ' + chosen };
    }

    let q = searchOf(env);
    if ((/[?&]worker=1(?:&|$)/.test(q) || typeof env.importScripts === 'function') && !ov) {
      if (inv.indexOf('wasm32') < 0) {
        throw new Error('bridge/lane.js: worker 宿主需要 wasm32，但站点未部署（清单：' + inv.join('/') + '）');
      }
      return { lane: 'wasm32', coi: coi, sab: sab, memory64: m64, forced: false, workerMode: true,
               why: 'worker 宿主：wasm64 在 DedicatedWorker 中未验证 ⇒ 选 wasm32' };
    }
    if (ov && ov !== auto.lane) {
      let whyWarn = '';
      if (ov === 'wasm64' && !coi) {
        whyWarn = '；⚠️ 没有 COI ⇒ wasm64 会硬失败';
      } else if (ov === 'wasm64' && !m64) {
        whyWarn = '；⚠️ 没有 memory64（' + m64Probe.reason + '）⇒ wasm64 会硬失败';
      }
      return { lane: ov, coi: coi, sab: sab, memory64: m64, forced: true,
               why: '显式覆盖为 ' + ov + '（环境本来该选 ' + auto.lane + '）' + whyWarn };
    }
    return { lane: auto.lane, coi: coi, sab: sab, memory64: m64, forced: false, why: auto.why };
  }

  function filesFor(lane) {
    if (!isValidLane(lane)) {
      throw new Error('bridge/lane.js: 未知或已退役车道 ' + JSON.stringify(lane) + '（仅允许 wasm32 / wasm64）');
    }
    return FILES[lane];
  }

  global.octaveLanePick = pickFrom;
  global.octaveLaneFiles = filesFor;
  global.octaveLaneState = pickFrom(global);
  global.octaveLanePlan = filesFor(global.octaveLaneState.lane);
})(typeof window !== 'undefined' ? window : self);
