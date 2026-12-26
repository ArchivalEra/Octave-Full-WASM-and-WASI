```json
{
  "status": "resolved",
  "settling": {
    "kind": "command",
    "steps": [
      {
        "argv": [
          "test",
          "-f",
          "build/assemble-site.sh"
        ]
      },
      {
        "argv": [
          "bash",
          "build/assemble-site.sh",
          "--selftest"
        ]
      },
      {
        "argv": [
          "python3",
          "build/113/check-lanes-single-source.py"
        ]
      }
    ],
    "on_zero": "已收敛为单一 assemble-site.sh 组装入口且双线单源检查全绿",
    "on_nonzero": "组装入口缺失或双线单源检查失败"
  }
}
```

# 88 · 删除晋升脚本与 `8761`/`8768` 多站仪式（2026-12-26）

维护者拍板直接全部砍掉旧“晋升（promote）”仪式税，不再维护 `bridge/` / `site/` / `/mnt/hdd/octave-wasm-build/site/` / `siteWebGL/` 多份重复站点：

- [x] **已删除 6 个脚本**：`build/promote-pages.sh`、`build/promote-w64-lane.sh`、`build/promote-webgl.sh`、`build/check-site-parity.sh`、`build/check-deploy-sha.sh`、`build/check-boot.sh`。
- [x] **已清理引用与闸门**：`.githooks/check-consistency.py`、`.gitignore`、`build/gates-selftest.sh`、`AGENTS.md`、`DEPLOY.md`、`dist/DEPLOY.md`、`build/113/prep-catalog-accept-site.sh`、`test/browser/{manifest.json,probe-caps.mjs,run.sh}`。
- [x] **单一站点口径**：直接从仓内 `site/`（配合 `release/products/{wasm32,wasm64}/`）用 `python3 build/serve-coi.py --dir site` 启动验证。
