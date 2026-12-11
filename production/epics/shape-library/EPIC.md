# Epic: 方块形状库

> **Layer**: Foundation
> **GDD**: design/gdd/shape-library.md（**Approved**，2026-04-23）
> **Architecture Module**: ShapeLibrary (Node) + ShapeData (class_name)
> **Status**: Implemented（5/5 Stories 收官 2026-06-21；13 AC + 11 TR 全覆盖，39 测试 headless 全绿）
> **Stories**: 5 stories created (2026-05-29) — see Stories table below
> **Manifest Version**: 2026-04-29
> **Engine Risk**: LOW

## Overview

实现 `ShapeLibrary extends Node`，持有 10 种 Polyomino 形状定义池（格数分布 1/2/2/3/3/4/4/4/4/4）+ 颜色权重配置表。向消费方（候选区 #7 / BlockPlacementController #6）提供 `get_shapes(count: int, fill_rate: float = 0.0) → Array[ShapeData]` 接口；向 LevelLoader / ColorResourceDefinition 暴露 `set_color_weights(weights: Dictionary) → void` 接口。形状大小按 fill_rate 加权（smoothstep 公式驱动 large/medium/small 三桶），颜色独立加权抽取。MVP 颜色池 BLUE/RED（各 0.5），GOLD 在 VS 引入。`ShapeData` 数据结构为 `{ cells: Array[Vector2i], color: CellState.CellColor }`，每次 `get_shapes` 调用返回形状 cells 副本以防外部修改污染池。

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|-----------------|-------------|
| ADR-0006: Shape Library & Color Weight Architecture（含 2026-04-29 a/b in-place revisions）| ShapeLibrary 实现为 Node；颜色权重以无类型 Dictionary（int key）存储规避 .tres enum key 反序列化降级；`get_shapes(count, fill_rate)` 接口签名（fill_rate 钳制 + push_error）；smoothstep 公式驱动形状大小权重 | LOW |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| TR-shape-001 | 10 种 Polyomino + PackedVector2Array 内部存储 + Array[Vector2i] 返回 | ADR-0006 ✅ |
| TR-shape-002 | 无类型 Dictionary（key=int CellColor，value=float） | ADR-0006 ✅ |
| TR-shape-003 | get_shapes(count, fill_rate=0.0)；fill_rate 越界钳制 + push_error；count<0 返 [] | ADR-0006 ✅（含 2026-04-29 b 修订）|
| TR-shape-004 | 形状大小 smoothstep 权重（s(f)=f²(3-2f)；w_large/w_medium/w_small）| ADR-0006 ✅（含 2026-04-29 b 修订）|
| TR-shape-005 | fill_rate=0.0 时大形状 66.7%（鼓励快速铺满）| ADR-0006 ✅ |
| TR-shape-006 | 颜色独立抽取；权重表空或全非正数保留旧权重 + push_error | ADR-0006 ✅ |
| TR-shape-007 | 返回值副本保护（cells 新建数组）| ADR-0006 ✅ |
| TR-shape-008 | GOLD MVP 透传（拦截由关卡加载器负责）| ADR-0006 ✅ |
| TR-shape-009 | RNG 确定性 + set_rng_seed(seed) 测试接口 | ADR-0006 ✅ |
| TR-shape-010 | set_color_weights(weights: Dictionary) 归一化 | ADR-0006 ✅ |
| TR-place-018 | MVP 颜色池 BLUE/RED 各 0.5；GOLD VS 引入 | ADR-0006 ✅ |

**总计**：11 条 TR 全部 ✅ ADR 覆盖。

## Definition of Done

This epic is complete when:
- All stories are implemented, reviewed, and closed via `/story-done`
- All acceptance criteria from `design/gdd/shape-library.md` (AC-01~AC-13) are verified
- All Logic stories have passing test files in `tests/unit/shape-library/`
- `ShapeLibrary.get_shapes(3, 0.0)` 返回 3 个合法 ShapeData，颜色分布符合 BLUE/RED 各 0.5
- `set_color_weights({...})` 调用后 `get_shapes()` 反映新权重；空表保留旧权重 + push_error
- 固定 `set_rng_seed(seed)` 后两实例 `get_shapes(3)` 首次结果一致（RNG 确定性）
- fill_rate=0.9 时大形状权重 < 中/小形状权重（smoothstep 公式验证）

## Stories

| # | Story | Type | Status | ADR |
|---|-------|------|--------|-----|
| 001 | ShapeData 数据类型 | Logic | Implemented | ADR-0006 |
| 002 | ShapeLibrary 形状池初始化 + RNG 接口 | Logic | Implemented | ADR-0006 |
| 003 | get_shapes 核心 + 加权选色 + count 边界 + 副本保护 | Logic | Implemented | ADR-0006 |
| 004 | set_color_weights + 权重边界 + NONE 忽略 + GOLD 透传 | Logic | Implemented | ADR-0006 |
| 005 | fill_rate 形状大小 smoothstep 加权 + fill_rate 边界 | Logic | Implemented | ADR-0006 |

**依赖链**：001 → 002 → 003 → {004, 005 可并行}
**覆盖**：13/13 AC（AC-01~AC-13）+ 11/11 TR（TR-shape-001~010 + TR-place-018）

### ⚠️ 实现期需注意的 ADR/GDD 不一致（以 GDD 为权威）

1. **形状坐标**（Story 002）：ADR-0006 代码示例 ID 5/6/7 仅 3 格，GDD R2 表格为 4 格。AC-01 格数分布 `1/2/2/3/3/4/4/4/4/4` 要求 5 个 4 格形状 → 按 GDD R2 实现。
2. **形状大小分桶**（Story 005）：ADR-0006 line 172 注释分桶错误，GDD F1 R4.2 权威分桶为 `小=1格(ID0)/中=2-3格(ID1-4)/大=4格(ID5-9)` → 按 GDD F1 实现。

> 这两处建议在实现后回填修订 ADR-0006（minor in-place revision）以消除文档漂移。

## Next Step

Run `/story-readiness production/epics/shape-library/story-001-shape-data-type.md` → `/dev-story` 开始实现（按依赖链顺序）。
