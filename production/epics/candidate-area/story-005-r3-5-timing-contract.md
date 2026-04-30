# Story 005: R3.5 同帧时序契约 + E9 拖拽中 board_cleared

> **Epic**: candidate-area
> **Status**: Ready
> **Layer**: Core
> **Type**: Integration
> **Manifest Version**: 2026-04-29
> **Estimate**: M（~3 hours）— 纯 Integration 测试 + signal_watcher emit_history 顺序断言 + frame_count 同帧验证 + 2 AC（AC-21/23 跨系统契约）

## Context

**GDD**: `design/gdd/candidate-area.md`
**Requirement**: `TR-candidate-006`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: ADR-0007 Candidate Area Architecture + ADR-0002 Signal Orchestration（Signal Emission Ordering Contracts 子节）
**ADR Decision Summary**: R3.5 同帧时序契约 4 项 — C1 `slot_consumed` 早于 `board_cleared` 同帧 emit（由 #6 R3.4 (b) 早于 (d) 保证）/ C2 `board_cleared` 仅在 occupied_count==0 时 emit / C3 `_on_board_cleared` 必须**同步**调用 `_pending_supplements.clear()`（非 call_deferred）/ C4 `_resolve_pending_supplements` 仅 call_deferred 路径调用。E9 拖拽中 board_cleared 到达：GDScript 引用计数自动保护被拖拽 ShapeData 不被过早释放。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: GDScript 信号广播默认同步，监听者按 connect 顺序调用；`call_deferred` 队列在所有同步信号广播完毕后帧末统一执行；GDScript 引用计数自动管理 RefCounted 子类（ShapeData）的释放时机。

**Control Manifest Rules (Core layer)**:
- Required: R3.5 C1 — slot_consumed 必须早于 board_cleared 同帧 emit（实现责任：#6 BlockPlacementController._execute_placement (b) 早于 (d)）— ADR-0002 + ADR-0007
- Required: R3.5 C3 — `_on_board_cleared()` 同步清空 `_pending_supplements`，非 call_deferred — ADR-0007
- Required: R3.5 C4 — `_resolve_pending_supplements()` 仅 call_deferred 路径调用 — ADR-0007
- Forbidden: 在 `_on_board_cleared` 中使用 `call_deferred` 清空 _pending_supplements（违反 R3.5 C3 → 帧末 _resolve 执行时队列仍非空 → R4 完成后再补 1 个形状到已被覆盖槽位）— ADR-0007

---

## Acceptance Criteria

*From GDD `design/gdd/candidate-area.md`，scoped to this story:*

- [ ] **AC-21** E9 拖拽中 board_cleared 健壮性 — **行为断言**（不依赖引用计数 API，GDScript 不公开）：mock InputHandler emit `touch_drag_start`（玩家拖拽 Slot[0]）；mock #6 BlockPlacementController 在拖拽中途 emit `board_cleared`；mock ShapeLibrary 第 2 次返回 [s3,s4,s5]；**测试代码持有 `var test_ref: ShapeData = candidate_area.get_shape_at(0)` 在 board_cleared 之前** → 断言 (1) CandidateArea 进入 REFRESHING 后正常退出至 READY；(2) `_slots[0..2]` 替换为 [s3,s4,s5]（包括被拖拽的 Slot[0]）；(3) `candidate_area_refreshed(BOARD_CLEARED)` emit；(4) **`is_instance_valid(test_ref) == true`**（旧 ShapeData 仍存活，未被过早释放 — GDScript 引用计数自动保护，测试代码持有的引用即为证据）；(5) **断言 #6 mock 收到 `candidate_area_refreshed` 信号后调用 `cancel_drag()` mock 方法**（行为断言替代实现细节）；(6) 测试不崩溃；(7) 状态机最终在 READY
- [ ] **AC-23** R3.5 同帧时序契约 C1 专项断言：mock #6 BlockPlacementController；BoardState 预填至仅差最后 1 格即触发全清；测试用 GdUnit4 `signal_watcher` 注册监听 `candidate_area.slot_consumed` + `block_ctrl.board_cleared` 两个信号 → (1) 触发会同时 emit 两个信号的放置流程；(2) `signal_watcher.get_signal_emit_history()` 返回的列表中 `slot_consumed` 索引 < `board_cleared` 索引（**严格顺序断言**）；(3) 两个信号都在 1 帧内 emit（断言 frame_count 相同）；(4) `_pending_supplements.is_empty() == true`（C3 契约：`_on_board_cleared` 应当已清空待补位队列）

---

## Implementation Notes

*Derived from ADR-0007 + ADR-0002 Implementation Guidelines:*

**本 Story 是纯集成测试 — 不引入新生产代码。**

依赖前序 Stories 已实现的代码：
- Story 003 `consume()` + `_resolve_pending_supplements()`（C4 契约）
- Story 003 `_pending_supplements` 字段
- Story 004 `_on_board_cleared()` 同步清空 + R4 全量刷新（C3 契约）
- Story 004 mock #6 BlockPlacementController emit `board_cleared` 的接入路径

**测试构造要点**：

```gdscript
# tests/integration/candidate-area/r3_5_timing_contract_test.gd
# AC-23 测试构造：

func test_ac23_r3_5_c1_slot_consumed_before_board_cleared():
    var mock_block_ctrl = MockBlockPlacementController.new()
    var mock_shape_lib = MockShapeLibrary.new()
    var board_state = BoardState.new()
    board_state.initialize(8, 8)
    # 预填 BoardState 至仅差最后 1 格（63 格 occupied）
    _prefill_board(board_state, 63)

    var candidate_area = CandidateArea.new()
    candidate_area.shape_library = mock_shape_lib
    candidate_area.board_state = board_state
    candidate_area.block_placement_controller = mock_block_ctrl
    add_child(candidate_area)
    await candidate_area.initialized

    var watcher = SignalWatcher.new()
    watcher.watch(candidate_area, "slot_consumed")
    watcher.watch(mock_block_ctrl, "board_cleared")

    # 模拟 #6 BlockPlacementController 的放置流程：
    # (a) 写入棋盘最后 1 格 → (b) candidate_area.consume(0) → (c) clear → (d) emit board_cleared
    var initial_frame = Engine.get_process_frames()
    board_state.set_cell(7, 7, CellState.new(true, CellState.CellColor.BLUE))
    candidate_area.consume(0)  # 内部 emit slot_consumed (b)
    # (c) clear cells（mock 简化为直接 clear all）
    for r in 8:
        for c in 8:
            board_state.set_cell(r, c, CellState.new(false, CellState.CellColor.NONE))
    mock_block_ctrl.board_cleared.emit()  # (d)

    # 断言时序
    var history = watcher.get_signal_emit_history()
    var slot_consumed_idx = history.find("slot_consumed")
    var board_cleared_idx = history.find("board_cleared")
    assert_lt(slot_consumed_idx, board_cleared_idx, \
        "C1 violated: slot_consumed must emit before board_cleared")
    var final_frame = Engine.get_process_frames()
    assert_eq(initial_frame, final_frame, "Both signals must emit in same frame")
    assert_true(candidate_area._get_pending_supplements_for_test().is_empty(), \
        "C3 violated: _pending_supplements should be cleared by _on_board_cleared")
```

**关键约束**：
- AC-21 测试**必须**在 `mock_block_ctrl.board_cleared.emit()` **之前** `var test_ref = candidate_area.get_shape_at(0)`，让测试代码持有 ShapeData 引用作为引用计数证据
- AC-21 中 mock_block_ctrl 应实现 `cancel_drag()` mock 方法 + 监听自己的 candidate_area_refreshed connect（可在 GameScene._wire_signals 模式中验证）
- AC-23 中 BoardState 预填至 63 格的辅助函数 `_prefill_board(board, count)` 需在测试 helper 中实现
- `signal_watcher.get_signal_emit_history()` 需要 GdUnit4 / GUT 框架支持；若框架不支持则用自定义 emit_log: Array[String] 替代（在 connect 回调中 append 信号名）

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- **Story 003**: `_pending_supplements` 字段 + `_resolve_pending_supplements()` 实现（本 Story 仅验证 C3/C4 契约成立）
- **Story 004**: `_on_board_cleared()` 同步清空 + R4 全量刷新实现（本 Story 仅验证 C3 同步清空已生效）
- **Story 006**: `_get_pending_supplements_for_test()` 测试钩子（本 Story AC-23 断言 (4) 依赖此钩子，可暂用 `candidate_area._pending_supplements.is_empty()` 直接访问）
- **#6 BlockPlacementController 实现**：R3.4 (b)→(d) 顺序硬序由 BlockPlacementController 实现保证（不在 candidate-area Epic 范围内；本 Story 通过 mock 模拟正确顺序的 #6 行为）

---

## QA Test Cases

*Integration story — automated test specs:*

- **AC-21** E9 拖拽中 board_cleared 健壮性
  - Given: mock InputHandler；mock #6 BlockPlacementController（实现 `cancel_drag()` mock 方法 + 监听 `candidate_area_refreshed` 信号）；mock ShapeLibrary 第 1 次返回 [s0,s1,s2]，第 2 次返回 [s3,s4,s5]；CandidateArea initialize；mock_input emit `touch_drag_start(0, Vector2i(3,4))` 模拟拖拽开始
  - When:
    1. **测试代码持有引用**：`var test_ref: ShapeData = candidate_area.get_shape_at(0)`
    2. mock_block_ctrl emit `board_cleared`
    3. `await candidate_area.candidate_area_refreshed`
  - Then:
    1. CandidateArea 进入 REFRESHING 后正常退出至 READY（`state == State.READY`）
    2. `_slots[0..2]` 替换为 [s3,s4,s5]（包括被拖拽的 Slot[0]）
    3. signal_watcher 验证 `candidate_area_refreshed(BOARD_CLEARED)` emit
    4. **`is_instance_valid(test_ref) == true`**（GDScript 引用计数保护 — 测试代码持有的引用使旧 ShapeData 不被释放，是引用计数行为的最直接断言）
    5. mock_block_ctrl `cancel_drag()` 被调用 1 次（行为断言 — 验证 #6 监听 candidate_area_refreshed 后取消拖拽的契约）
    6. 测试不崩溃
    7. `state == State.READY`
  - Edge cases: test_ref 在 emit 前 `null` 检查（确保 get_shape_at(0) 返回非 null）；ShapeData 是否 `extends RefCounted`（验证引用计数适用）

- **AC-23** R3.5 同帧时序契约 C1 专项断言
  - Given: mock #6 BlockPlacementController；BoardState 预填至 63 格 occupied（仅差 1 格全清）；CandidateArea initialize；GUT signal_watcher 监听 `candidate_area.slot_consumed` + `mock_block_ctrl.board_cleared`
  - When: 模拟 #6 R3.4 完整流程同帧执行：
    1. `var initial_frame = Engine.get_process_frames()`
    2. `board_state.set_cell(7, 7, CellState.new(true, BLUE))`（(a) 写入最后 1 格）
    3. `candidate_area.consume(0)`（(b) 内部 emit slot_consumed）
    4. （(c) 模拟消除：clear all cells）
    5. `mock_block_ctrl.board_cleared.emit()`（(d) emit）
    6. `var final_frame = Engine.get_process_frames()`
  - Then:
    1. signal_watcher.get_signal_emit_history() 中 `slot_consumed` 索引 < `board_cleared` 索引（严格顺序）
    2. `initial_frame == final_frame`（同帧 emit）
    3. `candidate_area._pending_supplements.is_empty() == true`（C3 契约 — `_on_board_cleared` 同步清空生效）
    4. emit `candidate_area_refreshed(BOARD_CLEARED)` 已触发
  - Edge cases:
    - **反例验证（可选）**：交换 step 3 和 step 5 顺序（先 emit board_cleared 后 consume）→ 断言 _pending_supplements 帧末执行后会再补 1 个形状到已被覆盖的槽位（违约后果验证）；本反例可作为单独失败测试用例标记 expect_fail
    - 同 slot_index 多次 consume 后再 emit board_cleared → C3 同步清空仍生效

---

## Test Evidence

**Story Type**: Integration
**Required evidence**: `tests/integration/candidate-area/r3_5_timing_contract_test.gd` — must exist and pass

**Status**: [ ] Not yet created

---

## Dependencies

- **Depends on**: Story 003（_pending_supplements + _resolve_pending_supplements）/ Story 004（_on_board_cleared + R4 全量刷新）
- **Soft depends**: Story 006（`_get_pending_supplements_for_test` 测试钩子；可暂访问 `_pending_supplements` 内部字段）
- **Unlocks**: 本 Story 是契约验证终点，无下游 stories 依赖此处
