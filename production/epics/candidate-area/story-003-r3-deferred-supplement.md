# Story 003: R3 逐槽补位 call_deferred 机制

> **Epic**: candidate-area
> **Status**: Ready
> **Layer**: Core
> **Type**: Logic
> **Manifest Version**: 2026-04-29
> **Estimate**: M（~3-4 hours）— call_deferred 机制 + Dictionary 幂等性 + RNG 确定性 + 6 AC（含 AC-13 顺序敏感）

## Context

**GDD**: `design/gdd/candidate-area.md`
**Requirement**: `TR-candidate-003` / `TR-candidate-004` / `TR-candidate-005`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: ADR-0007 Candidate Area Architecture
**ADR Decision Summary**: `consume(slot_index)` 同步置空 + emit slot_consumed + 入队 `_pending_supplements: Dictionary[int, bool]` + `call_deferred("_resolve_pending_supplements")` 推迟到帧末决定补位；`_resolve_pending_supplements` 帧末执行时若 `_pending_supplements` 已被 R4 同步清空则直接返回，否则按队列对每个 slot_index 调用 `get_shapes(1, _get_fill_rate())` 补位；R3.5 C4 契约：`_resolve_pending_supplements` 仅 call_deferred 路径调用，禁止外部直接调用。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: `call_deferred` 帧末执行队列严格按入队顺序；同一 _process 调用栈内 deferred 队列在所有同步信号广播完毕后统一执行。`is_zero_approx()` 容差 1e-5 用于 fill_rate 防御（理论 ≥ 0）。

**Control Manifest Rules (Core layer)**:
- Required: `consume()` 必须使用 `call_deferred("_resolve_pending_supplements")` 推迟到帧末（不立即补位）— ADR-0007
- Required: `_pending_supplements: Dictionary` 数据结构（key=slot_index，value=占位 bool；幂等性）— ADR-0007
- Required: `_resolve_pending_supplements()` 仅 call_deferred 路径调用（R3.5 C4 契约）— ADR-0007
- Required: `_get_fill_rate()` 公式 `board_state.get_occupied_count() / (get_width() * get_height())`，total<=0 防御返回 0.0 — ADR-0007 + #7 GDD R3
- Forbidden: 立即补位（`consume()` 中同步调用 `get_shapes(1, ...)`）违反 R3.5 时序契约 — ADR-0007

---

## Acceptance Criteria

*From GDD `design/gdd/candidate-area.md`，scoped to this story:*

- [ ] **AC-02** 槽位消耗：直接调用 `candidate_area.consume(0)`（无需通过 InputHandler 或 BoardState）→ `is_slot_empty(0) == true` AND `_slots[0] == null`
- [ ] **AC-03** 即时补位：Slot[0] 被消耗后在 `consume()` 调用返回时**帧末**已被填充（`is_slot_empty(0) == false`）；测试通过 `await get_tree().process_frame` 推进 deferred 队列
- [ ] **AC-04** 补位形状随机性确定性：固定 ShapeLibrary RNG seed=12345 + fill_rate=0.5；连续 `consume(0)` + 帧推进 10 次（每次记录返回 shape）；用同一 seed 跑两遍 → 两遍返回的 shape ID 序列**完全一致**（确定性）；序列中至少 3 种不同 shape ID（多样性证明 RNG 真实工作）
- [ ] **AC-06** 全量刷新触发条件（反向断言）：mock BoardState（不 emit `board_cleared`）；调用 `consume(0)` → `candidate_area_refreshed` 信号未触发；`slot_consumed(0)` 已触发；`is_slot_empty(0) == false`（R3 补位完成）
- [ ] **AC-11** 槽位消耗信号：形状被放置 → `slot_consumed(slot_index)` 信号已触发，参数值正确
- [ ] **AC-13** 连续快速放置——每次消耗触发独立形状库调用且顺序确定：mock ShapeLibrary 记录每次 `get_shapes(count, fill_rate)` 调用参数 `call_log`；固定 RNG seed=12345；依次调用 `consume(0)` / `consume(1)` / `consume(2)`（无帧间隔）；await 帧末后断言 (1) `call_log.size() == 4`（initialize 1 + 3 次消耗）；(2) `call_log[0] == {count: 3, fill_rate: 0.0}`（initialize）；(3) `call_log[1..3]` 的 count 均为 1（非批量）；(4) call_log[1..3] 的 fill_rate 反映各次实际 board 占用率（顺序敏感）；(5) 三槽 is_slot_empty 全 false；(6) 用同一 seed 跑两遍 call_log 完全一致

---

## Implementation Notes

*Derived from ADR-0007 Implementation Guidelines:*

```gdscript
## 在 CandidateArea 类中添加（依赖 Story 001 + Story 002）

## 内部字段
var _pending_supplements: Dictionary = {}  # Dictionary[int, bool]（TR-candidate-004）

## R3 逐槽补位（TR-candidate-003）
func consume(slot_index: int) -> void:
    if _state != State.READY:
        push_warning("CandidateArea.consume: ignored in state %s" % State.keys()[_state])
        return
    if slot_index < 0 or slot_index >= CANDIDATE_SLOT_COUNT:
        push_warning("CandidateArea.consume: out of range slot_index=%d" % slot_index)
        return

    ## step 1+2：置空 + emit slot_consumed（同步）
    _slots[slot_index] = null
    slot_consumed.emit(slot_index)

    ## step 3：入队 _pending_supplements 并 call_deferred（不立即补位）
    _pending_supplements[slot_index] = true
    call_deferred("_resolve_pending_supplements")

func _resolve_pending_supplements() -> void:
    ## R3.5 C4 契约：仅 call_deferred 路径调用
    if _pending_supplements.is_empty():
        return  # 已被 _on_board_cleared 清空（Story 004 实现）

    var fill_rate: float = _get_fill_rate()
    for slot_index in _pending_supplements.keys():
        assert(_slots[slot_index] == null, "R3 step 5: slot must be null after step 1")
        var shapes: Array[ShapeData] = shape_library.get_shapes(1, fill_rate)
        if shapes.is_empty():
            ## R7 空池 fail-safe — 槽位保持 null（与 Story 002 一致）
            push_warning("CandidateArea: shape pool exhausted at slot %d" % slot_index)
            continue
        _slots[slot_index] = shapes[0]
        ## 视觉淡入由 Story 007 R8 视觉层实现，本 Story 仅完成数据补位

    _pending_supplements.clear()  ## 帧末后必须清空（即使部分槽位空池）

func _get_fill_rate() -> float:
    var total: int = board_state.get_width() * board_state.get_height()
    if total <= 0:
        return 0.0  ## 防御：理论不发生（GRID_W/H ≥ 6）
    return float(board_state.get_occupied_count()) / float(total)
```

**关键约束**：
- `consume()` 步骤 1+2 是**同步**的（_slots 置空 + emit slot_consumed 立即生效）
- 步骤 3 `_pending_supplements[slot_index] = true` 是同步的（让监听 slot_consumed 的下游可立即查询）
- 步骤 4 `call_deferred` 推迟到**帧末**：所有同步信号广播完毕后引擎统一处理 deferred 队列
- `_pending_supplements` 是 Dictionary（不是 Array）— 同 slot_index 多次入队只补位 1 次（幂等性）
- `_resolve_pending_supplements` **必须** `_pending_supplements.clear()` 在末尾（无论是否实际补位），防止跨帧残留
- `_get_fill_rate()` 防御 total<=0 是理论不可能的边界（GRID_W/H 配置范围 6-10/6-12），但**保留**以防未来引擎或配置错误

**测试技巧**：
- `await get_tree().process_frame` 在测试中推进 1 帧让 `call_deferred` 队列执行
- mock ShapeLibrary 记录 call_log（参数列表）用于 AC-04/AC-13 断言

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- **Story 004**: `_on_board_cleared` 同步清空 _pending_supplements + R4 全量刷新（本 Story 仅在 _resolve_pending_supplements 中处理"已被清空"的分支 `if _pending_supplements.is_empty(): return`）
- **Story 005**: R3.5 C1-C4 跨系统时序契约集成测试（依赖 mock #6 BlockPlacementController）
- **Story 006**: `_exit_tree()` disconnect / 测试钩子接口
- **Story 007**: 视觉淡入 Tween（R3 补位的 80ms 淡入动画）

---

## QA Test Cases

*Logic story — automated test specs:*

- **AC-02** 槽位消耗
  - Given: CandidateArea 已 initialize，3 槽位填充（mock_a/b/c）
  - When: 调用 `candidate_area.consume(0)`
  - Then: `is_slot_empty(0) == true`，`_slots[0] == null`，**未 await 帧末**（验证步骤 1+2 是同步）
  - Edge cases: 验证 `_slots[1]/[2]` 未被修改（仅 slot 0 被置空）

- **AC-03** 即时补位
  - Given: CandidateArea 已 initialize；mock ShapeLibrary `get_shapes(1, _)` 返回 `[mock_x]`
  - When: 调用 `consume(0)` → `await get_tree().process_frame`
  - Then: `is_slot_empty(0) == false` AND `_slots[0] is mock_x`
  - Edge cases: 多次 consume 同一槽（理论不可能但作为契约幂等性）— `_pending_supplements[0]` 只入队 1 次，帧末只补位 1 次

- **AC-04** 补位形状随机性确定性
  - Given: 真实 ShapeLibrary 实例（非 mock）；`shape_library.set_rng_seed(12345)`；mock BoardState `get_occupied_count()` 返回固定值使 fill_rate=0.5
  - When: 连续 10 次 `consume(0) + await process_frame` 记录返回 shape；销毁实例 → 重建 → `set_rng_seed(12345)` → 重复 10 次
  - Then: 两遍 shape 序列完全一致；序列中至少 3 种不同 shape（cells.size() 或 cells 内容差异）
  - Edge cases: 验证不同 seed 得到不同序列（控制实验）

- **AC-06** 全量刷新触发条件（反向断言）
  - Given: CandidateArea 已 initialize；mock BoardState `get_occupied_count()` 返回非零（不会触发 board_cleared）；GUT signal_watcher 监听 `candidate_area_refreshed` + `slot_consumed`
  - When: 调用 `consume(0)` → `await process_frame`
  - Then: `assert_signal_not_emitted(candidate_area, "candidate_area_refreshed")`；`signal_watcher.get_emit_count(candidate_area, "slot_consumed") == 1`；`is_slot_empty(0) == false`
  - Edge cases: 连续 3 次 consume（不触发 R4）→ slot_consumed emit 3 次 / refreshed 0 次

- **AC-11** 槽位消耗信号
  - Given: CandidateArea 已 initialize；signal_watcher 监听 `slot_consumed`
  - When: 调用 `consume(0)`（**未 await 帧末**）
  - Then: `signal_watcher.assert_signal_emitted_with_parameters(candidate_area, "slot_consumed", [0])`
  - Edge cases: `consume(1)` / `consume(2)` 各自参数正确

- **AC-13** 连续快速放置
  - Given: mock ShapeLibrary 记录 call_log；`set_rng_seed(12345)`；CandidateArea initialize
  - When: 依次 `consume(0)` / `consume(1)` / `consume(2)`（**无帧间隔同步执行**）→ `await process_frame` 推进帧末
  - Then:
    1. `call_log.size() == 4`（initialize 1 次 + 3 个 consume 帧末补位 3 次合并 — 实际 _pending_supplements 收集 3 个 slot_index 帧末统一处理）
    2. `call_log[0]` == `{count: 3, fill_rate: 0.0}`
    3. `call_log[1..3]` 的 count 均 == 1（非批量）
    4. `call_log[1..3]` 的 fill_rate 反映各次调用时刻的实际 board_state.get_occupied_count() / total
    5. `is_slot_empty(0/1/2) == false`（三槽全部补位完成）
    6. 重新 set_rng_seed(12345) 跑两遍 call_log 完全一致
  - Edge cases: 同 slot_index 多次 consume（同帧内）— `_pending_supplements` 幂等性保证只补位 1 次

---

## Test Evidence

**Story Type**: Logic
**Required evidence**: `tests/unit/candidate-area/r3_supplement_test.gd` — must exist and pass

**Status**: [ ] Not yet created

---

## Dependencies

- **Depends on**: Story 001（数据层 + 状态机）/ Story 002（initialize() + state == READY 路径）
- **Unlocks**: Story 004（R4 全量刷新需要 `_pending_supplements` 字段存在以做 .clear()）/ Story 005（R3.5 集成测试需要 R3 路径完整）
