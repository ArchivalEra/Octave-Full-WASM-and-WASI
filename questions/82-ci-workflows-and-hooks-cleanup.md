```json
{
  "status": "resolved",
  "settling": {
    "kind": "command",
    "steps": [
      {
        "argv": [
          "python3",
          ".githooks/update-readme.py",
          "--selftest"
        ]
      },
      {
        "argv": [
          "python3",
          ".githooks/check-consistency.py",
          "--selftest"
        ]
      },
      {
        "argv": [
          "grep",
          "-q",
          "_run_repo_checks",
          "reflect-local/hook.py"
        ]
      },
      {
        "argv": [
          "python3",
          "reflect-local/hook.py",
          "--selftest"
        ]
      }
    ],
    "on_zero": "CI workflow 与受密封 hook.py 内置本仓检查清理并自证通过",
    "on_nonzero": "仍有重复渲染或缺失受管钩子"
  }
}
```

# 82 · P0/P1 修复 CI workflow 重复步骤、相位错配与 pre-commit 钩子受管化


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

## Answer

- 已移除 `.github/workflows/release.yml` 中重复的 `上传 identity 分片` step。
- 已梳理 `.github/workflows/gates.yml`：按 `commit` 与 `start-of-work` 相位拆分门禁调用，移除多余 `git add -A`，并将 `ruff` 固定为 `ruff==0.17.3`。
- 已将本地 `.git/hooks/pre-commit.einfacht-prev` 中的本仓专属检查直接合入受 `SEAL.json` 保护的 `reflect-local/hook.py`（`_run_repo_checks`，fail-closed 校验子脚本存在性并附带 `--selftest` 用例，消除重复 `facts.py --render-doc`），并已重新执行 `hook.py --chain`。
- 已删除 `.githooks/update-readme.py` 死代码 `return 0` 并将其 `--selftest` 纳入 `build/gates-selftest.sh`；已移除 `.githooks/check-consistency.py` 中已退役的 `CONTEXT.md` 术语证据行分支。
