// Run GNU Octave 11.3.0's official __run_test_suite__ inside real Chromium (wasm32 or wasm64).
// Usage:
//   sh test/browser/run.sh test/official/run-browser.mjs <URL> [all|matrix|subdir] [out.json]
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { chromium } from 'playwright-core';

function resolveChromiumExecutable() {
  const envPath = process.env.CHROMIUM_EXECUTABLE;
  if (envPath) {
    if (!fs.existsSync(envPath)) {
      throw new Error(`CHROMIUM_EXECUTABLE does not exist: ${envPath}`);
    }
    return envPath;
  }
  const candidates = [
    path.join(os.homedir(), '.cache/ms-playwright/chromium-1255/chrome-linux64/chrome'),
    path.join(os.homedir(), '.cache/ms-playwright/chromium-1255/chrome-linux/chrome'),
    '/usr/bin/chromium',
  ];
  for (const p of candidates) {
    if (fs.existsSync(p)) return p;
  }
  throw new Error('No memory64-capable Chromium executable found (set CHROMIUM_EXECUTABLE or install chromium-1255 / /usr/bin/chromium)');
}

const URL = process.argv[2] || 'http://127.0.0.1:8779/';
const FILTER = process.argv[3] || 'matrix';
const OUT_JSON = process.argv[4] || '';
const M_ROOT = '/usr/src/octave/m';

// Official GNU Octave 11.3.0 script categories (excluding browser-glue mounts under /usr/src/octave/m).
const OFFICIAL_CATS = [
  '+containers', '+matlab', '@ftp', 'audio', 'deprecated', 'elfun', 'general',
  'geometry', 'gui', 'help', 'image', 'io', 'java', 'legacy', 'linear-algebra',
  'miscellaneous', 'ode', 'optimization', 'path', 'pkg',
  'plot/appearance', 'plot/draw', 'plot/util',
  'polynomial', 'prefs', 'profiler', 'set', 'signal', 'sparse', 'specfun',
  'special-matrix', 'statistics', 'strings', 'testfun', 'time', 'web',
];

function parseSuiteOutput(fullConsole, fntestsLog) {
  const sumIdx = fullConsole.lastIndexOf('\nSummary:');
  const sumBlock = sumIdx >= 0 ? fullConsole.slice(sumIdx) : fullConsole;
  const mRes = fullConsole.match(/OFFICIAL_RESULT\s+lane=(\S+)\s+cat=(\S+)\s+pass=(\d+)\s+fail=(\d+)\s+xfail=(\d+)\s+xbug=(\d+)\s+skip=(\d+)\s+rts=(\d+)\s+reg=(\d+)/);
  const mPass = sumBlock.match(/^\s*PASS\s+(\d+)/m);
  const mFail = sumBlock.match(/^\s*FAIL\s+(\d+)/m);
  const mXf = sumBlock.match(/^\s*XFAIL\s+\(reported bug\)\s+(\d+)/m) || sumBlock.match(/^\s*XFAIL\s+(\d+)/m);
  const mSkip = sumBlock.match(/^\s*SKIP\s+\(missing feature\)\s+(\d+)/m);
  const mRts = sumBlock.match(/^\s*SKIP\s+\(run-time condition\)\s+(\d+)/m);
  const failingMap = new Map();
  const xfailBugMap = new Map();
  let curFile = '';
  for (const line of fntestsLog.split('\n')) {
    const fm = line.match(/^>>>>> processing (.+)$/);
    if (fm) { curFile = fm[1].trim(); continue; }
    if (line.startsWith('!!!!!') && curFile) {
      if (line.startsWith('!!!!! known bug:')) {
        xfailBugMap.set(curFile, (xfailBugMap.get(curFile) || 0) + 1);
      } else {
        failingMap.set(curFile, (failingMap.get(curFile) || 0) + 1);
      }
    }
  }
  return {
    matched_result: Boolean(mRes),
    pass: mPass ? Number(mPass[1]) : (mRes ? Number(mRes[3]) : 0),
    fail: mFail ? Number(mFail[1]) : (mRes ? Number(mRes[4]) : 0),
    xfail_bug: mXf ? Number(mXf[1]) : (mRes ? Number(mRes[6]) : 0),
    skipped_feature: mSkip ? Number(mSkip[1]) : (mRes ? Number(mRes[7]) : 0),
    skipped_runtime: mRts ? Number(mRts[1]) : (mRes ? Number(mRes[8]) : 0),
    failing_files: [...failingMap.entries()].map(([file, failures]) => ({ file, failures })),
    xfail_bug_files: [...xfailBugMap.entries()].map(([file, failures]) => ({ file, failures })),
  };
}

async function runCategory(browser, cat, timeoutMs) {
  const page = await browser.newPage();
  const logs = [];
  let pageCrashed = false;
  page.on('console', m => logs.push(m.text()));
  page.on('pageerror', e => logs.push('[pageerror] ' + e.message));
  page.on('crash', () => { pageCrashed = true; });
  const t0 = Date.now();
  try {
    await page.goto(URL, { waitUntil: 'domcontentloaded', timeout: 120000 });
    await page.waitForFunction(
      () => window.__octaveReady === true && window.Module && typeof window.Module.eval_string === 'function',
      null,
      { timeout: 120000 },
    );
    const lane = await page.evaluate(() => window.octaveLaneState?.lane || 'unknown');
    const coi = await page.evaluate(() => Boolean(window.crossOriginIsolated));
    const targetDir = cat === 'all' ? M_ROOT : `${M_ROOT}/${cat}`;
    const exists = await page.evaluate((d) => {
      try { return window.Module.FS.analyzePath(d).exists; } catch { return false; }
    }, targetDir);
    if (!exists) {
      return { category: cat, lane, coi, status: 'missing', duration_ms: Date.now() - t0, pass: 0, fail: 0, xfail_bug: 0, skipped_feature: 0, skipped_runtime: 0, failing_files: [], xfail_bug_files: [], error: `missing ${targetDir}` };
    }

    const sentinel = `__OFFICIAL_DONE_${Math.random().toString(36).slice(2)}__`;
    logs.length = 0;
    const code = `
      mkdir ('/tmp/official');
      cd ('/tmp/official');
      more off;
      try
        [dp, dn, dxf, dxb, dsk, drts, dreg] = __run_test_suite__ ({'${targetDir}'}, {});
        printf ('OFFICIAL_RESULT lane=%s cat=%s pass=%d fail=%d xfail=%d xbug=%d skip=%d rts=%d reg=%d\\n', '${lane}', '${cat}', dp, dn, dxf, dxb, dsk, drts, dreg);
      catch err
        printf ('OFFICIAL_ERROR: %s\\n', err.message);
      end_try_catch
      disp ('${sentinel}');
    `;
    const runStart = Date.now();
    let timedOut = false;
    const evalPromise = page.evaluate(async (c) => {
      if (typeof window.Module.eval_async === 'function') {
        await window.Module.eval_async(c);
      } else {
        window.Module.eval_string(c);
      }
    }, code).then(() => 'done', (e) => { throw e; });

    const waitSentinel = (async () => {
      while (Date.now() - runStart < timeoutMs) {
        if (pageCrashed || logs.some(l => l.includes(sentinel))) return 'sentinel';
        await new Promise(r => setTimeout(r, 150));
      }
      timedOut = true;
      return 'timeout';
    })();

    const raceRes = await Promise.race([evalPromise, waitSentinel]);
    if (raceRes === 'done' && !pageCrashed && !logs.some(l => l.includes(sentinel))) {
      const grace = Date.now();
      while (Date.now() - grace < 3000) {
        if (pageCrashed || logs.some(l => l.includes(sentinel))) break;
        await new Promise(r => setTimeout(r, 100));
      }
    }
    if (timedOut) {
      evalPromise.catch(() => {});
    }

    const fullConsole = logs.join('\n');
    const fntestsLog = (pageCrashed || timedOut) ? '' : await Promise.race([
      page.evaluate(() => {
        try { return window.Module.FS.readFile('/tmp/official/fntests.log', { encoding: 'utf8' }); }
        catch { return ''; }
      }).catch(() => ''),
      new Promise(r => setTimeout(() => r(''), 3000)),
    ]);
    const parsed = parseSuiteOutput(fullConsole, fntestsLog);
    const errLine = logs.find(l => l.includes('OFFICIAL_ERROR:')) || null;
    const finished = !timedOut && logs.some(l => l.includes(sentinel));
    const status = pageCrashed ? 'crashed' : (timedOut ? 'timeout' : (!finished ? 'incomplete' : (errLine ? 'error' : (parsed.fail > 0 ? 'fail' : 'pass'))));
    return {
      category: cat,
      lane,
      coi,
      status,
      duration_ms: Date.now() - runStart,
      pass: parsed.pass,
      fail: parsed.fail,
      xfail_bug: parsed.xfail_bug,
      skipped_feature: parsed.skipped_feature,
      skipped_runtime: parsed.skipped_runtime,
      failing_files: parsed.failing_files,
      xfail_bug_files: parsed.xfail_bug_files,
      error: pageCrashed ? 'page crashed' : (errLine || (timedOut ? `timeout after ${timeoutMs}ms` : (!finished ? 'missing sentinel' : null))),
    };
  } catch (e) {
    const msg = String(e && e.message ? e.message : e);
    return {
      category: cat,
      lane: 'unknown',
      coi: null,
      status: msg.includes('Target crashed') || pageCrashed ? 'crashed' : 'error',
      duration_ms: Date.now() - t0,
      pass: 0,
      fail: 0,
      xfail_bug: 0,
      skipped_feature: 0,
      skipped_runtime: 0,
      failing_files: [],
      xfail_bug_files: [],
      error: msg.split('\n')[0],
    };
  } finally {
    await Promise.race([
      page.close().catch(() => {}),
      new Promise(r => setTimeout(r, 2000)),
    ]);
  }
}

const cats = (FILTER === 'matrix' || FILTER === 'all') ? OFFICIAL_CATS : [FILTER];
const timeoutMs = Number(process.env.OFFICIAL_CAT_TIMEOUT_MS || 90000);
const executablePath = resolveChromiumExecutable();
const browser = await chromium.launch({
  executablePath,
  args: ['--no-proxy-server', '--no-sandbox', '--disable-dev-shm-usage'],
});

try {
  const results = [];
  for (const cat of cats) {
    const r = await runCategory(browser, cat, timeoutMs);
    results.push(r);
    console.log(`[${r.lane}] ${r.status.padEnd(7)} ${cat.padEnd(18)} pass=${String(r.pass).padStart(4)} fail=${String(r.fail).padStart(3)} skip=${String(r.skipped_feature + r.skipped_runtime).padStart(3)} ${r.duration_ms}ms${r.error ? ' :: ' + r.error : ''}`);
  }
  const totals = results.reduce((acc, r) => ({
    categories: acc.categories + 1,
    pass: acc.pass + r.pass,
    fail: acc.fail + r.fail,
    xfail_bug: acc.xfail_bug + r.xfail_bug,
    skipped_feature: acc.skipped_feature + r.skipped_feature,
    skipped_runtime: acc.skipped_runtime + r.skipped_runtime,
    crashed_categories: acc.crashed_categories + (r.status === 'crashed' ? 1 : 0),
    timeout_categories: acc.timeout_categories + (r.status === 'timeout' ? 1 : 0),
    error_categories: acc.error_categories + (r.status === 'error' ? 1 : 0),
  }), { categories: 0, pass: 0, fail: 0, xfail_bug: 0, skipped_feature: 0, skipped_runtime: 0, crashed_categories: 0, timeout_categories: 0, error_categories: 0 });
  const report = {
    url: URL,
    lane: results.find(r => r.lane !== 'unknown')?.lane || 'unknown',
    coi: results.find(r => r.coi !== null)?.coi ?? null,
    filter: FILTER,
    totals,
    results,
  };
  if (OUT_JSON) {
    fs.mkdirSync(path.dirname(path.resolve(OUT_JSON)), { recursive: true });
    fs.writeFileSync(OUT_JSON, JSON.stringify(report, null, 2) + '\n', 'utf8');
  }
  console.log('TOTALS:', JSON.stringify(totals));
} finally {
  await browser.close();
}
