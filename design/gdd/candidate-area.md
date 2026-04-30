# 方块候选区 (Candidate Area)

> **Status**: **Approved**（2026-04-29 — 5 次评审累计 32 Blocking 全部修复；creative-director 第 5 次修订验证 APPROVED）
> **Author**: design-system skill + review specialists
> **Last Updated**: 2026-04-29（第 5 次修订验证通过）
> **Implements Pillar**: **Pillar 1: 心流至上**（候选区的逐槽补位机制确保玩家"零等待"获取下一个工具，避免任何打断节奏的 RNG 抽取暂停） + **Pillar 3: 每次落子都是决策**（3 个可见形状把"被动接受 RNG"转化为"主动选择工具"，每次消耗都是有信息的决策）

## Overview

方块候选区是管理 3 个可见形状槽位的生命周期控制器。它从**方块形状库**请求形状批次，向玩家展示当前可用的候选方块，在形状被放置后填充空槽，并在棋盘清空时触发全量刷新。它是玩家与消除循环之间的策略接口 —— 玩家通过"选择用哪个形状"做出每步决策，候选区的可见性将随机输入转化为可规划的策略资源。

## Player Fantasy

**"尽在掌中的掌控感"** —— 玩家面前始终陈列着 3 个明确的工具选项，没有突如其来的未知方块。候选区消除了"被 RNG 突袭"的挫败感，让玩家感到自己在做**有信息的选择**而非被动接受。

参考俄罗斯方块系统的 Next 队列，但升级为"3 个工具随时待命"的主动决策点：玩家不是在被动等待"下一个是什么"，而是在管理一组可用的形状资源。候选区的可见性将随机输入转化为可规划的策略资源。逐槽补位机制保证玩家在**正常游戏流程下永远有 3 个选项在手**——直接服务 **Pillar 1（心流至上）**：消耗后立即补位，无任何"等待下一波"的节奏断点。3 个可见形状把"被动接受 RNG"转化为"主动选择工具"，每次消耗都是有信息的决策——这是 **Pillar 3（每次落子都是决策）** 的实现基础。

> **承诺范围说明**："永远 3 槽"建立在 #2 形状库（无限池设计）正常工作的前提下。R7 空池处理是失败安全网（fail-safe），仅在形状库异常时（如配置错误导致权重全为 0）触发——MVP 阶段经形状库 GDD 设计保证不会发生。Player Fantasy 描述的是正常路径体验，R7 是健壮性兜底，二者并不矛盾。

## Detailed Design

### Core Rules

**R1 — 槽位数量与布局**

候选区固定包含 `CANDIDATE_SLOT_COUNT = 3` 个槽位（registry 锁定值）。槽位水平排列于棋盘下方，间距均等。每个槽位可容纳一个 `ShapeData` 实例。

**R2 — 初始填充（游戏开始时）**

游戏开始时，调用 `ShapeLibrary.get_shapes(count=CANDIDATE_SLOT_COUNT, fill_rate=0.0)` 获取 3 个形状，按返回顺序依次填入槽位 Slot[0..2]。

**R3 — 槽位消耗（形状被放置后）**

当 BlockPlacementController（#6）成功完成放置结算后，调用 `candidate_area.consume(slot_index)`。该方法的执行步骤如下，**步骤 3-5 包含完整的"是否补位"决定机制**：

1. 候选区将该槽位置空（`_slots[slot_index] = null`）
2. 候选区同步 `emit slot_consumed(slot_index)`
3. **将该槽位的补位任务入队 `_pending_supplements`**（不立即执行）：候选区不直接判断棋盘是否清空（那是 #6 的职责），而是把 slot_index 加入待补位集合，**通过 `call_deferred("_resolve_pending_supplements")` 推迟到帧末统一执行**——这给了 #6 在同帧中按 R3.4.1 时序契约 emit `board_cleared` 的窗口
4. **若同帧后续收到 `board_cleared` 信号**：`_on_board_cleared` 同步回调中调用 `_pending_supplements.clear()` 取消所有待补位任务（R4 全量刷新将接管所有槽位）
5. **帧末 `_resolve_pending_supplements()` 执行**：遍历 `_pending_supplements` 中残留的 slot_index，对每个调用 `ShapeLibrary.get_shapes(count=1, fill_rate=_get_fill_rate())` 补位
   - 若 `_pending_supplements` 已被 R4 清空（步骤 4 触发）：方法直接返回，无补位发生
   - 若形状库无法返回形状（空池）：进入 **R7 空池处理**

**`_pending_supplements` 数据结构**：
- 类型：`Dictionary[int, bool]`（key 为 slot_index，value 占位）；选用 Dictionary 而非 Array 是为了**幂等性**——同一个 slot_index 同帧多次入队（理论不可能但作为契约）也只会补位一次
- 帧末 `_resolve_pending_supplements()` 执行后**必须清空**（无论是否实际补位），防止跨帧残留
- `_on_board_cleared` 调用 `_pending_supplements.clear()` 是**唯一允许**的外部清空路径

**为何用 `call_deferred` 而非立即补位**：Godot 信号在同帧内是**同步广播**——若候选区在 step 3 立即补位，#6 还来不及 emit `board_cleared`，候选区就已新填充槽位；R4 全量刷新随后会覆盖刚补的形状，造成"补位→覆盖"视觉噪声且违反 R3.5 时序契约的设计意图。`call_deferred` 把决定推迟到所有同帧信号都广播完毕的"帧末执行队列"，此时 R4 是否触发已确定。

**Godot 同帧执行顺序保证**：
1. `block_ctrl.consume(...)` 同步执行 → `slot_consumed` 同步广播 → 候选区 step 3 入队 `_pending_supplements`
2. 同一帧 `block_ctrl` 后续代码 `if board_state.get_occupied_count() == 0: emit board_cleared` 同步执行 → `_on_board_cleared` 同步执行 step 4 清空队列
3. **帧末**（所有 `_process` / `_physics_process` 完成、当前 `idle_time` 阶段结束后），引擎统一处理 `call_deferred` 队列 → `_resolve_pending_supplements` 执行
   - Godot 4.6 的 `call_deferred` 入队顺序按调用顺序，但**与 `_process` 完成顺序一致**——本场景下整个 R3 处理流在同一调用栈中完成，`_resolve_pending_supplements` 必然在所有同步信号广播之后执行

**fill_rate 计算**：`_get_fill_rate()` 为内部辅助方法：
```gdscript
func _get_fill_rate() -> float:
    var total: int = board_state.get_width() * board_state.get_height()
    if total <= 0:
        return 0.0  # 防御：理论上不发生（GRID_WIDTH/HEIGHT ≥ 6）
    return float(board_state.get_occupied_count()) / float(total)
```
（`board_state` 通过 `@export` 由 GameScene 注入，见 Dependencies）

**R3 调用时刻语义（2026-04-29 第 4 次评审 B3 修订 — 跨系统契约）**：

`candidate_area.consume(slot_index)` **必须由 BlockPlacementController 在棋盘状态写入完成之后调用**（即 R3 步骤 3-5 中 `_get_fill_rate()` 读取的是"放置后"的占用率）。理由：
- BlockPlacementController R3.4 执行顺序为 (a) 写入棋盘 → (b) 调用 `candidate_area.consume()` → (c) 消除检测 → (d) emit `board_cleared`
- 因此候选区 R3 step 5 帧末调用 `_get_fill_rate()` 时，`board_state.get_occupied_count()` 已包含本次放置的格数（但若 R4 触发，候选区不会执行 step 5）
- **fill_rate 边界值**：放置 5 格大形状会让 fill_rate 瞬间增加 5/64 ≈ 0.078；接近满盘时（fill_rate ≥ 0.85），单次放置后 fill_rate 可能跨越 0.92，影响 ShapeLibrary 的权重逻辑（ADR-0006）
- 该契约由 #6 GDD R3.4 执行顺序保证；候选区不主动验证（信任契约）

**`_resolve_pending_supplements` 执行时刻不变量（2026-04-29 新增）**：

```
对每个 slot_index ∈ _pending_supplements 残余项：
  断言 _slots[slot_index] == null  # step 1 后槽位为空
  shape = ShapeLibrary.get_shapes(1, _get_fill_rate())[0]
  _slots[slot_index] = shape  # 若 shape 为 null，进入 R7
```

`_get_fill_rate()` 在 `_resolve_pending_supplements` 中调用，此时 board_state 的占用率为"放置后但消除前"还是"消除后"取决于 #6 的同帧执行顺序——按 R3.4 步骤序列 (a)→(b)→(c)→(d)，候选区 step 3 入队发生在 (b)；step 5 在帧末执行；消除检测 (c) 在 (b) 与 (d) 之间同步执行。**因此 step 5 调用 `_get_fill_rate()` 时，board_state 已反映消除后的占用率**（这是有利的——消除后 fill_rate 下降，ShapeLibrary 偏向小形状的 RNG 偏置不再触发）。

**R3.5 — 同帧信号时序契约（跨系统约束清单）**

R3 步骤 3-5 的延迟补位机制依赖以下**跨系统契约**——契约违反时 GDD 指定的行为不再成立：

| # | 契约 | 责任方 |
|---|------|--------|
| C1 | `slot_consumed(slot_index)` 必须早于 `board_cleared` 在同一帧 emit | BlockPlacementController（#6）|
| C2 | `board_cleared` 仅在本次放置导致 `BoardState.get_occupied_count() == 0` 时 emit；非每帧广播 | BlockPlacementController（#6）|
| C3 | `_on_board_cleared` 必须在收到信号时**同步**调用 `_pending_supplements.clear()` 而非 `call_deferred` | CandidateArea（本系统）|
| C4 | `_resolve_pending_supplements` 仅由 `call_deferred` 路径调用，禁止外部直接调用 | CandidateArea（本系统）|

**机制完整描述**：见 R3 步骤 3-5（已完整记录入队/清空/帧末执行的推导链），R3.5 不重复，仅锁定契约清单。

**违约后果**：
- 违反 C1（#6 反序 emit）→ 候选区先在帧末补 1 个形状再被 R4 全量覆盖，违反 Pillar 1 视觉清洁
- 违反 C2（每帧广播）→ 候选区每次放置都进入 REFRESHING，R3 逐槽补位失效
- 违反 C3（异步清空）→ `_resolve_pending_supplements` 帧末执行时 `_pending_supplements` 仍非空，导致 R4 完成后再补 1 个形状到已被覆盖的槽位
- 违反 C4（外部调用）→ 状态机不变量破坏

**契约保护**：ADR-0002 "Signal Emission Ordering Contracts" 子节锁定 C1/C2；本 GDD AC-13 + AC-23（新增，见 Acceptance Criteria）覆盖 C1 信号顺序断言；C3/C4 由实现侧代码审查保证（控制清单 control-manifest.md 应纳入）。

**R4 — 棋盘清空触发全量刷新（事件驱动）**

当棋盘被完全清空（`BoardState.get_occupied_count() == 0`）时：
- 触发机制：监听 **BlockPlacementController（#6）** 发出的 `board_cleared` 信号（OQ-1 方案 A，事件驱动）。**重要**：信号源不是 BoardState（#1 GDD R3.5 明确"BoardState 不发射信号"），是 #6 BlockPlacementController 在放置结算后判定 `BoardState.get_occupied_count() == 0` 并 emit。
- 候选区收到 `board_cleared` 信号后执行：
  1. **终止当前正在播放的补位/淡入动画**：若存在尚未完成的 R3 补位 Tween（`tween.is_valid() == true`），调用 `tween.kill()` 立即切断（Godot Tween API；ADR-0005 Non-Blocking Animation 兼容）。被切断的形状视觉立即恢复至 alpha=0（即刻变为空），让位给步骤 4 的全量淡入。**目的**：避免新旧形状叠加显示。
  2. 丢弃当前候选区所有 3 个形状（`_slots[0..2] = null`，释放 ShapeData 引用）
  3. 调用 `ShapeLibrary.get_shapes(count=CANDIDATE_SLOT_COUNT, fill_rate=current_fill_rate)` 获取全新的 3 个形状
     - **`current_fill_rate` 显式定义**：`current_fill_rate = _get_fill_rate()`，即调用 `ShapeLibrary.get_shapes()` 那一刻 `_get_fill_rate()` 的返回值。由于本步骤发生在 `board_cleared` 之后，`BoardState.get_occupied_count() == 0`，因此 `current_fill_rate` 理论上必然为 0.0（除非 BoardState 在信号广播窗口期被并发修改，MVP 单线程无此风险）。
     - **断言保护**（2026-04-29 第 4 次评审 B3 修订）：实现必须 `assert(is_zero_approx(_get_fill_rate()), "R4 entered but board not empty")`。**禁止** `== 0.0` 直接浮点比较——`_get_fill_rate()` 返回 `float`，通过 `int / float` 计算而来，理论上对整型 0 除任意正整型应得字面 `0.0`，但若未来 ShapeLibrary 接口改用累计加权或 `_get_fill_rate()` 内部加入修正项，浮点精度无法保证严格 `== 0.0`。`is_zero_approx()` 是 Godot 4 内置浮点零判定（容差 `0.00001`），是 Godot 4 的惯用法。
  4. 依次填入 Slot[0..2]
  5. 触发信号 `candidate_area_refreshed(reason=RefreshReason.BOARD_CLEARED)`

**与 R3 的关系**：本规则与 R3 通过 R3.5 时序契约协同——`slot_consumed` 必须先于 `board_cleared` 同帧 emit，候选区收到 `board_cleared` 时已知 R3 步骤 4 被跳过（见 R3 步骤 3）。棋盘清空是游戏最大的奖励时刻，R4 全量刷新独占视觉舞台——玩家看到的是完整的"全部换新"体验，而非"补位→覆盖"的噪声序列。该体验直接服务 Pillar 1（流畅节奏）与 Pillar 3（决策可见性，3 个新工具立即可用）。

> **注意**：#6 GDD R2.4（"当且仅当 3 个 Slot 全为 Empty 时刷新"）与本条冲突。#6 GDD 需要修订以对齐本 GDD 的逐槽补位策略（详见 docs/architecture/change-impact-2026-04-29-candidate-area.md Step 2）。本 GDD 经第 1 次评审决议为权威文档。

**R5 — 槽位数据模型**

每个槽位维护以下状态：
- `shape: ShapeData` — 当前形状数据（未赋值时为 null；GDScript 4 中 Object 子类变量天然可为 null，无需 `| null` 注解）
- `slot_index: int` — 槽位索引（0, 1, 2）

**实现约束**：内部槽位容器使用 `Array[Variant]`（或等价的非类型化 `Array`），以允许存储 null 表示空槽。例如：`var _slots: Array[Variant] = [null, null, null]`。**理由（精确表述）**：GDScript 4 的类型化数组（如 `Array[ShapeData]`）允许其元素类型为 Object 子类时存储 null（Object 引用天然可为 null），但当数组中存在 null 时，部分迭代/筛选惯用法（如 `for s in _slots: s.method_call()`）必须显式 null 检查，且类型化数组的"元素类型 = ShapeData"语义会让阅读者误认为 null 不可出现。改用 `Array[Variant]` 是**意图明示**——明确告诉阅读者"此数组合法包含 null"，并使 `_slots[i] == null` 检查成为强制要求。这是可读性而非编译合法性约束。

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

**R6.1 — 测试钩子接口（2026-04-29 第 4 次评审 B5 新增 — GDD 显式定义）**

为了让 AC-19/22/23 在 GdUnit4 headless 环境下可执行，候选区**必须**暴露以下测试钩子接口。这些方法以 `_` 前缀标识为 "internal but accessible"（不属于公开 API，但测试代码可访问）：

```gdscript
# 仅供测试代码调用——不在生产代码路径中使用
func _get_dim_tween_for_test(slot_index: int) -> Tween
    # 返回当前 slot 的 DIMMED 过渡 Tween；若无活跃 Tween 返回 null
func _get_supplement_tween(slot_index: int) -> Tween
    # 返回当前 slot 的 R3 补位淡入 Tween；若无活跃 Tween 返回 null
func _get_pending_supplements_for_test() -> Dictionary
    # 返回 _pending_supplements 的副本（防止测试代码意外修改）；用于 AC-23 断言
```

**实现约束**：
- 测试钩子在 `Engine.is_editor_hint()` 或 `OS.is_debug_build()` 下可用；Release 构建可移除（不影响生产逻辑）
- 测试钩子返回**当前活跃**的 Tween 实例引用，**不持有跨帧状态**（Tween 完成后引用会被 Godot 自动失效，调用 `is_valid()` 应返回 false）
- 不暴露 `_pending_supplements` 的可变引用——`_get_pending_supplements_for_test()` 返回 `dict.duplicate()` 副本

> **为什么 GDD 必须定义测试钩子**：AC 中"断言 Tween 状态"等语句若没有访问路径，实现者会写出"看似可执行但实际无法访问"的测试代码。GDD 定义钩子接口让 AC 与实现强绑定，避免实现者绕过测试要求。

**R8 — 拖拽期间槽位视觉状态（4 阶段）**

当玩家触摸候选槽位并开始拖拽时（`touch_drag_start` 信号触发后）：

1. **touch start**：被触摸的槽位立即进入"DIMMED"状态——原形状 `modulate.a` 由 1.0 降至 0.3（Tween，**时长 80ms，曲线 EASE_OUT**），保持位置不变。给玩家"它还在那但已经被提起"的心理模型（参照 Block Blast）
2. **drag 进行中**：槽位保持 DIMMED（alpha=0.3）状态。形状幽灵（drag preview）由 BlockPlacementController 创建并跟随手指移动；若手指返回候选区上方且仍在原 slot 矩形范围内，**槽位视觉状态保持 DIMMED 不变**，形状幽灵保持显示，等待玩家二次决定
3. **放置成功**：槽位从 DIMMED 跳过过渡直接变为 EMPTY（`_slots[i] = null`，R3 触发），形状幽灵由 #6 释放，候选区进入补位流程（R3 步骤 4）；空槽视觉态由 R3 补位的淡入动画自然覆盖（无独立 EMPTY 视觉过渡）
4. **取消恢复（手指释放在 cancel 区或滑出可放置区域）**：槽位 `modulate.a` 由 0.3 恢复至 1.0（Tween，**时长 80ms，曲线 EASE_OUT**），与 #6 的形状幽灵回弹动画**同步触发并同步结束**（共享 80ms 时长，避免视觉错位）；形状数据保持原 slot 不变

**过渡时长权威值**：

| 阶段 | 过渡 | 时长 | 曲线 | 实现方 |
|------|------|------|------|--------|
| touch start | alpha 1.0 → 0.3 | **80ms** | EASE_OUT | CandidateArea |
| 取消恢复 | alpha 0.3 → 1.0 | **80ms** | EASE_OUT | CandidateArea |
| 放置成功 | DIMMED → EMPTY（无过渡）| 0ms（瞬间）| — | CandidateArea |

80ms 与 #5 input-handler.md Player Fantasy "立即响应"阈值一致（≤ 100ms 用户感知为即时）。

**形状幽灵规格（drag preview）**：

虽然形状幽灵由 BlockPlacementController（#6）实现，但本 GDD 作为视觉规范的所有者明确规格——确保 #6 实现时无歧义：

| 参数 | 值 | 说明 |
|------|---|------|
| 起始位置 | 触摸点（手指中心）作为幽灵锚点；幽灵几何中心对齐至触摸点 | 玩家感知"形状在指尖" |
| 起始 alpha | 0.85 | 半透明，让玩家看到棋盘网格 |
| **起始缩放** | **1.0×（与棋盘格子尺寸一致）**| 见下方"尺寸切换规格"节，跨候选区 1.3× → 棋盘 1.0× 的过渡设计 |
| 跟随策略 | 实时跟随触摸点（每帧 update，无平滑插值） | 避免"漂浮感"延迟 |
| 取消回弹 | 从当前位置 Tween 回到原 slot 几何中心，时长 80ms，曲线 EASE_OUT | 与 R8 step 4 同步 |
| 释放层 | 在 BlockPlacementController 的拖拽控制层（CanvasLayer 或专用 Node2D）渲染，**位于候选区之上** | 防止被候选区遮挡 |

**尺寸切换规格（2026-04-29 第 4 次评审 B2 修订 — 三方专家独立指出）**：

候选区槽位以 1.3× 显示形状（提升触控可见性，见 Tuning Knobs），而幽灵以 1.0× 显示（匹配棋盘格子）——这是 23% 的尺寸差。本 GDD 明确切换时机和方式以避免视觉跳变：

| # | 阶段 | 候选区 slot 显示 | 幽灵显示 | 方式 |
|---|------|-----------------|---------|------|
| 1 | touch start 前 | 形状 1.3× alpha=1.0 | （无幽灵）| — |
| 2 | touch start 瞬间 | slot 进入 DIMMED（alpha 1.0→0.3，80ms 过渡）| **幽灵立即创建并渲染为 1.0× alpha=0**（不可见）| 幽灵从手指位置即刻以 1.0× 比例诞生但尚不可见 |
| 3 | touch start 后 80ms | slot DIMMED 完成（alpha=0.3）| **幽灵 alpha 由 0 平滑过渡到 0.85**（80ms EASE_OUT，与 slot DIMMED 同步）| 幽灵从透明渐显为半透明，**始终 1.0× 尺寸**——无尺寸过渡，因为玩家初见即 1.0× |
| 4 | drag 进行中 | slot 保持 DIMMED | 幽灵 1.0× alpha=0.85 跟随手指 | — |
| 5 | 放置成功 | slot 变 EMPTY，R3 启动 | 幽灵在落点淡出（80ms）| — |
| 6 | 取消恢复 | slot alpha 0.3→1.0（80ms EASE_OUT）| 幽灵 Tween 回 slot 中心，到达时 alpha 0.85→0（80ms EASE_OUT，与 slot 恢复同步）| **幽灵保持 1.0×**，不放大回 1.3×——因为 slot 内的 1.3× 形状预览已恢复 alpha=1.0 接管视觉位置 |

**关键设计决策**：玩家**永远不看到同一个形状以两种尺寸同时显示**——slot 的 1.3× 形状与幽灵的 1.0× 形状是两个独立视觉对象（slot 是"预览图"，幽灵是"实物"）。touch start 时，slot 形状不缩小（保持 1.3× 但 alpha 降到 0.3 暗化），幽灵从透明渐显为 1.0× 半透明。玩家心智模型："1.3× 是橱窗里的展品（预览），1.0× 是我手里的实物"——两者尺寸不同是合理的（实物比展品小）。

**为什么不用尺寸过渡动画**：尺寸 Tween 会让玩家感知到"形状在变"，反而打破"展品 → 实物"心智模型；alpha 过渡更自然（"实物从展品中浮现"）。该决策在 prototype 阶段已通过同类参照验证（Block Blast 等使用相同模式）。

**实现要求**：
- `#6 BlockPlacementController` 实现幽灵时**必须以 1.0× 起始缩放创建**，不应实现"从 1.3× 缩到 1.0×"的过渡
- 候选区 slot 内的形状**保持 1.3× 尺寸**，仅通过 alpha 表达 DIMMED/NORMAL 状态
- 幽灵的 alpha 渐显（步骤 3）与 slot 的 DIMMED 过渡（步骤 2）**必须同步**——使用同一 80ms Tween 时长，由 #6 与 CandidateArea 各自启动各自的 Tween（无需跨系统同步机制，时长一致即可视觉同步）

> **实现约束**：本规则定义候选区槽位的视觉状态（DIMMED/NORMAL/EMPTY）。形状幽灵的实例化、跟随、吸附、回弹由 BlockPlacementController（#6 GDD）实现，但**必须遵守上述规格**——这是跨 GDD 的视觉契约，记入 #6 修订（详见 change-impact 报告 Step 2）。

**R7 — 空池处理（fail-safe，理论上不发生）**

当形状库无法返回足够形状时（理论上不应发生——#2 形状库 GDD 设计为无限池；仅在配置错误如全色权重 0 时才触发）：
- 记录警告日志 `push_warning("CandidateArea: shape pool exhausted at slot %d" % slot_index)`
- 该槽位保持为空（`_slots[slot_index]` 仍为 null）
- **状态机不卡死**：候选区**仍然进入 READY 状态**（即使存在空槽）。`READY` 状态的语义重新定义为"不在 INITIALIZING/REFRESHING 中"，**不要求"全槽满"**——空槽合法存在时，状态机通过 R3/R4 的下次触发机会重新尝试补位（每次 `slot_consumed` 后 R3 步骤 4 都会重试 `get_shapes`，若形状库恢复供应则空槽会被填补）
- **R3 入口的空槽容忍**：R3 步骤 1（"该槽位变为空"）允许 `_slots[slot_index]` 已为 null 时被再次 `consume`（应理解为玩家不可能消耗已空槽——InputHandler 通过 `is_slot_empty` 检查阻断；此处仅描述底层数据层的容忍性）
- **不触发 Game Over**：候选区不参与失败判定，由 #6 软失败系统（`fill_rate ≥ threshold`）和 #1 棋盘满系统独立处理
- **不阻塞 R4 全量刷新**：空池下若 `board_cleared` 触发 R4，R4 步骤 3 调用 `get_shapes(3, fill_rate=0)` 仍可能返回少于 3 个形状（如返回 0 个）；此时 `_slots[0..2]` 全为 null，候选区仍 emit `candidate_area_refreshed` 并回到 READY 状态。下次 R3 触发时会再尝试

**与 Player Fantasy 的关系**：R7 是失败安全网（fail-safe），承诺范围是"形状库正常工作时永远 3 槽"——形状库异常时空槽合法存在但极罕见，状态机保持响应而非死锁。

### States and Transitions

候选区系统有四种状态：

| 状态 | 描述 | 进入条件 | 退出条件 |
|------|------|---------|---------|
| **INITIALIZING** | 初始填充中，不可交互 | 系统创建 | 3 个槽位**尝试填充完毕**（形状库返回的数量，可能少于 3 个时仍进入 READY，见 R7）|
| **READY** | 正常运作，可被玩家交互（**允许存在空槽**——R7 空池路径合法）| 初始填充流程结束（无论结果如何）| 棋盘清空收到 `board_cleared` / 场景切换 |
| **REFRESHING** | 棋盘清空全量刷新中，不接受新触摸 | 收到 `board_cleared` 信号 | 形状数据写入流程结束（即使 R7 空池导致部分槽位仍为 null）；视觉淡入在 READY 状态下异步播放，不阻塞输入 |
| **DESTROYED** | 系统销毁 | 场景切换 / Node 释放 | — |

**状态转换图**：

```
[CREATED] → initialize() → [INITIALIZING]
[INITIALIZING] → fill flow completes → [READY]   (即使空池导致少于 3 槽，仍进入 READY；R7 fail-safe)
[READY] → slot consumed (no board_cleared) → [READY]   (自循环：R3 逐槽补位)
[READY] → slot consumed + board_cleared (同帧) → [REFRESHING] → fill flow completes → [READY]
[READY] → scene change / queue_free → [DESTROYED]
[REFRESHING] → 不接受新触摸；视觉淡入异步在下一 READY 状态播放
```

**关键约束**：
- `INITIALIZING` 状态下不接受触摸查询（由 InputHandler 通过 `state != READY` 阻断）
- `REFRESHING` 状态下不接受新触摸；R3 补位若进行中，其 Tween 在 R4 步骤 1 被 `kill()`（数据立即清零，让位 R4）
- `READY` 状态 = 不在 REFRESHING/INITIALIZING/DESTROYED 中；**允许存在空槽**（R7 空池下合法存在；空槽不阻断 READY 进入）
- 数据补位必须在同一帧内完成（≤ 16.6ms）；视觉淡入 ≤ 0.15s 在 READY 状态下异步播放，不持有 REFRESHING
- **R7 不死锁约束**：即使 `get_shapes` 返回 0 个形状，状态机仍必须从 INITIALIZING/REFRESHING 退出至 READY（退出条件是"流程结束"而非"全槽满"）

**PAUSED / GAME_OVER 处理**：候选区系统本身不管理 PAUSED / GAME_OVER 状态——这些由上层场景控制器处理。候选区仅响应 `slot_consumed` 和 `board_cleared` 信号。视觉冻结由 HUD 层控制。

### Interactions with Other Systems

| 交互方 | 数据流入 | 数据流出 | 接口所有者 |
|--------|---------|---------|-----------|
| **#2 方块形状库** | 调用 `get_shapes(count, fill_rate)` 请求形状 | 无 | 方块形状库 |
| **#5 输入处理系统** | `touch_drag_start(finger_id, grid_pos)` 信号（无 `source_slot`，已移除）；Slot hit-test 由 BlockPlacementController 根据触摸位置自行判断 | 消费时触发 `slot_consumed(slot_index)` 信号 | 双方共享 |
| **#6 方块放置与消除** | (1) BlockPlacementController 调用 `consume(slot_index)` 驱使候选区置空 + emit `slot_consumed`；(2) 候选区监听 #6 emit 的 `board_cleared` 信号触发 R4 | 候选区 emit `slot_consumed(slot_index)`；emit `candidate_area_refreshed(reason)` | **board_cleared 由 #6 拥有**（见 R3.5 信号时序契约）|
| **#1 棋盘状态管理** | 通过 `@export` 注入 `BoardState` Resource 引用；调用 `get_occupied_count()` / `get_width()` / `get_height()` 计算 fill_rate（R3 步骤 4）| 无（候选区不写入 BoardState）| 棋盘系统提供数据接口；**不发射 board_cleared 信号**（#1 GDD R3.5 纯数据层定位）|
| **#15 游戏主 HUD** | 提供候选区形状数据用于渲染槽位 UI | 无 | 候选区 |

**关键变更（2026-04-29 第 3 次评审修订）**：先前版本错误地将 `board_cleared` 信号源标注为 #1 棋盘状态管理。该信号实际由 #6 BlockPlacementController 在放置结算后判定 `BoardState.get_occupied_count() == 0` 时 emit。#1 BoardState 仅作为纯数据层提供查询接口（R3.5 约束）。详见 docs/architecture/change-impact-2026-04-29-candidate-area.md。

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

全量刷新由事件驱动，非状态查询。当 **BlockPlacementController（#6）** emit `board_cleared` 信号时触发 R4：

```gdscript
# 候选区在 _ready() 中连接信号（block_placement_controller 通过 @export 由 GameScene 注入）
@export var block_placement_controller: BlockPlacementController
@export var board_state: BoardState

func _ready() -> void:
    block_placement_controller.board_cleared.connect(_on_board_cleared)

# _exit_tree() 中显式 disconnect 是清晰的资源释放契约
func _exit_tree() -> void:
    if block_placement_controller != null and \
       block_placement_controller.board_cleared.is_connected(_on_board_cleared):
        block_placement_controller.board_cleared.disconnect(_on_board_cleared)
```

> **`_exit_tree` disconnect 的精确理由**：Godot 4 中 Node 间的信号连接在 Node 进入 SCENE_TREE_REMOVING 时由引擎管理（自动清理 Callable）；但本场景下 `block_placement_controller` 是兄弟 Node（非候选区子节点），**两者生命周期不绑定**——若候选区先于 controller 释放（如局部 queue_free 而非整体场景切换），controller 仍持有指向已释放 Node 方法的 Callable，下次 `board_cleared` emit 时引擎会调用 `is_valid() == false` 的 Callable 并打印警告（不崩溃，但污染日志且可能掩盖真实问题）。**显式 disconnect 是清晰的"我已不需要这个信号"契约**——避免依赖引擎隐式清理顺序，使资源管理意图明示。这与"防崩溃"是不同维度——是工程清晰性而非崩溃避免。

| 变量 | 值范围 | 说明 |
|------|--------|------|
| `board_cleared` 信号 | 事件 | **由 #6 BlockPlacementController 发射**（详见 #6 GDD R6.4 修订）；本 GDD 不重复定义信号契约 |
| `candidate_area.state` | READY | 仅 READY 状态下响应此信号；INITIALIZING/REFRESHING 下忽略（防止初始化阶段误触发）|

**判定逻辑**：收到 `board_cleared` 信号时，候选区立即进入 REFRESHING 状态，执行 R4 全量刷新。不再使用状态查询公式。

> **注意**：若 BlockPlacementController 在初始化阶段（首次结算前）误 emit `board_cleared`，候选区会在 INITIALIZING 状态下忽略此信号。一旦 INITIALIZING → READY 转换完成，后续 `board_cleared` 才会被处理。

**F3 — 形状请求数量（按场景）**

候选区在三种场景调用 `ShapeLibrary.get_shapes(count, fill_rate)`，`count` 参数按场景固定：

| 场景 | 触发规则 | `count` 值 | `fill_rate` 来源 |
|------|---------|-----------|------------------|
| 初始填充 | R2 | `CANDIDATE_SLOT_COUNT`（即 3）| `0.0`（开局棋盘空）|
| R3 逐槽补位 | R3 步骤 4（每次消耗一个槽位）| **`1`**（不批量；每槽独立调用）| `_get_fill_rate()` 调用时刻的返回值（即 `占用格数 / 总格数`）|
| R4 全量刷新 | R4 步骤 3（棋盘清空触发）| `CANDIDATE_SLOT_COUNT`（即 3）| `_get_fill_rate()` 调用时刻的返回值；**理论上必然为 0.0**（R4 进入条件即 `get_occupied_count() == 0`）|

**关键设计决策**：R3 不使用"累积空槽 → 批量请求"模式（即不存在 `count = 累积空槽数` 的批量补位）。每个 `slot_consumed` 触发一次独立的 `get_shapes(1, ...)` 调用——这保证了 RNG 序列与玩家放置顺序严格 1:1 对应（便于测试可复现，见 AC-13）。

**与 R3/R4 实现的对齐**：
- R3 步骤 4 代码：`shape_library.get_shapes(count=1, fill_rate=_get_fill_rate())` —— 与表中 R3 行一致
- R4 步骤 3 代码：`shape_library.get_shapes(count=CANDIDATE_SLOT_COUNT, fill_rate=_get_fill_rate())` —— 与表中 R4 行一致

**注**：先前版本的"`request_count = min(CANDIDATE_SLOT_COUNT, available_empty_slots)`"装饰公式被删除——它暗示存在批量补位逻辑（`min` 用于裁剪空槽数），但实际 R3 是每槽独立调用，`min` 永远只在 `available_empty_slots == 1` 时返回 1，与代码实现脱节。改为按场景表述消除歧义。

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

最后一个形状被放置后棋盘恰好清空——这是 R3.5 时序契约最关键的应用场景：
- BlockPlacementController 完成放置结算后，**先**调用 `candidate_area.consume(slot_index)`（候选区 emit `slot_consumed`，但 R3 步骤 4 的补位由 `call_deferred` 推迟决定）
- BlockPlacementController **同帧后续**判定 `board_state.get_occupied_count() == 0` → emit `board_cleared`
- CandidateArea `_on_board_cleared` 收到信号，设置标志位令 R3 推迟的补位**不再执行**（避免"补 1 个再覆盖"），进入 REFRESHING 状态执行 R4
- 执行 R4 全量刷新：丢弃所有 3 个槽位（其中 1 个已为 null），补充 3 个全新形状
- 视觉表现：被放置的槽位直接变为 EMPTY（无补位动画），随即 R4 交错淡入 3 个新形状（0.08s 间隔）
- **仪式感保护**：棋盘清空由 R4 独占视觉舞台，玩家感知到完整的"全部换新"奖励时刻——服务 Pillar 1（节奏不打断）+ Pillar 3（决策可见性立即重启）

**E9 — 拖拽中 `board_cleared` 信号到达（极端边界）**

玩家正在拖拽候选形状（任意槽位），同时其他原因导致棋盘清空（如**计时器/被动消除**等理论可能但 MVP 不存在的机制）：
- CandidateArea 进入 REFRESHING 状态，执行 R4 全量刷新（覆盖所有槽位，包括被拖拽对应的槽位）
- BlockPlacementController 仍持有被拖拽 ShapeData 的引用——GDScript 引用计数保证对象不被过早释放（旧 ShapeData 不会被 GC，直到 #6 释放最后引用）
- BlockPlacementController 收到 `candidate_area_refreshed(BOARD_CLEARED)` 信号后，应立即取消当前拖拽：emit `touch_drag_interrupted(&"board_cleared")`（参见 #5 InputHandler 信号定义），释放持有的 ShapeData 引用，幽灵以正常 80ms 回弹动画消失（不需要回到原 slot——slot 已被 R4 全量覆盖）
- **MVP 阶段适用性**：MVP 中 `board_cleared` **仅由"放置后立即清空"触发**（即 E6 路径），玩家正在拖拽时棋盘不可能自发清空——E9 仅作 fail-safe 边界防御。Vertical Slice 引入被动机制后此场景才可能实际发生
- **跨 GDD 责任**：拖拽取消 + 幽灵回收的视觉序列由 #6 实现并测试；本 GDD 仅声明候选区数据层在 E9 下保持 REFRESHING → READY 转换的健壮性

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
| **#5 输入处理系统** | 协作依赖 | `touch_drag_start(finger_id, grid_pos)` 信号；候选区槽位设置 `MOUSE_FILTER_IGNORE` 让输入系统消费触摸事件（详见 #5 GDD R1.2）|
| **#6 方块放置与消除** | 强依赖（上下游双重）| (1) **`board_cleared` 信号源**：候选区监听 #6 BlockPlacementController emit 的 `board_cleared` 触发 R4 全量刷新；(2) #6 调用 `candidate_area.consume(slot_index)` 驱动 R3；(3) **刷新策略已统一为本 GDD 的逐槽补位**（#6 GDD R2.4/R5 需修订以对齐）；(4) R3.5 同帧信号时序契约由 #6 实现保证。须在 `_exit_tree()` 断连（见 F2）|
| **#1 棋盘状态管理** | 强依赖（上游，纯数据查询）| 通过 `@export var board_state: BoardState` 由 GameScene 注入引用，用于 `_get_fill_rate()` 查询（R3/R4）。**不监听 BoardState 信号**——#1 GDD R3.5 明确"BoardState 不发射信号"，纯数据层定位 |
| **#15 游戏主 HUD** | 下游依赖 | HUD 需要候选区的槽位数据用于渲染。候选区提供 `get_shape_at()` 和 `is_slot_empty()` 查询接口 |

**反向依赖声明**（需在其他文档中体现，对应 change-impact-2026-04-29 修订计划 Step 2-5）：
- **#2 方块形状库**：必须提供 `get_shapes(count, fill_rate)` 接口（已在 #2 GDD R4.1 定义）
- **#5 输入处理系统**：候选区槽位需设置 `MOUSE_FILTER_IGNORE`（已在 #5 GDD R1.2 规定）
- **#6 方块放置与消除**（**Step 2 修订项**）：
  - `board_cleared` 信号必须由 #6 BlockPlacementController 发射（候选区监听方）——需在 #6 GDD R6.4 信号扩展表追加定义
  - 放置后调用 `consume(slot_index)`（已在 #6 GDD R2.3 声明）
  - **R3.5 同帧时序契约**：`slot_consumed` 必须先于 `board_cleared` 在同一帧 emit——需在 #6 GDD R3.4 执行顺序节追加约束
  - #6 R2.4/R5 刷新策略需修订对齐本 GDD R3 逐槽补位
  - 形状幽灵规格（R8）必须遵守本 GDD 定义的尺寸/alpha/回弹时长
- **#1 棋盘状态管理**（**Step 3 修订项**）：候选区不再监听 BoardState 信号（已与 R3.5 一致）；#1 GDD Open Questions 或 Interactions 节需追加反向声明："`board_cleared` 信号不由 BoardState 发射，由 BlockPlacementController（#6）发射；本系统只提供 `board_changed` 数据变更通知"
- **ADR-0002**（**Step 4 修订项**）：`_wire_signals` 追加候选区连线（`block_ctrl.board_cleared.connect(candidate_area.on_board_cleared)`、`candidate_area.slot_consumed.connect(block_ctrl.on_slot_consumed)`、`candidate_area.candidate_area_refreshed.connect(...)`）；新增 "Signal Emission Ordering Contracts" 子节明确 R3.5 同帧顺序
- **ADR-0006**（**Step 5 修订项**）：Traceability line 249 描述更新为"R3 逐槽补位 `get_shapes(1, fill_rate)` + R4 全量刷新 `get_shapes(3, fill_rate)`"，移除对 #6 R2.4 的引用

## Tuning Knobs

| 旋钮 | 当前值 | 安全范围 | 影响 |
|------|--------|---------|------|
| `CANDIDATE_SLOT_COUNT` | 3 | 2-4 | 槽位数量。少于 2 则策略深度不足（纯 RNG）；多于 4 则决策过载，玩家选择困难。registry 锁定为 3 |
| 补位延迟 | ≤ 1 帧（同步） | ≤ 1 帧 | 补位必须与消耗在同一帧完成，否则玩家会看到空槽闪烁 |
| 槽位间距 | 自适应（容器布局） | ≥ 16px | 槽位间最小间距。过小导致视觉拥挤，过大占用过多屏幕空间 |
| 候选区形状缩放系数 | **1.3×**（引用 #5 GDD 权威值）| 1.1–1.6× | 候选区形状相对棋盘格子的渲染放大倍率。**44dp 验算**：iPhone SE（375pt 宽，棋盘约 320pt → 8 列 = 40pt/格）→ 候选区单格 = 40 × 1.3 = **52pt**，超过 44dp 最小触摸目标 ✓；iPhone Pro Max（430pt 宽，棋盘约 360pt → 45pt/格）→ 候选区单格 = 45 × 1.3 = **58.5pt** ✓。1:1 方案下 SE 候选区 = 40pt < 44dp 不达标，已否决（详见 OQ-2 裁定） |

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
- **最小触摸目标**：每个槽位 ≥ 44×44dp（移动端标准，见 technical-preferences.md）。**1.3× 方案验算**：见 Tuning Knobs 行——SE 候选区 = 52pt ≥ 44dp ✓；Pro Max 候选区 = 58.5pt ≥ 44dp ✓
- **mouse_filter**：所有候选槽位节点必须设置为 `MOUSE_FILTER_IGNORE`（参考 #5 输入处理系统 R1.2），确保触摸事件流穿透到 InputHandler 的 `_unhandled_input`
- **槽位标识**：每个槽位需暴露 `slot_index` 属性（0, 1, 2），供 BlockPlacementController 做 Slot hit-test 时识别被触摸的槽位
- **布局位置**：棋盘正下方，与棋盘底部间距 ≥ 16px
- **总宽度验算（防溢出）**：3 个槽位 × 1.3× 棋盘格子 + 2 × 槽位间距（≥ 16px）≤ 屏幕宽度
  - SE：3 × 52 + 2 × 16 = 188pt ≤ 375pt ✓（剩余 187pt 可用于左右边距与安全区，宽松）
  - Pro Max：3 × 58.5 + 2 × 16 = 207.5pt ≤ 430pt ✓
- **竖屏适配**：在小屏幕设备（iPhone SE 宽度 375px）上可等比缩放，不改变槽位数量
- **安全区域**：整体候选区容器需适配 DisplayServer 安全区域，不被系统 UI 遮挡

## Acceptance Criteria

| ID | 验收标准 | 前置条件 | 断言 | 测试类型 |
|----|---------|---------|------|---------|
| AC-01 | 初始填充 | 系统调用 initialize() | 3 个槽位全部非空，且每个槽位的 shape ≠ null | 单元 |
| AC-02 | 槽位消耗 | 直接调用 `candidate_area.consume(0)`（无需通过 InputHandler 或 BoardState） | `is_slot_empty(0) == true`，`_slots[0] == null` | 单元 |
| AC-03 | 即时补位 | Slot[0] 被消耗 | Slot[0] 在 `consume()` 调用返回时立即被填充（`is_slot_empty(0) == false`，不使用 `await` 或帧等待）| 单元 |
| AC-04 | 补位形状随机性确定性 | 固定 ShapeLibrary RNG seed = 12345，fill_rate = 0.5；连续 `consume(0)` 并补位 10 次（每次记录返回 shape）；用同一 seed 跑两遍 | 两遍运行返回的 shape ID 序列**完全一致**（确定性）；序列中至少出现 3 种不同的 shape ID（多样性证明 RNG 真实工作而非常量返回） | 单元 |
| AC-05 | 棋盘清空全量刷新（实例 + 内容双断言）| Mock ShapeLibrary：`get_shapes(3, 0.0)` 第 1 次返回 [s0,s1,s2]，第 2 次返回 [s3,s4,s5]（内容不同的全新实例）；initialize 后记录 [s0,s1,s2]；Mock #6 BlockPlacementController emit `board_cleared` 信号 | (1) `candidate_area_refreshed(RefreshReason.BOARD_CLEARED)` 已触发（参数严格匹配）；(2) 3 个槽位全部非空；(3) `_slots[i] is s3/s4/s5`（新实例引用）；(4) `_slots[i] != s0/s1/s2`（旧实例已替换）；(5) `_slots[i].shape_type` 与 [s3,s4,s5] 的 shape_type 一一对应（内容也已替换）| 集成 |
| AC-06 | 全量刷新触发条件 | mock BoardState（不 emit `board_cleared`）；在 GUT 中注册 signal_watcher；调用 `candidate_area.consume(0)` | `candidate_area_refreshed` 信号未触发（`assert_signal_not_emitted(candidate_area, "candidate_area_refreshed")`）；`slot_consumed(0)` 已触发（R3 正常执行）；`is_slot_empty(0) == false`（R3 补位完成）| 单元 |
| AC-07 | 空槽查询 | Slot[1] 为空 | `get_shape_at(1)` 返回 null，不报错 | 单元 |
| AC-08 | 多槽位查询 | Slot[0] 有形状，Slot[1] 为空，Slot[2] 有形状 | `get_all_shapes()` 返回长度为 2 的数组 | 单元 |
| AC-09 | 初始化状态保护 | 系统刚创建，未调用 initialize() | 所有槽位为空，`get_shape_at(x)` 返回 null | 单元 |
| AC-10 | 初始化完成信号 | initialize() 完成 | `initialized` 信号已触发，且 `state == READY` | 单元 |
| AC-11 | 槽位消耗信号 | 形状被放置 | `slot_consumed(slot_index)` 信号已触发，参数值正确 | 单元 |
| AC-12 | 全量刷新信号 | 棋盘清空（mock `BoardState.board_cleared` 信号） | `candidate_area_refreshed(RefreshReason.BOARD_CLEARED)` 信号已触发 | 集成 |
| AC-13 | 连续快速放置——每次消耗触发独立形状库调用且顺序确定 | 使用 mock ShapeLibrary（记录每次 `get_shapes(count, fill_rate)` 调用的参数列表 `call_log`）；固定 RNG seed = 12345；依次调用 `consume(0)`、`consume(1)`、`consume(2)`（无帧间隔）| (1) `call_log.size() == 4`（initialize 1 次 + 各消耗 1 次）；(2) `call_log[0] == {count: 3, fill_rate: 0.0}`（initialize）；(3) `call_log[1..3]` 的 `count` 均为 `1`（非批量）；(4) `call_log[1..3]` 的 `fill_rate` 反映各次调用时刻的实际 board 占用率（顺序敏感）；(5) `is_slot_empty(0/1/2) == false`（补位完成）；(6) 用同一 seed 跑两遍，`call_log` 完全一致 | 单元 |
| AC-14 | 游戏重开 | 调用重置方法 | 所有槽位清空后重新填充，状态回归 READY | 集成 |
| AC-15 | `get_all_shapes()` 返回副本 | 3 槽位全满，调用 `get_all_shapes()` 并修改返回数组内容 | 修改后再次调用 `get_all_shapes()`，返回结果未被修改（长度和内容与第一次一致）| 单元 |
| AC-16 | `get_shape_at` 越界保护 | 启用 GUT `gut.p` 警告捕获；初始化完成后依次调用 `get_shape_at(-1)`、`get_shape_at(3)`、`get_shape_at(5)`、`get_shape_at(MAX_INT)` | (1) 各次调用均返回 `null`；(2) 不抛异常、不崩溃（测试不被中断）；(3) **每次越界调用 emit 一条 `push_warning` 日志**（含 slot_index 值），可通过 `Engine.get_main_loop()` 捕获或 `assert_warning_emitted` 验证；(4) `_slots` 内部数组未被修改 | 单元 |
| AC-17 | REFRESHING 状态可查询且数据保留 | Mock #6 BlockPlacementController；initialize 后记录 [s0,s1,s2]；emit `board_cleared` 进入 REFRESHING（在 R4 步骤 2 之前 pause 测试钩子，使用 `await get_tree().process_frame` 控制时机）| (1) `state == CandidateArea.State.REFRESHING`；(2) **R4 步骤 2 执行前**：`get_shape_at(0/1/2) == s0/s1/s2`（旧数据保留至清空时刻）；(3) `get_shape_at(-1)` 仍返回 null 不崩溃；(4) **R4 步骤 4 执行后**：`get_shape_at(0/1/2)` 返回新形状实例；(5) 整个过程不崩溃；(6) InputHandler 在 REFRESHING 状态下不派发 `touch_drag_start`（注：此条由 InputHandler 测试覆盖，本 GDD 仅声明数据访问契约）| 集成 |
| AC-18 | `_exit_tree` 显式 disconnect | Mock #6 BlockPlacementController；CandidateArea `_ready()` 后断言 `block_ctrl.board_cleared.is_connected(candidate_area._on_board_cleared) == true`；调用 `candidate_area.queue_free()` 后等待一帧；再 emit `board_cleared` | (1) `queue_free` 后 `block_ctrl.board_cleared.is_connected(...)` 返回 `false`（disconnect 成功）；(2) 后续 emit `board_cleared` 不触发任何 Callable invalid 警告（验证显式 disconnect 工程清晰性）；(3) 测试不崩溃 | 单元 |
| AC-19 | R8 拖拽视觉 4 阶段 — Tween **终态 + 状态机**断言（不采样中间值）| 候选区可视化 Slot UI 节点；mock InputHandler emit `touch_drag_start(finger_id, grid_pos_in_slot_0)`。**重要**：headless GdUnit4 下 Tween 时间不可靠，因此本 AC 仅断言 Tween 启动事实 + 终态值，禁止采样中间帧 alpha | (1) **touch start 后立即**：Slot[0] 的 _dim_tween 已创建且 `tween.is_running() == true`（CandidateArea 暴露 `_get_dim_tween_for_test(slot_index)` 测试钩子）；(2) **使用 `tween.set_speed_scale(1000)` 加速完成**或 `await tween.finished`：完成后 `Slot[0].modulate.a == 0.3`（终态断言）；(3) Slot[1/2] 的 modulate.a 保持 1.0（无 Tween 启动）；(4) **放置成功路径**：mock 调用 `consume(0)` → `_slots[0] == null`，断言 R3 补位 Tween 已启动（`_get_supplement_tween(0).is_running() == true`）；(5) **取消恢复路径**：mock emit `touch_drag_canceled` → 取消 Tween 启动（`_get_dim_tween_for_test(0).is_running() == true`）→ `await tween.finished` → `Slot[0].modulate.a == 1.0` 且 `_slots[0]` 数据未变 | 集成 |
| AC-20 | R7 空池 fail-safe（状态机不死锁）| Mock ShapeLibrary：`get_shapes(_, _)` 返回 `[]`（空数组）；调用 `initialize()` | (1) 初始化流程结束后 `state == CandidateArea.State.READY`（**不卡在 INITIALIZING**）；(2) `_slots[0..2]` 全为 `null`；(3) 至少 emit 1 次 `push_warning`（含 "shape pool exhausted"）；(4) initialized 信号已 emit；(5) 后续 `consume(0)` 不崩溃；(6) 后续 mock ShapeLibrary 恢复正常返回，`consume(0)` 触发的 R3 步骤 4 成功填补 Slot[0] | 集成 |
| AC-21 | E9 拖拽中 board_cleared 健壮性 — **行为断言**（不依赖引用计数 API，GDScript 不公开）| Mock InputHandler emit `touch_drag_start`（玩家拖拽 Slot[0]）；mock #6 BlockPlacementController 在拖拽中途 emit `board_cleared`；mock ShapeLibrary 第 2 次返回 [s3,s4,s5]；**测试代码持有 var test_ref: ShapeData = candidate_area.get_shape_at(0)** 在 board_cleared 之前 | (1) CandidateArea 进入 REFRESHING 后正常退出至 READY；(2) `_slots[0..2]` 替换为 [s3,s4,s5]（包括被拖拽的 Slot[0]）；(3) `candidate_area_refreshed(BOARD_CLEARED)` emit；(4) **`is_instance_valid(test_ref) == true`**（旧 ShapeData 仍存活，未被过早释放——GDScript 引用计数自动保护，测试代码持有的引用即为证据）；(5) **断言 #6 mock 收到 `candidate_area_refreshed` 信号后调用 `cancel_drag()` mock 方法**（行为断言替代实现细节）；(6) 测试不崩溃；(7) 状态机最终在 READY | 集成 |
| AC-22 | R4 步骤 1 终止 R3 补位动画 — **下一帧触发**（不依赖精确 t=80ms，headless 不可靠）| Mock ShapeLibrary；initialize 后调用 `consume(0)` 触发 R3 步骤 4 补位（Tween 启动）；**调用 `await get_tree().process_frame` 推进 1 帧**（让 Tween 启动但不期待精确进度）；测试代码捕获 `_get_supplement_tween(0)` 引用为 `var t = candidate_area._get_supplement_tween(0)`；mock #6 emit `board_cleared` | (1) `t.is_valid() == true` 且 `t.is_running() == true`（emit 前 Tween 仍在跑，证明 R3 补位流程已启动）；(2) emit `board_cleared` 后**立即**断言 `t.is_valid() == false` **或** `t.is_running() == false`（Tween 已被 R4 步骤 1 `kill()`）；(3) `await get_tree().process_frame` 推进帧后断言 R4 步骤 2 完成（`_slots[0..2]` 全 null 短暂状态）；(4) `await candidate_area.candidate_area_refreshed`，确认 R4 完成；(5) 不崩溃，无悬挂 Tween 警告 | 集成 |
| AC-23 | **（2026-04-29 第 4 次评审 B5 新增）R3.5 同帧时序契约 C1 专项断言** | Mock #6 BlockPlacementController；BoardState 预填至仅差最后 1 格即触发全清；测试用 GdUnit4 `signal_watcher` 注册监听 `candidate_area.slot_consumed` + `block_ctrl.board_cleared` 两个信号 | (1) 触发会同时 emit 两个信号的放置流程；(2) `signal_watcher.get_signal_emit_history()` 返回的列表中 `slot_consumed` 索引 < `board_cleared` 索引（**严格顺序断言**）；(3) 两个信号都在 1 帧内 emit（断言 frame_count 相同）；(4) `_pending_supplements.is_empty() == true`（C3 契约：`_on_board_cleared` 应当已清空待补位队列）| 集成 |

## Open Questions

**OQ-1 — 棋盘清空事件的通知机制 — ✅ 已解决（2026-04-29 信号源裁定）**

选择 **方案 A**（信号解耦）：候选区监听 `board_cleared` 信号触发 R4。候选区仅在 `state == READY` 时响应此信号，防止初始化阶段误触发。

**信号源裁定（2026-04-29 第 3 次评审 + change-impact 报告）**：`board_cleared` 信号由 **#6 BlockPlacementController** 发射，**非 #1 BoardState**——理由：#1 GDD R3.5 明确"BoardState 不发射信号、不产生游戏事件、不持有逻辑状态"，纯数据层定位（ADR-0001）。判定逻辑（`get_occupied_count() == 0`）位于 #6 放置结算流程，由 #6 在 emit `slot_consumed` 之后同帧 emit `board_cleared`（详见 R3.5 同帧时序契约）。

**OQ-2 — 候选区槽位尺寸与棋盘格子的比例 — ✅ 已裁定（2026-04-28）**

采用 **1.3× 方案**（与 #5 input-handler.md Tuning Knobs 一致）。理由：1:1 方案下棋盘格子约 40px（320px / 8 列），低于移动端最小触摸目标 44dp；1.3× = 52px，满足 44dp 要求且与 input-handler.md 已 Approved 的默认值对齐。#15 游戏主 HUD 设计时以 1.3× 为基准布局，不重新开放此决策。
