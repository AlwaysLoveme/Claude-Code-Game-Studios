# 输入处理系统 (Input Processing)

> **Status**: Revised
> **Author**: User + Claude Agents
> **Last Updated**: 2026-04-28
> **Revision Notes**: 8 Blocking fixed（第 2 次评审）—— AC-14 参数顺序（B1）；AC-19 yield→await + 验证机制重设（B2）；AC-04b 右下角精确边界（B3）；DisplayServer 坐标系 screen px→viewport logical px + CANCEL_EDGE_MARGIN_PX 单位统一（B4+B5）；source_slot 从 touch_drag_start 移除，BlockPlacementController 自行做 Slot hit-test（B6）；touch_drag_interrupted 信号 + R4.6「完全松手」判定规则明确化（B7）；InputHandler 挂载位置明确为 GameScene 直接子节点（B8）。5 处过时引用清理（第 3 次精益复核）—— R7.1 _slot_rects→_pending_init_params；Interactions 表移除 set_candidate_slot_rect()；两处 source_slot 注释更正；E5 替换为 reset() 中途 _pending_init_params 清空边界场景
> **Implements Pillar**: 基础设施层（服务 Pillar 1 心流至上）

## Overview

输入处理系统是《云海航路》的唯一输入界面——玩家将手指放到屏幕上，触碰、拖拽、松开，所有的游戏决策都经由这个系统翻译成棋盘上的坐标和语义化事件。它封装 Godot 触控原始事件（`InputEventScreenTouch` / `InputEventScreenDrag`），执行屏幕坐标到棋盘格的映射（`screen_to_grid()`），并向 BlockPlacementController 发射结构化的触控信号（`touch_drag_start` / `touch_drag_move` / `touch_drag_end`）。

本系统不持有游戏逻辑状态，不判断放置是否合法，不决定是否消除——它只做三件事：（1）追踪手指；（2）把像素坐标变成棋盘格坐标；（3）把原始触控事件翻译成语义化信号。架构决策由 **ADR-0004: Mobile Touch Input Architecture** 管辖（InputHandler 作为独立 `Node2D` 模块，使用 `_unhandled_input`，GAME_OVER 冻结由 BlockPlacementController 负责）。

**与已 Approved 下游系统的接口契约（来自 #6 GDD）**
- `screen_to_grid(screen_pos: Vector2) → Vector2i` — 越界返回 `(-1, -1)`
- `touch_drag_start(finger_id: int, grid_pos: Vector2i)` — 信号（MVP：无 source_slot，BlockPlacementController 自行做 Slot hit-test）
- `touch_drag_move(finger_id: int, grid_pos: Vector2i)` — 信号
- `touch_drag_end(finger_id: int, grid_pos: Vector2i)` — `grid_pos == (-1,-1)` 表示取消
- `touch_drag_interrupted(reason: StringName)` — 信号，非正常操作被打断时发射（如多点触控，见 R6.7）

## Player Fantasy

**无形中的飞行感**

输入处理系统属于基础设施层——玩家不会注意到它，但他们会通过它感知一切。本系统的成功定义是"玩家从未意识到它的存在"：没有"没点上"的挫败，没有"游戏反应慢"的抱怨，不需要二次触摸来调整位置。

**核心情绪弧线**：
- **触碰**：手指落下的一瞬间，形状像被气流托起般轻盈离开候选区——不是瞬间消失，而是有一个 80ms 以内的尺度放大 + 微浮起的视觉确认
- **拖拽**：形状精准跟随手指，零延迟、零阻力，像飞行器被方向盘直接控制——玩家只决定"去向"，系统负责"到达"
- **悬停**：手指在棋盘上方停留时，目标网格微微发光——跑道迎接降落的隐喻，给玩家一个"就在这里"的确认感
- **着陆**：松开手指的瞬间，方块带着轻微重量感落入格子——有 100ms 内的过冲-安定动画，像飞行器在跑道上滑行两步后停稳

**锚定时刻**：从触碰到放置完成 < 400ms。整个过程像把手伸进温水——瞬间适应，永不突兀。

**与 Pillar 的对齐**：
- **Pillar 1（心流至上）**：触控到响应 ≤ 1 帧，无死区，无"是否注册了"的疑虑——这是心流的前提
- **Pillar 2（世界通过玩法呼吸）**：形状的飞行重量感和着陆感，让云海世界的物理感延伸到手指上
- **Pillar 3（每次落子都是决策）**：悬停预览让玩家看到落点确认——决策在悬停时做出，执行在松手时完成
- **Pillar 4（过关是一场仪式）**：每次放置产生的微反馈（视觉 + 触觉）是整个过关仪式的前奏音符

**参照手感**：*Block Blast* 的精确吸附 + *Alto's Odyssey* 的零延迟响应 + *Spiritfarer* 的温柔着陆感。

**注意**：悬停预览的视觉表现（网格发光、形状过冲动画）由 BlockPlacementController 和游戏主 HUD 实现，本系统只负责提供干净的位置信号（`touch_drag_move(grid_pos)`）。输入层与表现层的边界由 ADR-0004 确立。

## Detailed Design

### Core Rules

**R1 模块架构**
- R1.1 `InputHandler extends Node2D`，封装所有触控原始事件处理，向 BlockPlacementController 发射语义化信号
- R1.2 使用 `_unhandled_input(event: InputEvent)` 接收事件——候选区 Slot 必须设置 `mouse_filter = MOUSE_FILTER_IGNORE`，不消费任何触控事件，确保完整 touch-drag-release 流到达 InputHandler
- R1.3 不持有游戏逻辑状态，不判断放置合法性，不决定是否消除——只做触控追踪、坐标转换和信号发射
- R1.4 节点挂载于 **GameScene 的直接子节点**（不在 CanvasLayer / SubViewport 内），由 GameScene._initialize_systems() 在 `_ready()` 末尾调用 `initialize()`。挂载于 GameScene 直接子节点可保证 `_unhandled_input` 正常接收触控事件流（CanvasLayer / SubViewport 下的事件路由不同）
- R1.5 GAME_OVER 冻结由 BlockPlacementController 负责——InputHandler 始终发射信号，不感知游戏状态

**R2 初始化**
- R2.1 `initialize(board_rect: Rect2, grid_width: int, grid_height: int) → void`
  - `board_rect`：棋盘视图在屏幕空间的 Rect2 边界
  - `grid_width` / `grid_height`：棋盘格数，由 GameScene 从 BoardState.get_width()/get_height() 读取
- R2.2 计算并缓存：
  - `_board_rect = board_rect`
  - `_cell_size_x = board_rect.size.x / float(grid_width)`
  - `_cell_size_y = board_rect.size.y / float(grid_height)`
  - `_safe_area: Rect2 = _get_safe_area_in_viewport_coords()` —— 通过内部转换函数获取（见 F2 前注）
  - `_cancel_rect: Rect2 = _compute_cancel_rect(_safe_area, CANCEL_EDGE_MARGIN_PX)` —— 调用安全计算函数（见 F2）
  - `_is_initialized = true`
- R2.3 `initialize()` 可重复调用（棋盘尺寸变更/屏幕旋转时）
- R2.4 **候选区 Slot 区域**：InputHandler 不负责 Slot hit-test，不存储 Slot 矩形。Slot 来源判断由 BlockPlacementController 自行维护（设计决策：MVP 阶段减少 InputHandler 对 UI 布局的依赖）
- R2.5 初始化前 `_is_initialized = false`；所有触控事件在初始化前静默忽略
- R2.6 **拖拽中延迟初始化**：若 `_tracked_finger_id != -1`（TRACKING 状态/正在拖拽），`initialize()` 不立即生效——新参数存入 `_pending_init_params`，在 `touch_drag_end` 发射后自动应用。理由：拖拽中途切换棋盘尺寸会导致 `screen_to_grid()` 结果跳变，玩家手指下的网格坐标突然改变，产生视觉断裂

**R3 坐标映射（screen_to_grid）**
- R3.1 签名：`func screen_to_grid(screen_pos: Vector2) → Vector2i`
- R3.2 若 `_is_initialized == false` → 返回 `Vector2i(-1, -1)`
- R3.3 若 `screen_pos` 不在 `_board_rect` 内 → 返回 `Vector2i(-1, -1)`
- R3.4 计算本地坐标：`local = screen_pos - _board_rect.position`
- R3.5 `col = int(local.x / _cell_size_x)`, `row = int(local.y / _cell_size_y)`
- R3.6 若 `col < 0 or col >= _grid_width or row < 0 or row >= _grid_height` → 返回 `Vector2i(-1, -1)`
- R3.7 返回 `Vector2i(col, row)` —— `.x` 对应列（水平方向），`.y` 对应行（垂直方向），符合 Godot Vector2 惯例
- R3.8 与候选区 1.3× 缩放无关——`screen_to_grid` 只处理棋盘区域

**R4 多点触控处理**
- R4.1 仅追踪第一根手指（finger_id = event.index）；`_tracked_finger_id` 初始值 = -1
- R4.2 第一根手指按下（InputEventScreenTouch.pressed=true）：
  - 记录 `_tracked_finger_id = event.index`
  - 计算 `grid_pos = screen_to_grid(event.position)`
  - 发射 `touch_drag_start(finger_id, grid_pos)`
- R4.3 非追踪手指的触控：静默忽略（不记录 finger_id、不发射信号）
- R4.4 追踪手指松开（InputEventScreenTouch.pressed=false）：
  - 计算 `grid_pos = screen_to_grid(event.position)`
  - 发射 `touch_drag_end(finger_id, grid_pos)`
  - 重置 `_tracked_finger_id = -1`
- R4.5 第二根及以上手指落下：`_tracked_finger_id` 不为 -1 → 静默忽略
- R4.6 **追踪手指松开后其他手指仍在屏幕**：
  - 追踪手指（finger_id == `_tracked_finger_id`）的 ScreenTouch.pressed=false 到达时：
    1. 发射 `touch_drag_end(finger_id, grid_pos)`
    2. 发射 `touch_drag_interrupted(reason=&"multi_touch")`
    3. 重置 `_tracked_finger_id = -1`，系统回到 IDLE 状态
  - **"完全松手"判定**：系统以 `_tracked_finger_id` 重置为 -1（步骤 3）作为 IDLE 恢复标志，不设超时窗口。玩家需要主动发起新的 ScreenTouch.pressed=true（finger_id 任意，包括之前的非追踪手指）才能开始新拖拽
  - 其他仍在屏幕上的手指的后续 drag/release 事件按 R4.3/R4.5 静默忽略，直到玩家发起新的触控按下
  - **理由**：Block Blast 式游戏体验中，多指操作不是预期行为；`touch_drag_interrupted` 信号让消费方可以触发形状归位反馈，消除"游戏卡死"的感知

**R5 拖拽事件**
- R5.1 仅处理 `_tracked_finger_id` 对应的 `InputEventScreenDrag` 事件；`_tracked_finger_id == -1` 时所有 drag 静默忽略
- R5.2 边缘检测：若 `event.position` 不在 `_cancel_rect` 内（即手指靠近屏幕安全区边缘 margin 区域或已滑出安全区）→ 发射 `touch_drag_end(finger_id, Vector2i(-1, -1))`，重置 `_tracked_finger_id = -1`
- R5.3 正常拖拽：计算 `grid_pos = screen_to_grid(event.position)`，发射 `touch_drag_move(finger_id, grid_pos)`
- R5.4 `touch_drag_move` 的 grid_pos 可能为 `(-1,-1)`（手指在安全区内但在棋盘外）——消费方负责处理

**R6 信号定义**
- R6.1 `signal touch_drag_start(finger_id: int, grid_pos: Vector2i)`
- R6.2 `signal touch_drag_move(finger_id: int, grid_pos: Vector2i)`
- R6.3 `signal touch_drag_end(finger_id: int, grid_pos: Vector2i)`
- R6.4 `grid_pos == Vector2i(-1, -1)` 表示取消/越界
- R6.5 Slot 来源判断由 BlockPlacementController 负责（它持有 Slot 布局信息），InputHandler 不提供 source_slot 参数（参见 R2.4）
- R6.6 **信号发射顺序**：同帧内如果同时产生 `touch_drag_start` 和 `touch_drag_move`（手指按下瞬间即触发 drag 事件），`touch_drag_start` 必须先于 `touch_drag_move` 发射。GDScript 单线程顺序执行保证此顺序——`_unhandled_input` 中先处理 ScreenTouch（发射 start），后处理同帧的 ScreenDrag（发射 move）
- R6.7 `signal touch_drag_interrupted(reason: StringName)` — 追踪手指松开但操作被非正常打断时发射（在 `touch_drag_end` 之后、`_tracked_finger_id` 重置之后）。reason 取值：
  - `&"multi_touch"`：追踪手指松开时其他手指仍在屏幕（R4.6 场景）
  - （后续可扩展：`&"app_pause"` 等）
  - **消费方责任**：BlockPlacementController 订阅此信号后应在 1 帧内触发形状归位动画（弹回候选区），让玩家明白操作已被重置

**R7 状态管理**
- R7.1 `_enter_tree()` 时重置 `_tracked_finger_id = -1`、`_is_initialized = false`、清空 `_pending_init_params`
- R7.2 `_exit_tree()` 时重置全部状态，防止场景切换后残留
- R7.3 提供 `reset()` 方法供外部强制重置（如测试场景、游戏暂停恢复）

### States and Transitions

| 状态 | 描述 |
|------|------|
| IDLE | 无追踪手指，等待触控 |
| TRACKING | 已追踪手指，正在处理拖拽 |

| 当前状态 | 触发条件 | 目标状态 |
|----------|----------|----------|
| IDLE | ScreenTouch.pressed（第一根手指）| TRACKING |
| IDLE | ScreenTouch.pressed（非第一根手指）| IDLE（静默忽略）|
| IDLE | ScreenDrag（无追踪手指）| IDLE（静默忽略）|
| IDLE | ScreenTouch.released（无追踪手指）| IDLE（静默忽略）|
| TRACKING | 追踪手指的 ScreenDrag，position 不在 `_cancel_rect` 内 | IDLE（`touch_drag_end` 带 `(-1,-1)`）|
| TRACKING | 追踪手指的 ScreenDrag，position 在 `_cancel_rect` 内 | TRACKING（`touch_drag_move`）|
| TRACKING | 追踪手指的 ScreenTouch.released（屏幕上无其他手指）| IDLE（`touch_drag_end` 带 grid_pos）|
| TRACKING | 追踪手指的 ScreenTouch.released（屏幕上还有其他手指）| IDLE（先发射 `touch_drag_end`，再发射 `touch_drag_interrupted(&"multi_touch")`）|
| TRACKING | 非追踪手指的任何事件 | TRACKING（静默忽略）|
| TRACKING | 场景切换 / `reset()` 调用 | IDLE（状态重置，不发射信号）|

### Interactions with Other Systems

**上游依赖（本系统依赖的系统）**

| 系统 | 接口 | 数据方向 | GDD 状态 |
|------|------|---------|---------|
| GameScene | `initialize()` 调用方 | GameScene → InputHandler | 待设计 |
| DisplayServer | `get_display_safe_area()` | 引擎 API | 无 |

**下游输出（依赖本系统的系统）**

| 系统 | 消费接口 | GDD 状态 |
|------|---------|---------|
| 方块放置与消除（#6）| `touch_drag_start/move/end` 信号；`screen_to_grid()` | **已 Approved**（实现阶段对齐 `Vector2i(col, row)` 约定；signal 无 `source_slot` 参数）|
| 方块候选区（#7）（待设计）| Slot 区域需设置 `mouse_filter = MOUSE_FILTER_IGNORE` | 未设计 |

## Formulas

**F1 屏幕坐标到棋盘格映射**

```
col = floor((screen_pos.x - board_rect.x) / cell_size_x)
row = floor((screen_pos.y - board_rect.y) / cell_size_y)
```

**Variables:**
| Variable | Symbol | Type | Range | Description |
|----------|--------|------|-------|-------------|
| `screen_pos.x` | float | px | `[0, viewport_width)` | 手指屏幕 X 坐标 |
| `screen_pos.y` | float | px | `[0, viewport_height)` | 手指屏幕 Y 坐标 |
| `board_rect.x` | float | px | ≥ 0 | 棋盘左边缘屏幕 X |
| `board_rect.y` | float | px | ≥ 0 | 棋盘上边缘屏幕 Y |
| `cell_size_x` | float | px | `board_rect.w / grid_width` | 单格宽度 |
| `cell_size_y` | float | px | `board_rect.h / grid_height` | 单格高度 |

**Output Range:** `col ∈ [-1, grid_width-1]`, `row ∈ [-1, grid_height-1]`（越界时 -1）
**Example:** board_rect=(40,100), cell_size=40, screen_pos=(210,290) → col=floor(170/40)=4, row=floor(190/40)=4 → `Vector2i(4, 4)`

---

**F2 取消边界计算**

> ⚠️ **坐标系说明（重要）**：`DisplayServer.get_display_safe_area()` 返回的是**屏幕物理像素坐标**（screen pixels），而 `InputEventScreenTouch.position` / `InputEventScreenDrag.position` 是**视口逻辑坐标**（viewport logical pixels）。在 DPI=3 的设备（如 iPhone 14）上两者差 3×，若直接使用会导致 `cancel_rect.has_point()` 永远返回错误结果，边缘取消在真机上完全失效。
>
> 必须通过 `_get_safe_area_in_viewport_coords()` 进行坐标转换后再传入 F2。实现参考（GDScript）：
> ```
> func _get_safe_area_in_viewport_coords() → Rect2:
>     var screen_area: Rect2i = DisplayServer.get_display_safe_area()
>     var scale: float = get_viewport().get_screen_transform().get_scale().x
>     return Rect2(
>         screen_area.position.x / scale, screen_area.position.y / scale,
>         screen_area.size.x / scale,     screen_area.size.y / scale
>     )
> ```
> 转换后所有坐标均为视口逻辑像素，与 touch 事件坐标系一致。

> ⚠️ **单位说明**：F2 所有变量均使用**视口逻辑像素（logical px）**，与 touch 坐标系一致。`CANCEL_EDGE_MARGIN_PX` 旋钮以 logical px 为单位定义（不是 dp；在 iOS/Android 上 1 logical px ≈ 1 dp，换算关系由操作系统管理）。

```
# _compute_cancel_rect(safe_area: Rect2, edge_margin_px: float) → Rect2:
shrunk = safe_area.grow(-edge_margin_px)
min_w = 80.0   # logical px, 最小有效宽度
min_h = 80.0   # logical px, 最小有效高度
if shrunk.size.x < min_w:
    shrunk.position.x = safe_area.position.x + (safe_area.size.x - min_w) / 2
    shrunk.size.x = min_w
if shrunk.size.y < min_h:
    shrunk.position.y = safe_area.position.y + (safe_area.size.y - min_h) / 2
    shrunk.size.y = min_h
return shrunk
```

| Variable | Symbol | Type | Range | Description |
|----------|--------|------|-------|-------------|
| `safe_area` | Rect2 | logical px | 视口坐标系 | `_get_safe_area_in_viewport_coords()` 返回值（已从 screen px 转换） |
| `CANCEL_EDGE_MARGIN_PX` | float | logical px | 10–40 | 默认 20（Tuning Knobs）|
| `cancel_rect` | Rect2 | logical px | safe_area 的内缩版本 | 手指在此矩形内视为正常拖拽，在此外触发取消 |
| `min_w / min_h` | float | logical px | 80（常量）| 取消矩形的最小宽高——防止 `grow(-N)` 在窄屏上产生负尺寸 |

**行为说明：** `grow(-N)` 使矩形四边各向内收缩 N logical px。手指在收缩后的矩形内 → 正常拖拽；在矩形外但在安全区内（margin 环带）或安全区外 → 触发取消。

**窄屏保护：** 当 safe_area 的宽度/高度 < `2 × CANCEL_EDGE_MARGIN_PX + min_size` 时（如 iPhone SE 逻辑分辨率 375×667、margin=20），`grow(-N)` 会导致负尺寸。此时使用 `min_w/min_h` 作为保底值，将取消矩形居中放置在安全区中心。

**Example 1（正常屏幕，logical px）:** safe_area=Rect2(0,44,390,750), CANCEL_EDGE_MARGIN_PX=20 → shrunk=Rect2(20,64,350,710) → 尺寸 > min_w/min_h → 直接返回 Rect2(20,64,350,710)

**Example 2（iPhone SE，logical px）:** safe_area=Rect2(0,44,375,667), CANCEL_EDGE_MARGIN_PX=20 → shrunk=Rect2(20,64,335,627) → 尺寸仍 > min_w/min_h → 返回 Rect2(20,64,335,627)

**Example 3（极端窄屏/横屏异常，logical px）:** safe_area=Rect2(0,0,50,50), CANCEL_EDGE_MARGIN_PX=20 → shrunk=Rect2(20,20,10,10) → 宽/高 < min_w=80 → 居中裁剪为 Rect2(-15,-15,80,80)（部分溢出安全区，但 `has_point()` 仍能正确判定）

---

**F3 触控事件频率上限（工程参考）**

```
E_drag_max = 60 帧 × 最大拖拽时长 2s = ~120 次 _unhandled_input 调用/次放置
E_drag_typical = 30 帧 × 0.5s = ~15 次调用/次放置
```

每次调用只做一次 Rect2.has_point() 判断 + 一次 Vector2 运算 + 一次信号发射，O(1) 复杂度，无性能风险。

## Edge Cases

- **E1 初始化前收到触控事件**：`_is_initialized == false` 时，`_unhandled_input` 静默忽略所有事件；不发射信号，不记录错误。理由：`_unhandled_input` 可能在 `initialize()` 之前被 Godot 调用（节点进入树但 GameScene 尚未初始化系统）。

- **E2 手指滑出棋盘但在安全区内**：`screen_to_grid()` 返回 `(-1,-1)`，`touch_drag_move` 正常发射带 `(-1,-1)`——消费方据此隐藏形状预览或显示越界指示。理由：玩家可能暂时把手移出棋盘区域，不应立即取消拖拽。

- **E3 单根手指松开后又立即按下**：`touch_drag_end` 发射 → `_tracked_finger_id = -1` → 新手指按下 → `touch_drag_start` 发射。两次事件之间有完整的 IDLE 状态窗口，无需去抖。

- **E4 `initialize()` 重复调用且参数不同**：棋盘尺寸从 8×8 改为 10×12 →
  - 如果当前 IDLE（`_tracked_finger_id == -1`）→ `_cell_size_x/y` 和 `_cancel_rect` 立即重新计算
  - 如果当前 TRACKING（正在拖拽）→ 新参数存入 `_pending_init_params`，在 `touch_drag_end` 发射后自动应用。理由：拖拽中切换棋盘尺寸会导致 `screen_to_grid()` 结果跳变

- **E5 拖拽中调用 `reset()`**：若 `_pending_init_params` 已有待应用的参数（E4 场景，拖拽中重新初始化），调用 `reset()` 时直接清空 `_pending_init_params`，不发射任何信号（见 R7.3）。外部需在 `reset()` 后重新调用 `initialize()`。

- **E6 屏幕旋转时触控正在进行中**：屏幕旋转触发 `_safe_area` 变更，但正在 TRACKING 中的手指继续追踪，使用旧的 `_cancel_rect`。松手后、下次拖拽时使用新旋转后的安全区值。理由：旋转中断是罕见的，保持追踪状态不中断比立即重新计算更重要。

- **E7 `DisplayServer.get_display_safe_area()` 返回空矩形**：在某些模拟器或异常环境下可能返回 `Rect2i(0,0,0,0)` → `grow(-N)` 后尺寸为负 → F2 的 `min_w/min_h` 保护触发 → `cancel_rect` 变为以 (0,0) 为中心的 80×80 矩形。不崩溃，功能受限但可用

- **E8 快速连续多点触控**：第一根手指按下 → 松开 → 第二根手指在 1 帧内按下。`_tracked_finger_id` 重置和重新赋值之间无竞态条件（GDScript 单线程执行）。

## Dependencies

**上游依赖（本系统依赖的系统）**

| 系统 | 依赖内容 | 依赖类型 | GDD 状态 |
|------|---------|---------|---------|
| 无（Foundation 层）| — | — | 本系统不依赖其他游戏系统 |

**引擎依赖**

| 引擎 API | 用途 | 版本约束 |
|----------|------|---------|
| `DisplayServer.get_display_safe_area()` | 取消边界计算 | Godot 4.6（需在目标设备验证）|
| `InputEventScreenTouch` | 触控按下/松开事件 | Godot 4.x（稳定 API）|
| `InputEventScreenDrag` | 拖拽位置流 | Godot 4.x（稳定 API）|

**下游被依赖（依赖本系统的系统）**

| 系统 | 消费内容 | GDD 状态 |
|------|---------|---------|
| 方块放置与消除（#6）| `touch_drag_start`/`move`/`end` 信号；`screen_to_grid()` 接口 | **已 Approved**（实现阶段对齐 `Vector2i(col, row)` 约定；signal 无 `source_slot` 参数，需同步移除）|
| 方块候选区（#7）| Slot 区域需设置 `mouse_filter = MOUSE_FILTER_IGNORE` | 未设计 |
| 游戏主 HUD（#15）| 依赖输入流做 UI 响应（待确认）| 未设计 |

**信号消费时序契约（Pillar 1 保证）**

> ⚠️ **实现要求**：以下约定是 Pillar 1「触控到响应 ≤ 1 帧」的结构性前提，消费方必须遵守：
> - BlockPlacementController 对 `touch_drag_start` / `touch_drag_move` 的**视觉响应**必须通过**同步信号连接**处理（不使用 `CONNECT_DEFERRED`），且在 `_process()` 或同帧调用链中完成初步视觉状态变更
> - `touch_drag_interrupted` 的**形状归位动画触发**必须在收到信号后 1 帧内发起
> - 信号处理函数的 CPU 成本建议 < 1ms（避免在每次 drag 事件中执行 BoardState 全量查询）
> - 违反以上任一约定将导致 80ms Player Fantasy 目标无法达成，且在 Editor 模拟器中不易察觉（须真机验证）

**双向一致性检查**
- #6 GDD 中定义的 `screen_to_grid()` 契约与本 GDD R3 一致
- #6 GDD 中的 `touch_drag_start` 信号消费方需同步移除 `source_slot` 参数，改为自行维护 Slot hit-test（参见 R2.4 / R6.5）

## Tuning Knobs

| 调节旋钮 | 默认值 | 安全范围 | 影响哪个游戏体验 |
|---------|-------|---------|--------------|
| `CANCEL_EDGE_MARGIN_PX` | 20（logical px）| 10–40 logical px | 取消触发的敏感度；越小越需要滑出更远才取消（不易误取消但可能滑到屏幕外）；越大越靠近边缘就取消（防误触但增加取消频率）。**单位为视口逻辑像素，与 touch 坐标系一致，传入 F2 之前无需额外换算。** |
| 候选区形状缩放系数 | 1.3× | 1.1–1.6× | 候选区形状相对网格的放大倍率；影响触控精确感和可见性（iPhone SE 上最小触摸目标 ≥ 44 logical px）|
| **`min_cancel_rect_size`** | 80（logical px）| 60–120 logical px | 取消矩形最小宽高（F2）；防止窄屏上 `grow(-N)` 产生负尺寸；过小导致边缘误取消，过大则取消区域覆盖有效输入范围 |

**与 #6 GDD 的旋钮关系**：
- `CANCEL_EDGE_MARGIN_PX` 以本 GDD 为权威定义（#6 GDD 中同名旋钮是引用）
- `DRAG_SNAP_THRESHOLD`（吸附距离）、`DRAG_GHOST_VALID_ALPHA`（合法预览透明度）、`DRAG_GHOST_INVALID_ALPHA`（非法预览透明度）定义在 #6 GDD 中——本系统不处理视觉层面的吸附和透明度，这些由 BlockPlacementController 消费 `touch_drag_move` 信号后自行实现

## Acceptance Criteria

> **测试类型说明**：`[L]` = 逻辑类，可 GUT 自动化；`[手工]` = 需在真机/模拟器上手动验证；`[混合]` = 逻辑层可自动化，设备层需手工。

| # | 前置条件 | 测试场景 | 通过条件 | 类型 | 优先级 |
|---|---------|---------|---------|------|-------|
| AC-01 | InputHandler 已 `initialize(board_rect=Rect2(40,100,320,320), grid_width=8, grid_height=8)` | 调用 `screen_to_grid(Vector2(210,290))` | 返回 `Vector2i(4, 4)`（col=4, row=4）| [L] | P0 |
| AC-02 | InputHandler 已初始化（8×8 棋盘，board_rect=Rect2(40,100,320,320)）| 调用 `screen_to_grid(Vector2(0, 0))`（棋盘左上角外）| 返回 `Vector2i(-1, -1)`（越界）| [L] | P0 |
| AC-03 | InputHandler 已初始化（8×8 棋盘）| 调用 `screen_to_grid(Vector2(40, 100))`（棋盘左上角精确点）| 返回 `Vector2i(0, 0)` | [L] | P0 |
| AC-04 | InputHandler 已初始化（8×8 棋盘，board_rect=Rect2(40,100,320,320)）| 调用 `screen_to_grid(Vector2(359, 419))`（棋盘内最右下格中心附近，距右下角边界 1px）| 返回 `Vector2i(7, 7)` | [L] | P0 |
| AC-04b | InputHandler 已初始化（8×8 棋盘，board_rect=Rect2(40,100,320,320)）| 调用 `screen_to_grid(Vector2(360, 420))`（`board_rect.end` 精确点，即 Rect2 右下角边界）| 返回 `Vector2i(-1, -1)`（越界；Godot 4 `Rect2.has_point()` 对右/下边排他）| [L] | P0 |
| AC-05 | InputHandler 节点进入场景树但 `initialize()` 未调用 | 注入 `InputEventScreenTouch.pressed=true` 事件 | `_is_initialized == false` → 静默忽略；无信号发射；无 push_error | [L] | P0 |
| AC-06 | InputHandler 已初始化（8×8，board_rect=Rect2(40,100,320,320)）；`_tracked_finger_id == -1`（IDLE 状态）| 注入第一根手指 `InputEventScreenTouch.pressed=true`（finger_id=0，position=Vector2(120, 180)，在安全区内）| `_tracked_finger_id == 0`；`touch_drag_start` 信号已发射；信号携带 `finger_id=0`、`grid_pos == Vector2i(2, 2)`（screen_to_grid 结果：col=floor(80/40)=2, row=floor(80/40)=2） | [L] | P0 |
| AC-07 | InputHandler 已初始化；`_tracked_finger_id == 0`（TRACKING 状态）| 注入第二根手指 `InputEventScreenTouch.pressed=true`（finger_id=1）| `_tracked_finger_id` 仍为 0；无新信号发射；静默忽略 | [L] | P0 |
| AC-08 | InputHandler 已初始化；`_tracked_finger_id == 0`；注入 `InputEventScreenDrag`（finger_id=0，position 在 `_cancel_rect` 内）| 拖拽事件在安全区内正常处理 | `touch_drag_move` 信号已发射；信号携带 `finger_id=0` 和对应的 `grid_pos` | [L] | P0 |
| AC-09 | InputHandler 已初始化；`_tracked_finger_id == 0`；注入 `InputEventScreenDrag`（finger_id=0，position 在 `_cancel_rect` 外）| 手指滑出取消边界 | `touch_drag_end` 信号已发射；`grid_pos == Vector2i(-1, -1)`；`_tracked_finger_id == -1`；无 `touch_drag_move` 发射 | [L] | P0 |
| AC-10 | InputHandler 已初始化；`_tracked_finger_id == 0`；注入 `InputEventScreenTouch.pressed=false`（finger_id=0，position 在棋盘内）| 追踪手指松开 | `touch_drag_end` 信号已发射；`grid_pos` 为对应棋盘格坐标；`_tracked_finger_id == -1` | [L] | P0 |
| AC-11 | InputHandler 已初始化 | 注入触控事件（position 在候选区 Slot 视觉区域内）| `touch_drag_start` 信号正常发射，携带 `finger_id` 和 `grid_pos`（若 position 在棋盘外则 `grid_pos == Vector2i(-1,-1)`）；InputHandler 不判断 source_slot，不崩溃 | [L] | P1 |
| AC-12 | InputHandler 已初始化 | 注入触控事件（任意位置，包括棋盘外）| `touch_drag_start` 信号携带正确的 `grid_pos`（棋盘外 = `Vector2i(-1,-1)`）；信号**不含** source_slot 参数 | [L] | P1 |
| AC-13 | InputHandler 已初始化；调用 `reset()` | 注入触控事件 | `_tracked_finger_id == -1`；`_is_initialized == false`；所有触控静默忽略（reset 后需重新 initialize）| [L] | P1 |
| AC-14 | InputHandler 已初始化（board_rect=Rect2(40,100,320,320), 8×8）| 调用 `initialize(Rect2(0,80,360,360), 10, 12)` 重新初始化（参数顺序：board_rect, grid_width, grid_height），再调用 `screen_to_grid(Vector2(36, 116))` | 返回 `Vector2i(1, 1)`（基于新 board_rect 和 grid 尺寸计算：col=floor(36/36)=1, row=floor(36/36)=1）；与旧参数下的返回值不同 | [L] | P1 |
| AC-15 | iPhone SE 真机或 375px 宽度模拟器 | 验证 `DisplayServer.get_display_safe_area()` 返回值 | 返回的 Rect2i 不含刘海/Home 条区域；`cancel_rect` 计算正确。**截图存 production/qa/evidence/ac15-safe-area-iphonese.png** | [手工] | P1 |
| AC-16 | 中端 Android 目标设备（或等效模拟器）| 连续拖拽 50 次（从候选区到棋盘再到松手）| 所有 50 次拖拽：`touch_drag_start` 1 次 + `touch_drag_move` ≥ 5 次 + `touch_drag_end` 1 次；无掉帧（≤16.6ms/frame）；无 push_error | [混合] | P1 |
| AC-17 | InputHandler 已初始化；`_tracked_finger_id == 0`（TRACKING 状态）| 调用 `initialize()` 传入新棋盘尺寸 | `_cell_size_x/y` 和 `_cancel_rect` 不改变；`_pending_init_params` 已缓存；注入 `touch_drag_end` 后，`_cell_size_x/y` 和 `_cancel_rect` 更新为新值 | [L] | P0 |
| AC-18 | iPhone SE 逻辑分辨率（375×667 logical px），`CANCEL_EDGE_MARGIN_PX=20`；模拟器 `_get_safe_area_in_viewport_coords()` 返回 `Rect2(0, 44, 375, 667)`（DPI 无关，已转换为逻辑像素）| 调用 `initialize()`，断言 `_cancel_rect` 的值 | `_cancel_rect == Rect2(20, 64, 335, 627)`（safe_area 四边各内缩 20px，尺寸 335×627 均 > min_w/min_h=80）；`_cancel_rect.size.x > 0`，`_cancel_rect.size.y > 0`（无负尺寸）| [L] | P0 |
| AC-19 | InputHandler 已初始化；`_tracked_finger_id == -1`（IDLE 状态）| 同一帧内先调用 `_unhandled_input` 注入 `InputEventScreenTouch.pressed=true`（finger_id=0），再注入 `InputEventScreenDrag`（finger_id=0）| `touch_drag_start` 先于 `touch_drag_move` 发射。验证方式：在 GUT 中用 `var received: Array[String] = []` 连接两个信号各自 append 信号名，注入事件后（无需 `await`，GDScript 同步执行）断言 `received[0] == "touch_drag_start"` 且 `received[1] == "touch_drag_move"` | [L] | P1 |

**测试文件建议路径：** `tests/unit/input_handler/input_handler_test.gd`

## Visual/Audio Requirements

本系统为纯数据层——不渲染任何视觉元素，不触发任何音效。所有视觉反馈（形状拖拽幽灵、网格高亮、放置动画）由 BlockPlacementController 和游戏主 HUD（#15）实现。

## UI Requirements

本系统不定义任何 UI——但为下游系统提供以下约束：
- 候选区 Slot 必须设置 `mouse_filter = MOUSE_FILTER_IGNORE`（见 R1.2），否则触控事件将被 Control 节点消费，无法到达 `_unhandled_input`
- 候选区形状的 1.3× 缩放仅影响视觉呈现，不影响 `screen_to_grid` 的坐标映射（R3.8）

## Open Questions

1. ~~**`Vector2i(col, row)` 约定变更对 #6 GDD 的影响**~~ — **已裁定（creative-director, 2026-04-27）**：本 GDD 的 `Vector2i(col, row)` 与 #6 GDD 的 `screen_to_grid()` 返回值一致。#6 GDD 中虽然文字描述为 `row, col`，但实际使用的 `grid_pos.x` 对应水平方向（列），`grid_pos.y` 对应垂直方向（行），与本 GDD 行为一致。无需修改。**保留 `Vector2i(col, row)` 作为权威定义**。

2. ~~**`source_slot` 参数是否需要在 MVP 阶段使用**~~ — **已裁定（2026-04-28）**：MVP 阶段从 `touch_drag_start` 信号移除 `source_slot` 参数。BlockPlacementController 自行维��� Slot hit-test（持有 Slot 布局信息，不依赖 InputHandler 传递）。InputHandler 不存储 `_slot_rects`，不提供 `set_candidate_slot_rect()` 接口。后续如需在信号层传递 Slot 来源，需新增专项 ADR 或在本 GDD 做版本修订。
