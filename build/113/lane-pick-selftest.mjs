// 选档器的宿主侧纯函数自检（一线一名：wasm32 / wasm64；零 silent fallback）
// Copyright (C) 2026 ArchivalEra
// SPDX-License-Identifier: AGPL-3.0-or-later
import { readFileSync } from 'node:fs';

const HERE = new URL('.', import.meta.url).pathname;
const SRC = readFileSync(HERE + '../../bridge/lane.js', 'utf8');

function load(env) {
  const g = Object.assign({ self: null }, env);
  g.self = g;
  new Function('global', 'self', SRC)(g, g);
  return g;
}

function pick(env) {
  return load(env).octaveLaneState;
}

const SAB = function () {};
const two = ['wasm32', 'wasm64'];
const only32 = ['wasm32'];
const CASES = [
  ['站点只有 wasm32 + COI + m64 ⇒ wasm32',
   () => pick({ crossOriginIsolated: true, SharedArrayBuffer: SAB, memory64: true, __octaveLanes: only32 }).lane === 'wasm32'],
  ['双线站 + 无 COI ⇒ wasm32',
   () => pick({ crossOriginIsolated: false, memory64: true, __octaveLanes: two }).lane === 'wasm32'],
  ['双线站 + COI + m64 ⇒ wasm64',
   () => pick({ crossOriginIsolated: true, SharedArrayBuffer: SAB, memory64: true, __octaveLanes: two }).lane === 'wasm64'],
  ['双线站 + COI + 无 m64 ⇒ wasm32（且 why 记录探测原因）',
   () => {
     const st = pick({ crossOriginIsolated: true, SharedArrayBuffer: SAB, memory64: false, __octaveLanes: two });
     return st.lane === 'wasm32' && st.why.includes('memory64');
   }],
  ['清单只有 wasm64 但引擎无 m64 ⇒ 必抛错（零 silent fallback）',
   () => {
     try { pick({ crossOriginIsolated: true, SharedArrayBuffer: SAB, memory64: false, __octaveLanes: ['wasm64'] }); return false; }
     catch (e) { return String(e).includes('没有当前环境可运行的车道'); }
   }],
  ['★ 缺 lanes.js（无 __octaveLanes）⇒ 必抛错（拒绝静默回落 wasm32）',
   () => {
     try { pick({ crossOriginIsolated: true, SharedArrayBuffer: SAB, memory64: true }); return false; }
     catch (e) { return String(e).includes('__octaveLanes'); }
   }],
  ['★ __octaveLanes 含已退役名 w64 ⇒ 必抛错',
   () => {
     try { pick({ crossOriginIsolated: true, SharedArrayBuffer: SAB, memory64: true, __octaveLanes: ['w64'] }); return false; }
     catch (e) { return String(e).includes('非法或已退役'); }
   }],
  ['★ 旧覆盖名 ?lane=w64 ⇒ 必抛错（不再静默忽略）',
   () => {
     try { pick({ crossOriginIsolated: false, memory64: true, __octaveLanes: two, location: { search: '?lane=w64' } }); return false; }
     catch (e) { return String(e).includes('非法或已退役'); }
   }],
  ['★ filesFor 传入未知车道 ⇒ 必抛错（拒绝静默回落 FILES.wasm32）',
   () => {
     const g = load({ crossOriginIsolated: true, SharedArrayBuffer: SAB, memory64: true, __octaveLanes: two });
     try { g.octaveLaneFiles('bogus'); return false; }
     catch (e) { return String(e).includes('未知或已退役车道'); }
   }],
  ['★ ?lane=wasm64 但站点未部署 wasm64 ⇒ 必抛错',
   () => {
     try { pick({ crossOriginIsolated: true, SharedArrayBuffer: SAB, memory64: true, __octaveLanes: only32, location: { search: '?lane=wasm64' } }); return false; }
     catch (e) { return String(e).includes('未在站点清单中部署'); }
   }],
  ['★ ?lane=%E0%A4%A 非法 URL 编码 ⇒ 抛带上下文的 Error（非裸 URIError）',
   () => {
     try { pick({ crossOriginIsolated: true, SharedArrayBuffer: SAB, memory64: true, __octaveLanes: two, location: { search: '?lane=%E0%A4%A' } }); return false; }
     catch (e) { return String(e).includes('非法的 URL 编码'); }
   }],
  ['★ ?lane= 空值 ⇒ 必抛错',
   () => {
     try { pick({ crossOriginIsolated: true, SharedArrayBuffer: SAB, memory64: true, __octaveLanes: two, location: { search: '?lane=' } }); return false; }
     catch (e) { return String(e).includes('非法或已退役'); }
   }],
  ['★ __octaveLanes 空数组 / 非数组 ⇒ 必抛错',
   () => {
     let ok1 = false, ok2 = false;
     try { pick({ crossOriginIsolated: true, SharedArrayBuffer: SAB, memory64: true, __octaveLanes: [] }); }
     catch (e) { ok1 = String(e).includes('__octaveLanes'); }
     try { pick({ crossOriginIsolated: true, SharedArrayBuffer: SAB, memory64: true, __octaveLanes: 'wasm32' }); }
     catch (e) { ok2 = String(e).includes('__octaveLanes'); }
     return ok1 && ok2;
   }],
  ['★ probeMemory64 抛错时原因写入 state.why（不静默吞）',
   () => {
     const FakeWA = { Memory: function () { throw new Error('m64_disabled_test'); } };
     const st = pick({ crossOriginIsolated: true, SharedArrayBuffer: SAB, WebAssembly: FakeWA, __octaveLanes: two });
     return st.lane === 'wasm32' && st.why.includes('m64_disabled_test');
   }],
  ['worker 宿主（importScripts 在场）但站点只有 wasm64 ⇒ 必抛错',
   () => {
     try { pick({ importScripts: function () {}, crossOriginIsolated: true, SharedArrayBuffer: SAB, memory64: true, __octaveLanes: ['wasm64'] }); return false; }
     catch (e) { return String(e).includes('worker 宿主需要 wasm32'); }
   }],
  ['worker 宿主（importScripts 在场）⇒ wasm32',
   () => pick({ importScripts: function () {}, crossOriginIsolated: true, SharedArrayBuffer: SAB, memory64: true, __octaveLanes: two }).lane === 'wasm32'],
];

let pass = 0, fail = 0;
for (const [name, fn] of CASES) {
  let ok = false;
  try { ok = Boolean(fn()); } catch (e) { console.log('  THREW:', e); ok = false; }
  ok ? pass++ : fail++;
  console.log(`${ok ? 'PASS' : 'fail'} | ${name}`);
}
console.log(`=== lane-pick 自检：${pass} PASS / ${fail} FAIL ===`);
process.exit(fail ? 1 : 0);
