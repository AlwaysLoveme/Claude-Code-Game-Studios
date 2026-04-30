# ADR-0007: Candidate Area Architecture (Deferred Supplement Pattern)

## Status
Accepted

## Date
2026-04-29

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.6 |
| **Domain** | Core / Gameplay |
| **Knowledge Risk** | LOW — `call_deferred` 调度、Tween API、Signal API 自 Godot 4.0 起稳定，4.4–4.6 无破坏性变更 |
| **References Consulted** | `docs/engine-reference/godot/VERSION.md`；`docs/engine-reference/godot/current-best-practices.md`（call_deferred 帧末执行模型）；ADR-0002（Signal Emission Ordering Contracts 子节）；ADR-0005（CLEARING/AWAITING_CANDIDATE_REFRESH 状态机）；ADR-0006（get_shapes(count, fill_rate) 接口） |
| **Post-Cutoff APIs Used** | `is_zero_approx()`（Godot 4.0+，浮点零判定容差 1e-5 — 用于 R4 fill_rate 断言保护）；`Tween.kill()`（4.0+，用于 R4 步骤 1 切断 R3 补位 Tween） |
| **Verification Required** | 确认 `call_deferred("_resolve_pending_supplements")` 在同一 _process 调用栈内的 deferred 队列严格按入队顺序执行；确认 `_on_board_cleared` 同步回调（非 deferred）在 emit 后立即调用；确认 Tween.kill() 切断进行中 Tween 后 Tween.is_valid() 返回 false |

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | ADR-0001（BoardState as Resource — 候选区通过 @export 注入只读）；ADR-0002（Signal Orchestration + Signal Emission Ordering Contracts）；ADR-0005（CLEARING/AWAITING_CANDIDATE_REFRESH 状态机）；ADR-0006（ShapeLibrary get_shapes(count, fill_rate) 接口） |
| **Enables** | Epic: 方块候选区 (#7) 实现 |
| **Blocks** | Epic: 方块放置与消除 (#6) 实现（BlockPlacementController 调用 consume() 驱动 R3） |
| **Ordering Note** | 本 ADR 必须在 CandidateArea 编码前 Accepted；引用的上游 ADR 全部已 Accepted |

## Context

### Problem Statement

候选区 GDD（#7 candidate-area.md，2026-04-29 Approved）经 5 次评审累计 32 Blocking 全部修复，定义了一套**双路径补位机制**：

- **R3 逐槽补位**：每次 `consume(slot_index)` 后，候选区通过 `call_deferred` 推迟到帧末决定是否补 1 个形状到该槽位
- **R4 全量刷新**：当 BlockPlacementController emit `board_cleared` 时，候选区同步收到信号 → 清空 `_pending_supplements` → 进入 REFRESHING → 调用 `get_shapes(3, 0.0)` 全量替换 → emit `candidate_area_refreshed`

两条路径必须协同：若同帧内 `slot_consumed` 与 `board_cleared` 都被 emit，R4 必须接管所有槽位（包括 R3 推迟未执行的那个），避免"补位→覆盖"视觉噪声。这套同步语义无法仅靠"系统直接调用"或"信号广播"实现——需要**deferred queue + 同步信号清空标志位**的组合模式。

此外：
- E9 拖拽中 `board_cleared` 到达时，被拖拽 ShapeData 不能过早释放（GDScript 引用计数兜底）
- R7 空池 fail-safe：`get_shapes` 返回空时状态机不能死锁
- R8 拖拽视觉 4 阶段 + 形状幽灵跨 GDD 契约（与 #6 的幽灵 1.0× 缩放协同）
- 测试钩子接口：3 个 `_get_*_for_test` 方法 GDD 显式定义

### Constraints

- 不能违反 ADR-0001（BoardState 为纯数据层，候选区只读 `get_occupied_count()`/`get_width()`/`get_height()`）
- 不能违反 ADR-0002（信号通信 + Signal Emission Ordering Contracts 已锁定 `slot_consumed` 早于 `board_cleared`）
- 必须与 ADR-0005 `_execute_placement` 顺序对齐（(a)→(b)→(c)→(d)）
- 必须与 ADR-0006 `get_shapes(count, fill_rate)` 接口一致（fill_rate 由候选区 `_get_fill_rate()` 在调用时刻计算）
- Headless GUT/GdUnit4 测试可控（测试钩子 + Tween.kill() + 信号 watcher）

### Requirements

- 4 态状态机：INITIALIZING / READY（允许空槽）/ REFRESHING / DESTROYED
- 数据写入接口：consume(slot_index) / reset()
- 数据查询接口：get_shape_at / is_slot_empty / get_all_shapes（返回副本）
- 信号：slot_consumed / candidate_area_refreshed / initialized
- 测试钩子：_get_dim_tween_for_test / _get_supplement_tween / _get_pending_supplements_for_test

## Decision

**CandidateArea 实现为 `class_name CandidateArea extends Node`，使用 `call_deferred` 推迟 R3 逐槽补位决定到帧末，配合 `_on_board_cleared` 同步清空 `_pending_supplements: Dictionary[int, bool]` 实现 R3/R4 协同。所有跨系统通信通过 ADR-0002 信号编排 + 依赖注入完成；ShapeData 持有链交由 GDScript 引用计数管理。**

### Class Skeleton

```gdscript
class_name CandidateArea extends Node

const CANDIDATE_SLOT_COUNT: int = 3  # registry 锁定值

enum State { INITIALIZING, READY, REFRESHING, DESTROYED }
enum RefreshReason { BOARD_CLEARED }

## 依赖注入（GameScene._initialize_systems 阶段连接）
@export var shape_library: ShapeLibrary
@export var board_state: BoardState
@export var block_placement_controller: BlockPlacementController  # 监听 board_cleared

## 内部状态
var _slots: Array[Variant] = [null, null, null]  # 合法包含 null（见 R5）
var _state: State = State.INITIALIZING
var _pending_supplements: Dictionary = {}        # Dictionary[int, bool] 等价；幂等性优先

## R3 补位 Tween / R8 DIMMED Tween 缓存（仅供测试钩子访问）
var _supplement_tweens: Array[Tween] = [null, null, null]
var _dim_tweens: Array[Tween] = [null, null, null]

## 公开信号
signal slot_consumed(slot_index: int)
signal candidate_area_refreshed(reason: RefreshReason)
signal initialized

func _ready() -> void:
    block_placement_controller.board_cleared.connect(_on_board_cleared)
    initialize()

func _exit_tree() -> void:
    ## 显式 disconnect 是工程清晰性约束（见 #7 GDD F2）
    ## 候选区与 controller 是兄弟节点，生命周期不绑定；显式 disconnect 防止
    ## 候选区先释放后 controller emit 时 Callable 失效告警
    if block_placement_controller != null \
       and block_placement_controller.board_cleared.is_connected(_on_board_cleared):
        block_placement_controller.board_cleared.disconnect(_on_board_cleared)
    _state = State.DESTROYED
```

### R2 初始填充

```gdscript
func initialize() -> void:
    _state = State.INITIALIZING
    var shapes: Array[ShapeData] = shape_library.get_shapes(CANDIDATE_SLOT_COUNT, 0.0)
    for i in CANDIDATE_SLOT_COUNT:
        if i < shapes.size():
            _slots[i] = shapes[i]
        else:
            ## R7 fail-safe：形状库返回少于 3 个时槽位保持 null
            push_warning("CandidateArea.initialize: shape pool exhausted at slot %d" % i)
            _slots[i] = null
    _state = State.READY  # 即使空槽存在也进入 READY（R7 不死锁约束）
    initialized.emit()
```

### R3 逐槽补位（call_deferred 推迟决定）

```gdscript
func consume(slot_index: int) -> void:
    if _state != State.READY:
        push_warning("CandidateArea.consume: ignored in state %s" % State.keys()[_state])
        return
    if slot_index < 0 or slot_index >= CANDIDATE_SLOT_COUNT:
        push_warning("CandidateArea.consume: out of range slot_index=%d" % slot_index)
        return

    # step 1+2：置空 + emit slot_consumed（同步）
    _slots[slot_index] = null
    slot_consumed.emit(slot_index)

    # step 3：入队 _pending_supplements 并 call_deferred（不立即补位）
    _pending_supplements[slot_index] = true
    call_deferred("_resolve_pending_supplements")

func _on_board_cleared() -> void:
    ## R3.5 C3 契约：必须同步清空（非 call_deferred）
    ## 在帧末 _resolve_pending_supplements 执行前清空，让 R4 全量刷新接管
    _pending_supplements.clear()
    _execute_r4_full_refresh()

func _resolve_pending_supplements() -> void:
    ## R3.5 C4 契约：仅 call_deferred 路径调用，禁止外部直接调用
    if _pending_supplements.is_empty():
        return  # 已被 _on_board_cleared 清空
    var fill_rate: float = _get_fill_rate()
    for slot_index in _pending_supplements.keys():
        assert(_slots[slot_index] == null, "R3 step 5: slot must be null after step 1")
        var shapes: Array[ShapeData] = shape_library.get_shapes(1, fill_rate)
        if shapes.is_empty():
            ## R7 空池 fail-safe — 槽位保持 null，状态机不死锁
            push_warning("CandidateArea: shape pool exhausted at slot %d" % slot_index)
            continue
        _slots[slot_index] = shapes[0]
        _start_supplement_fade_in(slot_index)  # ≤ 0.15s 视觉淡入，不阻塞数据层
    _pending_supplements.clear()  # 帧末后必须清空（即使部分槽位空池）
```

### R4 棋盘清空全量刷新

```gdscript
func _execute_r4_full_refresh() -> void:
    if _state == State.INITIALIZING or _state == State.DESTROYED:
        return  # 防止初始化阶段误触发（见 F2）

    _state = State.REFRESHING

    ## R4 step 1：终止当前进行中的 R3 补位 Tween
    for i in CANDIDATE_SLOT_COUNT:
        if _supplement_tweens[i] != null and _supplement_tweens[i].is_valid():
            _supplement_tweens[i].kill()
            _supplement_tweens[i] = null

    ## R4 step 2：丢弃所有槽位
    for i in CANDIDATE_SLOT_COUNT:
        _slots[i] = null

    ## R4 step 3：调用 get_shapes(3, current_fill_rate)
    var current_fill_rate: float = _get_fill_rate()
    assert(is_zero_approx(current_fill_rate), \
        "R4 entered but board not empty: fill_rate=%f" % current_fill_rate)
    var shapes: Array[ShapeData] = shape_library.get_shapes(CANDIDATE_SLOT_COUNT, current_fill_rate)

    ## R4 step 4：依次填入 + 视觉交错淡入（80ms 间隔，与 R7 fail-safe 兼容）
    for i in shapes.size():
        _slots[i] = shapes[i]
    _start_full_refresh_fade_in()  # 视觉层异步，不阻塞数据

    ## R4 step 5：emit candidate_area_refreshed
    _state = State.READY
    candidate_area_refreshed.emit(RefreshReason.BOARD_CLEARED)

func _get_fill_rate() -> float:
    var total: int = board_state.get_width() * board_state.get_height()
    if total <= 0:
        return 0.0  # 防御：理论不发生（GRID_WIDTH/HEIGHT ≥ 6）
    return float(board_state.get_occupied_count()) / float(total)
```

### 同帧时序：R3.5 契约的实现保证

| 契约 | ADR-0007 实现位置 |
|------|-----------------|
| C1 — slot_consumed 早于 board_cleared | 由 BlockPlacementController.R3.4 (b)→(d) 顺序保证（ADR-0005）；CandidateArea 的 `consume()` 是 (b) 的内部实现 |
| C2 — board_cleared 仅在 occupied_count==0 时 emit | BlockPlacementController 实现责任（ADR-0005 _execute_placement (d) 步骤）|
| C3 — _on_board_cleared 同步清空 _pending_supplements | `_on_board_cleared()` 直接调用 `_pending_supplements.clear()`，非 call_deferred |
| C4 — _resolve_pending_supplements 仅 call_deferred 调用 | 私有方法 + `_` 前缀；通过文档约束；测试通过 GDScript 覆盖率工具验证调用栈 |

### 状态机转换

```
[CREATED] --initialize()--> [INITIALIZING]
[INITIALIZING] --fill flow completes--> [READY]   (即使空池，R7 fail-safe)
[READY] --consume() (no board_cleared this frame)--> [READY]   (自循环：R3 逐槽补位)
[READY] --board_cleared signal--> [REFRESHING]
[REFRESHING] --R4 fill flow completes--> [READY]   (emit candidate_area_refreshed)
[*] --queue_free()--> [DESTROYED]
```

**关键约束**：
- `INITIALIZING` 下 InputHandler 通过 `state != READY` 阻断触摸查询
- `REFRESHING` 下不接受新触摸；R3 补位 Tween 进行中时由 R4 step 1 `kill()`
- `READY` = 不在 INITIALIZING/REFRESHING/DESTROYED 中；**允许空槽存在**（R7 兼容）
- 数据补位必须同帧完成（≤ 16.6ms）；视觉淡入 ≤ 0.15s 异步

### 测试钩子接口

```gdscript
## 仅供测试代码访问（OS.is_debug_build() 下可用，Release 构建可移除）
func _get_dim_tween_for_test(slot_index: int) -> Tween:
    return _dim_tweens[slot_index] if slot_index >= 0 and slot_index < CANDIDATE_SLOT_COUNT else null

func _get_supplement_tween(slot_index: int) -> Tween:
    return _supplement_tweens[slot_index] if slot_index >= 0 and slot_index < CANDIDATE_SLOT_COUNT else null

func _get_pending_supplements_for_test() -> Dictionary:
    return _pending_supplements.duplicate()  # 副本，防止测试代码意外修改
```

### E9 拖拽中 board_cleared 处理

GDScript 引用计数自动保护：BlockPlacementController 持有的 ShapeData 引用在候选区 `_slots[i] = null` 后**不被过早释放**（候选区只是放弃自己的引用）。R4 全量刷新后：
- 候选区 emit `candidate_area_refreshed` → 监听该信号的 BlockPlacementController（已在 ADR-0005 _execute_placement (e) await）应取消当前拖拽 + emit `touch_drag_interrupted(&"board_cleared")`
- BlockPlacementController 释放最后一个 ShapeData 引用后，Godot 自动 GC 旧形状

跨 GDD 责任：拖拽取消 + 幽灵回收的视觉序列由 #6 实现并测试；本 ADR 仅声明候选区数据层在 E9 下保持 REFRESHING → READY 转换的健壮性。

## Alternatives Considered

### Alternative 1: 立即补位（无 call_deferred）

- **Description**: `consume(slot_index)` 同步立即调用 `get_shapes(1, ...)` 补位
- **Pros**: 实现最简单；无 deferred 队列调度复杂度
- **Cons**: 同帧 board_cleared emit 时已补位的形状会被 R4 全量覆盖，造成"补位→覆盖"视觉噪声且违反 R3.5 时序契约设计意图
- **Rejection Reason**: 直接违反 #7 GDD R3 设计意图

### Alternative 2: 显式状态查询替代信号

- **Description**: BlockPlacementController 在每次 consume 后查询 `board_state.get_occupied_count()` 决定是否触发 R4
- **Pros**: 无需信号编排
- **Cons**: 候选区被迫持有 BoardState 反向控制权（违反 ADR-0001 数据层定位）；时序仍然脆弱（必须确保查询发生在所有写入完成后）
- **Rejection Reason**: 违反 ADR-0001 + ADR-0002 已确立的信号编排模式

### Alternative 3: SignalBus / EventBus 全局事件

- **Description**: 使用 Autoload EventBus 解耦 board_cleared 信号源
- **Pros**: 零跨系统直接引用
- **Cons**: 违反 ADR-0001 禁止 game-logic Autoload 约定；调试复杂度高
- **Rejection Reason**: 违反 ADR-0001

## Consequences

### Positive

- **同帧时序明确**：`call_deferred` + 同步 `_on_board_cleared` 清空标志位的组合模式精确匹配 R3.5 契约
- **R7 fail-safe 健壮**：空池场景下状态机仍能进入 READY，不死锁
- **可测试性**：测试钩子 + Tween.kill() + signal_watcher 全覆盖 23 条 AC
- **ADR-0002 一致**：所有跨系统通信仍通过信号 + 依赖注入；不破坏 Signal Orchestration 模式

### Negative

- **call_deferred 调度依赖**：实现者必须理解 Godot 4 帧末 deferred 队列执行模型；新人易写出"立即补位"的错误版本
- **测试钩子代码进入生产**：`_get_*_for_test` 方法在 Release 构建可剥离但需要构建脚本配合

### Risks

- **风险**：`_on_board_cleared` 误用 `call_deferred` 而非同步调用 `_pending_supplements.clear()` → 违反 R3.5 C3 契约
  **缓解**：本 ADR + control-manifest 明确约束；AC-23 信号顺序专项断言覆盖

- **风险**：测试钩子被生产代码错误调用（绕过状态机 invariant）
  **缓解**：方法名 `_` 前缀 + 命名约定 `_for_test`；代码审查阶段拦截

- **风险（LOW）**：Tween.kill() 在某些 Godot 4.6 边界场景下不立即失效（`is_valid()` 仍返回 true 一帧）
  **缓解**：AC-22 显式断言"emit board_cleared 后立即 `is_valid() == false` 或 `is_running() == false`"，二选一兼容性更好

## GDD Requirements Addressed

| GDD 系统 | 需求 ID | 需求 | 本 ADR 如何满足 |
|---------|--------|------|--------------|
| candidate-area.md | TR-candidate-001 | CANDIDATE_SLOT_COUNT=3 | const 锁定值 |
| candidate-area.md | TR-candidate-002 | 初始填充 get_shapes(3, 0.0) → Slot[0..2] | initialize() 实现 |
| candidate-area.md | TR-candidate-003 | consume() R3 步骤 1-5 (call_deferred) | consume() + _resolve_pending_supplements() 实现 |
| candidate-area.md | TR-candidate-004 | _pending_supplements: Dictionary[int, bool] 幂等性 | 类内字段 + Dictionary 选型理由 |
| candidate-area.md | TR-candidate-005 | _get_fill_rate() 公式 | 实现节明确公式 + 防御 total<=0 |
| candidate-area.md | TR-candidate-006 | R3.5 C1-C4 时序契约 | "同帧时序契约的实现保证"表 |
| candidate-area.md | TR-candidate-007 | R4 监听 board_cleared + assert is_zero_approx | _execute_r4_full_refresh() 实现 |
| candidate-area.md | TR-candidate-008 | R4 step 1 kill() 进行中 R3 Tween | _execute_r4_full_refresh() step 1 |
| candidate-area.md | TR-candidate-009 | _slots: Array[Variant] 含 null | 类内字段定义 + 注释 |
| candidate-area.md | TR-candidate-010 | 公开接口（get_shape_at / consume / reset 等）| Class Skeleton 列出 |
| candidate-area.md | TR-candidate-011 | 测试钩子 _get_*_for_test | "测试钩子接口"节 |
| candidate-area.md | TR-candidate-012 | R7 空池 fail-safe | initialize() / _resolve_pending_supplements() 中 push_warning + 槽位保持 null |
| candidate-area.md | TR-candidate-013 | R8 拖拽视觉 4 阶段 + 幽灵 1.0× | 由 GDD R8 + #6 GDD Visual/Audio Requirements 跨 GDD 契约共同保证；本 ADR 仅锁定数据层支持 |
| candidate-area.md | TR-candidate-014 | 状态机 4 态 + R7 不死锁 | 状态机转换图 |
| candidate-area.md | TR-candidate-015 | 信号定义 + _exit_tree() disconnect | Class Skeleton + _exit_tree 实现 |

## Performance Implications

- **CPU**: `consume()` 同步开销 ≤ 1µs；`_resolve_pending_supplements()` 帧末执行，最多 3 次 `get_shapes(1, fill_rate)` 调用（每次 O(colors+shapes) ≤ 10 次随机），总开销 ≤ 100µs
- **Memory**: `_pending_supplements: Dictionary[int, bool]` 最多 3 entries（≤ 100 bytes）；`_supplement_tweens` / `_dim_tweens` 最多 6 Tween 引用（≤ 200 bytes）
- **Load Time**: 无影响
- **Network**: 不适用

## Migration Plan

无现有代码，无迁移需求。本 ADR 在 CandidateArea 编码前 Accepted。

## Validation Criteria

1. **R3 逐槽补位 deferred 调度测试**（AC-03/04/06）：固定 RNG seed，连续 consume 3 次，断言 `_pending_supplements` 在帧末后为空 + 三槽全部填充
2. **R3.5 C1 同帧顺序断言**（AC-23）：signal_watcher 记录 `slot_consumed` 与 `board_cleared` emit 索引，前者必须 < 后者
3. **R3.5 C3 同步清空断言**：emit board_cleared 后立即查询 `_get_pending_supplements_for_test()` 返回空 Dictionary
4. **R4 全量刷新 vs R3 补位互斥**（AC-05/AC-22）：R3 补位 Tween 进行中 emit board_cleared，断言 Tween.is_valid() 立即变 false + 槽位被 R4 替换
5. **R7 空池不死锁**（AC-20）：mock ShapeLibrary 返回 []，断言 state == READY + initialized 信号已 emit + 后续 consume 不崩溃
6. **E9 引用计数保护**（AC-21）：测试代码持有 `var test_ref = candidate_area.get_shape_at(0)`，emit board_cleared 后断言 `is_instance_valid(test_ref) == true`

## Related Decisions

- [ADR-0001](adr-0001-boardstate-as-resource.md) — BoardState 注入只读，候选区遵循纯数据层定位
- [ADR-0002](adr-0002-signal-orchestration.md) — Signal Emission Ordering Contracts 锁定 R3.5 C1/C2
- [ADR-0005](adr-0005-non-blocking-animation.md) — _execute_placement (b) consume() / (d) board_cleared / (e) await candidate_area_refreshed
- [ADR-0006](adr-0006-shape-library-color-weight.md) — get_shapes(count, fill_rate) 接口契约
- design/gdd/candidate-area.md — #7 GDD Approved（5 次评审累计 32 Blocking 全部修复）
- design/gdd/block-placement-elimination.md — #6 GDD R3.4 / R3.4.1 / R6.4 同步修订
