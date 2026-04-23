# ADR-0004: Mobile Touch Input Architecture (InputHandler Module)

## Status
Accepted

## Date
2026-04-22

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.6 |
| **Domain** | Input |
| **Knowledge Risk** | HIGH — Dual-focus system (4.6) 将鼠标/触控焦点与键盘焦点分离 |
| **References Consulted** | `docs/engine-reference/godot/modules/input.md`；`docs/engine-reference/godot/breaking-changes.md` |
| **Post-Cutoff APIs Used** | `DisplayServer.get_display_safe_area()` — 需在目标设备验证；Dual-focus 系统 (4.6) |
| **Verification Required** | 确认 `InputEventScreenTouch` / `InputEventScreenDrag` 在 Godot 4.6 Compatibility 渲染器下行为不变；确认 `DisplayServer.get_display_safe_area()` 在 iPhone SE 和 Android 目标设备返回正确 Rect2i；在 4.6 Dual-focus 模型下触控游戏不需要处理键盘焦点（`grab_focus()` 不影响触控焦点）|

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | ADR-0002（Signal Orchestration）— InputHandler 信号由 GameScene 连线到 BlockPlacementController |
| **Enables** | Epic: 输入处理系统 (#5) 实现；Epic: 方块放置与消除 (#6) 实现 |
| **Blocks** | #5 GDD 设计和实现；#6 BlockPlacementController 实现（依赖 InputHandler 信号）|
| **Ordering Note** | 本 ADR 在 #5 GDD 设计前必须 Accepted，作为 #5 GDD 的架构约束 |

## Context

### Problem Statement

游戏的核心操作是触控拖放：玩家从候选区拾取方块形状，拖拽到棋盘目标位置后松手放置。这是游戏唯一的输入模式，也是 GDD 列举为"主要手感挑战"的技术风险点。必须设计一套清晰的触控输入架构，涵盖：屏幕坐标到棋盘格坐标的映射、多点触控处理、屏幕边缘取消、GAME_OVER 状态下的输入冻结。

### Constraints

- 纯触控游戏，无键盘/手柄输入（CLAUDE.md technical-preferences.md）
- 最小触摸目标 44×44dp（移动端可访问性标准）
- iPhone SE（375px）至 Pro Max（430px）宽度范围适配
- Godot 4.6 Dual-focus 系统：触控焦点与键盘焦点分离（对纯触控游戏透明，但禁止意外调用 `grab_focus()`）
- 边缘取消须通过 `DisplayServer.get_display_safe_area()` API（#6 GDD EC5）

### Requirements

- `screen_to_grid(screen_pos) → Vector2i`：屏幕坐标映射到棋盘格，越界返回 `(-1,-1)`
- 仅追踪第一根手指（finger_id）；第二根手指静默忽略（#6 GDD EC4）
- 手指滑出安全区外 `CANCEL_EDGE_MARGIN` dp 时触发取消（#6 GDD EC5）
- GAME_OVER 状态下 BlockPlacementController 冻结输入（InputHandler 无感知，由 Controller 决定是否响应信号）
- 坐标映射与候选区 1.3× 缩放无关（#6 GDD R3.0）

## Decision

**InputHandler 作为独立的 `Node2D` 模块，封装所有触控原始事件，向 BlockPlacementController 发射语义化信号（touch_drag_start/move/end）。BlockPlacementController 负责决定何时忽略这些信号（如 GAME_OVER 状态）。**

### InputHandler 核心设计

```gdscript
class_name InputHandler extends Node2D

## 由 GameScene 注入（初始化时传入）
## board_rect: 棋盘视图在屏幕空间的 Rect2（用于坐标映射）
## grid_width / grid_height: 棋盘格数，由 GameScene 从 board_state.get_width/height() 读取后传入
##   GameScene 示例：input_handler.initialize(board_view.get_board_rect(),
##                       board_state.get_width(), board_state.get_height())
func initialize(board_rect: Rect2, grid_width: int, grid_height: int) -> void:
    _board_rect = board_rect
    _grid_width = grid_width
    _grid_height = grid_height
    _cell_size_x = board_rect.size.x / float(grid_width)   # 水平格尺寸（dp）
    _cell_size_y = board_rect.size.y / float(grid_height)  # 垂直格尺寸（dp）
    _safe_area = DisplayServer.get_display_safe_area()      # 缓存，避免每帧调用
    # 预计算取消边界（Rect2i → Rect2 转换一次，消除每帧 drag 事件的重复构造）
    _cancel_rect = Rect2(_safe_area).grow(-CANCEL_EDGE_MARGIN)

## 公开 API
func screen_to_grid(screen_pos: Vector2) -> Vector2i:
    if not _board_rect.has_point(screen_pos):
        return Vector2i(-1, -1)
    var local: Vector2 = screen_pos - _board_rect.position
    var col: int = int(local.x / _cell_size_x)
    var row: int = int(local.y / _cell_size_y)
    if col < 0 or col >= _grid_width: return Vector2i(-1, -1)
    if row < 0 or row >= _grid_height: return Vector2i(-1, -1)
    return Vector2i(row, col)

## 发射信号（语义化，非原始输入事件）
signal touch_drag_start(finger_id: int, grid_pos: Vector2i)
signal touch_drag_move(finger_id: int, grid_pos: Vector2i)
signal touch_drag_end(finger_id: int, grid_pos: Vector2i)
## touch_drag_end with grid_pos == (-1,-1) 表示取消（滑出边缘）

## 内部处理
## ⚠️ 使用 _unhandled_input（非 _input）：
##    候选区 Button 等 Control 节点消费的触控事件不会到达此处，
##    防止每次形状拾取动作同时触发 touch_drag_start(-1,-1) 信号。
func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventScreenTouch:
        _handle_touch(event)
    elif event is InputEventScreenDrag:
        _handle_drag(event)
```

### 坐标映射原理

```
屏幕空间 (screen_pos: Vector2)
    │ 减去 board_rect.position
    ▼
棋盘本地空间 (local: Vector2)
    │ 除以 cell_size（由 board_rect.size / grid_dimensions 计算）
    ▼
棋盘格坐标 (Vector2i(row, col))

注意：与候选区 1.3× 缩放无关。
      screen_to_grid 只处理棋盘区域，候选区有独立的触控检测。
```

### 屏幕边缘取消逻辑

```gdscript
const CANCEL_EDGE_MARGIN: float = 20.0  # dp（可调旋钮）

func _handle_drag(event: InputEventScreenDrag) -> void:
    if event.index != _tracked_finger_id: return  # 忽略第二根手指

    # 边缘检测：_cancel_rect 在 initialize() 中预计算，无每帧 Rect2i→Rect2 转换开销
    if not _cancel_rect.has_point(event.position):
        emit_signal("touch_drag_end", _tracked_finger_id, Vector2i(-1, -1))
        _tracked_finger_id = -1
        return

    var grid_pos: Vector2i = screen_to_grid(event.position)
    emit_signal("touch_drag_move", _tracked_finger_id, grid_pos)
```

### 多点触控处理

```gdscript
var _tracked_finger_id: int = -1  # -1 = 无追踪

func _handle_touch(event: InputEventScreenTouch) -> void:
    if event.pressed:
        if _tracked_finger_id == -1:  # 仅第一根手指
            _tracked_finger_id = event.index
            var grid_pos: Vector2i = screen_to_grid(event.position)
            emit_signal("touch_drag_start", event.index, grid_pos)
        # 第二根手指：静默忽略
    else:
        if event.index == _tracked_finger_id:
            var grid_pos: Vector2i = screen_to_grid(event.position)
            emit_signal("touch_drag_end", event.index, grid_pos)
            _tracked_finger_id = -1
```

### Godot 4.6 Dual-Focus 注意事项

```gdscript
# 纯触控游戏无需处理键盘焦点
# 禁止在触控响应逻辑中调用 grab_focus()
# Control 节点的 mouse_filter 应设为 MOUSE_FILTER_IGNORE（棋盘区域不拦截 Control 焦点事件）
# 候选区 Slot 按钮若使用 Button 节点，需验证在 4.6 Dual-focus 下触摸点击行为正常
#
# 重要：InputHandler 使用 _unhandled_input 而非 _input
# 候选区 Button 节点会消费触控点击；_unhandled_input 确保已被 UI 处理的事件不再到达 InputHandler
# 若使用 _input，每次从候选区拾取形状都会触发 touch_drag_start(finger_id, (-1,-1))
```

## Alternatives Considered

### Alternative 1: 直接在 BlockPlacementController 中处理 _input()

- **Description**: BlockPlacementController 自己实现 `_input(event)` 处理所有触控事件，不抽取 InputHandler
- **Pros**: 更简单，减少一个模块
- **Cons**: BlockPlacementController 职责膨胀（状态机 + 放置逻辑 + 输入处理）；`screen_to_grid` 耦合在游戏逻辑中；难以单独测试输入映射逻辑
- **Rejection Reason**: 单一职责违反；输入处理和游戏逻辑分离有利于 #5 GDD 独立设计

### Alternative 2: Godot Input Actions 系统

- **Description**: 将触控手势注册为 Godot Input Actions（`ui_touch_start` 等），通过 `Input.is_action_pressed()` 查询
- **Pros**: Godot 原生 Input Map 系统
- **Cons**: Input Actions 为离散事件设计（按键），不适合连续拖放位置追踪；无法直接传递坐标信息
- **Rejection Reason**: 触控拖放需要连续坐标流，不适合 Action-based 系统

### Alternative 3: 在 GameScene 中直接处理 _input()

- **Description**: GameScene 实现 `_unhandled_input()` 并直接调用 BlockPlacementController 方法
- **Pros**: 减少信号传递
- **Cons**: GameScene 已经承担编排职责；直接调用违反 ADR-0002 的信号通信规范
- **Rejection Reason**: 违反 ADR-0002 的信号模式约定

## Consequences

### Positive

- **可测试性**：`screen_to_grid()` 可独立单元测试（注入任意 board_rect 和 grid_size）
- **职责清晰**：InputHandler 只做坐标转换和信号发射；不关心游戏逻辑状态
- **GAME_OVER 冻结简化**：BlockPlacementController 在 GAME_OVER 状态下忽略收到的信号，InputHandler 无需知道游戏状态

### Negative

- **额外模块**：多一个 Node；GameScene 需要额外连线
- **board_rect 依赖**：InputHandler 需要在 BoardView 布局完成后才能初始化（须在 BoardView._ready() 后）

### Risks

- **风险**：board_rect 在布局前获取导致坐标错误
  **缓解**：GameScene._initialize_systems() 在 `_ready()` 末尾调用，所有子节点已完成布局
- **风险**：DisplayServer.get_display_safe_area() 在模拟器上返回错误值
  **缓解**：真机测试 AC9（iPhone SE + Android 目标设备），不依赖模拟器安全区值

## GDD Requirements Addressed

| GDD 系统 | 需求 ID | 需求 | 本 ADR 如何满足 |
|---------|--------|------|--------------|
| block-placement-elimination.md | TR-place-001 | screen_to_grid(screen_pos) → Vector2i，越界返 (-1,-1) | Key Interfaces 定义了完整方法签名 |
| block-placement-elimination.md | TR-place-002 | 仅追踪第一个 finger_id，忽略第二根手指 | 多点触控处理代码明确实现此逻辑 |
| block-placement-elimination.md | TR-place-003 | 锚点格语义：手指位置直接映射到棋盘格 | screen_to_grid 的坐标映射原理节说明 |
| block-placement-elimination.md | TR-place-012 | GAME_OVER 状态下冻结全部输入 | BlockPlacementController 在 GAME_OVER 状态忽略信号（InputHandler 无需变更）|
| block-placement-elimination.md | TR-place-017 | 滑出安全区外 CANCEL_EDGE_MARGIN dp 触发取消 | 边缘取消逻辑节完整实现 |

## Performance Implications

- **CPU**: `_unhandled_input()` 每帧触控事件约 1-2 次调用（已被 UI 消费的事件不计入）；`screen_to_grid` 计算 O(1)；DisplayServer.get_display_safe_area() 在 initialize() 中缓存，无每帧开销；`_cancel_rect` 在 initialize() 中预计算，_handle_drag 无 Rect2i→Rect2 转换开销
- **Memory**: InputHandler 节点内存可忽略
- **Load Time**: 无影响
- **Network**: 不适用

## Migration Plan

无现有代码，无迁移需求。本 ADR 在 #5 Input Processing GDD 设计前确立架构约束。

## Validation Criteria

1. **坐标映射测试**：`screen_to_grid()` 单元测试覆盖角落格（(0,0)、(7,7)）和越界坐标
2. **多点触控测试**：注入两个 touch_start 事件后，只有第一个 finger_id 触发 touch_drag_start 信号
3. **边缘取消测试**（AC9）：手机真机验证安全区边缘取消行为
4. **设备兼容测试**（AC11）：iPhone SE 375px 上最小触摸目标 ≥ 44×44dp

## Related Decisions

- [ADR-0002](adr-0002-signal-orchestration.md) — GameScene 连线 InputHandler 信号到 BlockPlacementController
- [docs/architecture/architecture.md](architecture.md) — Core Layer InputHandler 节，帧更新路径数据流
- design/gdd/block-placement-elimination.md — R3.0 锚点定义；EC4 多点触控；EC5 边缘取消；TR-place-001~003
