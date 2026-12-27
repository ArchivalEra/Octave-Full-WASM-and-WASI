# Octave-Full-Wasm

[English](README.md) · [中文](README.zh.md) · [Deutsch](README.de.md)

GNU Octave 11.3.0, stuffed into WebAssembly so it runs entirely on your own machine —
in a browser, on WASI, or embedded behind a tiny C ABI. No server ever executes your
code. If your eigenvalue computation melts a laptop fan, that is strictly between you
and your browser tab.

After three months of letting **Einfacht** audit every number we dared write in prose,
we stopped fighting it. This README is not a spec sheet and carries no live benchmarks,
file counts, or triumphant commit diaries. Think of it as an invitation: come in, kick
the tires, and grab the real facts from the carriers that actually stay honest.

## What's in the box

Five ways to run the same interpreter, each with exactly one name:

| Line | Where it runs | What it expects | Mood |
|---|---|---|---|
| `wasm32` | Any modern browser | No COI headers, single thread | Quiet, polite, works almost anywhere |
| `wasm64` | Modern browsers with `memory64` | COI headers + threads (`mimalloc`) | Likes more RAM and says so loudly if missing |
| `wasi32` | `wasmtime` / `node:wasi` | Standard WASI Preview 1 | Headless, no graphics, zero patience for `.oct` |
| `cabi` | Native host (`liboctave_embed`) | A C linker | Closest to desktop Octave |
| `nshm` | Rust hosts | `nsh-core` | Same engine, fewer segfault excuses |

No silent fallback between lines. If a host asks for something it cannot provide, it
complains out loud instead of pretending to succeed.

## Take it for a spin

Assemble the ephemeral web directory and serve it locally:

```sh
bash build/assemble-site.sh _site
python3 build/serve-coi.py --dir _site --port 8080          # wasm64 (COI enabled)
python3 build/serve-coi.py --dir _site --port 8081 --no-coi # wasm32 (no COI)
```

A plain `python3 -m http.server` will not send COI headers (or the `ETag` + `no-cache`
rules that save you from redownloading the whole interpreter on every refresh). For
`wasi32`, `cabi`, and `nshm`, wander into [`wasi32/`](wasi32/), [`cabi/`](cabi/), and
[`nshm/`](nshm/).

## Packages (yes, really)

We retired our homemade package market, shadow database, and in-browser compiler
experiments. Package management is just upstream GNU Octave `pkg`:

- Pure `.m` Octave Forge `.tar.gz` archives install straight through native `pkg`.
- C++ Forge packages on `wasm32` and `wasm64` use prebuilt `<pkg>-<ver>-<arch>-api-v61.tar.gz` archives (checked by `dylink.0` so the wrong arch gets rejected at the door).
- Static `wasi32` has no `dlopen` and politely refuses `.oct`, `.mex`, and `src/`.

Browser limitations still exist — no subprocesses, no shell, no JVM/Qt/PortAudio/Magick.
We document the edges rather than hiding them behind a loading spinner.

## Where the actual facts live

Go straight to the Einfacht carriers and repo registries; they are machine-checked,
unlike anyone's memory:

| File | Why you'd open it |
|---|---|
| [`STATE.md`](STATE.md) | Live rendered status from the ledger |
| [`FACTS.json`](FACTS.json) | Measured values, each paired with its replay command |
| [`PRINCIPLES.md`](PRINCIPLES.md) | Executable rules the repo refuses to bend |
| [`AGENTS.md`](AGENTS.md) | Operating contract if you (or an agent) plan to edit things |
| [`questions/`](questions/) | Open tickets and unfinished arguments |
| [`history/`](history/) | Append-only archive of how we got here |
| [`build/official-tests/four-line-comparison.json`](build/official-tests/four-line-comparison.json) | Latest official Octave test-suite comparison across lines |
| [`DEPLOY.md`](DEPLOY.md) · [`docs/embed-api.md`](docs/embed-api.md) | Hosting and embedding notes |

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

Per-file listing: `git ls-files` — this block is a summary so the README stays readable.
Re-run: `python3 .githooks/update-readme.py --check`
<!-- /AUTO -->

## License

AGPL-3.0-or-later for the build glue, browser host, and fork modifications. GNU Octave
itself is GPL-3.0-or-later; bundled numerical libraries keep their own licenses.
Because some bundled pieces are GPL-2.0-only, the combined work is distributed under
AGPL-3.0-or-later. See [`THIRD-PARTY-NOTICES.md`](THIRD-PARTY-NOTICES.md) for the full
roll call, and note that this repository is the corresponding source under AGPL-3.0 §13.
