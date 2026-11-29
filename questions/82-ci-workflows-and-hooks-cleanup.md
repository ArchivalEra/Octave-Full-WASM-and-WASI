# 82 · P0/P1 修复 CI workflow 重复步骤、相位错配与 pre-commit 钩子受管化

**Status:** ready-for-agent
**Settling:** 不存在 —— 本工单第一交付物：修复 `.github/workflows/{release,gates}.yml` 并将本地 pre-commit 专属检查纳入仓库受管脚本，消除重复渲染与死代码

## 待清理项

1. **CI workflow 修复**
   - 移除 [`.github/workflows/release.yml`](.github/workflows/release.yml) 中连续重复两次的 `上传 identity 分片` step。
   - 梳理 [`.github/workflows/gates.yml`](.github/workflows/gates.yml)：按 `commit` 与 `start-of-work` 相位拆分门禁调用（不再混跑），去掉不必要的 `git add -A`，并固定 `ruff` 版本。
2. **Pre-commit 钩子受管化与去重**
   - 将仅存在于本地 `.git/hooks/pre-commit.einfacht-prev` 的本仓专属检查抽入版本库受管脚本，确保新克隆运行 `reflect-local/hook.py --chain` 即可完整挂载。
   - 消除与 [`reflect-local/hook.py`](reflect-local/hook.py) 重复执行 `zreflect/facts.py --render-doc` 的冗余步骤。
3. **`.githooks/` 清理**
   - 清理 [`.githooks/update-readme.py`](.githooks/update-readme.py) 中的死代码 `return 0`，并将其 `--selftest` 纳入 [`build/gates-selftest.sh`](build/gates-selftest.sh)。
   - 清理 [`.githooks/check-consistency.py`](.githooks/check-consistency.py) 因 `CONTEXT.md` 已移除而永久跳过的术语证据行分支。
