```json
{
  "status": "resolved",
  "settling": {
    "kind": "command",
    "steps": [
      {
        "argv": [
          "python3",
          ".githooks/check-whitelist.py"
        ]
      },
      {
        "argv": [
          "python3",
          "build/make-release.py",
          "--selftest"
        ]
      },
      {
        "argv": [
          "grep",
          "-q",
          "embed/oct_embed.h",
          "cabi/README.md"
        ]
      },
      {
        "argv": [
          "grep",
          "-q",
          "embed/oct_embed.h",
          "wasi/README.md"
        ]
      },
      {
        "argv": [
          "grep",
          "-q",
          "F77_CHAR_ARG_LEN_TYPE",
          "history/questions/62-full-rebuild-abi-divergence.md"
        ]
      }
    ],
    "on_zero": ".gitignore、.zcode/、.video_agent/ 与目录搬迁断链全部清理且自证全绿",
    "on_nonzero": "仍有残留断链或白名单漂移"
  }
}
```

# 81 · P0 清理 `.gitignore` 死规则、`.zcode`/`.video_agent` 残留与目录搬迁断链


## 待清理项

1. **`.gitignore` 死规则与重复规则**
   - 清理已不存在路径的白名单/忽略规则（如 `!CONTEXT.md`、`!.githooks/check_readme_sync.py`、`!build/113/var-to-let.mjs`、`!build/embed/*`、`!build/native/README.md`、`!build/wasi/README.md` 及冗余的 `build/{native,wasi}/{src,obj,out}/` 规则）。
   - 合并完全重复条目（`!.githooks/check-consistency.py`、`!upstream-patches/octave-wasm-quantstack/*`、`!test/fixtures/pyodide-sync/*`），更新过时的 `.scratch/open-questions/` 注释。
2. **`.zcode/` 与 `.video_agent/` 残留**
   - 清理 [`.zcode/config.json`](.zcode/config.json) 中指向不存在脚本（`inject-state.py`、`stop-refresh.py`）的失效 hook 配置。
   - 更新或清理过期 [`.zcodeignore`](.zcodeignore)（含 `!HANDOFF.md`、`!bridge/octplot.html`、`!.githooks/install.sh` 等失效条目），并移除未跟踪残留 `.video_agent/`。
3. **目录搬迁后的断链**
   - 修复 [`cabi/README.md`](cabi/README.md) 与 [`wasi/README.md`](wasi/README.md) 中残留的 `build/embed/oct_embed.h` 引用，改为 [`embed/oct_embed.h`](embed/oct_embed.h)。
   - 修复 [`build/make-release.py`](build/make-release.py) 中指向不存在脚本 `build/113/check-release-v4.py` 的死引用。
   - 修复 [`history/questions/62-full-rebuild-abi-divergence.md`](history/questions/62-full-rebuild-abi-divergence.md) 中 `Settling:` 仍指向 `questions/62-...` 的旧路径。

## Answer

- 已清理 `.gitignore` 中已退役路径（`!CONTEXT.md`、`!.githooks/check_readme_sync.py`、`!build/113/var-to-let.mjs`、`!build/native/README.md`、`!build/wasi/README.md` 与冗余 `build/{native,wasi}/{src,obj,out}/`）并合并重复规则（`!.githooks/check-consistency.py`、`!upstream-patches/octave-wasm-quantstack/*`、`!test/fixtures/pyodide-sync/*`），更新过时的 `.scratch/open-questions/` 注释。
- 已清理 `.zcode/config.json` 中指向不存在脚本的失效 hook 配置、更新 `.zcodeignore` 失效白名单并移除未跟踪的 `.video_agent/`。
- 已修复 `cabi/README.md`、`wasi/README.md`（`embed/oct_embed.h`）、`build/make-release.py`（指向 `../Static-Contract/site/dist/tools/check-release-v4.py`）与 `history/questions/62-full-rebuild-abi-divergence.md` 中的断链。
