# AGENTS.md · Octave-Full-Wasm

Operating rules and non-obvious failure deltas for agents working in this repo.
For live state, executable architectural principles, open tickets, and history,
read [`STATE.md`](STATE.md), [`PRINCIPLES.md`](PRINCIPLES.md),
[`questions/`](questions/), and [`history/`](history/). Do not duplicate their
contents here. If this file disagrees with a script, trust the script and fix
this file.

## Standing red lines

1. **Client-side only.** Octave always runs in browser wasm. Zero server-side
   code-execution endpoints, ever.
2. **No history rewriting.** No force-push, no deleting git objects, no
   `--no-verify`.
3. **Read-only course repo.** `/mnt/hdd/zcode-projects/GONGCHENGSHUXUE20260917`
   is strictly read-only. Coordinate cross-repo via T3 Code threads (legacy
   mailboxes are retired).
4. **One line, one name.** Only two product lines exist:
   - `wasm32` — single-thread wasm32, no COI required.
   - `wasm64` — multi-thread wasm64 + mimalloc, requires COI + threads, zero Rust FFI.
   Never reintroduce retired aliases (`threads`, `w64-base`,
   `IllegalPerformance`, `wasm64ip`, `wasm64std`, `w64-std`, `wasm32-final`,
   `master`, `product`, `base`, `w64`, `w64-threads`). Canonical source:
   [`build/lanes.json`](build/lanes.json). Artifacts are AGPL-3.0-or-later
   ([`docs/RUST-SORT-KERNEL-LICENSE.md`](docs/RUST-SORT-KERNEL-LICENSE.md)).
5. **Zero silent fallback.** Missing/invalid lane config, unknown or retired
   `?lane=`, failed asset fetches, or broken runtime preconditions must throw
   explicitly with context—never swallow exceptions or degrade silently.
6. **Never degrade `http://127.0.0.1:8761/`.** It serves the last
   browser-verified build. Experiments write only to isolated staging sites
   (`siteWebGL/` or `/mnt/hdd/octave-wasm-build/site-test-*/`); promote only
   through `build/promote-*.sh` after browser checks pass.
7. **Push requires maintainer approval.** Origin is split: fetch = HTTPS
   (silent read-only PAT), push = SSH alias `github-ArchivalEra` (FIDO2 phone
   MFA; never put `ssh://` in fetch URL). Do not push until the maintainer
   approves the change summary and review conclusion in chat.

```sh
# push recipe (proxy is mandatory; direct ports time out)
export https_proxy=http://127.0.0.1:2080 http_proxy=http://127.0.0.1:2080
git push ssh://git@github-ArchivalEra/ArchivalEra/Octave-Full-WASM-and-WASI.git master
```

## Repo map

| Path | Role |
|---|---|
| `/mnt/hdd/zcode-projects/Octave-Full-Wasm` | writable git repo |
| `/mnt/hdd/octave-wasm-build/` | staging/live sites, build logs (non-git) |
| `/mnt/hdd/crossbuild-tools/` | one-off toolchains, playwright browsers |
| docker container `o113` | Emscripten build environment for Octave 11.3.0 |
| `build/lanes.json`, `build/plugins.json` | single-source lane & plugin registries |
| `release/products/{wasm32,wasm64}/` | authoritative product artifacts (`site/wasm64/` symlinks here) |
| `bridge/` → `site/` | browser glue (sync edits to `site/` or run browser tests stale) |
| `test/browser/` | Playwright browser acceptance suites |

## Failure-delta gotchas

- **Container copy trap.** Scripts and `main.cc` inside `o113` are copies.
  After editing repo build scripts or `main.cc`, `docker cp` them into `o113`
  before running.
- **`relink.sh` required env.** Always pass the matching `LANE_TAG`, `OCT`,
  and `INST_TREE` env vars when running `relink.sh link wasm64` (or `wasm32`);
  check `relink.sh explain <lane>` (exact path lives in
  [`PRINCIPLES.md`](PRINCIPLES.md) under `single_name_per_line`) instead of
  guessing.
- **Browser `memory64` testing.** Older Chromium builds silently fall back
  from `wasm64` to `wasm32`. Verify `wasm64` on a Chromium build with default
  `memory64` support (confirm `octaveLaneState.lane === 'wasm64'`), never trust
  a green `wasm32` fallback.
- **Emscripten MEMFS `EEXIST`.** `octave.js` raises errno `20` on existing
  dirs/files (Linux uses `17`). Match both when guarding `mkdirp`/`symlink`.
- **`addpath` reads MEMFS, not HTTP.** Files must be written to MEMFS first.
  Never guess mount points—`build/assets-meta.json` is the source of truth.
- **Boot path discipline.** Never touch the interpreter before
  `Module.execute_interp()`, and never run probes or self-checks on the boot
  path. Always test `dlopen` on a fresh page (second call on the same page is
  unreliable).
- **HTTP caching.** Only `no-cache` + `ETag` is valid (`no-store` breaks
  caching; missing `ETag` forces full retransfers). Enforced by
  `build/serve-coi.py --selftest`.
- **Stage `release/products/wasm64/` with `site/wasm64/`.** `site/wasm64/*`
  are relative symlinks into `../../release/products/wasm64/`.
- **Never use `sleep`.** Run long jobs in the background instead.
- **Shell traps.** `pkill -f 'x'` matches itself (use `'x[y]'`); `rc=$?` after
  a pipe reads the last stage; `&&` before `&` backgrounds the whole chain;
  `grep -c` exits non-zero on zero matches.
- **Real browser required.** "It compiles" ≠ "it works". Any change touching
  runtime loading, GL, fonts, or assets requires real browser verification.
- **Suspect the instrument first.** A probe timeout shorter than the transfer
  turns a working build red. Trust artifacts (`sha256sum`, logs, probes), not
  impressions.

## Verify and promote

Executable lane/plugin/fallback checks are defined once in
[`PRINCIPLES.md`](PRINCIPLES.md); run repo selftests with:

```sh
sh build/gates-selftest.sh
python3 build/make-release.py --selftest
```

Promotion sequence (when shipping a verified build to `http://127.0.0.1:8761/`):

```sh
sh build/sweep.sh http://127.0.0.1:8768/          # staging green first
sh build/promote-pages.sh                         # or promote-webgl / promote-w64-lane
sh build/check-boot.sh http://127.0.0.1:8761/
sh build/check-deploy-sha.sh <site> <sha> <URL>
sh build/sweep.sh http://127.0.0.1:8761/          # plain, then PROBES=1
sh build/check-site-parity.sh --strict
```
