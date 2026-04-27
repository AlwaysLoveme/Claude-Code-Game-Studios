# Epic: 方块形状库

> **Layer**: Foundation
> **GDD**: 未设计 — run `/design-system 方块形状库` first
> **Architecture Module**: ShapeLibrary (Node)
> **Status**: Blocked — GDD 未设计
> **Stories**: Not yet created — GDD must be Approved before `/create-stories shape-library`

## Overview

实现 `ShapeLibrary extends Node`，持有所有可放置的 Polyomino 形状定义池及颜色权重配置表。向 BlockPlacementController 提供 `get_shapes(count: int) → Array[ShapeData]` 接口，向 LevelConfig 暴露 `set_color_weights(weights: Dictionary) → void` 接口以支持关卡级颜色策略配置。MVP 颜色池为 BLUE/RED（各 0.5 概率），GOLD 在 Vertical Slice 引入。`ShapeData` 数据结构为 `{ cells: Array[Vector2i], color: CellState.CellColor }`。

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|-----------------|-------------|
| ADR-0006: Shape Library & Color Weight Architecture | ShapeLibrary 实现为 Node，颜色权重以 int key Dictionary 存储（规避 .tres enum key 反序列化降级），通过 get_shapes()/set_color_weights() 接口对外 | LOW |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| TR-place-018 | MVP 颜色池限定为 BLUE/RED（各 0.5 概率）；GOLD 在 Vertical Slice 引入 | ADR-0006 ✅ |
| TR-place-004 | CANDIDATE_SLOT_COUNT=3 候选 Slot 管理（ShapeLibrary 提供形状） | ADR-0006 ✅（部分）|
| _待 GDD 设计后补充_ | — | — |

> ⚠️ **Blocked**：GDD 未设计。所有 Story 将处于 Blocked 状态，直到 `/design-system 方块形状库` 完成并 Approved，且 TR 注册表通过 `/architecture-review` 更新。

## Definition of Done

This epic is complete when:
- All stories are implemented, reviewed, and closed via `/story-done`
- All acceptance criteria from GDD（待设计后填入）are verified
- All Logic stories have passing test files in `tests/unit/shape-library/`
- `ShapeLibrary.get_shapes(3)` 返回 3 个合法 ShapeData，颜色分布符合当前权重配置
- `set_color_weights()` 可被 LevelConfig 调用，更新后 `get_shapes()` 反映新权重

## Next Step

1. Run `/design-system 方块形状库` to author and approve the GDD
2. Then run `/create-stories shape-library`
