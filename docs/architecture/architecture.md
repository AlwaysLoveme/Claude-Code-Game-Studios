# 云海航路 — Master Architecture

## Document Status

| Field | Value |
|-------|-------|
| Version | 1 |
| Last Updated | 2026-04-22 |
| Engine | Godot 4.6 |
| GDDs Covered | board-state-management.md (#1), block-placement-elimination.md (#6) |
| ADRs Referenced | 无（见 Required ADRs 节） |
| Technical Director Sign-Off | 2026-04-22 — APPROVED |
| Lead Programmer Feasibility | Skipped (lean mode) |

---

## Engine Knowledge Gap Summary

| 风险级别 | 领域 | 影响系统 | 应对策略 |
|---------|------|---------|---------|
| **HIGH** | Input — Dual-focus (4.6) | #5 InputHandler、#6 BlockPlacementController | 触控游戏禁用键盘焦点逻辑；Control 节点焦点实现须在 4.6 下验证 |
| **HIGH** | UI — Dual-focus (4.6) | #15 GameHUD、#18 MapUI、#20 Settings | 自定义焦点绘制须兼容双焦点模型 |
| **HIGH** | Rendering — Glow (4.6) | #16 EliminationFeedback、#17 VictoryCeremony | Glow 现在在 tonemapping 前处理；粒子/光晕效果须重新校准强度 |
| **MEDIUM** | FileAccess (4.4) | #13 SaveLoad | `store_*` 系列返回 `bool`，必须检查返回值 |
| **MEDIUM** | Resources (4.5) | #1 BoardState | `duplicate_deep()` 可用；但 #1 已禁止 `duplicate()`，使用 `clone()` |

> 所有 Godot API 使用前须对照 `docs/engine-reference/godot/` 核验。

---

## Architecture Principles

1. **数据下沉，事件上浮**：Foundation 层持有纯数据；系统向上通过信号通信，不向下直接调用。
2. **Resource 存数据，Node 存行为**：BoardState / LevelConfig 用 `Resource`；游戏逻辑用 `Node2D` / `Node`。
3. **场景编排，而非全局状态**：`GameScene._ready()` 负责信号连线；除 SceneManager 外，不用 Autoload Singleton 承载游戏逻辑。
4. **依赖注入保证可测试性**：核心系统通过 `initialize()` 接收依赖，不使用 `get_parent()` 或 `$NodePath` 运行时查找。
5. **引擎 API 须核验**：任何 Godot 4.6 API 使用前须核对 `docs/engine-reference/godot/` 对应模块文档。

---

## System Layer Map

```
┌─────────────────────────────────────────────────────────────────────┐
│  PRESENTATION LAYER                                                 │
│  #15 GameHUD       #16 EliminationFeedback   #17 VictoryCeremony   │
│  #18 MapUI         #20 Settings/Pause        #23 AudioSystem       │
│  #24 Tutorial (VS) #25 ColorblindMode (VS)                         │
├─────────────────────────────────────────────────────────────────────┤
│  FEATURE LAYER                                                      │
│  #7  CandidateArea     #9  ResourceGenerator  #10 ResourceTracker  │
│  #11 QuotaSystem       #12 VictoryCondition   #14 MapNavigation    │
│  #21 NodeTypeRouter(VS) #22 DifficultyScaler(VS)                   │
│  #26 HistoryFragments(α) #27 ShipCosmeticsUnlock(α)               │
├─────────────────────────────────────────────────────────────────────┤
│  CORE LAYER                                                         │
│  #5 InputHandler   #6 BlockPlacementController                     │
│  #2 ShapeLibrary   #8 FillRateMonitor                              │
├─────────────────────────────────────────────────────────────────────┤
│  FOUNDATION LAYER                                                   │
│  #1 BoardState(Resource)  #3 ColorResourceTypes  #4 LevelConfig    │
│  #13 SaveLoad             #19 SceneManager       SignalBus(scene)  │
├─────────────────────────────────────────────────────────────────────┤
│  PLATFORM LAYER                                                     │
│  Godot 4.6 · Jolt 2D · DisplayServer · AudioServer · FileAccess   │
└─────────────────────────────────────────────────────────────────────┘
```

**优先级标注**：`(VS)` = Vertical Slice，`(α)` = Alpha，未标注 = MVP

---

## Module Ownership

### Foundation Layer

#### BoardState (`Resource`)
| 字段 | 内容 |
|------|------|
| **Owns** | `_cells: Array[CellState]`（平铺一维，行优先）；`_width: int`；`_height: int` |
| **Exposes** | 见下方 API Boundaries |
| **Consumes** | 无（纯数据层）|
| **Engine APIs** | `class_name BoardState extends Resource` |
| **GDD Source** | board-state-management.md #1 |

#### CellState (`class_name`)
| 字段 | 内容 |
|------|------|
| **Owns** | `occupied: bool`；`color: CellState.CellColor`（枚举定义在类内部）|
| **Exposes** | `enum CellColor { NONE=0, BLUE=1, RED=2, GOLD=3 }`；全局 class_name |
| **Consumes** | 无 |
| **Engine APIs** | 纯 GDScript |

#### LevelConfig (`Resource`)
| 字段 | 内容 |
|------|------|
| **Owns** | 关卡资源配额目标、颜色权重 Dictionary、GRID_WIDTH/HEIGHT 覆盖值（可选）|
| **Exposes** | Resource 属性直接读取 |
| **Consumes** | 无 |
| **Engine APIs** | `class_name LevelConfig extends Resource` |
| **Note** | Provisional — #4 GDD 尚未设计 |

#### SceneManager (`Autoload Node`)
| 字段 | 内容 |
|------|------|
| **Owns** | 当前场景路径、过渡动画队列 |
| **Exposes** | `goto_scene(path: String, transition: TransitionType) → void` |
| **Consumes** | `SceneTree.change_scene_to_file()` |
| **Engine APIs** | `Node`（Autoload）；`SceneTree` |
| **Note** | **全项目唯一 Autoload**；#19 GDD 尚未设计 |

#### SaveLoad (`Node`)
| 字段 | 内容 |
|------|------|
| **Owns** | PlayerProgress 序列化/反序列化逻辑 |
| **Exposes** | `save(progress: PlayerProgress) → bool`；`load() → PlayerProgress`；`has_save() → bool` |
| **Consumes** | `ConfigFile`（偏好）或 `FileAccess`（二进制）|
| **Engine APIs** | `ConfigFile`；Godot 4.4 起 `FileAccess.store_*` 返回 `bool`（⚠️ 须检查）|

---

### Core Layer

#### InputHandler (`Node2D`)
| 字段 | 内容 |
|------|------|
| **Owns** | 当前追踪的 finger_id；安全区 `Rect2i` 缓存；board_rect 变换 |
| **Exposes** | `screen_to_grid(screen_pos: Vector2) → Vector2i`（越界返 `Vector2i(-1,-1)`）；信号：`touch_drag_start(finger_id, grid_pos)`，`touch_drag_move(finger_id, grid_pos)`，`touch_drag_end(finger_id, grid_pos)` |
| **Consumes** | `DisplayServer.get_display_safe_area() → Rect2i`；board_rect（由 GameScene 注入）|
| **Engine APIs** | `_input(event: InputEvent)`；`InputEventScreenTouch`；`InputEventScreenDrag`；`DisplayServer`（⚠️ HIGH RISK — Dual-focus 4.6）|

> **实现约束**：仅追踪第一个 finger_id；第二根手指事件静默忽略。`screen_to_grid` 用 `board_rect` 做仿射逆变换，与候选区 1.3× 缩放无关。

#### BlockPlacementController (`Node2D`)
| 字段 | 内容 |
|------|------|
| **Owns** | 7 态状态机；3 Slot 的 Empty/non-Empty 状态；`_resource_stats: Dictionary`；软失败检测循环逻辑 |
| **Exposes** | 信号（见下）；`initialize(board: BoardState, library: ShapeLibrary) → void` |
| **Consumes** | `BoardState`（注入）；`ShapeLibrary.get_shapes(count)`（调用）；`InputHandler` 信号（连线）|
| **Engine APIs** | `Node2D`；`SceneTreeTimer`（SOFT_FAIL_CHECK_DELAY 定时）；`DisplayServer.get_display_safe_area()`（EC5）（⚠️ HIGH RISK）|

**发射信号：**

| 信号 | 接收方 | 数据 |
|------|--------|------|
| `elimination_occurred(cleared_cells: Array[Dictionary], combo_count: int)` | ResourceGenerator | 已去重格列表 + 连消数 |
| `cells_cleared(cleared_cells: Array[Dictionary])` | EliminationFeedback | 粒子/音效触发 |
| `block_placed(position: Vector2i, color: CellState.CellColor)` | EliminationFeedback | 放置音效触发 |
| `soft_fail_triggered()` | FillRateMonitor（统计）| 无额外数据 |
| `game_over_animation_requested()` | EliminationFeedback | 棋盘失败动画 |
| `game_over_screen_requested(resource_stats: Dictionary)` | GameHUD | 本局资源统计 |

#### ShapeLibrary (`Node`)
| 字段 | 内容 |
|------|------|
| **Owns** | Polyomino 形状定义库；当前颜色权重 Dictionary |
| **Exposes** | `get_shapes(count: int) → Array[ShapeData]`；`set_color_weights(weights: Dictionary[CellState.CellColor, float]) → void` |
| **Consumes** | 无 |
| **Engine APIs** | 纯 GDScript |
| **Note** | ShapeData = `{ cells: Array[Vector2i], color: CellState.CellColor }`；MVP 颜色池 BLUE/RED（各 0.5）|

#### FillRateMonitor (`Node`)
| 字段 | 内容 |
|------|------|
| **Owns** | fill_rate 阈值（0.85）；上次警告状态 |
| **Exposes** | 信号：`fill_rate_warning(rate: float)` |
| **Consumes** | `BoardState.get_occupied_count()`；`BoardState.get_width/get_height()`（注入）|
| **Note** | #8 职责：HUD 预警视觉；不参与 GAME_OVER 流程（2026-04-22 架构裁定）|

---

### Feature Layer（Provisional — 待对应 GDD 设计后精化）

| 模块 | 系统 # | 预期消费 | 预期发射 |
|------|--------|---------|---------|
| CandidateArea | #7 | ShapeLibrary；BlockPlacementController 通知 Slot Empty | Slot 选中/拖拽触发给 InputHandler |
| ResourceGenerator | #9 | `elimination_occurred` 信号 | `resources_generated(fuel: int, gear: int, ore: int)` |
| ResourceTracker | #10 | `resources_generated` 信号 | `resource_updated(type: CellState.CellColor, count: int)` |
| QuotaSystem | #11 | `resource_updated` 信号；LevelConfig | `quota_reached(level_id: int)` |
| VictoryCondition | #12 | `quota_reached` 信号 | `level_completed(stats: Dictionary)` |
| MapNavigation | #14 | VictoryCondition；PlayerProgress；LevelConfig | `map_advanced(node_id: int)` |

---

### Presentation Layer（Provisional）

| 模块 | 系统 # | 主要职责 | 引擎风险 |
|------|--------|---------|---------|
| GameHUD | #15 | 资源槽显示、配额进度条、fill_rate 预警视觉、Game Over 页面 | HIGH（UI Dual-focus）|
| EliminationFeedback | #16 | 消除粒子、棋盘失败动画 | HIGH（Rendering glow）|
| VictoryCeremony | #17 | 过关飞船动画、场景转换触发 | HIGH（Rendering）|
| MapUI | #18 | 地图节点渲染、选择交互 | HIGH（UI）|
| AudioSystem | #23 | 音效池（8 × AudioStreamPlayer）、BGM 淡入淡出 | LOW |
| Settings/Pause | #20 | 暂停状态、音量/灵敏度调节 | HIGH（UI）|

---

## Data Flow

### 1. 帧更新路径（触控拖拽）

```
[玩家手指] ─InputEventScreenTouch/Drag→ InputHandler._input()
    │
    ├─ screen_to_grid(finger_pos) → Vector2i (grid_coord)
    ├─ 第一根手指：touch_drag_start(finger_id, grid_coord)
    │       → BlockPlacementController: IDLE → DRAGGING
    │         锚点格 = grid_coord
    │
    ├─ 每帧 touch_drag_move: 更新 anchor_cell，渲染拖拽幽灵
    │       合法位置: α=0.9; 非法位置: 红叠加 α=0.35
    │
    └─ touch_drag_end → BlockPlacementController: 见放置链路
```

### 2. 放置→消除→检测链路

```
touch_drag_end
    │
    ▼
BlockPlacementController.on_drag_end()
    │
    ├─[非法放置]─────────────────────────────────────→ DRAGGING → IDLE
    │                                                   形状回 Slot
    │
    └─[合法放置]
         │
         ▼
         BoardState.set_cell() × N                      ← 同步写入
         Slot.mark_empty()
         State: PLACING
         │
         ├─[有行/列消除]
         │   emit cells_cleared()   ─────────────────→ EliminationFeedback（异步, 不阻塞）
         │   emit elimination_occurred()  ────────────→ ResourceGenerator
         │   State: CLEARING
         │   [SceneTreeTimer: CLEARING_ANIM_DURATION=0.25s]
         │
         ├─[全 Slot Empty]─── State: REFRESHING
         │                    ShapeLibrary.get_shapes(3)
         │                    State: CHECKING_FAIL
         │
         └─[有非 Empty Slot]─ State: CHECKING_FAIL
              │
              [SceneTreeTimer: SOFT_FAIL_CHECK_DELAY=0.30s]
              │
              ├─[有合法落点]──────────────────────────→ IDLE
              └─[无合法落点]
                   emit soft_fail_triggered()
                   freeze_input()
                   emit game_over_animation_requested() → EliminationFeedback
                   [棋盘失败动画 0.6-0.8s]
                   emit game_over_screen_requested(stats) → GameHUD
                   State: GAME_OVER
```

### 3. 资源→胜利链路

```
ResourceGenerator.on_elimination(cleared_cells, combo_count)
    │
    ├─ fuel += |{BLUE cells}|
    ├─ gear += |{RED cells}|
    └─ emit resources_generated(fuel, gear, ore)
         │
         ▼
    ResourceTracker.add_resources()
    emit resource_updated(type, count)
         │
         ├───────────────────────────────────→ GameHUD.update_resource_display()
         └─────────→ QuotaSystem.check_quota()
                          │
                          └─[配额达成] emit quota_reached()
                               │
                               ▼
                          VictoryCondition.on_quota_reached()
                          emit level_completed(stats)
                               │
                               ├───→ VictoryCeremony.play()
                               ├───→ SaveLoad.save_progress()
                               └─── [仪式结束] SceneManager.goto_scene(map.tscn)
```

### 4. 初始化顺序

```
GameScene._ready():
  1. var board_state := BoardState.new()          ← Foundation
  2. var level_cfg := LevelConfig.load(level_id)  ← Foundation
  3. shape_library.set_color_weights(level_cfg.color_weights)  ← Core
  4. block_ctrl.initialize(board_state, shape_library)         ← Core
  5. fill_rate_monitor.initialize(board_state)                 ← Core
  6. input_handler.initialize(board_view.get_board_rect(),
                               board_state.get_width(), board_state.get_height())    ← Core
  7. quota_system.initialize(level_cfg)                        ← Feature
  8. game_hud.initialize(resource_tracker, quota_system)       ← Presentation
  9. _wire_signals()  ← 见信号连线节
```

### 5. 信号连线（GameScene 编排）

```gdscript
func _wire_signals() -> void:
    # Core → Feature
    block_ctrl.elimination_occurred.connect(resource_gen.on_elimination)
    block_ctrl.cells_cleared.connect(elimination_feedback.on_cells_cleared)
    block_ctrl.block_placed.connect(elimination_feedback.on_block_placed)
    block_ctrl.soft_fail_triggered.connect(fill_rate_monitor.on_soft_fail)
    block_ctrl.game_over_animation_requested.connect(
        elimination_feedback.on_game_over_animation)
    block_ctrl.game_over_screen_requested.connect(game_hud.on_game_over)

    # Feature → Feature
    resource_gen.resources_generated.connect(resource_tracker.add_resources)
    resource_tracker.resource_updated.connect(quota_system.check_quota)

    # Feature → Presentation
    resource_tracker.resource_updated.connect(game_hud.update_resource_display)
    quota_system.quota_reached.connect(victory_condition.on_quota_reached)
    fill_rate_monitor.fill_rate_warning.connect(game_hud.on_fill_rate_warning)

    # Victory chain
    victory_condition.level_completed.connect(victory_ceremony.play)
    victory_condition.level_completed.connect(save_load.save_progress)
```

### 6. 存档路径

```
SaveLoad.save_progress(stats):
    var cfg := ConfigFile.new()
    cfg.set_value("progress", "current_level", stats.level_id)
    cfg.set_value("progress", "map_nodes_unlocked", stats.map_nodes)
    var result: Error = cfg.save("user://progress.cfg")  ← ⚠️ 检查 result == OK
    return result == OK

SaveLoad.load() → PlayerProgress:
    var cfg := ConfigFile.new()
    if cfg.load("user://progress.cfg") != OK: return PlayerProgress.default()
    var p := PlayerProgress.new()
    p.current_level = cfg.get_value("progress", "current_level", 1)
    return p
```

---

## API Boundaries

### BoardState（完整契约）

```gdscript
class_name BoardState extends Resource

## CellColor 枚举（定义在类内部）
enum CellColor { NONE = 0, BLUE = 1, RED = 2, GOLD = 3 }

## 读取 API（所有返回值均为副本，非引用）
func get_cell(row: int, col: int) -> CellState          # 须先通过边界检查
func get_row(row: int) -> Array[CellState]
func get_column(col: int) -> Array[CellState]
func get_width() -> int                                  # 不暴露 _width 字段
func get_height() -> int
func get_occupied_count() -> int                         # O(n)，无缓存

## 写入 API
func set_cell(row: int, col: int, state: CellState) -> void
func clear_cells(cells: Array[Vector2i]) -> void         # Vector2i(row, col)

## 工具
func clone() -> BoardState

## 信号
signal board_changed

## 调用方约束
## - 调用 get_cell/set_cell 前须验证 row ∈ [0,height-1] AND col ∈ [0,width-1]
## - MVP 阶段禁止 set_cell(occupied=true, color=NONE)
## - 禁止调用 duplicate() — 始终使用 clone()
## - clone() 用于 BoardState 快照（软失败检测、测试）
```

### BlockPlacementController（公开接口）

```gdscript
class_name BlockPlacementController extends Node2D

## 注入依赖（_ready() 前设置，或通过 initialize() 注入）
var board_state: BoardState       # 由 GameScene 创建并注入
var shape_library: ShapeLibrary   # 由 GameScene 注入

func initialize(board: BoardState, library: ShapeLibrary) -> void

## 只读状态
enum PlacementState {
    IDLE, DRAGGING, PLACING, CLEARING,
    REFRESHING, CHECKING_FAIL, GAME_OVER
}
var state: PlacementState  # 外部只读

## 发射信号（类型化）
signal elimination_occurred(cleared_cells: Array[Dictionary], combo_count: int)
signal cells_cleared(cleared_cells: Array[Dictionary])
signal block_placed(position: Vector2i, color: CellState.CellColor)
signal soft_fail_triggered()
signal game_over_animation_requested()
signal game_over_screen_requested(resource_stats: Dictionary)

## 约束
## - 外部不调用任何方法触发放置逻辑——只通过连线 InputHandler 信号驱动
## - GAME_OVER 状态下所有 InputHandler 信号被忽略（输入冻结）
## - cleared_cells 每项结构：{ row: int, col: int, color: CellState.CellColor }
## - resource_stats 结构：{ CellState.CellColor.BLUE: int, .RED: int, .GOLD: int }
```

### InputHandler（公开接口）

```gdscript
class_name InputHandler extends Node2D

## 初始化（GameScene._ready() 中调用）
## board_rect: BoardView 在屏幕空间的 Rect2（用于坐标映射）
## grid_width / grid_height: 棋盘格数，由 GameScene 从 board_state 读取后传入
func initialize(board_rect: Rect2, grid_width: int, grid_height: int) -> void

## 坐标映射
func screen_to_grid(screen_pos: Vector2) -> Vector2i
## 返回 Vector2i(-1, -1) 表示越界

## 发射信号
signal touch_drag_start(finger_id: int, grid_pos: Vector2i)
signal touch_drag_move(finger_id: int, grid_pos: Vector2i)
signal touch_drag_end(finger_id: int, grid_pos: Vector2i)

## 约束
## - 同时只追踪一个 finger_id；第二根手指事件静默丢弃
## - 安全区通过 DisplayServer.get_display_safe_area() 获取并缓存（⚠️ HIGH RISK）
## - _cancel_rect（Rect2）在 initialize() 中预计算，无每次 drag 事件的 Rect2i→Rect2 转换
## - 安全区外 CANCEL_EDGE_MARGIN dp 触发取消（touch_drag_end with (-1,-1)）
## - 使用 _unhandled_input（非 _input），确保候选区 Button 消费的事件不被重复处理
```

### ShapeLibrary（公开接口）

```gdscript
class_name ShapeLibrary extends Node

## ShapeData 结构（内联定义或单独 class_name）
## { cells: Array[Vector2i], color: CellState.CellColor }

func get_shapes(count: int) -> Array[ShapeData]
## count 通常为 CANDIDATE_SLOT_COUNT=3
## MVP 颜色池：BLUE/RED 各 0.5 概率

func set_color_weights(weights: Dictionary) -> void
## weights: Dictionary[CellState.CellColor, float]
## 由关卡配置（LevelConfig）在关卡初始化时调用
## Vertical Slice 引入；MVP 使用默认 50/50
```

---

## 推荐场景结构

```
res://
├── scenes/
│   ├── Main.tscn           ← 入口场景，含 SceneManager Autoload
│   ├── GameScene.tscn      ← 单关卡游戏场景
│   │   ├── BoardView       (Node2D)    — 棋盘格视觉渲染
│   │   ├── BlockPlacementController (Node2D)
│   │   ├── CandidateAreaView (Node2D) — 3 Slot 候选区
│   │   ├── InputHandler    (Node2D)
│   │   ├── FillRateMonitor (Node)
│   │   ├── ResourceGenerator (Node)
│   │   ├── ResourceTracker (Node)
│   │   ├── QuotaSystem     (Node)
│   │   ├── VictoryCondition (Node)
│   │   ├── ShapeLibrary    (Node)
│   │   ├── EliminationFeedbackLayer (Node2D)  — 粒子/glow
│   │   ├── GameHUD         (CanvasLayer)       — HUD + Game Over 面板
│   │   └── SaveLoad        (Node)
│   ├── MapScene.tscn       ← 地图场景
│   └── GameOverScene.tscn  ← 独立 Game Over 场景（或 CanvasLayer 覆盖）
├── resources/
│   ├── board_state.gd      ← Resource 脚本
│   ├── cell_state.gd
│   ├── level_config.gd
│   └── levels/
│       ├── level_001.tres  ← LevelConfig 实例
│       └── ...
└── src/
    ├── core/
    │   ├── block_placement_controller.gd
    │   ├── input_handler.gd
    │   ├── shape_library.gd
    │   └── fill_rate_monitor.gd
    ├── foundation/
    │   ├── board_state.gd
    │   ├── cell_state.gd
    │   ├── level_config.gd
    │   ├── save_load.gd
    │   └── scene_manager.gd
    └── feature/ presentation/  ← 待后续 GDD 设计后创建
```

---

## ADR Audit

现有 ADR 数量：**0**

所有架构决策均来自本次 `/create-architecture` 会话。所有决策须通过 `/architecture-decision` 创建正式 ADR 后才能指导实现。

**Traceability Gap**（32 项技术需求，0 个 ADR 覆盖）：

| Req 分组 | 需求数 | 覆盖 ADR | 状态 |
|---------|--------|---------|------|
| TR-board-001~011 | 11 | — | ❌ GAP |
| TR-place-001~021 | 21 | — | ❌ GAP |

---

## Required ADRs

### Foundation 层（编码前必须创建）

| 优先级 | ADR 标题 | 覆盖需求 | 运行命令 |
|--------|---------|---------|---------|
| P0 | BoardState as Resource (Dependency Injection) | TR-board-001, TR-board-009, TR-board-010 | `/architecture-decision BoardState as Resource` |
| P0 | Scene-Level Signal Orchestration (GameScene as Wire-up Orchestrator) | TR-place-021, TR-place-013~016 | `/architecture-decision Signal Orchestration Pattern` |
| P0 | Rendering Backend: Compatibility (OpenGL 3.3 / GLES3) | TR-place-019, TR-place-020 | `/architecture-decision Rendering Backend Selection` |
| P0 | Mobile Touch Input Architecture (InputHandler Module) | TR-place-001~003, TR-place-012, TR-place-017 | `/architecture-decision Touch Input Architecture` |

### Core 层（对应系统编码前创建）

| 优先级 | ADR 标题 | 覆盖需求 | 运行命令 |
|--------|---------|---------|---------|
| P1 | Non-Blocking Animation Architecture (CLEARING State Pattern) | TR-place-011, TR-place-009 | `/architecture-decision Non-Blocking Animation` |
| P1 | Save/Load Pattern (ConfigFile for PlayerProgress) | TR-save-* (future) | `/architecture-decision Save Load Pattern` |

### Feature 层（对应 GDD 设计后创建）

| 优先级 | ADR 标题 | 说明 |
|--------|---------|------|
| P2 | Resource Economy Architecture | #9/#10/#11 GDD 设计后 |
| P2 | Level Config Data Schema | #4 GDD 设计后 |
| P3 | Audio Bus Layout | #23 GDD 设计后 |

---

## Open Questions

| # | 问题 | 阻断哪个系统 | 何时解决 |
|---|------|------------|---------|
| OQ-1 | EliminationFeedback 粒子方案：`Particles2D`（GPU）vs `CPUParticles2D`？中端 Android 目标性能分析需要后决定 | #16 编码前 | `/prototype 消除粒子效果` 后 |
| OQ-2 | Game Over 页面：独立场景 `game_over.tscn` 还是 `GameScene` 内 CanvasLayer 覆盖？影响 #15/#19 接口设计 | #15/#19 GDD 设计时 | #15 GDD 设计时裁定 |
| OQ-3 | `screen_to_grid` 坐标变换：依赖 `BoardView.get_board_rect()`，需确认 BoardView 是否始终在 CanvasLayer 0 坐标系内 | #5 GDD 设计时 | #5 GDD 设计时 |
| OQ-4 | LevelConfig 颜色权重格式：`Dictionary[CellState.CellColor, float]` 是否适合 .tres 序列化？ | #4 GDD 设计时 | #4 GDD 设计时 |
