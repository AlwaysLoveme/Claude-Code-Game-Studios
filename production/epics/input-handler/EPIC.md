# Epic: 输入处理系统

> **Layer**: Foundation（依赖图无依赖；architecture.md 归入 Core Layer — 以 systems-index.md 为准）
> **GDD**: design/gdd/input-handler.md（**Approved**，2026-04-28 第 2 次评审 8 Blocking 全修复 + 第 3 次精益复核）
> **Architecture Module**: InputHandler (Node2D)
> **Status**: Ready
> **Stories**: Not yet created — run `/create-stories input-handler`
> **Manifest Version**: 2026-04-29
> **Engine Risk**: ⚠️ HIGH — Godot 4.6 Dual-focus 系统须专项验证 + DisplayServer.get_display_safe_area() 设备验证

## Overview

实现 `InputHandler extends Node2D`，封装所有原始触控事件（`InputEventScreenTouch` / `InputEventScreenDrag`），向 BlockPlacementController 发射 4 个语义化信号（`touch_drag_start` / `touch_drag_move` / `touch_drag_end` / `touch_drag_interrupted`），并暴露 `screen_to_grid(screen_pos: Vector2) → Vector2i` 坐标映射接口（越界返回 `Vector2i(-1,-1)`）。仅追踪第一根手指（finger_id），第二根手指静默忽略（追踪手指松开时其他手指仍在屏幕则发射 `touch_drag_interrupted(&"multi_touch")`）。安全区边缘取消通过 `DisplayServer.get_display_safe_area()` 实现，**必须使用 `_get_safe_area_in_viewport_coords()` 进行 screen px → viewport logical px 转换**（DPI≥2 设备关键）。InputHandler 必须挂载于 GameScene 直接子节点（不在 CanvasLayer / SubViewport），使用 `_unhandled_input` 接收事件（候选区 Button 消费的事件不再到达）。

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|-----------------|-------------|
| ADR-0004: Mobile Touch Input Architecture | InputHandler 独立 Node2D 模块；`_unhandled_input` 而非 `_input`；3 参数 `initialize(board_rect, grid_width, grid_height)`；`_cancel_rect` 在 initialize 中预计算；DisplayServer.get_display_safe_area() 缓存 | **HIGH** — Godot 4.6 Dual-focus；DisplayServer.get_display_safe_area() 须设备验证 |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| TR-input-001 | 挂载于 GameScene 直接子节点 + _unhandled_input + initialize 末尾调用 | ADR-0004 ✅ |
| TR-input-002 | _is_initialized 状态机；可重复 initialize | ADR-0004 ✅ |
| TR-input-003 | 拖拽中重新 initialize：_pending_init_params 缓冲 | ADR-0004（部分）/ #5 GDD R2.6 ✅ |
| TR-input-004 | screen_to_grid → Vector2i(col, row)；越界 (-1,-1) | ADR-0004 ✅ |
| TR-input-005 | 边缘取消 _cancel_rect + touch_drag_end((-1,-1)) | ADR-0004 ✅ |
| TR-input-006 | _get_safe_area_in_viewport_coords()（screen px → viewport logical px）| #5 GDD F2 + control-manifest ✅ |
| TR-input-007 | 仅追踪第一根手指 + touch_drag_interrupted(&"multi_touch") | ADR-0004 ✅ |
| TR-input-008 | 4 信号定义（drag_start/move/end/interrupted）MVP 无 source_slot | ADR-0004 + #5 GDD R6 ✅ |
| TR-input-009 | 同帧 ScreenTouch+ScreenDrag：drag_start 先于 drag_move | #5 GDD R6.6 ✅ |
| TR-input-010 | 候选区 Slot mouse_filter = MOUSE_FILTER_IGNORE | ADR-0004 + #5 GDD R1.2 ✅ |
| TR-input-011 | CANCEL_EDGE_MARGIN_PX = 20 logical px（10-40 安全范围）| ADR-0004 + Tuning Knobs ✅ |
| TR-input-012 | _cancel_rect 最小尺寸保护（80 logical px 居中）| #5 GDD F2 ✅ |
| TR-place-001 | screen_to_grid 越界返 (-1,-1)（同 TR-input-004）| ADR-0004 ✅ |
| TR-place-002 | 仅追踪第一个 finger_id（同 TR-input-007）| ADR-0004 ✅ |
| TR-place-003 | 锚点格语义（与 1.3× 候选区缩放无关）| ADR-0004 ✅ |
| TR-place-012 | GAME_OVER 输入冻结（由 BlockPlacementController 状态守卫，InputHandler 无感知）| ADR-0004 ✅ |
| TR-place-017 | 安全区外 CANCEL_EDGE_MARGIN dp 触发取消 | ADR-0004 ✅ |

**总计**：12 条 TR-input + 5 条交叉 TR-place 全部 ✅ ADR + control-manifest 覆盖。

## Definition of Done

This epic is complete when:
- All stories are implemented, reviewed, and closed via `/story-done`
- All acceptance criteria from `design/gdd/input-handler.md` (AC-01~AC-19) are verified
- All Logic stories have passing test files in `tests/unit/input-handler/`
- `screen_to_grid()` 在 375px / 430px 宽度模拟器上坐标映射精度验证通过
- **真机验证**：iPhone SE / Pro Max + 中端 Android 验证 `DisplayServer.get_display_safe_area()` 返回值正确性
- **真机验证**：Godot 4.6 Dual-focus 行为 — 触控不调用 `grab_focus()`；Control 节点 mouse_filter 配置正确
- 多点触控：注入两个 touch_start 后只有第一个 finger_id 触发 touch_drag_start；追踪手指松开时其他手指仍在屏幕则发射 touch_drag_interrupted
- 拖拽中重新 initialize：参数存入 `_pending_init_params`，touch_drag_end 后应用，验证坐标无跳变

## Engine Risk Mitigation

⚠️ **HIGH Engine Risk** — 建议 Story 顺序：
1. **第一个 Story**：在 iPhone SE + 中端 Android 真机验证 `DisplayServer.get_display_safe_area()` 返回 Rect2i 正确（含安全区/刘海/Home 条）
2. **第二个 Story**：验证 Godot 4.6 Dual-focus 行为不影响触控游戏（无意外 `grab_focus()` 触发）
3. 验证通过后再实现核心逻辑 stories

## Next Step

Run `/create-stories input-handler` to break this epic into implementable stories.
