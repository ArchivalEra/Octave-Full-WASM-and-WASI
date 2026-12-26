# Domain Docs

How the engineering skills should consume this repo's domain documentation when exploring the codebase.

## Before exploring, read these

- **`STATE.md`** at the repo root (live status, `AUTO:FACTS` and `AUTO:GATES`).
- **`AGENTS.md`** and **`PRINCIPLES.md`** at the repo root (hard rules and architectural principles).
- **`docs/adr/`**: if present, read ADRs that touch the area you're about to work in.

> **本仓现状**（写成状态，别当承诺）：原 `CONTEXT.md` 与 `retractions.json` 已随 Einfacht Trust v2 升级退役；
> 活状态与数字索引在 `STATE.md` + `FACTS.json`，不变式在 `invariants.json`，
> 历史记录在 `history/`，`docs/adr/` 尚不存在（遇到缺席路径**静默跳过**）。

## File structure

Single-context repo:

```text
/
├── STATE.md
├── AGENTS.md
├── PRINCIPLES.md
├── FACTS.json
├── invariants.json
└── history/
```

**本仓 = 单上下文**（无 `CONTEXT-MAP.md` 或 `packages/*` 多包结构）。

## Use the repo's vocabulary

When your output names a domain concept (in an issue title, a refactor proposal, a hypothesis, a test name), use the canonical terms from `AGENTS.md`, `PRINCIPLES.md`, and `FACTS.json`:

> 本仓语言纪律：代码/DOM 名字不改；"闸门"这类多义词按具体职责具名（提交前检查 / 运行时能力门 / 保活闸门 / 三列一致性闸门）。

## 本仓的约束来源：`invariants.json`

`docs/adr/` 是"我们决定了 X"。`invariants.json` 是机器核对的硬约束，`zreflect/check_invariants.py` 会在违反时报错。
`history/` 是 append-only 的历史目录（不在活状态扫描范围内，里面的原文保留是对的）。
