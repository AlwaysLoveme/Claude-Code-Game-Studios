# Epic: 方块候选区

> **Layer**: Core
> **GDD**: design/gdd/candidate-area.md（**Approved**，2026-04-29 — 5 次评审累计 32 Blocking 全部修复）
> **Architecture Module**: CandidateArea (Node) + 4 态状态机 + Deferred Supplement Pattern
> **Status**: Ready
> **Stories**: 7 created（2026-04-30）
> **Manifest Version**: 2026-04-29
> **Engine Risk**: LOW（call_deferred / Tween / Signal API 自 Godot 4.0 起稳定）

## Overview

实现《云海航路》候选区双路径补位机制：`CandidateArea extends Node` 管理 3 个可见形状槽位的生命周期。**R3 逐槽补位**：每次 `consume(slot_index)` 同步 emit `slot_consumed` + 通过 `call_deferred("_resolve_pending_supplements")` 把补位决定推迟到帧末。**R4 全量刷新**：监听 BlockPlacementController emit 的 `board_cleared` 信号 → `_on_board_cleared` 同步清空 `_pending_supplements` → 进入 REFRESHING 状态 → `get_shapes(3, 0.0)` 全量替换 → emit `candidate_area_refreshed`。

R3.5 同帧时序契约（与 #6 跨 GDD 同步）4 项：C1 `slot_consumed` 早于 `board_cleared` / C2 `board_cleared` 仅在 occupied_count==0 时 emit / C3 `_on_board_cleared` 必须**同步**清空 `_pending_supplements`（非 call_deferred）/ C4 `_resolve_pending_supplements` 仅 call_deferred 路径调用。R7 空池 fail-safe：`get_shapes` 返回 [] 时槽位保持 null + 状态机仍进入 READY（不死锁）。R8 拖拽视觉 4 阶段（DIMMED 80ms → drag → 放置/取消恢复 80ms）+ 形状幽灵 1.0× 跨 GDD 契约（#6 实现侧遵守）。

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|-----------------|-------------|
| ADR-0007: Candidate Area Architecture（Deferred Supplement Pattern）| CandidateArea Node + 4 态状态机 + call_deferred R3 / 同步清空 R4 / Tween.kill() / is_zero_approx 断言 / 测试钩子 | LOW |
| ADR-0002: Signal Orchestration（含 Signal Emission Ordering Contracts）| 候选区 connect block_ctrl.board_cleared；emit slot_consumed/candidate_area_refreshed/initialized；GameScene._wire_signals 编排；R3.5 C1/C2 契约由 #6 实现保证 | LOW |
| ADR-0006: Shape Library & Color Weight | 候选区调用 get_shapes(count, fill_rate)：R2/R3/R4 三场景 count ∈ {1, 3} | LOW |
| ADR-0001: BoardState as Resource | board_state 通过 @export 注入只读，调用 get_occupied_count / get_width / get_height 计算 fill_rate | LOW |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| TR-candidate-001 | CANDIDATE_SLOT_COUNT=3（registry 锁定）| ADR-0007 ✅（supersedes TR-place-004）|
| TR-candidate-002 | 初始填充 get_shapes(3, 0.0) → Slot[0..2] | ADR-0007 ✅ |
| TR-candidate-003 | consume() R3 步骤 1-5（call_deferred 推迟）| ADR-0007 ✅ |
| TR-candidate-004 | _pending_supplements: Dictionary[int, bool] 幂等性 | ADR-0007 ✅ |
| TR-candidate-005 | _get_fill_rate() 公式 | ADR-0007 ✅ |
| TR-candidate-006 | R3.5 C1-C4 时序契约 | ADR-0007 + ADR-0002 Signal Emission Ordering Contracts ✅ |
| TR-candidate-007 | R4 监听 board_cleared + is_zero_approx 断言 | ADR-0007 ✅ |
| TR-candidate-008 | R4 步骤 1 kill() R3 补位 Tween | ADR-0007 ✅ |
| TR-candidate-009 | _slots: Array[Variant] 含 null | ADR-0007 ✅ |
| TR-candidate-010 | 公开接口 get_shape_at / consume / reset 等 | ADR-0007 ✅ |
| TR-candidate-011 | 测试钩子 _get_*_for_test | ADR-0007 ✅ |
| TR-candidate-012 | R7 空池 fail-safe（不死锁）| ADR-0007 ✅ |
| TR-candidate-013 | R8 拖拽视觉 4 阶段 + 幽灵 1.0× 跨 GDD 契约 | ADR-0007（数据层）+ #7 GDD R8 + #6 GDD（实现侧）✅ |
| TR-candidate-014 | 状态机 4 态 + R7 不死锁约束 | ADR-0007 ✅ |
| TR-candidate-015 | 信号定义 + _exit_tree() 显式 disconnect | ADR-0007 ✅ |

**总计**：15 条 TR-candidate 全部 ✅ ADR 覆盖。

## Definition of Done

This epic is complete when:
- All stories are implemented, reviewed, and closed via `/story-done`
- All acceptance criteria from `design/gdd/candidate-area.md` (AC-01~AC-23) are verified
- All Logic stories have passing test files in `tests/unit/candidate-area/` 或 `tests/integration/candidate-area/`
- R3.5 C1-C4 契约：AC-23 信号顺序专项断言通过；AC-22 R4 步骤 1 Tween.kill() 验证
- R7 空池 fail-safe（AC-20）：mock ShapeLibrary 返回 [] 后状态机仍进入 READY，后续 consume 不崩溃
- E9 引用计数保护（AC-21）：测试代码持有 `var test_ref = candidate_area.get_shape_at(0)`，emit board_cleared 后断言 `is_instance_valid(test_ref) == true`
- AC-19 R8 拖拽视觉：Tween 终态 + 状态机断言（不采样中间帧 alpha）
- _exit_tree disconnect：AC-18 验证 queue_free 后 `block_ctrl.board_cleared.is_connected(...) == false`，无 Callable invalid 警告

## Cross-Epic Dependencies

| 上游 Epic | 依赖内容 | 状态 |
|----------|---------|------|
| board-state-management | BoardState.get_occupied_count / get_width / get_height 只读查询 | Ready（8 stories）|
| shape-library | ShapeLibrary.get_shapes(count, fill_rate) 接口 | Ready |
| block-placement-elimination | BlockPlacementController.board_cleared 信号 + consume() 调用源 | Ready（partial — TR-place-007 待 ADR-0010）|

## Stories

| # | Story | Type | Status | ADR | Depends on |
|---|-------|------|--------|-----|-----------|
| 001 | [数据层 + 4 态状态机基础](story-001-data-layer-state-machine.md) | Logic | Implemented | ADR-0007 | None（Foundation）|
| 002 | [R2 初始填充 + R7 空池 fail-safe](story-002-initial-fill-empty-pool-failsafe.md) | Logic | Implemented | ADR-0007 | 001 |
| 003 | [R3 逐槽补位 call_deferred 机制](story-003-r3-deferred-supplement.md) | Logic | Ready | ADR-0007 | 001, 002 |
| 004 | [R4 全量刷新 + Tween.kill()](story-004-r4-full-refresh.md) | Integration | Ready | ADR-0007 | 001, 002, 003 |
| 005 | [R3.5 同帧时序契约 + E9](story-005-r3-5-timing-contract.md) | Integration | Ready | ADR-0007 + ADR-0002 | 003, 004 |
| 006 | [_exit_tree + 测试钩子接口](story-006-exit-tree-test-hooks.md) | Integration | Ready | ADR-0007 | 001, 003, 004 |
| 007 | [R8 拖拽视觉 4 阶段](story-007-r8-drag-visual-4-stages.md) | Visual/Feel | Ready | ADR-0007 + #7 GDD R8 | 001-006 全部 |

**类型分布**：3 Logic + 3 Integration + 1 Visual/Feel
**AC 覆盖**：23 AC 全部映射到 stories
**TR 覆盖**：15 TR-candidate 全部映射到 stories

## Next Step

Run `/story-readiness production/epics/candidate-area/story-001-data-layer-state-machine.md` 验证 Story 001 实现就绪，然后 `/dev-story` 启动实现。

**建议实施顺序**（按依赖链 + 风险递增）：
1. **Story 001**（数据层基础）— 无跨系统依赖，最快完成
2. **Story 002**（R2 初始填充 + R7 fail-safe）— 引入 ShapeLibrary mock
3. **Story 003**（R3 call_deferred 机制）— 引入幂等性 + RNG 确定性测试
4. **Story 004**（R4 全量刷新 + Tween.kill()）— 引入 mock #6 BlockPlacementController
5. **Story 005**（R3.5 同帧时序集成）— 验证跨系统契约 C1-C4
6. **Story 006**（_exit_tree + 测试钩子）— 完成生产层接口
7. **Story 007**（R8 拖拽视觉）— 视觉层最后实现，依赖数据层稳定 + 跨 GDD 形状幽灵契约
