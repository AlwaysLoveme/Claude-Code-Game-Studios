# ADR-0001: BoardState as Resource (Dependency Injection Pattern)

## Status
Accepted（含 2026-06-21 in-place revision）

## Date
2026-04-22（修订 2026-06-21）

## Revision History

- **2026-06-21（实现期修订）**：测试基础设施解锁（GdUnit4 v5.0.3→v6.1.3，Godot 4.6→4.7）后首次实跑 board-state 测试，暴露守卫实现层调整需求：
  1. **移除 `set_cell` / `get_row` / `get_column` / `initialize` 非法输入守卫中的 `assert(false)`**，保留 `push_error + return`。理由：这些守卫验证的是**调用方传入的非法输入**（越界坐标、非法状态组合、非法尺寸），AC（AC-05/06、bounds 系列）明确要求"优雅拒绝并保持旧值/继续运行"；`assert()` 的 GDScript 语义是捕获"绝不应发生"的内部不变量，在 debug 下硬中止与该意图冲突且使守卫路径不可测。**调用方约束 #1/#2 不变**（仍要求调用前验证边界），仅守卫的失败处理由"push_error + assert + return"改为"push_error + return"。
  2. 引擎兼容字段 Godot 4.6 → **4.7**（项目 re-pin，见 VERSION.md）。
  3. 文中"GUT 测试框架"应读作 **GdUnit4 v6.1.3**（项目实际框架）。

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.6 |
| **Domain** | Core |
| **Knowledge Risk** | LOW — Resource system unchanged in 4.4–4.6 |
| **References Consulted** | `docs/engine-reference/godot/VERSION.md`；`docs/engine-reference/godot/deprecated-apis.md` |
| **Post-Cutoff APIs Used** | `duplicate_deep()` (4.5) — 可用但本项目选择自定义 `clone()`，见 Decision 节 |
| **Verification Required** | 确认 `class_name BoardState extends Resource` 在 Godot 4.6 中可通过 `BoardState.new()` 正确实例化；确认 Resource 实例在 `ResourceSaver.save()` 不被意外序列化到磁盘 |

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | None |
| **Enables** | ADR-0002（Signal Orchestration Pattern）— BoardState 注入点决定了 GameScene 的编排职责 |
| **Blocks** | Epic: 棋盘状态管理 (#1) 实现；Epic: 方块放置与消除 (#6) 实现 |
| **Ordering Note** | 本 ADR 必须在任何涉及 BoardState 读写的系统开始编码前 Accepted |

## Context

### Problem Statement

游戏的核心数据结构 BoardState（8×8 网格，含每格 CellState）需要被多个系统读写（#6 BlockPlacementController、#8 FillRateMonitor、未来的 #7/#9 等）。必须决定 BoardState 如何存在于运行时以及系统如何获取它的引用。

### Constraints

- 单人移动端游戏，无网络，无跨场景持久化 BoardState（每关重新创建）
- 技术偏好要求"所有公共方法必须可单元测试（依赖注入优于单例）"（CLAUDE.md Coding Standards）
- GDDs 已明确规定 BoardState 为 Resource，不使用 Autoload（#1 GDD R3.x；#6 GDD Dependencies 节）
- GUT 测试框架：测试文件需要在 `_ready()` 外独立创建 BoardState 实例

### Requirements

- BoardState 必须可在测试中脱离场景树独立实例化
- 多个系统可同时持有同一 BoardState 实例的引用（共享状态）
- 每关游戏开始时创建新实例；关卡结束时随场景释放
- 支持 clone()（用于软失败检测快照和测试 fixture）

## Decision

**BoardState 实现为 `class_name BoardState extends Resource`，由 `GameScene._ready()` 创建并通过 `initialize()` 方法注入给所有需要它的系统。**

### 架构示意

```
GameScene._ready():
    var board_state := BoardState.new()            ← 唯一创建点
    block_ctrl.initialize(board_state, library)    ← 注入 Core 层
    fill_rate_monitor.initialize(board_state)      ← 注入 Core 层
    # 未来系统同样通过 initialize() 接收注入
    # board_state 随 GameScene 自动释放（Godot 引用计数）

BoardState (Resource):
    extends Resource                               ← 不是 Node，无场景树依赖
    class_name BoardState
    # 内部：_cells: Array[CellState], _width, _height（私有）
    # 可在任何 GDScript 上下文中通过 BoardState.new() 创建
```

### Key Interfaces

```gdscript
class_name BoardState extends Resource

# 读取（返回副本，非引用）
func get_cell(row: int, col: int) -> CellState
func get_row(row: int) -> Array[CellState]
func get_column(col: int) -> Array[CellState]
func get_width() -> int
func get_height() -> int
func get_occupied_count() -> int     # O(n)，无缓存

# 写入
func set_cell(row: int, col: int, state: CellState) -> void
func clear_cells(cells: Array[Vector2i]) -> void  # Vector2i(row, col)

# 工具
func clone() -> BoardState           # 禁止使用 duplicate()

# 信号（类型化，遵循 ADR-0002 typed signal 规范）
signal board_changed(changed_cells: Array[Vector2i])
# changed_cells: 本次写入或清除的格坐标列表（Vector2i(row, col)），空数组 = 全量重置（initialize 时）
```

### 调用方约束

1. 调用 `get_cell / set_cell` 前**必须**先验证边界（`row ∈ [0, height-1]` AND `col ∈ [0, width-1]`）
2. MVP 阶段**禁止** `set_cell(occupied=true, color=NONE)`
3. **禁止**调用 `duplicate()`——始终使用 `clone()`
4. **禁止**直接写入 `_cells` 字段——所有写入通过 `set_cell / clear_cells` API

## Alternatives Considered

### Alternative 1: BoardState as Autoload Singleton

- **Description**: 将 BoardState 注册为全局 Autoload，所有系统直接通过 `BoardState.get_cell(...)` 访问
- **Pros**: 无需注入，任何节点随时可访问
- **Cons**: 测试时无法注入 mock；多关卡游戏需要手动重置全局状态；违反 CLAUDE.md 禁止游戏逻辑 Singleton 的约定
- **Rejection Reason**: 测试不隔离；全局状态跨关卡污染风险高

### Alternative 2: BoardState as Node2D in Scene Tree

- **Description**: BoardState 作为 Node2D 挂入 GameScene，其他节点通过 `get_node("BoardState")` 查找
- **Pros**: Godot 原生节点结构，编辑器可见
- **Cons**: 依赖场景路径字符串（脆弱）；测试需要场景树；Node 生命周期比 Resource 复杂；纯数据结构不需要 `_process()` 等 Node 特性
- **Rejection Reason**: Resource 更轻量，更适合纯数据；路径查找在重构时易断裂

### Alternative 3: BoardState 作为 Dictionary 传递

- **Description**: 用 Dictionary 表示棋盘状态，各系统共享同一 Dictionary 引用
- **Pros**: 无需 class_name，实现最简单
- **Cons**: 无类型安全；无法定义 API 边界；无法添加方法（如 `clone()`）；GUT 测试无法 mock 特定方法
- **Rejection Reason**: 无法满足可测试性和 API 边界要求

## Consequences

### Positive

- **可测试性**：GUT 测试可直接 `BoardState.new()` 创建 fixture，无需场景树
- **生命周期清晰**：BoardState 随 GameScene 引用计数自动释放，无需手动清理
- **API 边界明确**：`get_*` 返回副本，外部无法意外持有内部数组引用
- **轻量**：Resource 不带 Node 的渲染/物理开销

### Negative

- **GameScene 编排责任增加**：GameScene._ready() 需要创建并分发 BoardState 引用，随系统增多略显繁琐
- **无编辑器可视化**：BoardState 不挂在场景树，调试时需要自定义编辑器插件或打印输出

### Risks

- **风险**：clone() 忘记实现导致所有系统共享同一实例的副作用
  **缓解**：ADR 明确禁止 `duplicate()`，GUT 测试中验证 clone() 返回独立实例
- **风险**：多系统持有引用时写入竞争
  **缓解**：#6 GDD 规定 BlockPlacementController 是唯一写入方；其他系统只读

## GDD Requirements Addressed

| GDD 系统 | 需求 ID | 需求 | 本 ADR 如何满足 |
|---------|--------|------|--------------|
| board-state-management.md | TR-board-001 | BoardState 实现为 Godot Resource，通过依赖注入传递，不使用 Autoload Singleton | 本 ADR 的核心决策 |
| board-state-management.md | TR-board-002 | CellState 使用 class_name，包含 occupied + CellColor 两个字段 | CellState class_name 与 BoardState 协同，同样为 Resource-compatible 类型 |
| board-state-management.md | TR-board-009 | 提供 clone() 方法，禁止 duplicate() | Key Interfaces 明确定义 clone()；Calling Conventions 明确禁止 duplicate() |
| block-placement-elimination.md | TR-place-005 | 放置合法性验证需要读取 CellState | get_cell() 副本返回满足读取需求且防止意外写入 |
| block-placement-elimination.md | TR-place-021 | 本系统不直接持有下游系统引用 | 依赖注入模式确保 BoardState 是唯一共享引用，无跨系统直接 Node 引用 |

## Performance Implications

- **CPU**: 可忽略。Resource 实例化 O(1)；get_cell 副本复制 = 2 个 bool/int 字段赋值
- **Memory**: 默认 8×8 = 64 个 CellState 实例，每个约 16 bytes → ~1 KB，远低于 256 MB 预算
- **Load Time**: BoardState.new() 在 `_ready()` 中同步创建，无异步加载
- **Network**: 不适用（单机游戏）

## Migration Plan

无现有代码，无迁移需求。本 ADR 为绿地决策。

## Validation Criteria

1. **单元测试**：`BoardState.new()` 在 GUT headless 中可正常创建，无需场景树
2. **克隆测试**：`clone()` 返回的实例与原实例独立（修改克隆不影响原）
3. **注入测试**：BlockPlacementController 通过 `initialize(mock_board)` 接收 mock BoardState 后正确读写
4. **边界测试**：越界 `get_cell(-1, 0)` / `get_cell(8, 0)` 触发 push_error 而非 crash

## Related Decisions

- [docs/architecture/architecture.md](docs/architecture/architecture.md) — Foundation Layer 节定义了 BoardState 在整体架构中的位置
- ADR-0002（待创建）：Signal Orchestration Pattern — 依赖本 ADR 确定 GameScene 注入职责
- design/gdd/board-state-management.md — #1 GDD R3.x 规定 Resource 模式
- design/gdd/block-placement-elimination.md — #6 GDD Dependencies 节确认依赖此模式
