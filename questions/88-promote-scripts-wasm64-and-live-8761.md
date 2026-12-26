```json
{
  "status": "ready-for-agent",
  "settling": {
    "kind": "none",
    "first_deliverable": "promote-pages.sh、promote-w64-lane.sh、check-site-parity.sh 全部迁移至 wasm32/wasm64（site/wasm64/），在隔离站完成 PROBES=1 浏览器验收后晋升至 8761 并通过 check-boot/check-deploy-sha/check-site-parity --strict"
  }
}
```

# 88 · 晋升脚本迁移至 `site/wasm64/` 与 `8761` 投产验收

## 待办

1. **脚本单名化迁移**：更新 `build/promote-pages.sh`、`build/promote-w64-lane.sh`、`build/check-site-parity.sh`（及涉旧路径的 `build/promote-webgl.sh`），彻底移除 `base`/`w64` 旧部署路径，统一为 `wasm32`（根）与 `wasm64`（`site/wasm64/`）。
2. **投产前验收**：在隔离站跑完 `build/sweep.sh` 与 `PROBES=1` 全量浏览器验收，确认 `wasm32`（无 COI）与 `wasm64`（COI + `memory64`）均为零 4xx/5xx、零静默降级。
3. **受管辖晋升**：通过 `build/promote-*.sh` 晋升至 `http://127.0.0.1:8761/`，复核 `check-boot.sh`、`check-deploy-sha.sh` 与 `check-site-parity.sh --strict` 全绿。
