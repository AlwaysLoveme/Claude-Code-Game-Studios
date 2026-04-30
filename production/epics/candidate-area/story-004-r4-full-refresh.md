# Story 004: R4 全量刷新 + Tween.kill() 切断 R3 补位

> **Epic**: candidate-area
> **Status**: Ready
> **Layer**: Core
> **Type**: Integration
> **Manifest Version**: 2026-04-29
> **Estimate**: M（~3 hours）— R4 全量刷新 + Tween.kill() + 4 AC（含 AC-22 Tween 二选一兼容性）+ mock #6 BlockPlacementController

## Context

**GDD**: `design/gdd/candidate-area.md`
**Requirement**: `TR-candidate-007` / `TR-candidate-008`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: ADR-0007 Candidate Area Architecture
**ADR Decision Summary**: 监听 BlockPlacementController emit 的 `board_cleared` 信号 → `_on_board_cleared()` 同步清空 `_pending_supplements`（R3.5 C3 契约）→ 进入 REFRESHING 状态 → R4 步骤 1 `tween.kill()` 切断进行中的 R3 补位 Tween → R4 步骤 2 丢弃所有槽位 → R4 步骤 3 调用 `get_shapes(3, current_fill_rate)` + `assert(is_zero_approx(_get_fill_rate()))` → R4 步骤 4 依次填入 → R4 步骤 5 emit `candidate_area_refreshed(BOARD_CLEARED)`。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: `Tween.kill()` 切断进行中的 Tween，调用后 `Tween.is_valid()` 返回 false（Verification Required — AC-22 显式断言"二选一兼容性"`is_valid() == false` **或** `is_running() == false`）；`is_zero_approx()` 容差 1e-5 用于浮点零判定。

**Control Manifest Rules (Core layer)**:
- Required: `_on_board_cleared()` 必须**同步**调用 `_pending_supplements.clear()`，不用 call_deferred（R3.5 C3 契约）— ADR-0007
- Required: R4 步骤 1 必须 `tween.kill()` 切断进行中的 R3 补位 Tween（避免新旧形状叠加）— ADR-0007
- Required: 浮点零判定使用 `is_zero_approx()`，禁止 `== 0.0`（容差 1e-5 是 Godot 4 惯用法）— ADR-0007 + control-manifest
- Forbidden: `_on_board_cleared` 用 `call_deferred` 清空 _pending_supplements（违反 R3.5 C3）— ADR-0007

---

## Acceptance Criteria

*From GDD `design/gdd/candidate-area.md`，scoped to this story:*

- [ ] **AC-05** 棋盘清空全量刷新（实例 + 内容双断言）：mock ShapeLibrary `get_shapes(3, 0.0)` 第 1 次返回 [s0,s1,s2]，第 2 次返回 [s3,s4,s5]（内容不同的全新实例）；initialize 后记录 [s0,s1,s2]；mock #6 BlockPlacementController emit `board_cleared` → 断言 (1) `candidate_area_refreshed(BOARD_CLEARED)` 已触发；(2) 3 槽位全部非空；(3) `_slots[i] is s3/s4/s5`（新实例引用）；(4) `_slots[i] != s0/s1/s2`（旧实例已替换）；(5) `_slots[i].shape_type` 与 [s3,s4,s5] 一一对应（内容也已替换）
- [ ] **AC-12** 全量刷新信号：棋盘清空（mock board_cleared）→ `candidate_area_refreshed(RefreshReason.BOARD_CLEARED)` 信号已触发
- [ ] **AC-17** REFRESHING 状态可查询且数据保留：mock #6 BlockPlacementController；initialize 后记录 [s0,s1,s2]；emit `board_cleared` 进入 REFRESHING（在 R4 步骤 2 之前 pause 测试钩子，使用 `await get_tree().process_frame` 控制时机）→ 断言 (1) `state == State.REFRESHING`；(2) **R4 步骤 2 执行前**：`get_shape_at(0/1/2) == s0/s1/s2`（旧数据保留至清空时刻）；(3) `get_shape_at(-1)` 仍返回 null 不崩溃；(4) **R4 步骤 4 执行后**：`get_shape_at(0/1/2)` 返回新形状实例；(5) 整个过程不崩溃
- [ ] **AC-22** R4 步骤 1 终止 R3 补位动画：mock ShapeLibrary；initialize 后调用 `consume(0)` 触发 R3 步骤 4 补位（Tween 启动）；调用 `await get_tree().process_frame` 推进 1 帧（让 Tween 启动）；测试代码捕获 `var t = candidate_area._get_supplement_tween(0)`（依赖 Story 006 测试钩子）；mock #6 emit `board_cleared` → 断言 (1) `t.is_valid() == true` AND `t.is_running() == true`（emit 前 Tween 仍在跑）；(2) emit `board_cleared` 后**立即** `t.is_valid() == false` **或** `t.is_running() == false`（Tween 已被 R4 步骤 1 kill()）；(3) `await process_frame` 推进帧后断言 R4 步骤 2 完成（`_slots[0..2]` 全 null 短暂状态）；(4) `await candidate_area.candidate_area_refreshed`，确认 R4 完成；(5) 不崩溃，无悬挂 Tween 警告

---

## Implementation Notes

*Derived from ADR-0007 Implementation Guidelines:*

```gdscript
## 在 CandidateArea 类中添加（依赖 Story 001/002/003）

@export var block_placement_controller: BlockPlacementController  # 由 GameScene 注入

## R3 补位 Tween 缓存（仅供测试钩子访问；Story 006 暴露 _get_supplement_tween）
var _supplement_tweens: Array[Tween] = [null, null, null]

func _ready() -> void:
    ## R3.5 C3 契约：必须 connect 到 #6 BlockPlacementController 的 board_cleared
    block_placement_controller.board_cleared.connect(_on_board_cleared)
    initialize()  # Story 002 实现

## R4 监听器（TR-candidate-007）
func _on_board_cleared() -> void:
    ## R3.5 C3 契约：必须**同步**清空（非 call_deferred）
    ## 在帧末 _resolve_pending_supplements 执行前清空，让 R4 接管
    _pending_supplements.clear()
    _execute_r4_full_refresh()

func _execute_r4_full_refresh() -> void:
    if _state == State.INITIALIZING or _state == State.DESTROYED:
        return  # 防止初始化阶段误触发（见 #7 GDD F2 注意事项）

    _state = State.REFRESHING

    ## R4 步骤 1：终止当前进行中的 R3 补位 Tween（TR-candidate-008）
    for i in CANDIDATE_SLOT_COUNT:
        if _supplement_tweens[i] != null and _supplement_tweens[i].is_valid():
            _supplement_tweens[i].kill()
            _supplement_tweens[i] = null

    ## R4 步骤 2：丢弃所有槽位
    for i in CANDIDATE_SLOT_COUNT:
        _slots[i] = null

    ## R4 步骤 3：调用 get_shapes(3, current_fill_rate)
    var current_fill_rate: float = _get_fill_rate()
    assert(is_zero_approx(current_fill_rate), \
        "R4 entered but board not empty: fill_rate=%f" % current_fill_rate)
    var shapes: Array[ShapeData] = shape_library.get_shapes(CANDIDATE_SLOT_COUNT, current_fill_rate)

    ## R4 步骤 4：依次填入（与 R7 fail-safe 兼容 — 形状库返回少于 3 个时槽位保持 null）
    for i in shapes.size():
        _slots[i] = shapes[i]
    ## 视觉交错淡入由 Story 007 R8 视觉层实现

    ## R4 步骤 5：emit candidate_area_refreshed
    _state = State.READY
    candidate_area_refreshed.emit(RefreshReason.BOARD_CLEARED)
```

**关键约束**：
- `_on_board_cleared` 是**同步**回调（非 call_deferred）— Godot 信号广播默认同步，无需额外处理
- `_pending_supplements.clear()` **必须**在 `_execute_r4_full_refresh()` **之前**执行（R3.5 C3 契约：让帧末 `_resolve_pending_supplements` 看到空队列直接返回）
- R4 步骤 1 的 `tween.kill()` 必须**在丢弃 _slots 之前**：避免 Tween 在槽位被 null 后继续修改 `modulate.a` 触发空引用警告
- `assert(is_zero_approx(_get_fill_rate()))` 是**防御性断言**：理论上 `board_cleared` 信号触发时 `get_occupied_count() == 0`（由 #6 R3.4 step (d) 保证）；assert 失败说明 #6 实现违反契约
- R4 步骤 4 的 `for i in shapes.size()` 是 R7 fail-safe 兼容写法：若 `shapes.size() < 3` 则部分槽位保持 null，state 仍 READY

**Integration 测试要求**：
- mock `BlockPlacementController` emit `board_cleared` 信号驱动 R4
- 必须验证"emit 前后"的状态变化（AC-17 中 R4 步骤 2 之前 / 之后）
- AC-22 依赖 Story 006 暴露的 `_get_supplement_tween(slot_index)` 测试钩子访问 Tween 引用

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- **Story 005**: R3.5 同帧时序契约 C1（slot_consumed 早于 board_cleared）的集成验证 — 本 Story 仅验证 R4 收到 board_cleared 后行为正确，不测试时序顺序
- **Story 006**: `_get_supplement_tween(slot_index)` 测试钩子接口（AC-22 依赖此钩子；本 Story 在测试中可暂用 `candidate_area._supplement_tweens[i]` 直接访问内部字段，但生产代码不暴露）
- **Story 007**: R3/R4 视觉淡入 Tween 的实际启动（本 Story 仅占位 `_supplement_tweens[i]` 字段；R3 补位淡入 Tween 由 Story 007 启动）

---

## QA Test Cases

*Integration story — automated test specs:*

- **AC-05** 棋盘清空全量刷新（实例 + 内容双断言）
  - Given: mock #6 BlockPlacementController（GUT mock 类）；mock ShapeLibrary `get_shapes(3, 0.0)` 第 1 次返回 [s0,s1,s2]，第 2 次返回 [s3,s4,s5]（不同 ShapeData 实例）；CandidateArea 注入 mock 后 initialize
  - When: 记录 `var initial_shapes = [_slots[0], _slots[1], _slots[2]]`；mock_block_ctrl emit `board_cleared`
  - Then:
    1. `signal_watcher.assert_signal_emitted_with_parameters(candidate_area, "candidate_area_refreshed", [RefreshReason.BOARD_CLEARED])`
    2. `is_slot_empty(0/1/2) == false`
    3. `_slots[0] is s3` AND `_slots[1] is s4` AND `_slots[2] is s5`（实例引用）
    4. `_slots[0] != initial_shapes[0]`（旧实例已替换）
    5. `_slots[i].cells.hash() == s3/s4/s5.cells.hash()`（内容一致性）
  - Edge cases: get_shapes 第 2 次返回 [] → R7 fail-safe，三槽全 null + state == READY + push_warning

- **AC-12** 全量刷新信号
  - Given: mock #6 + mock ShapeLibrary；CandidateArea initialize
  - When: mock_block_ctrl emit `board_cleared`
  - Then: `signal_watcher.assert_signal_emitted_with_parameters(candidate_area, "candidate_area_refreshed", [RefreshReason.BOARD_CLEARED])`
  - Edge cases: 多次 emit `board_cleared` → 每次 emit 都触发一次 candidate_area_refreshed（不去重）

- **AC-17** REFRESHING 状态可查询且数据保留
  - Given: mock #6 + mock ShapeLibrary；CandidateArea initialize 后记录 `var initial = [s0,s1,s2]`；构造测试钩子在 `_execute_r4_full_refresh` 步骤 1 之前 pause（可通过覆写或注入断点）
  - When: emit `board_cleared` → 在 R4 步骤 2 之前断言 / 步骤 4 之后再次断言
  - Then:
    1. `state == State.REFRESHING`（步骤 2 之前）
    2. **R4 步骤 2 之前**：`get_shape_at(0/1/2)` 返回 [s0,s1,s2]（旧数据保留至清空时刻）
    3. `get_shape_at(-1)` 仍返回 null 不崩溃
    4. **R4 步骤 4 之后**：`get_shape_at(0/1/2)` 返回新形状实例
    5. 全程不崩溃
  - Edge cases: REFRESHING 状态下调用 `consume(0)` 应被 state 守卫拒绝（push_warning，Story 003 已实现）

- **AC-22** R4 步骤 1 终止 R3 补位动画
  - Given: mock ShapeLibrary；CandidateArea initialize；调用 `consume(0)` 触发 R3 步骤 4 补位（启动 _supplement_tweens[0]）；`await get_tree().process_frame` 推进 1 帧让 Tween 启动；测试代码 `var t = candidate_area._supplement_tweens[0]`（或通过 Story 006 钩子）
  - When: mock_block_ctrl emit `board_cleared`
  - Then:
    1. emit 前断言：`t.is_valid() == true` AND `t.is_running() == true`（R3 补位 Tween 仍在跑）
    2. emit 后**立即**断言（不 await）：`t.is_valid() == false` **或** `t.is_running() == false`（Tween 已被 kill()）
    3. `await get_tree().process_frame` 推进帧后断言 R4 步骤 2 完成（一帧内 _slots[0..2] 全 null 的过渡状态可被捕获）
    4. `await candidate_area.candidate_area_refreshed` 确认 R4 完成
    5. 不崩溃，无 "Tween still running" 警告
  - Edge cases: emit board_cleared 时 Tween 已自然结束（R3 补位淡入 ≤ 0.15s）— `is_valid()` 已 false，kill() 调用是 no-op，不报错

---

## Test Evidence

**Story Type**: Integration
**Required evidence**: `tests/integration/candidate-area/r4_full_refresh_test.gd` — must exist and pass

**Status**: [ ] Not yet created

---

## Dependencies

- **Depends on**: Story 001（数据层）/ Story 002（initialize / state == READY）/ Story 003（_pending_supplements 字段需要存在以做 .clear()）
- **Soft depends**: Story 006（`_get_supplement_tween` 测试钩子；本 Story 测试可暂访问内部字段，待 Story 006 完成后切换到钩子）
- **Unlocks**: Story 005（R3.5 集成测试需要 R4 路径完整）/ Story 007（R8 视觉层需要 R4 数据层稳定）
