# Epic: 关卡配置数据

> **Layer**: Foundation
> **GDD**: 未设计 — run `/design-system 关卡配置数据` first
> **Architecture Module**: LevelConfig (Resource) — 当前为 Provisional 状态
> **Status**: Blocked — GDD 未设计，且无专属 ADR
> **Stories**: Not yet created — GDD must be Approved and ADR created before `/create-stories level-config`

## Overview

实现 `LevelConfig extends Resource`，持有每关的资源配额目标、颜色权重 Dictionary 和可选棋盘尺寸覆盖值，作为关卡数据的外部配置层（数据驱动，不硬编码）。LevelConfig 由 GameScene 加载并通过 `initialize()` 注入给 QuotaSystem（#11）、ShapeLibrary（#2）和 BoardState（#1）。当前架构文档对此模块标注为 "Provisional"，需 GDD 设计后精化接口规格，并补充专属 ADR（目前零 ADR 覆盖）。

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|-----------------|-------------|
| _无专属 ADR_ | LevelConfig 接口为 Provisional，待 GDD 设计后须创建 ADR | — |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| _待 GDD 设计后填入_ | — | — |

> ⚠️ **双重阻塞**：GDD 未设计 + 无专属 ADR。建议在 GDD Approved 后立即运行 `/architecture-decision` 补充 ADR，再创建 Story。关键待定接口：
> - `get_quota_targets() → Dictionary`（配额目标）
> - `get_color_weights() → Dictionary`（关卡颜色权重，传递给 ShapeLibrary）
> - `get_grid_size() → Vector2i`（可选，覆盖默认 8×8）

## Definition of Done

This epic is complete when:
- All stories are implemented, reviewed, and closed via `/story-done`
- All acceptance criteria from GDD（待设计后填入）are verified
- All Logic stories have passing test files in `tests/unit/level-config/`
- LevelConfig 可从 `.tres` 文件加载，5 关测试配置均可正确解析配额目标和颜色权重
- ShapeLibrary 的 `set_color_weights()` 接收 LevelConfig 数据后颜色分布符合预期

## Next Step

1. Run `/design-system 关卡配置数据` to author and approve the GDD
2. Run `/architecture-decision` to create a dedicated ADR for LevelConfig interface
3. Then run `/create-stories level-config`
