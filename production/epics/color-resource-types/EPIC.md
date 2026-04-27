# Epic: 颜色/资源类型定义

> **Layer**: Foundation
> **GDD**: 未设计 — run `/design-system 颜色/资源类型定义` first
> **Architecture Module**: CellState.CellColor (枚举，嵌入 CellState 类内)
> **Status**: Blocked — GDD 未设计
> **Stories**: Not yet created — GDD must be Approved before `/create-stories color-resource-types`

## Overview

定义游戏颜色系统与资源类型的完整映射关系：`CellColor` 枚举（NONE/BLUE/RED/GOLD）及其对应资源产出（BLUE→燃料/fuel、RED→齿轮/gear、GOLD→矿石/ore）。此枚举已在 ADR-0001 和 GDD #1 中确定定义位置（`CellState` 类内部），本 Epic 的核心工作是通过 GDD 正式确认颜色→资源的映射规则、MVP 颜色集范围、以及各颜色的游戏含义与视觉标识约定，确保所有下游系统（资源生成 #9、HUD #15、颜色权重 ADR-0006）有统一权威来源。

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|-----------------|-------------|
| ADR-0001: BoardState as Resource | CellColor 枚举定义在 CellState 类内部，访问路径 CellState.CellColor.BLUE | LOW |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| TR-board-003 | CellColor 枚举定义在 CellState 类内部：enum CellColor { NONE=0, BLUE=1, RED=2, GOLD=3 } | ADR-0001 ✅ |
| _待 GDD 设计后补充颜色→资源映射 TR-ID_ | — | — |

> ⚠️ **Blocked**：GDD 未设计。本 Epic 实现范围可能极小（仅 1 个 Story：确认枚举值及颜色→资源映射表），但对下游所有资源系统有基础约束作用，需正式 GDD 背书。

## Definition of Done

This epic is complete when:
- All stories are implemented, reviewed, and closed via `/story-done`
- All acceptance criteria from GDD（待设计后填入）are verified
- `CellState.CellColor` 枚举值（NONE=0, BLUE=1, RED=2, GOLD=3）有对应单元测试验证枚举整数值不变
- 颜色→资源类型映射表有文档记录，所有下游系统引用此文档而非硬编码

## Next Step

1. Run `/design-system 颜色/资源类型定义` to author and approve the GDD
2. Then run `/create-stories color-resource-types`
