// Native GNU Octave pkg end-to-end acceptance (zero market / zero catalog / zero shadow DB).
// Tests: pure-.m install/load/use/list/uninstall, arch-matched C++ .oct install/load/use/uninstall,
// and strict fail-loud ARCH_MISMATCH rejection of opposite-arch .oct tarballs.
// Usage: sh test/browser/run.sh test/browser/accept-native-pkg.mjs <URL>
import { chromium } from 'playwright-core';

const URL = process.argv[2] || 'http://127.0.0.1:8789/';
const browser = await chromium.launch({
  args: ['--no-proxy-server', '--no-sandbox', '--disable-dev-shm-usage'],
});

let pass = 0, fail = 0;
function check(name, cond, detail = '') {
  if (cond) {
    pass++;
    console.log(`PASS | ${name}${detail ? ' :: ' + detail : ''}`);
  } else {
    fail++;
    console.log(`FAIL | ${name}${detail ? ' :: ' + detail : ''}`);
  }
}

try {
  const page = await browser.newPage();
  const logs = [];
  const badHttp = [];
  page.on('console', m => logs.push(m.text()));
  page.on('pageerror', e => logs.push('[pageerror] ' + e.message));
  page.on('response', r => {
    if (r.status() >= 400 && !r.url().endsWith('/favicon.ico')) {
      badHttp.push(`${r.status()} ${r.url()}`);
    }
  });

  await page.goto(URL, { waitUntil: 'domcontentloaded', timeout: 120000 });
  await page.waitForFunction(
    () => window.__octaveReady === true && window.Module && typeof window.Module.eval_string === 'function',
    null,
    { timeout: 120000 },
  );

  const info = await page.evaluate(() => ({
    lane: window.octaveLaneState?.lane || 'unknown',
    coi: Boolean(window.crossOriginIsolated),
    hasInstallPackage: typeof window.OctaveAssets?.installPackage === 'function',
    hasCatalog: typeof window.OctaveAssets?.catalog === 'function',
    hasBrowse: typeof window.OctaveAssets?.browse === 'function',
  }));
  const lane = info.lane;
  const wrongLane = lane === 'wasm64' ? 'wasm32' : 'wasm64';

  check('API has installPackage and removed market catalog/browse',
    info.hasInstallPackage && !info.hasCatalog && !info.hasBrowse,
    JSON.stringify(info));
  check('no 4xx/5xx on boot (zero forge-catalog 404)', badHttp.length === 0, badHttp.join(', '));

  const runOct = async (expr) => {
    const sentinel = `__NP_${Math.random().toString(36).slice(2)}__`;
    const before = logs.length;
    const rc = await page.evaluate((code) => window.Module.eval_string(code),
      `${expr}; disp('${sentinel}');`);
    const t0 = Date.now();
    while (Date.now() - t0 < 20000) {
      if (logs.slice(before).some(l => l.includes(sentinel))) break;
      await new Promise(r => setTimeout(r, 80));
    }
    const out = logs.slice(before).join('\n');
    return { rc, out, err: await page.evaluate(() => window.Module.last_error_message?.() || '') };
  };

  // Check canonical_host_type and api_version match lane natively.
  const cfg = await runOct(
    "printf('HOST=%s API=%s\\n', __octave_config_info__('canonical_host_type'), __octave_config_info__('api_version'));"
  );
  check('canonical_host_type matches lane natively',
    cfg.rc === 0 && cfg.out.includes(`HOST=${lane}-unknown-emscripten API=api-v61`),
    cfg.out.replace(/\s+/g, ' ').trim());

  // 1) Pure .m Forge tarball install -> list -> load -> call -> uninstall.
  const pureRes = await page.evaluate(() => window.OctaveAssets.installPackage('test-pkgs/splines-1.3.5.tar.gz'));
  check('pure-.m installPackage(splines-1.3.5.tar.gz) ok',
    pureRes && pureRes.ok === true && pureRes.octCount === 0, JSON.stringify(pureRes));

  const pureVerify = await runOct(
    "pkgs = pkg('list'); assert(any(cellfun(@(p) strcmp(p.name, 'splines'), pkgs))); " +
    "pkg('load', 'splines'); pp = csape([0 1 2], [0 1 0]); assert(abs(ppval(pp, 1) - 1) < 1e-10); " +
    "disp('SPLINES_OK');"
  );
  check('pure-.m pkg list/load/csape ok',
    pureVerify.rc === 0 && pureVerify.out.includes('SPLINES_OK'),
    pureVerify.err || pureVerify.out.slice(-200));

  const pureUn = await runOct(
    "pkg('uninstall', 'splines'); pkgs = pkg('list'); " +
    "assert(!any(cellfun(@(p) strcmp(p.name, 'splines'), pkgs))); disp('SPLINES_UN_OK');"
  );
  check('pure-.m pkg uninstall ok',
    pureUn.rc === 0 && pureUn.out.includes('SPLINES_UN_OK'),
    pureUn.err || pureUn.out.slice(-200));

  // 2) Prebuilt arch-matched C++ .oct Forge tarball install -> load -> call -> uninstall.
  const binUrl = `test-pkgs/struct-1.0.18-${lane}-api-v61.tar.gz`;
  const binRes = await page.evaluate((u) => window.OctaveAssets.installPackage(u), binUrl);
  check(`binary .oct installPackage(${binUrl}) ok`,
    binRes && binRes.ok === true && binRes.octCount === 4 && binRes.arch === lane,
    JSON.stringify(binRes));

  const binVerify = await runOct(
    "pkgs = pkg('list'); assert(any(cellfun(@(p) strcmp(p.name, 'struct'), pkgs))); " +
    "pkg('load', 'struct'); s = cell2fields({10; 20}, {'a', 'b'}, 1, struct()); " +
    "assert(s.a == 10 && s.b == 20); " +
    "printf('STRUCT_WHICH=%s\\n', which('cell2fields')); disp('STRUCT_OK');"
  );
  check(`binary .oct (${lane}) pkg load + cell2fields ok`,
    binVerify.rc === 0 && binVerify.out.includes('STRUCT_OK') && binVerify.out.includes(`${lane}-unknown-emscripten-api-v61`),
    binVerify.err || binVerify.out.slice(-240));

  const binUn = await runOct(
    "pkg('uninstall', 'struct'); pkgs = pkg('list'); " +
    "assert(!any(cellfun(@(p) strcmp(p.name, 'struct'), pkgs))); disp('STRUCT_UN_OK');"
  );
  check('binary .oct pkg uninstall ok',
    binUn.rc === 0 && binUn.out.includes('STRUCT_UN_OK'),
    binUn.err || binUn.out.slice(-200));

  // 3) Negative test: wrong-arch .oct tarball MUST fail loudly with ARCH_MISMATCH.
  const badUrl = `test-pkgs/struct-1.0.18-${wrongLane}-api-v61.tar.gz`;
  const badRes = await page.evaluate(async (u) => {
    try {
      await window.OctaveAssets.installPackage(u);
      return { rejected: false };
    } catch (e) {
      return { rejected: true, code: e?.code || null, message: String(e?.message || e) };
    }
  }, badUrl);
  check(`wrong-arch (${wrongLane} -> ${lane}) rejected loudly with ARCH_MISMATCH`,
    badRes.rejected === true && badRes.code === 'ARCH_MISMATCH',
    JSON.stringify(badRes));

  // 4) Confirm no /tmp/webassets.json shadow ledger was created.
  const shadowExists = await page.evaluate(() => {
    try { return window.Module.FS.analyzePath('/tmp/webassets.json').exists; } catch { return false; }
  });
  check('no /tmp/webassets.json shadow DB created', !shadowExists);

  // 5) Confirm zero unexpected 4xx/5xx during entire session.
  check('zero 4xx/5xx across full pkg lifecycle', badHttp.length === 0, badHttp.join(', '));

  console.log(`=== accept-native-pkg (${lane}): ${pass} PASS / ${fail} FAIL ===`);
  if (fail > 0) process.exit(1);
} finally {
  await browser.close();
}
