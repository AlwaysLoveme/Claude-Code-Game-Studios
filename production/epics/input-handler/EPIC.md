# Epic: 输入处理系统

> **Layer**: Foundation（依赖图无依赖；architecture.md 归入 Core Layer — 以 systems-index.md 为准）
> **GDD**: 未设计 — run `/design-system 输入处理系统` first
> **Architecture Module**: InputHandler (Node2D)
> **Status**: Blocked — GDD 未设计
> **Stories**: Not yet created — GDD must be Approved before `/create-stories input-handler`
> **Engine Risk**: ⚠️ HIGH — Godot 4.6 Dual-focus 系统须专项验证

## Overview

实现 `InputHandler extends Node2D`，封装所有原始触控事件（`InputEventScreenTouch` / `InputEventScreenDrag`），向 BlockPlacementController 发射语义化信号（`touch_drag_start` / `touch_drag_move` / `touch_drag_end`），并暴露 `screen_to_grid(screen_pos: Vector2) → Vector2i` 坐标映射接口（越界返回 `Vector2i(-1,-1)`）。仅追踪第一根手指（finger_id），第二根手指静默忽略。安全区边缘取消路径通过 `DisplayServer.get_display_safe_area()` 实现，须在目标设备验证返回值正确性。

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|-----------------|-------------|
| ADR-0004: Mobile Touch Input Architecture | 独立 InputHandler 模块封装触控事件，向 BlockPlacementController 发射语义信号，坐标映射与游戏逻辑完全分离 | **HIGH** — Godot 4.6 Dual-focus；DisplayServer.get_display_safe_area() 须设备验证 |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| TR-place-001 | screen_to_grid(screen_pos: Vector2) → Vector2i，越界返回 Vector2i(-1,-1) | ADR-0004 ✅ |
| TR-place-002 | 多点触控处理：仅追踪第一个 finger_id，第二根手指事件静默忽略 | ADR-0004 ✅ |
| TR-place-003 | 锚点格语义：手指屏幕坐标直接映射到棋盘格，形状其余格以锚点格为基准按固定偏移渲染 | ADR-0004 ✅ |
| TR-place-012 | GAME_OVER 状态下冻结全部输入，直到外部 reset 指令触发回 IDLE | ADR-0004 ✅ |
| TR-place-017 | 手指滑出 DisplayServer.get_display_safe_area() 外 CANCEL_EDGE_MARGIN dp 时主动触发拖拽取消 | ADR-0004 ✅ |
| _待 GDD 设计后补充_ | — | — |

> ⚠️ **Blocked**：GDD 未设计。所有 Story 将处于 Blocked 状态，直到 GDD Approved。
>
> ⚠️ **Engine Risk HIGH**：实现时须对照 `docs/engine-reference/godot/` 核验 Godot 4.6 Dual-focus API 行为。建议本 Epic 第一个 Story 为"在目标设备验证 DisplayServer.get_display_safe_area() 返回值"，验证通过后再实现后续逻辑。

## Definition of Done

This epic is complete when:
- All stories are implemented, reviewed, and closed via `/story-done`
- All acceptance criteria from GDD（待设计后填入）are verified
- All Logic stories have passing test files in `tests/unit/input-handler/`
- `screen_to_grid()` 在 375px 宽设备上坐标映射精度验证通过
- `DisplayServer.get_display_safe_area()` 在 iPhone SE / Pro Max 两端验证边界取消行为正确
- Godot 4.6 Dual-focus 行为验证：触控焦点与键盘焦点分离，游戏 UI 不被错误焦点打断

## Next Step

1. Run `/design-system 输入处理系统` to author and approve the GDD
2. Then run `/create-stories input-handler`
