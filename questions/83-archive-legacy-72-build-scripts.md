# 83 · P1 归档 `build/` 根目录 7.2.0 遗留构建脚本并修正旧路径

**Status:** ready-for-agent
**Settling:** 不存在 —— 本工单第一交付物：将 7.2.0 遗留构建脚本统一归档并清理 `build/recover*.sh`、`build/doctor.json` 与 `build/promote-webgl.sh` 中的过期路径

## 待清理项

1. **归档 7.2.0 遗留脚本**
   - 将 `build/` 根目录混放的 7.2.0 遗留构建脚本（`reconf*.sh`、`rebuild-pic-libs.sh`、`build_dldfcn.sh`、`build_oct.sh`、`build_pkg_oct.sh`、`forge-build.sh` 等）归入 `build/legacy-72/` 或按需清理，避免误执行破坏 11.3.0 挂载口径。
2. **合并/更新恢复脚本与过时路径**
   - 检查并合并/重写 `build/recover.sh` 与 `build/recover-113.sh` 的过期头注释（均已指向 `o113` 容器）。
   - 修复 [`build/doctor.json`](build/doctor.json) 注释中的旧路径 `build/lib/doctor.py` → `zreflect/doctor.py`。
   - 修复 [`build/promote-webgl.sh`](build/promote-webgl.sh) 中仍打印外部路径 `/mnt/hdd/octave-wasm-build/sweep.sh` 的提示。
