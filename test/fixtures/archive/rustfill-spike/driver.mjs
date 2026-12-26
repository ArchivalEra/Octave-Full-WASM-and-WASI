// 差分门 + 计时 driver（工单 63 G2/G2b）：同进程装载 base(C++)/cand(Rust)/mut(Rust 边界变异)。
// G2 差分：输入域 = 4096 网格 + 边界 {1,0,63,65537}，输出逐位对比。
// G2b 变异：源码级边界变异（最后元素不写）——差分门必须抓住，抓不住 ⇒ 门不合格。
// 计时：n=2^24，交错 3 轮 × 5 样本取 min。
// 用法：node driver.mjs <base.js> <cand.js> <mut.js>
import { createRequire } from 'module';
const require = createRequire(import.meta.url);
const norm = (p) => (p.includes('/') ? p : `./${p}`);
const [, baseJs, candJs, mutJs] = process.argv.slice(1);
const V = 3.14159;
const base = await require(norm(baseJs))();
const cand = await require(norm(candJs))();
const mut = await require(norm(mutJs))();
const grids = [];
for (let n = 1; n <= 4096; n = Math.floor(n * 1.31) + 1) grids.push(n);
for (const n of [1, 0, 63, 65537]) grids.push(n);

function runFill(m, v, n) {
  const ptr = m._malloc(n * 8);
  m._octave_fill_f64(v, n, ptr);
  const out = m.HEAPF64.slice(ptr / 8, ptr / 8 + Math.max(n, 1)).slice(0, Math.max(n, 1));
  return out;
}
let failures = 0;
for (const n of grids) {
  const b = runFill(base, V, n), c = runFill(cand, V, n);
  for (let i = 0; i < n; i++)
    if (b[i] !== c[i]) { failures++; console.error(`DIFF n=${n} i=${i}: base=${b[i]} cand=${c[i]}`); break; }
}
console.log(`diff: ${grids.length} 个输入域，failures=${failures} ${failures === 0 ? '✓ 逐位一致' : '✗ 不等价'}`);
let mutCaught = 0, mutObservable = 0;
for (const n of grids) {
  if (n < 1) continue;                     // n=0 时边界变异不可观测——不算漏检
  mutObservable++;
  const b = runFill(base, V, n), mu = runFill(mut, V, n);
  for (let i = 0; i < n; i++)
    if (b[i] !== mu[i]) { mutCaught++; break; }
}
console.log(`mutation: ${mutCaught}/${mutObservable} 被抓（n=0 不可观测不计）${mutCaught === mutObservable ? ' ✓ 差分门合格（G2b）' : ' ✗ 差分门漏检'}`);
if (failures > 0 || mutCaught !== mutObservable) process.exit(4);
const N = 1 << 24;
const res = { base: [], cand: [] };
const ptrs = { base: base._malloc(N * 8), cand: cand._malloc(N * 8) };   // 轮外一次分配（循环内泄漏会撞内存顶）
for (let r = 0; r < 3; r++)
  for (const v of ['base', 'cand']) {
    const m = v === 'base' ? base : cand;
    const ptr = ptrs[v];
    m._octave_fill_f64(V, N, ptr);
    const ts = [];
    for (let i = 0; i < 5; i++) { const t0 = performance.now(); m._octave_fill_f64(V, N, ptr); ts.push(performance.now() - t0); }
    res[v].push(Math.min(...ts));
  }
const b = Math.min(...res.base), c = Math.min(...res.cand);
console.log(`fill 2^24: base=${b.toFixed(1)}ms cand=${c.toFixed(1)}ms 比值=${(c / b).toFixed(3)} ${c / b <= 0.5 ? '⇒ ADOPT（≥2×）' : '⇒ REJECT（<2× 门槛）'}`);
process.exit(c / b <= 0.5 ? 0 : 1);
