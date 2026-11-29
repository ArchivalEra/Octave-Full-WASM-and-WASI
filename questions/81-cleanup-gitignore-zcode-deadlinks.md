# 81 · P0 清理 `.gitignore` 死规则、`.zcode`/`.video_agent` 残留与目录搬迁断链

**Status:** ready-for-agent
**Settling:** 不存在 —— 本工单第一交付物：清理 [`.gitignore`](.gitignore)、`.zcode/`、`.video_agent/` 并修复全部已确认断链，且 `python3 zreflect/registry.py --run commit` 全绿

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
