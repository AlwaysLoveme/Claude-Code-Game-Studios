# ADR-0002: Scene-Level Signal Orchestration (GameScene as Wire-up Orchestrator)

## Status
Accepted

## Date
2026-04-22

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.6 |
| **Domain** | Core |
| **Knowledge Risk** | LOW — Godot 4.x 信号系统在 4.4–4.6 无破坏性变更 |
| **References Consulted** | `docs/engine-reference/godot/VERSION.md`；`docs/engine-reference/godot/deprecated-apis.md` |
| **Post-Cutoff APIs Used** | None |
| **Verification Required** | 确认类型化信号连接（typed signal connections）在 Godot 4.6 无变化；确认 `signal.connect(callable)` 语法在目标版本有效 |

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | ADR-0001（BoardState as Resource）— GameScene 的编排职责依赖注入模式确立 |
| **Enables** | ADR-0004（Touch Input Architecture）— InputHandler 信号连线模式需遵循本 ADR |
| **Blocks** | Epic: 方块放置与消除 (#6) 实现；Epic: 颜色资源生成 (#9) 实现 |
| **Ordering Note** | 本 ADR 必须在任何跨系统信号连线编码前 Accepted |

## Context

### Problem Statement

#6 GDD 明确要求"本系统不直接持有下游系统引用，所有通信经由 Godot 信号系统"。游戏中有多个系统需要通信（#6→#9→#10→#11→#12；#6→#16；#6→#15），必须决定这些信号如何被连线：由谁负责建立生产方和消费方之间的连接。

### Constraints

- 系统间不允许直接持有对方引用（#6 GDD TR-place-021）
- 全项目除 SceneManager 外禁止 Autoload Singleton（ADR-0001）
- 信号连线必须支持在 GUT headless 测试中被替换为 mock
- Godot 4.x 推荐类型化信号（typed callable），禁止字符串信号连接

### Requirements

- 系统发射信号时不需要知道谁在监听
- 消费方不需要知道信号来自哪个节点（松耦合）
- 每个游戏场景（关卡）初始化时建立信号连线，场景卸载时自动断开
- 支持测试时用 mock callable 替换真实连线

## Decision

**信号连线由 `GameScene._ready()` 集中管理。GameScene 持有所有系统的 `@onready` 引用，在 `_wire_signals()` 中建立所有连线。系统本身不互相持有引用，只知道自己发射哪些信号。**

### 信号通信模型

```
模式：场景级编排（Scene-Level Orchestration）
- 生产方：只声明并发射信号，不知道消费方
- 消费方：只声明处理函数，不知道生产方
- 编排方：GameScene（唯一知道两者的节点）
- 连线时机：GameScene._ready() 调用 _wire_signals()
- 断线时机：场景卸载时 Godot 自动清理（引用计数）
```

### Key Interfaces

```gdscript
## GameScene.gd
extends Node2D

# 所有系统的 onready 引用（GameScene 是唯一持有所有引用的节点）
@onready var block_ctrl: BlockPlacementController = %BlockPlacementController
@onready var resource_gen: ResourceGenerator = %ResourceGenerator
@onready var resource_tracker: ResourceTracker = %ResourceTracker
@onready var quota_system: QuotaSystem = %QuotaSystem
@onready var victory_condition: VictoryCondition = %VictoryCondition
@onready var elimination_feedback: EliminationFeedback = %EliminationFeedback
@onready var fill_rate_monitor: FillRateMonitor = %FillRateMonitor
@onready var game_hud: GameHUD = %GameHUD
@onready var victory_ceremony: VictoryCeremony = %VictoryCeremony
@onready var save_load: SaveLoad = %SaveLoad

func _ready() -> void:
    _initialize_systems()
    _wire_signals()

func _initialize_systems() -> void:
    var board_state := BoardState.new()
    var level_cfg := _load_level_config()
    shape_library.set_color_weights(level_cfg.color_weights)
    block_ctrl.initialize(board_state, shape_library)
    fill_rate_monitor.initialize(board_state)
    input_handler.initialize(board_view.get_board_rect())
    quota_system.initialize(level_cfg)
    game_hud.initialize(resource_tracker, quota_system)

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

### 信号命名约定

```gdscript
# 信号名：snake_case 过去式动词（CLAUDE.md 命名规范）
signal elimination_occurred(cleared_cells: Array[Dictionary], combo_count: int)
signal resources_generated(fuel: int, gear: int, ore: int)
signal resource_updated(type: CellState.CellColor, count: int)
signal quota_reached()
signal level_completed(stats: Dictionary)

# 处理函数名：on_[信号名]（消费方约定）
func on_elimination(cleared_cells: Array[Dictionary], combo_count: int) -> void
func on_cells_cleared(cleared_cells: Array[Dictionary]) -> void
```

## Alternatives Considered

### Alternative 1: EventBus Autoload Singleton

- **Description**: 全局 EventBus Autoload，系统通过 `EventBus.emit_signal("elimination_occurred", ...)` 发射，通过 `EventBus.elimination_occurred.connect(...)` 订阅
- **Pros**: 系统完全解耦，不需要 GameScene 知道任何系统；支持跨场景通信
- **Cons**: 调试困难（GodotEditor 信号查看器看不到 EventBus 上的连接）；信号字符串拼写错误只在运行时暴露；ADR-0001 已禁止游戏逻辑 Autoload；测试时须清理全局事件状态
- **Rejection Reason**: 违反 ADR-0001 禁止 Autoload for game logic 的约定；调试复杂度高

### Alternative 2: 系统间直接引用

- **Description**: 各系统通过 `get_node()` 或 `export var` 持有下游系统引用，直接调用方法
- **Pros**: 最简单，无额外编排层
- **Cons**: 双向耦合（A 知道 B，B 知道 A）；单元测试需要完整场景树；#6 GDD TR-place-021 明确禁止
- **Rejection Reason**: GDD 已明确禁止；测试隔离性差

### Alternative 3: 混合（Foundation/Core 用场景编排，跨场景用 EventBus）

- **Description**: 场景内信号用 GameScene 编排；场景间通信（如从 GameScene 到 MapScene 传递结果）用 EventBus
- **Pros**: 平衡灵活性和调试性
- **Cons**: 当前 MVP 无跨场景实时通信需求（GameScene 完成后通过 SceneManager 跳转即可）；复杂度暂不必要
- **Rejection Reason**: MVP 阶段 over-engineering；需要时可在 Alpha 阶段引入

## Consequences

### Positive

- **可读性**：`_wire_signals()` 是完整的系统通信地图，一处查看所有连线
- **可测试性**：测试中可将 `block_ctrl.elimination_occurred.connect(mock_fn)` 替换真实消费方
- **Godot 原生**：使用内置类型化信号，Godot 编辑器信号查看器可显示所有连接
- **自动清理**：场景卸载时 Godot 引用计数自动断开所有信号连接

### Negative

- **GameScene 随系统增多而膨胀**：每新增系统需在 GameScene 添加 `@onready` 和连线
  缓解：`_wire_signals()` 按层分区注释，保持可读性

### Risks

- **风险**：GameScene 变成上帝类（God Class），持有太多责任
  **缓解**：GameScene 仅做初始化和连线，不含游戏逻辑；如超过约 100 行可拆分为 `GameSceneInitializer` 辅助节点
- **风险**：信号连线顺序错误导致初始化时序 bug
  **缓解**：`_initialize_systems()` 完成后再调用 `_wire_signals()`，确保所有系统已就绪

## GDD Requirements Addressed

| GDD 系统 | 需求 ID | 需求 | 本 ADR 如何满足 |
|---------|--------|------|--------------|
| block-placement-elimination.md | TR-place-021 | 本系统不直接持有下游系统引用，所有通信通过 Godot 信号 | GameScene 编排模式确保 BlockPlacementController 只发射信号，不持有消费方引用 |
| block-placement-elimination.md | TR-place-013 | elimination_occurred 信号结构 | Key Interfaces 定义了信号签名和对应消费方连线 |
| block-placement-elimination.md | TR-place-014~016 | cells_cleared / block_placed / game_over_* 信号 | _wire_signals() 中全部明确连线 |

## Performance Implications

- **CPU**: 可忽略。信号连接是一次性操作（在 `_ready()` 中执行）；信号发射约 O(listeners) 次 callable 调用
- **Memory**: 每条连接约 64 bytes（Callable 结构）；~20 条连接 ≈ 1.3 KB
- **Load Time**: 无影响
- **Network**: 不适用

## Migration Plan

无现有代码，无迁移需求。

## Validation Criteria

1. **连线完整性测试**：GameScene 加载后，所有 `_wire_signals()` 中的连接可通过 `signal.get_connections()` 验证存在
2. **解耦测试**：将 `block_ctrl` 单独实例化时，不依赖场景中其他节点即可正常运行
3. **Mock 测试**：替换 `resource_gen.on_elimination` 为 mock callable 后，`elimination_occurred` 信号正确触发 mock

## Related Decisions

- [ADR-0001](adr-0001-boardstate-as-resource.md) — 依赖注入模式是本 ADR 编排模式的基础
- [docs/architecture/architecture.md](architecture.md) — Data Flow 节的 `_wire_signals()` 代码片段
- design/gdd/block-placement-elimination.md — TR-place-021 是本 ADR 的直接触发需求
