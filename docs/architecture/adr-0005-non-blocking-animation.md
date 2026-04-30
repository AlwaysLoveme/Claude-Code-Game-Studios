# ADR-0005: Non-Blocking Animation Architecture (CLEARING State Pattern)

## Status
Accepted（2026-04-22 — minor in-place revision 2026-04-29：状态机 REFRESHING → AWAITING_CANDIDATE_REFRESH 改名 + _execute_placement 追加 candidate_area.consume() / board_cleared emit / candidate_area_refreshed await，对齐 #6 GDD R3.4/R3.4.1 + #7 R3/R4 跨 GDD 契约）

## Date
2026-04-22（原始）/ 2026-04-29（/architecture-review BLOCKING-2 + BLOCKING-3 修复）

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.6 |
| **Domain** | Core |
| **Knowledge Risk** | LOW — GDScript `await` 与 SceneTreeTimer 自 Godot 4.0 起稳定，4.4–4.6 无破坏性变更 |
| **References Consulted** | `docs/engine-reference/godot/VERSION.md`；`docs/engine-reference/godot/breaking-changes.md`；`docs/engine-reference/godot/current-best-practices.md` |
| **Post-Cutoff APIs Used** | None（SceneTreeTimer / await 均在 LLM 训练数据中） |
| **Verification Required** | 确认 `await get_tree().create_timer(duration).timeout` 在 GAME_OVER 场景销毁时不触发 "dangling await" 错误；测试 is_instance_valid(self) 守卫策略 |

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | ADR-0001（BoardState as Resource）— 状态机写入 board_state；ADR-0002（Signal Orchestration）— 状态机发射信号由 GameScene 连线 + Signal Emission Ordering Contracts（slot_consumed 早于 board_cleared）；ADR-0006（Shape Library）— candidate_area.consume() 链路最终触发 get_shapes(1, fill_rate) |
| **Enables** | #5 InputHandler GDD 设计可参考状态机中的输入接受/拒绝约定 |
| **Blocks** | Epic: 方块放置与消除 (#6) 实现；Epic: 软失败检测逻辑 |
| **Ordering Note** | 本 ADR 必须在 BlockPlacementController 开始编码前 Accepted |

## Context

### Problem Statement

#6 GDD 定义了 7 态状态机，其中 CLEARING 状态需要等待消除动画播放（0.25s），CHECKING_FAIL 状态需要延迟后执行软失败检测（0.30s）。游戏逻辑（BoardState 写入、信号发射）必须在这些延迟**之前**同步完成，动画延迟期间不应阻塞帧循环或输入响应。必须决定：如何在 GDScript 中实现"逻辑同步完成，等待异步，继续状态机"的模式。

### Constraints

- GDScript 单线程执行（无原生多线程游戏逻辑）
- CLEARING_ANIM_DURATION = 0.25s，SOFT_FAIL_CHECK_DELAY = 0.30s（可调旋钮，见调节旋钮节）
- SOFT_FAIL_CHECK_DELAY 必须 ≥ CLEARING_ANIM_DURATION + 0.05s（确保消除动画完整播放后再判定 GAME_OVER）
- 消除动画由 EliminationFeedback (#16) 处理（本系统不持有动画引用）
- CLEARING 状态期间输入不响应（#6 GDD EC3）
- BoardState 在任何 await 之前必须已完成写入

### Requirements

- 7 态状态机：IDLE / DRAGGING / PLACING / CLEARING / AWAITING_CANDIDATE_REFRESH / CHECKING_FAIL / GAME_OVER（2026-04-29 修订：原 REFRESHING 改名）
- 游戏逻辑（BoardState 写入 + 信号发射）必须同步执行，在进入 CLEARING 状态之前完成
- CLEARING 等待期间帧循环正常运行（玩家可见动画在此期间播放）
- 软失败检测必须在所有刷新逻辑完成后执行（不提前触发）
- GAME_OVER 状态输入冻结：BlockPlacementController 忽略 InputHandler 信号（InputHandler 无感知）
- 所有状态转换必须支持 GUT 单元测试（可注入 mock board_state 和 shape_library）

## Decision

**BlockPlacementController 使用 GDScript 枚举状态机（`enum PlacementState`），配合 `match` 语句实现状态驱动逻辑；异步等待通过 `await get_tree().create_timer(duration).timeout` 实现。游戏逻辑（BoardState 写入、信号发射）在 `await` 调用前同步完成。**

### 核心原则：逻辑-视觉分离

```
放置触发时序：
  1. [同步] BoardState.set_cell × N        ← 棋盘状态立即更新
  2. [同步] 收集 cleared_cells（颜色 + 坐标）
  3. [同步] BoardState.clear_cells()        ← 棋盘格立即清空
  4. [同步] emit cells_cleared()            → EliminationFeedback 开始异步动画
  5. [同步] emit elimination_occurred()     → ResourceGenerator 处理资源
  6. [同步] _change_state(CLEARING)         ← 状态机进入 CLEARING
  7. [await] get_tree().create_timer(CLEARING_ANIM_DURATION).timeout
             ← 仅状态机等待；帧循环、动画、物理继续正常运行
  8. [同步] _post_clearing()               ← 进入 CHECKING_FAIL（候选区刷新由 #7 自治，无需本系统等待）
```

### 状态机实现

```gdscript
class_name BlockPlacementController extends Node2D

enum PlacementState {
    IDLE,
    DRAGGING,
    PLACING,
    CLEARING,
    AWAITING_CANDIDATE_REFRESH,  ## 2026-04-29 修订：原 REFRESHING 改名
                                  ## 语义变化：从"主动刷新候选区"改为"等待 candidate_area_refreshed 信号回执"
                                  ## 仅在 board_cleared emit 后进入；候选区 R4 全量刷新完成后退出
    CHECKING_FAIL,
    GAME_OVER
}

const CLEARING_ANIM_DURATION: float = 0.25  # 秒（可调旋钮）
const SOFT_FAIL_CHECK_DELAY: float  = 0.30  # 秒（必须 ≥ CLEARING_ANIM_DURATION + 0.05）

var _state: PlacementState = PlacementState.IDLE

## 所有外部访问均只读
var state: PlacementState:
    get: return _state

func _change_state(new_state: PlacementState) -> void:
    _state = new_state

## InputHandler 信号处理：CLEARING / GAME_OVER 状态拒绝输入
func _on_touch_drag_start(finger_id: int, grid_pos: Vector2i) -> void:
    if _state != PlacementState.IDLE:
        return  # 拒绝非 IDLE 状态的输入
    # ... 处理拖拽开始

func _on_touch_drag_end(finger_id: int, grid_pos: Vector2i) -> void:
    if _state != PlacementState.DRAGGING:
        return  # 只在 DRAGGING 状态响应松手
    # ... 执行放置逻辑（见下方）
```

### 放置链路（含 await 模式 + 候选区集成 — 2026-04-29 修订）

**R3.4 执行顺序契约（来自 #6 GDD line 79-90 + R3.4.1 同帧时序）**：
(a) 写入棋盘 → (b) `candidate_area.consume(slot_index)`（候选区内部 emit `slot_consumed`，并 call_deferred 入队 R3 逐槽补位）→ (c) 消除检测 + 同步发射 cells_cleared/elimination_occurred → (d) 若 `occupied_count == 0` 则 emit `board_cleared`（候选区监听后执行 R4 全量刷新）→ (e) CLEARING await → (f) post_clearing。

```gdscript
func _execute_placement(polyomino: ShapeData, anchor: Vector2i) -> void:
    # ── (a) 同步：写入棋盘 ──
    for offset in polyomino.cells:
        var pos: Vector2i = anchor + offset
        board_state.set_cell(pos.x, pos.y, CellState.new(true, polyomino.color))
    _change_state(PlacementState.PLACING)
    block_placed.emit(anchor, polyomino.color)

    # ── (b) 同步：通知候选区消耗（新增 — BLOCKING-3 修复）──
    # candidate_area 通过 @export 由 GameScene 注入；调用 consume() 后候选区内部
    # emit slot_consumed 并 call_deferred 入队 R3 逐槽补位（详见 #7 GDD R3 step 3）
    # 必须在 (d) board_cleared emit 之前执行 — R3.4.1 同帧时序契约由本顺序保证
    candidate_area.consume(polyomino.slot_index)

    # ── (c) 同步：消除检测 ──
    var clear_rows: Array[int] = _detect_full_rows()
    var clear_cols: Array[int] = _detect_full_columns()

    var has_clearing: bool = not (clear_rows.is_empty() and clear_cols.is_empty())
    if has_clearing:
        # 收集消除格（颜色记录在清空前），清空棋盘格，同步发射信号
        var cleared_cells: Array[Dictionary] = _collect_cleared_cells(clear_rows, clear_cols)
        var combo: int = clear_rows.size() + clear_cols.size()
        var coords: Array[Vector2i] = cleared_cells.map(func(d): return Vector2i(d.row, d.col))
        board_state.clear_cells(coords)
        cells_cleared.emit(cleared_cells)            # → EliminationFeedback（异步动画）
        elimination_occurred.emit(cleared_cells, combo)  # → ResourceGenerator（资源结算）
        _change_state(PlacementState.CLEARING)

    # ── (d) 同步：判定棋盘清空 + emit board_cleared（新增 — BLOCKING-3 修复）──
    # 仅在本次放置导致 occupied_count == 0 时 emit；同帧顺序在 slot_consumed 之后
    # 候选区监听此信号后：(1) call _pending_supplements.clear() 取消 R3 推迟补位
    #                    (2) 进入 REFRESHING 状态执行 R4 全量刷新 get_shapes(3, 0.0)
    #                    (3) 完成后 emit candidate_area_refreshed
    var board_cleared_this_frame: bool = (board_state.get_occupied_count() == 0)
    if board_cleared_this_frame:
        board_cleared.emit()
        _change_state(PlacementState.AWAITING_CANDIDATE_REFRESH)

    # ── (e) 非阻塞等待 — 路径分叉 ──
    if has_clearing:
        # CLEARING 路径：等待消除动画
        await get_tree().create_timer(CLEARING_ANIM_DURATION).timeout
        if not is_instance_valid(self): return

    if board_cleared_this_frame:
        # AWAITING_CANDIDATE_REFRESH 路径：等待候选区 R4 完成回执
        # 避免软失败检测在空候选区上误触发（候选区刚 clear，未补位完成时无形状可检查）
        await candidate_area.candidate_area_refreshed
        if not is_instance_valid(self): return

    # ── (f) 同步：进入 CHECKING_FAIL ──
    _post_clearing()

func _post_clearing() -> void:
    # 2026-04-29 修订：移除 _slot_manager.refresh() — 候选区刷新已由 #7 自治
    # （R3 逐槽补位 by call_deferred；R4 全量刷新 by board_cleared 监听）
    # 本系统不再主动驱动候选区数据写入，仅通过 (b) consume() + (d) board_cleared 触发
    _change_state(PlacementState.CHECKING_FAIL)
    await _check_soft_fail_with_delay()

func _check_soft_fail_with_delay() -> void:
    # 非阻塞等待（消除动画已结束，此延迟确保刷新视觉完成后再判定）
    await get_tree().create_timer(SOFT_FAIL_CHECK_DELAY).timeout

    if not is_instance_valid(self):
        return

    if _has_any_valid_placement():
        _change_state(PlacementState.IDLE)
    else:
        soft_fail_triggered.emit()
        game_over_animation_requested.emit()
        _change_state(PlacementState.GAME_OVER)
        # 等待动画结束后显示 Game Over 页面（由 EliminationFeedback 信号触发）
        await _on_game_over_animation_complete()
        if not is_instance_valid(self): return
        game_over_screen_requested.emit(_resource_stats)
```

### 状态转换表（2026-04-29 修订）

| 当前状态 | 触发条件 | 目标状态 |
|----------|----------|----------|
| IDLE | 触碰非 Empty Slot | DRAGGING |
| DRAGGING | 松手 + 合法位置 | PLACING |
| DRAGGING | 松手 + 非法位置 / 取消 | IDLE |
| PLACING | 有行/列满足消除 | CLEARING |
| PLACING | 无消除，棋盘**未**清空 | CHECKING_FAIL |
| PLACING | 无消除，棋盘**已**清空（emit board_cleared）| AWAITING_CANDIDATE_REFRESH |
| CLEARING | （await CLEARING_ANIM 结束）棋盘**未**清空 | CHECKING_FAIL |
| CLEARING | （await CLEARING_ANIM 结束）棋盘**已**清空（emit board_cleared）| AWAITING_CANDIDATE_REFRESH |
| AWAITING_CANDIDATE_REFRESH | 收到 `candidate_area_refreshed(BOARD_CLEARED)` 信号 | CHECKING_FAIL |
| CHECKING_FAIL | （await SOFT_FAIL_CHECK_DELAY 结束）有合法放置 | IDLE |
| CHECKING_FAIL | （await SOFT_FAIL_CHECK_DELAY 结束）无合法放置 | GAME_OVER |
| GAME_OVER | 外部 reset 指令 | IDLE |

**关键变化（vs 2026-04-22 原版）**：
- 原 `REFRESHING`（"主动刷新候选区"）已废弃，改为 `AWAITING_CANDIDATE_REFRESH`（"等待 candidate_area_refreshed 回执"）
- 转换条件由"全 Slot Empty"改为"棋盘 occupied_count == 0"——刷新触发已从候选区状态查询改为棋盘清空事件驱动（候选区 OQ-1 方案 A）
- 候选区 R3 逐槽补位为同帧 call_deferred 完成，**不需要本系统等待**——`_execute_placement` (b) 调用 `consume()` 后立即继续后续步骤，不进入新状态

### 输入守卫规则

```gdscript
# InputHandler 信号处理函数的统一守卫：
# touch_drag_start → 仅 IDLE 响应
# touch_drag_move  → 仅 DRAGGING 响应
# touch_drag_end   → 仅 DRAGGING 响应
# 其余状态（CLEARING / GAME_OVER 等）静默忽略，无需通知 InputHandler
```

### await 安全模式

所有 `await` 调用后立即检查 `is_instance_valid(self)`：
```gdscript
await get_tree().create_timer(duration).timeout
if not is_instance_valid(self): return  # 场景已销毁，不继续执行
```
这是 GDScript 4.x 中避免"悬空 await"的标准守卫，防止场景切换（关卡重置）时触发野指针错误。

## Alternatives Considered

### Alternative 1: 全状态类层次（每状态一个 GDScript 类）

- **Description**: 每个状态（IdleState、DraggingState 等）一个独立类，实现 `enter()`/`exit()`/`handle_input()` 接口；Controller 持有当前状态类引用并委托
- **Pros**: 状态隔离彻底；每个状态类可独立测试
- **Cons**: 7 个类文件 + 1 个基类 + Controller = 9 个文件，远超此规模需要的复杂度；GDScript 类实例化开销比 enum 变量切换高；状态间数据共享（board_state 引用、slot 状态）需要通过 context 对象传递，增加耦合
- **Rejection Reason**: 过度设计；enum + match 在 GDScript 中是 7-10 态状态机的惯用实现；系统总行数 < 300 行，不需要类层次管理

### Alternative 2: `_process(delta)` 手动计时

- **Description**: 在 `_process(delta)` 中维护 `_timer: float` 变量，每帧递减，到零时触发状态转换
- **Pros**: 无 await，无"悬空"风险；完全同步，行为可预测
- **Cons**: 需要在每帧 `_process` 中检查当前状态并路由定时逻辑，与状态机的其余事件驱动逻辑混合；计时器重置容易出错（忘记重置 / 多次递减）；代码冗长
- **Rejection Reason**: SceneTreeTimer/await 组合是 Godot 4.x 的惯用定时模式；`_process` 定时器增加不必要的复杂度，可读性低于内联 await

### Alternative 3: 用 AnimationPlayer 驱动状态转换

- **Description**: 创建 AnimationPlayer 动画，在关键帧中通过 AnimationPlayer 的 Method Track 调用状态机方法
- **Pros**: 状态转换时序可在动画编辑器中直观调整
- **Cons**: 游戏逻辑绑定到动画资源（.tres 文件），破坏逻辑与视觉分离原则；测试时必须加载动画资源；状态机转换条件（合法放置 vs 非法）无法在 AnimationPlayer 中表达，需要混合使用两套机制
- **Rejection Reason**: 违反逻辑-视觉分离原则；AnimationPlayer 是视觉反馈工具，不是游戏逻辑状态机工具

## Consequences

### Positive

- **可读性**：状态机转换与 await 内联，逻辑-等待-继续 的顺序一目了然
- **测试友好**：GUT 测试可以 `await` 定时器或注入 mock get_tree() 来跳过实际等待
- **帧循环不阻塞**：await 期间渲染、物理、动画系统正常运行
- **与 ADR-0002 一致**：所有跨系统通信仍通过信号（await 不改变信号架构）

### Negative

- **await 调用链**：`_execute_placement → _post_clearing → _check_soft_fail_with_delay` 形成 await 调用链；链中任何函数都不能被无 await 的调用方"同步等待"
- **场景销毁安全**：每个 await 后需要 `is_instance_valid(self)` 守卫，增加少量样板代码

### Risks

- **风险**：场景切换（关卡重置）时 await 仍在进行，导致后续代码在已销毁的 Controller 上执行
  **缓解**：所有 await 后增加 `if not is_instance_valid(self): return` 守卫；GameScene 卸载时 Godot 会自动断开信号，但 await 的函数体需要手动保护

- **风险**：CLEARING 等待期间玩家多次触碰屏幕，产生积压的 touch_drag_start 事件队列
  **缓解**：输入守卫规则（非 IDLE 状态静默忽略）确保积压事件不造成后续状态混乱；GUT 测试中注入多个事件验证守卫生效

- **风险**：SOFT_FAIL_CHECK_DELAY 配置为小于 CLEARING_ANIM_DURATION 时 GAME_OVER 过早弹出
  **缓解**：在 `initialize()` 中断言 `SOFT_FAIL_CHECK_DELAY >= CLEARING_ANIM_DURATION + 0.05`；调节旋钮文档明确下界约束

- **风险（LOW）**：Godot 4.6 Dual-focus 系统下，CLEARING 状态的输入屏蔽若依赖焦点判断可能失效
  **缓解**：输入屏蔽通过状态守卫实现（非 IDLE 状态的 `touch_drag_start` 被静默忽略），与焦点系统无关；但如果候选区使用 Button 等 Control 节点，在 GAME_OVER 状态下应额外调用 `set_process_input(false)` 完全禁用 InputHandler，而非仅依赖 Controller 忽略信号

## GDD Requirements Addressed

| GDD 系统 | 需求 ID | 需求 | 本 ADR 如何满足 |
|---------|--------|------|--------------|
| block-placement-elimination.md | TR-place-009 | 软失败检测 ≤1800 次格读取；SOFT_FAIL_CHECK_DELAY=0.30s | _check_soft_fail_with_delay() 定义 await 延迟 + F3 复杂度约束 |
| block-placement-elimination.md | TR-place-010 | 状态机（2026-04-29 修订：REFRESHING → AWAITING_CANDIDATE_REFRESH）| PlacementState 枚举 + 状态转换表完整定义 |
| block-placement-elimination.md | TR-place-011 | CLEARING_ANIM_DURATION=0.25s 异步动画不阻塞逻辑 | await get_tree().create_timer() 模式 + 逻辑-视觉分离原则 |
| block-placement-elimination.md | TR-place-006 | 放置后同帧检测全行列（通过 ADR-0001 的 get_row/get_column 接口）| 消除检测在 await 前同步执行 |
| block-placement-elimination.md | TR-place-022 | board_cleared 信号由本系统 emit；同帧 slot_consumed 之后 | _execute_placement (d) 步骤；条件 `board_state.get_occupied_count() == 0` |
| block-placement-elimination.md | TR-place-023 | R3.4 执行顺序契约 (a)→(b)→(c)→(d) | _execute_placement 完整顺序保证；AWAITING_CANDIDATE_REFRESH 等待 candidate_area_refreshed |
| candidate-area.md（#7）| R3.5 同帧时序 C1 | slot_consumed 早于 board_cleared 同帧 emit | (b) 调用 consume() 内部 emit slot_consumed 在 (d) emit board_cleared 之前 — 顺序由 GDScript 单线程同步执行保证 |
| candidate-area.md（#7）| R4 事件驱动全量刷新 | 候选区监听 board_cleared 触发 R4 | _execute_placement (d) emit board_cleared；(e) await candidate_area.candidate_area_refreshed 回执后才进入 CHECKING_FAIL |

## Performance Implications

- **CPU**: SceneTreeTimer 是 Godot 内置轻量定时器，每帧 O(1) 检查；await 挂起当前 coroutine，不消耗 CPU
- **Memory**: 每个活跃 SceneTreeTimer 约 16 bytes；最多同时 2 个计时器（CLEARING + 软失败检测，不重叠）
- **Load Time**: 无影响
- **Network**: 不适用

## Migration Plan

无现有代码，无迁移需求。本 ADR 为绿地决策，在 BlockPlacementController 编码前 Accepted。

## Validation Criteria

1. **状态机测试**：13 条状态转换（GDD 转换表）各有对应的 GUT 测试用例，覆盖合法触发条件和状态守卫（非法触发被拒绝）
2. **非阻塞测试**：在 CLEARING await 期间注入 board_state.get_occupied_count()，验证棋盘状态已完成更新
3. **await 安全测试**：在 CLEARING await 进行中销毁 Controller 节点，验证无 GDScript 错误输出
4. **延迟约束测试**：以低于下界的 SOFT_FAIL_CHECK_DELAY 初始化，验证 assert 触发

## Related Decisions

- [ADR-0001](adr-0001-boardstate-as-resource.md) — BoardState 通过 initialize() 注入；状态机直接写入 board_state
- [ADR-0002](adr-0002-signal-orchestration.md) — 状态机发射的所有信号由 GameScene._wire_signals() 连线
- [ADR-0004](adr-0004-touch-input-architecture.md) — InputHandler 信号由本 ADR 的输入守卫规则处理/拒绝
- design/gdd/block-placement-elimination.md — States and Transitions 节；EC3（CLEARING 期间拒绝输入）；R4.6（逻辑-视觉分离执行顺序）
