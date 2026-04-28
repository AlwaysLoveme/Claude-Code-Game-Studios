# 方块候选区 (Candidate Area)

> **Status**: In Review (第 2 次评审 — 2026-04-28 — NEEDS REVISION，修订中)
> **Author**: design-system skill + review specialists
> **Last Updated**: 2026-04-28
> **Implements Pillar**: Pillar 2 — 有目的的消除（通过可见候选赋予策略决策）

## Overview

方块候选区是管理 3 个可见形状槽位的生命周期控制器。它从**方块形状库**请求形状批次，向玩家展示当前可用的候选方块，在形状被放置后填充空槽，并在棋盘清空时触发全量刷新。它是玩家与消除循环之间的策略接口 —— 玩家通过"选择用哪个形状"做出每步决策，候选区的可见性将随机输入转化为可规划的策略资源。

## Player Fantasy

**"尽在掌中的掌控感"** —— 玩家面前始终陈列着 3 个明确的工具选项，没有突如其来的未知方块。候选区消除了"被 RNG 突袭"的挫败感，让玩家感到自己在做**有信息的选择**而非被动接受。

参考俄罗斯方块系统的 Next 队列，但升级为"3 个工具随时待命"的主动决策点：玩家不是在被动等待"下一个是什么"，而是在管理一组可用的形状资源。候选区的可见性将随机输入转化为可规划的策略资源，让玩家感到自己在做**有信息的选择**而非盲目接受。逐槽补位机制确保玩家永远有 3 个选项在手——这正是 Pillar 2（有目的的消除）的核心体验。

## Detailed Design

### Core Rules

**R1 — 槽位数量与布局**

候选区固定包含 `CANDIDATE_SLOT_COUNT = 3` 个槽位（registry 锁定值）。槽位水平排列于棋盘下方，间距均等。每个槽位可容纳一个 `ShapeData` 实例。

**R2 — 初始填充（游戏开始时）**

游戏开始时，调用 `ShapeLibrary.get_shapes(count=CANDIDATE_SLOT_COUNT, fill_rate=0.0)` 获取 3 个形状，按返回顺序依次填入槽位 Slot[0..2]。

**R3 — 槽位消耗（形状被放置后）**

当一个候选形状被成功放置到棋盘后：
1. 该槽位变为空（`shape = null`）
2. 触发信号 `slot_consumed(slot_index)`
3. **检查是否触发 board_cleared**：若本次放置导致棋盘清空（由 BlockPlacementController 判断并 emit `board_cleared`），则 **跳过步骤 4**——R4 全量刷新将接管，R3 不执行补位
4. **立即**从形状库补充 1 个新形状到该槽位（调用 `ShapeLibrary.get_shapes(count=1, fill_rate=_get_fill_rate())`）
5. 若形状库无法返回形状（空池），进入 **R7 空池处理**

**fill_rate 计算**：`_get_fill_rate()` 为内部辅助方法：
```gdscript
func _get_fill_rate() -> float:
    return board_state.get_occupied_count() / float(board_state.get_width() * board_state.get_height())
```
（`board_state` 通过 `@export` 由 GameScene 注入，见 Dependencies）

**R4 — 棋盘清空触发全量刷新（事件驱动）**

当棋盘被完全清空（`BoardState.get_occupied_count() == 0`）时：
- 触发机制：监听棋盘系统发出的 `board_cleared` 信号（OQ-1 方案 A，事件驱动）
- 候选区收到信号后执行：
  1. 终止当前正在播放的补位动画（如有，≤ 1 帧切断）
  2. 丢弃当前候选区所有 3 个形状
  3. 调用 `ShapeLibrary.get_shapes(count=CANDIDATE_SLOT_COUNT, fill_rate=current_fill_rate)` 获取全新的 3 个形状
  4. 依次填入 Slot[0..2]
  5. 触发信号 `candidate_area_refreshed(reason=RefreshReason.BOARD_CLEARED)`

**与 R3 的关系**：当本次放置同时触发 `board_cleared` 时，**R3 步骤 4 不执行**（见 R3 规则第 3 步）。棋盘清空是游戏最大的奖励时刻（Pillar 2 仪式感），R4 全量刷新独占视觉舞台——玩家看到的是完整的"全部换新"体验，而非"补位→覆盖"的噪声序列。设计决策（2026-04-28 creatve-director 裁定）。

> **注意**：#6 GDD R2.4（"当且仅当 3 个 Slot 全为 Empty 时刷新"）与本条冲突。#6 GDD 需要修订以对齐本 GDD 的逐槽补位策略。本 GDD 经第 1 次评审决议为权威文档。

**R5 — 槽位数据模型**

每个槽位维护以下状态：
- `shape: ShapeData` — 当前形状数据（未赋值时为 null；GDScript 4 中 Object 子类变量天然可为 null，无需 `| null` 注解）
- `slot_index: int` — 槽位索引（0, 1, 2）

**实现约束**：内部槽位容器使用 `Array[Variant]`（而非 `Array[ShapeData]`），以允许存储 null 表示空槽。例如：`var _slots: Array[Variant] = [null, null, null]`。`Array[ShapeData]` 类型化数组在 GDScript 4 中不允许包含 null 元素，若用于内部存储会触发运行时类型错误。

**不变量**：槽位是否为空由 `_slots[slot_index] == null` 唯一确定。不维护独立的 `is_empty` 布尔字段——`is_slot_empty(slot_index)` 实现为 `return _slots[slot_index] == null`。

**R6 — 形状查询接口**

外部系统通过槽位索引获取形状数据：
```gdscript
func get_shape_at(slot_index: int) -> ShapeData   # 可返回 null（GDScript Object 引用天然可为 null）；调用方必须做 null 检查
func is_slot_empty(slot_index: int) -> bool
func get_all_shapes() -> Array[ShapeData]          # 返回非空槽位的形状副本（已过滤 null）
func consume(slot_index: int) -> void              # 消耗指定槽位（供 BlockPlacementController 调用）
func reset() -> void                               # 重置系统（游戏重开，见 E1）
```

> **注意**：`ShapeData | null` 是伪代码语义描述，不是合法 GDScript 语法。实现时使用 `-> ShapeData` 注解（返回 null 合法，不触发类型错误）。

**R8 — 拖拽期间槽位视觉状态**

当玩家触摸候选槽位并开始拖拽时（`touch_drag_start` 信号触发后）：
1. **touch start**：被触摸的槽位立即进入"DIMMED"状态——原形状 alpha 降至 ~0.3，保持位置不变。给玩家"它还在那但已经被提起"的心理模型（参照 Block Blast）
2. **drag 进行中**：槽位保持 DIMMED 状态，形状幽灵跟随手指移动。若手指返回候选区上方，槽位恢复原状（alpha 恢复至 1.0），形状幽灵吸附回槽位
3. **放置成功**：槽位从 DIMMED 变为 EMPTY（R3），触发补位动画
4. **取消（手指回到候选区或滑出取消区）**：槽位从 DIMMED 恢复为 NORMAL（alpha 恢复至 1.0），形状返回槽位

**过渡时长**：touch start 的 alpha 过渡 ≤ 80ms（与 InputHandler Player Fantasy 一致），取消恢复 ≤ 80ms。

> **实现约束**：本规则定义候选区槽位的视觉状态。拖拽幽灵的跟随、吸附、缩放由 BlockPlacementController 实现（#6 GDD）。

**R7 — 空池处理**

当形状库无法返回足够形状时（理论上不应发生，因为形状库是无限池）：
- 记录警告日志 `push_warning("CandidateArea: shape pool exhausted at slot %d" % slot_index)`
- 该槽位保持为空
- 不触发 Game Over，由棋盘满/软失败系统独立判定

### States and Transitions

候选区系统有四种状态：

| 状态 | 描述 | 进入条件 | 退出条件 |
|------|------|---------|---------|
| **INITIALIZING** | 初始填充中，不可交互 | 系统创建 | 3 个槽位全部填充完毕 |
| **READY** | 正常运作，可被玩家交互 | 初始填充完成 | 棋盘清空 / 游戏结束/场景切换 |
| **REFRESHING** | 棋盘清空全量刷新中，不接受新触摸 | 收到 `board_cleared` 信号 | 3 个新形状数据全部写入槽位（≤ 1 帧；视觉淡入在 READY 状态下异步播放，不阻塞输入）|
| **DESTROYED** | 系统销毁 | 场景切换 | — |

**状态转换图**：

```
[CREATED] → initialize() → [INITIALIZING]
[INITIALIZING] → all slots filled → [READY]
[READY] → slot consumed → [READY]  (自循环：R3 逐槽补位)
[READY] → board_cleared signal → [REFRESHING] → all shape data written (≤1 frame) → [READY]
[READY] → scene change → [DESTROYED]
```

**关键约束**：
- `INITIALIZING` 状态下不接受触摸查询（由 InputHandler 负责）
- `REFRESHING` 状态下不接受新触摸；正在播放的补位视觉动画立即终止（数据已写入，仅打断动画）
- `READY` 状态 = 不在 REFRESHING/INITIALIZING 中，接受触摸查询（可以有空槽——R7 空池时合法）
- 数据补位必须在同一帧内完成（≤ 16.6ms）；视觉淡入 ≤ 0.15s 在 READY 状态下异步播放，不持有 REFRESHING

**PAUSED / GAME_OVER 处理**：候选区系统本身不管理 PAUSED / GAME_OVER 状态——这些由上层场景控制器处理。候选区仅响应 `slot_consumed` 和 `board_cleared` 信号。视觉冻结由 HUD 层控制。

### Interactions with Other Systems

| 交互方 | 数据流入 | 数据流出 | 接口所有者 |
|--------|---------|---------|-----------|
| **#2 方块形状库** | 调用 `get_shapes(count, fill_rate)` 请求形状 | 无 | 方块形状库 |
| **#5 输入处理系统** | `touch_drag_start(finger_id, grid_pos)` 信号（无 `source_slot`，已移除）；Slot hit-test 由 BlockPlacementController 根据触摸位置自行判断 | 消费时触发 `slot_consumed(slot_index)` 信号 | 双方共享 |
| **#6 方块放置与消除** | 接收 `slot_consumed` 信号，知道哪个槽位被消耗 | 从候选区获取形状数据用于放置到棋盘 | 方块放置与消除 |
| **#1 棋盘状态管理** | 监听 `board_cleared` 信号（由棋盘系统发出）| 触发 R4 全量刷新 | 棋盘系统 |
| **#15 游戏主 HUD** | 提供候选区形状数据用于渲染槽位 UI | 无 | 候选区 |

**信号定义**（CandidateArea extends Node）：

```gdscript
signal slot_consumed(slot_index: int)        # 某个槽位被消耗（用于触发补位和 HUD 更新）
signal candidate_area_refreshed(reason: RefreshReason)  # 全量刷新事件
signal initialized                            # 初始填充完成，候选区就绪

enum RefreshReason { BOARD_CLEARED }
```

> **reason 类型说明**：使用 enum 而非 String，提供编译时安全性和 IDE 补全。MVP 阶段仅 `BOARD_CLEARED` 一种原因，Vertical Slice 可扩展（如 `LEVEL_START`、`POWER_UP`）。

**ShapeData 引用管理**：GDScript 使用引用计数，无所有权转移语义。`ShapeData` 的持有链为 `ShapeLibrary → CandidateArea（_slots[i]）→ BlockPlacementController`。当 CandidateArea 消耗槽位（`_slots[i] = null`）时，BlockPlacementController 可能仍持有该 `ShapeData` 的引用——这是合法状态，GC 会在引用为零时自动回收。BlockPlacementController 应在放置结算完成后主动清空其 ShapeData 引用（防止长期持有）。详见 E9（拖拽中 board_cleared 到达）。

## Formulas

**F1 — 槽位补位时机（性能约束，非公式）**

槽位补位的数据操作必须在同一帧内完成（≤ 16.6ms @ 60fps）。视觉层淡入动画 ≤ 0.15s 独立于数据层。

| 变量 | 值 | 说明 |
|------|---|------|
| `t_supplement_data` | ≤ 1 帧 | 数据补位（ShapeLibrary.get_shapes + 槽位赋值）耗时 |
| `t_fade_in` | ≤ 0.15s | 视觉淡入动画时长（表现层，不阻塞逻辑）|

**示例**：玩家在 0.5s 内连续放置 3 个形状 → 每次数据补位在同一帧内完成 → `is_slot_empty()` 立即返回 false → 视觉上形状以 150ms 淡入出现，玩家不感知到空槽闪烁。

**F2 — 棋盘清空刷新触发（事件驱动，OQ-1 方案 A）**

全量刷新由事件驱动，非状态查询。当棋盘系统发出 `board_cleared` 信号时触发 R4：

```gdscript
# 候选区在 _ready() 中连接信号
board_state.board_cleared.connect(_on_board_cleared)

# 必须在 _exit_tree() 中断连，防止 Node 释放后 Resource 仍存活触发悬挂回调崩溃
func _exit_tree() -> void:
    if board_state != null and board_state.board_cleared.is_connected(_on_board_cleared):
        board_state.board_cleared.disconnect(_on_board_cleared)
```

| 变量 | 值范围 | 说明 |
|------|--------|------|
| `board_cleared` 信号 | 事件 | 棋盘系统在全盘消除后发出（需 #1 GDD 补充）|
| `candidate_area.state` | READY | 仅 READY 状态下响应此信号；INITIALIZING/REFRESHING 下忽略 |

**判定逻辑**：收到 `board_cleared` 信号时，候选区立即进入 REFRESHING 状态，执行 R4 全量刷新。不再使用状态查询公式。

> **注意**：若棋盘系统在初始化阶段（`occupied_count == 0`）就发出 `board_cleared`，候选区需在连接信号前确保已完成初始化（`state == READY`），避免不必要的全量刷新。

**F3 — 形状请求数量**

```
request_count = min(CANDIDATE_SLOT_COUNT, available_empty_slots)
```

| 变量 | 值 | 说明 |
|------|---|------|
| `CANDIDATE_SLOT_COUNT` | 3 | registry 锁定值 |
| `available_empty_slots` | 0..3 | 当前空槽数量 |
| `request_count` | 0..3 | 实际请求形状数量 |

**示例**：初始填充 → `min(3, 3) = 3`；单个消耗补位 → `min(3, 1) = 1`；清空刷新 → `min(3, 3) = 3`。

## Edge Cases

**E1 — 游戏重开**

游戏重开时（玩家重新开始或场景重载）：
1. 清空所有槽位（释放 ShapeData 引用的持有）
2. 重置状态为 INITIALIZING
3. 重新调用 initialize() 执行 R2 初始填充

**E2 — 初始化未完成时被查询**

若外部系统在 `INITIALIZING` 状态下调用 `get_shape_at()`：
- 返回 null（不报错）
- 调用方应检查 `state == READY` 后再查询

**E3 — 屏幕旋转/重排**

候选区槽位布局由 Control 节点自动处理（HBoxContainer 或自定义容器）。屏幕尺寸变化时：
- 槽位间距自动重新计算
- 形状数据不变，仅视觉位置更新
- 不触发刷新或重新填充

**E4 — 候选区触摸但尚未选择**

玩家触摸了一个候选槽位并拖动，但拖动过程中未释放（手指悬停在棋盘上方）：
- 槽位保持非空状态（尚未消耗）
- 只有释放到棋盘上并成功放置后才消耗（R3）
- 若拖动取消（回到候选区或取消边缘），槽位保持原状

**E5 — 快速连续放置**

玩家在 0.3 秒内连续放置 3 个形状：
- 每个放置独立触发 R3 补位
- 3 次补位在同一逻辑帧队列中串行执行（非并发）
- 形状库的 RNG 序列因 3 次连续调用而确定

**E6 — 最后一个形状放置后棋盘清空**

最后一个形状被放置后棋盘恰好清空：
- BlockPlacementController 判定清空，emit `board_cleared` 信号
- CandidateArea 收到信号，**R3 步骤 4 不执行**（跳过补位，直接进入 R4）
- 执行 R4 全量刷新：丢弃 3 个旧形状（其中 1 个已为空），补充 3 个全新形状
- 视觉表现：被放置的槽位直接变为 EMPTY（无补位动画），随即 R4 交错淡入 3 个新形状（0.08s 间隔）
- **仪式感保护**：棋盘清空由 R4 独占视觉舞台，玩家感知到完整的"全部换新"奖励时刻（Pillar 2）

**E9 — 拖拽中 `board_cleared` 信号到达（新增）**

玩家正在拖拽候选形状，棋盘系统发出 `board_cleared` 信号：
- CandidateArea 进入 REFRESHING 状态，执行 R4 全量刷新（覆盖所有槽位，包括被拖拽的槽位）
- BlockPlacementController 仍持有被拖拽 ShapeData 的引用——GDScript 引用计数保证对象不被过早释放
- BlockPlacementController 收到 `candidate_area_refreshed` 信号后，应立即取消当前拖拽（发射 `touch_drag_interrupted(&"board_cleared")` 如适用），并释放持有的 ShapeData 引用
- 此为极罕见场景，玩家拖拽中棋盘同时清空，视为可接受的游戏行为

**E7 — 候选区槽位视觉与数据不一致**

若 HUD 渲染延迟导致槽位显示形状与数据不匹配：
- 以数据为准（`get_shape_at()` 返回值）
- HUD 层负责监听 `slot_consumed` 信号同步视觉
- 候选区系统不等待视觉确认

**E8 — 形状库返回重复形状**

3 个候选槽中出现完全相同的形状（同一形状类型+同一颜色）：
- 这是合法状态，不拒绝
- 由玩家自行决定是否使用哪一个
- 形状库负责控制重复概率（颜色权重，非候选区职责）

## Dependencies

| 依赖系统 | 依赖类型 | 说明 |
|---------|---------|------|
| **#2 方块形状库** | 强依赖（上游） | 提供 `get_shapes(count, fill_rate)` 接口。无此系统则候选区无形状可填充 |
| **#5 输入处理系统** | 协作依赖 | `touch_drag_start` 信号的 `source_slot` 参数标识被触摸的槽位索引。输入系统消费 Control 节点的触摸事件 |
| **#6 方块放置与消除** | 协作依赖 | 放置逻辑消费候选区的形状。**刷新策略已统一为本 GDD 的逐槽补位**（#6 GDD R2.4/R5 需修订以对齐）|
| **#1 棋盘状态管理** | 强依赖（上游，双重）| （1）通过 `@export var board_state: BoardState` 由 GameScene 注入引用，用于 `_get_fill_rate()` 查询（R3/R4）；（2）监听 `board_cleared` 信号触发 R4 全量刷新。须在 `_exit_tree()` 断连（见 F2）|
| **#15 游戏主 HUD** | 下游依赖 | HUD 需要候选区的槽位数据用于渲染。候选区提供 `get_shape_at()` 和 `is_slot_empty()` 查询接口 |

**反向依赖声明**（需在其他文档中体现）：
- #2 方块形状库：必须提供 `get_shapes(count, fill_rate)` 接口（已在 #2 GDD R4.1 定义）
- #5 输入处理系统：候选区槽位需设置 `MOUSE_FILTER_IGNORE`（已在 #5 GDD R1.2 规定）
- #6 方块放置与消除：放置后调用 `consume(slot_index)`（已在 #6 GDD R2.3 声明）；**#6 R2.4/R5 刷新策略需修订以对齐本 GDD 的逐槽补位**
- #1 棋盘状态管理：必须提供 `board_cleared` 信号（需补充至 #1 GDD）；候选区作为下游消费方需追加至 #1 GDD 下游依赖表

## Tuning Knobs

| 旋钮 | 当前值 | 安全范围 | 影响 |
|------|--------|---------|------|
| `CANDIDATE_SLOT_COUNT` | 3 | 2-4 | 槽位数量。少于 2 则策略深度不足（纯 RNG）；多于 4 则决策过载，玩家选择困难。registry 锁定为 3 |
| 补位延迟 | ≤ 1 帧（同步） | ≤ 1 帧 | 补位必须与消耗在同一帧完成，否则玩家会看到空槽闪烁 |
| 槽位间距 | 自适应（容器布局） | ≥ 16px | 槽位间最小间距。过小导致视觉拥挤，过大占用过多屏幕空间 |
| 候选区形状缩放系数 | **1.3×**（引用 #5 GDD 权威值）| 1.1–1.6× | 候选区形状相对棋盘格子的渲染放大倍率，影响触控精确感和可见性。**裁定（2026-04-28）**：采用 1.3× 方案（#5 input-handler.md Tuning Knobs 已定义为默认值）；1:1 方案在 iPhone SE（40px 格子）上违反 44dp 最小触摸目标要求，已否决 |

**无运行时可调参数**：候选区是纯机制系统，所有值在开发期固定。无需暴露给策划工具（槽位数量已通过 registry 锁定）。

## Visual/Audio Requirements

**视觉要求**：
- 每个候选槽位以与棋盘格子相同的尺寸渲染形状预览
- 空槽位显示为灰色占位符（边框色值需与背景对比度 ≥ 3:1，填充 alpha ≥ 0.2）。增加非颜色区分手段：虚线边框或内部"+"图标，确保色盲玩家可辨识
- 形状使用其在棋盘上的相同颜色渲染（BLUE=蓝，RED=红，GOLD=金）
- **拖拽期间**：被触摸的槽位 alpha 降至 ~0.3（过渡 ≤ 80ms），形状幽灵跟随手指移动（R8）
- 槽位被消耗时有短暂的"飞出"动画（形状向棋盘方向淡化消失），时长 ≤ 0.15s（与淡入合并为单次过渡）
- 补位的新形状有"淡入"动画（从透明到不透明），时长 ≤ 0.15s
- 全量刷新时 3 个槽位依次出现（依次延迟 0.08s，接近人类序列感知阈值 100ms），而非同时弹出

**音频要求**（由 #23 音频系统实现）：
- 槽位消耗：轻快的"拾取"音效（短促的高频音）
- 补位：柔和的"出现"音效（低频音）
- 全量刷新：特殊音效（区别于单次补位，表达"额外奖励"），建议配合触觉反馈

## UI Requirements

- **容器类型**：HBoxContainer 或等效的水平自动布局节点
- **最小触摸目标**：每个槽位 ≥ 44×44dp（移动端标准，见 technical-preferences.md）
- **mouse_filter**：所有候选槽位节点必须设置为 `MOUSE_FILTER_IGNORE`（参考 #5 输入处理系统 R1.2），确保触摸事件流穿透到 InputHandler 的 `_unhandled_input`
- **槽位标识**：每个槽位需暴露 `slot_index` 属性（0, 1, 2），供 BlockPlacementController 做 Slot hit-test 时识别被触摸的槽位
- **布局位置**：棋盘正下方，与棋盘底部间距 ≥ 16px
- **竖屏适配**：在小屏幕设备（iPhone SE 宽度 375px）上可等比缩放，不改变槽位数量
- **安全区域**：整体候选区容器需适配 DisplayServer 安全区域，不被系统 UI 遮挡

## Acceptance Criteria

| ID | 验收标准 | 前置条件 | 断言 | 测试类型 |
|----|---------|---------|------|---------|
| AC-01 | 初始填充 | 系统调用 initialize() | 3 个槽位全部非空，且每个槽位的 shape ≠ null | 单元 |
| AC-02 | 槽位消耗 | 直接调用 `candidate_area.consume(0)`（无需通过 InputHandler 或 BoardState） | `is_slot_empty(0) == true`，`_slots[0] == null` | 单元 |
| AC-03 | 即时补位 | Slot[0] 被消耗 | Slot[0] 在 `consume()` 调用返回时立即被填充（`is_slot_empty(0) == false`，不使用 `await` 或帧等待）| 单元 |
| AC-04 | 补位形状随机性 | 固定 ShapeLibrary RNG seed 为已知值（如 12345），fill_rate = 0.5。连续消耗并补位 10 次 | 收集每次补位返回的 shape ID，至少出现 2 种不同的 shape ID | 单元 |
| AC-05 | 棋盘清空全量刷新 | 使用 mock ShapeLibrary（固定返���序列，记录 initialize 后 Slot[0..2] 的 shape 实例为 [s0,s1,s2]）；mock BoardState 直接 emit `board_cleared` 信号 | `candidate_area_refreshed(RefreshReason.BOARD_CLEARED)` 已触发；3 个槽位全部非空；Slot[0..2] 的 shape 实例与刷新前记录的 [s0,s1,s2] 不同（mock 返回新的 shape 实例）| 集成 |
| AC-06 | 全量刷新触发条件 | mock BoardState（不 emit `board_cleared`）；在 GUT 中注册 signal_watcher；调用 `candidate_area.consume(0)` | `candidate_area_refreshed` 信号未触发（`assert_signal_not_emitted(candidate_area, "candidate_area_refreshed")`）；`slot_consumed(0)` 已触发（R3 正常执行）；`is_slot_empty(0) == false`（R3 补位完成）| 单元 |
| AC-07 | 空槽查询 | Slot[1] 为空 | `get_shape_at(1)` 返回 null，不报错 | 单元 |
| AC-08 | 多槽位查询 | Slot[0] 有形状，Slot[1] 为空，Slot[2] 有形状 | `get_all_shapes()` 返回长度为 2 的数组 | 单元 |
| AC-09 | 初始化状态保护 | 系统刚创建，未调用 initialize() | 所有槽位为空，`get_shape_at(x)` 返回 null | 单元 |
| AC-10 | 初始化完成信号 | initialize() 完成 | `initialized` 信号已触发，且 `state == READY` | 单元 |
| AC-11 | 槽位消耗信号 | 形状被放置 | `slot_consumed(slot_index)` 信号已触发，参数值正确 | 单元 |
| AC-12 | 全量刷新信号 | 棋盘清空（mock `BoardState.board_cleared` 信号） | `candidate_area_refreshed(RefreshReason.BOARD_CLEARED)` 信号已触发 | 集成 |
| AC-13 | 连续快速放置——每次消耗触发独立形状库调用 | 使用 mock ShapeLibrary（记录每次 `get_shapes()` 调用的 count 参数）；依次调用 `consume(0)`、`consume(1)`、`consume(2)`（无帧间隔）| mock `get_shapes` 被调用 4 次（initialize 1 次 + 各消耗 1 次）；第 2-4 次调用的 count 参数均为 1（非批量）；`is_slot_empty(0/1/2) == false` | 单元 |
| AC-14 | 游戏重开 | 调用重置方法 | 所有槽位清空后重新填充，状态回归 READY | 集成 |
| AC-15 | `get_all_shapes()` 返回副本 | 3 槽位全满，调用 `get_all_shapes()` 并修改返回数组内容 | 修改后再次调用 `get_all_shapes()`，返回结果未被修改（长度和内容与第一次一致）| 单元 |
| AC-16 | `get_shape_at` 越界保护 | 调用 `get_shape_at(-1)` 或 `get_shape_at(5)` | 返回 null，不崩溃 | 单元 |
| AC-17 | REFRESHING 状态可查询（触摸阻断由 InputHandler 负责）| mock BoardState emit `board_cleared` 进入 REFRESHING | `candidate_area.state == CandidateArea.State.REFRESHING`；`get_shape_at(0)` 返回刷新前记录的 shape 实例（非 null，数据未提前清空）；`get_shape_at(0)` 不崩溃。注：InputHandler 通过读取 `state != READY` 自行决定是否派发 `touch_drag_start`，属于 InputHandler 的测试职责 | 单元 |

## Open Questions

**OQ-1 — 棋盘清空事件的通知机制 — ✅ 已解决**

选择 **方案 A**（信号解耦）：候选区监听棋盘系统发出的 `board_cleared` 信号。候选区仅在 `state == READY` 时响应此信号，防止初始化阶段误触发。`board_cleared` 信号需由 #1 棋盘状态管理 GDD 补充定义。

**OQ-2 — 候选区槽位尺寸与棋盘格子的比例 — ✅ 已裁定（2026-04-28）**

采用 **1.3× 方案**（与 #5 input-handler.md Tuning Knobs 一致）。理由：1:1 方案下棋盘格子约 40px（320px / 8 列），低于移动端最小触摸目标 44dp；1.3× = 52px，满足 44dp 要求且与 input-handler.md 已 Approved 的默认值对齐。#15 游戏主 HUD 设计时以 1.3× 为基准布局，不重新开放此决策。
