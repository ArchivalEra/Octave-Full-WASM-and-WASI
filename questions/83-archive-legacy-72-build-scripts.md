```json
{
  "status": "resolved",
  "settling": {
    "kind": "command",
    "steps": [
      {
        "argv": [
          "test",
          "-d",
          "build/legacy-72"
        ]
      },
      {
        "argv": [
          "test",
          "-f",
          "build/legacy-72/reconf.sh"
        ]
      },
      {
        "argv": [
          "grep",
          "-q",
          "zreflect/doctor.py",
          "build/doctor.json"
        ]
      },
      {
        "argv": [
          "python3",
          "-c",
          "import sys; sys.exit(1 if '/mnt/hdd/octave-wasm-build/sweep.sh' in open('build/promote-webgl.sh', encoding='utf-8').read() else 0)"
        ]
      }
    ],
    "on_zero": "7.2.0 遗留构建脚本已归档且旧路径提示已修复",
    "on_nonzero": "仍有遗留脚本或旧路径未清"
  }
}
```

# 83 · P1 归档 `build/` 根目录 7.2.0 遗留构建脚本并修正旧路径


## 待清理项

1. **归档 7.2.0 遗留脚本**
   - 将 `build/` 根目录混放的 7.2.0 遗留构建脚本（`reconf*.sh`、`rebuild-pic-libs.sh`、`build_dldfcn.sh`、`build_oct.sh`、`build_pkg_oct.sh`、`forge-build.sh` 等）归入 `build/legacy-72/` 或按需清理，避免误执行破坏 11.3.0 挂载口径。
2. **合并/更新恢复脚本与过时路径**
   - 检查并合并/重写 `build/recover.sh` 与 `build/recover-113.sh` 的过期头注释（均已指向 `o113` 容器）。
   - 修复 [`build/doctor.json`](build/doctor.json) 注释中的旧路径 `build/lib/doctor.py` → `zreflect/doctor.py`。
   - 修复 [`build/promote-webgl.sh`](build/promote-webgl.sh) 中仍打印外部路径 `/mnt/hdd/octave-wasm-build/sweep.sh` 的提示。

## Answer

- 已将 `build/` 根目录 10 个 7.2.0 遗留构建脚本（`reconf*.sh`、`rebuild-pic-libs.sh`、`build_dldfcn.sh`、`build_oct.sh`、`build_pkg_oct.sh`、`forge-build.sh`）统一 `git mv` 归档至 `build/legacy-72/` 并同步更新 `.gitignore`。
- 已更新 `build/recover-113.sh` 过期头注释、`build/doctor.json` 旧路径提示（`zreflect/doctor.py`）以及 `build/promote-webgl.sh` 中外部 `sweep.sh` 路径提示（改为 `build/sweep.sh`）。
