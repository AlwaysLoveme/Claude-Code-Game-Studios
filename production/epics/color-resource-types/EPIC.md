# Epic: 颜色/资源类型定义

> **Layer**: Foundation
> **GDD**: design/gdd/color-resource-definition.md（**Approved**，2026-04-27 修订）
> **Architecture Module**: ColorResourceDefinition (RefCounted) + CellState.CellColor（枚举，定义在 CellState 类内）
> **Status**: Ready
> **Stories**: Not yet created — run `/create-stories color-resource-types`
> **Manifest Version**: 2026-04-29
> **Engine Risk**: LOW

## Overview

实现 `ColorResourceDefinition extends RefCounted`，作为颜色 → 资源映射的权威服务层：把 `CellState.CellColor` 枚举值（NONE/BLUE/RED/GOLD）映射为 StringName 资源 key（`&"fuel"` / `&"gear"` / `&"ore"`），维护"当前阶段激活集"（Tutorial / MVP / VS）+ "关卡级覆盖集"（来自 #4 LevelConfig），并提供 `is_color_active()` / `resolve_resource()` / `set_stage()` / `set_level_active_colors()` / `clear_level_override()` 接口。本系统为下游所有资源系统（#9 颜色资源生成 / #15 HUD / #11 配额 / ADR-0006 颜色权重）提供统一权威映射，确保跨系统语义一致。

实现遵循 ADR-0008 RefCounted Service Pattern：依赖注入（不使用 Autoload），map 语句而非 Dictionary（编译期 exhaustiveness），StringName 资源 key（O(1) 指针比较）。

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|-----------------|-------------|
| ADR-0008: RefCounted Service Pattern | 无状态查询服务实现为 RefCounted；StringName 资源 key；match 语句映射；GameScene 唯一创建点 + initialize() 注入；关卡卸载必须 clear_level_override() | LOW |
| ADR-0001: BoardState as Resource（仅 CellColor 枚举定义位置）| CellColor 枚举定义在 CellState 类内部，访问路径 CellState.CellColor.BLUE | LOW |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| TR-color-001 | extends RefCounted + match 语句映射（编译期 exhaustiveness）| ADR-0008 ✅ |
| TR-color-002 | StringName 资源 key（&"fuel" / &"gear" / &"ore"）| ADR-0008 ✅ |
| TR-color-003 | resolve_resource() 不检查激活状态（职责分离）| ADR-0008 ✅ |
| TR-color-004 | 阶段默认激活集 + set_stage() 注入 | ADR-0008 ✅ |
| TR-color-005 | set_level_active_colors() / clear_level_override() | ADR-0008 ✅ |
| TR-color-006 | LevelLoader 关卡卸载必须调用 clear_level_override() | ADR-0008 ✅（跨系统契约）|
| TR-color-007 | set_stage_for_testing() GUT 隔离 | ADR-0008 ✅ |
| TR-color-008 | resolve_resource(NONE) Debug assert / Release push_error | ADR-0008 ✅ |
| TR-color-009 | 色彩层 / 资源层分离 | ADR-0008 ✅ |
| TR-color-010 | 中文显示名（燃料/齿轮/矿石）权威定义 | ADR-0008 ✅ |
| TR-board-003 | CellColor 枚举定义在 CellState 类内部 | ADR-0001 ✅ |

**总计**：11 条 TR 全部 ✅ ADR 覆盖。

## Definition of Done

This epic is complete when:
- All stories are implemented, reviewed, and closed via `/story-done`
- All acceptance criteria from `design/gdd/color-resource-definition.md` (AC 全集 22 条) are verified
- All Logic stories have passing test files in `tests/unit/color-resource-types/`
- `CellState.CellColor` 枚举值（NONE=0, BLUE=1, RED=2, GOLD=3）有单元测试验证整数值不变
- `ColorResourceDefinition.resolve_resource(BLUE) == &"fuel"`（指针比较验证 StringName literal 编译）
- `set_stage(Stage.MVP)` 后 `is_color_active(GOLD) == false`；`set_stage(Stage.VS)` 后 `is_color_active(GOLD) == true`
- `set_level_active_colors([BLUE])` 后即使 `_stage == MVP` `is_color_active(RED) == false`；`clear_level_override()` 恢复 MVP 行为
- Debug 构建 `resolve_resource(NONE)` 触发 assert；Release 构建返回 `&""` + push_error
- 测试隔离：每个测试 setup 调用 `set_stage_for_testing(Stage.MVP)` 后状态干净

## Next Step

Run `/create-stories color-resource-types` to break this epic into implementable stories.
