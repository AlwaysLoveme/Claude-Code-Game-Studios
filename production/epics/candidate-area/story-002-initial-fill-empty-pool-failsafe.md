# Story 002: R2 初始填充 + R7 空池 fail-safe

> **Epic**: candidate-area
> **Status**: Ready
> **Layer**: Core
> **Type**: Logic
> **Manifest Version**: 2026-04-29
> **Estimate**: S（~2 hours）— initialize() + R7 fail-safe + 3 AC（需 mock ShapeLibrary）

## Context

**GDD**: `design/gdd/candidate-area.md`
**Requirement**: `TR-candidate-002` / `TR-candidate-012`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: ADR-0007 Candidate Area Architecture
**ADR Decision Summary**: 初始填充调用 `ShapeLibrary.get_shapes(CANDIDATE_SLOT_COUNT, 0.0)` 获取 3 个形状，按返回顺序填入 Slot[0..2]；R7 fail-safe — 空池场景下槽位保持 null 但状态机仍进入 READY（不死锁）；emit `initialized` 信号通知就绪。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: ShapeLibrary 接口签名 `get_shapes(count: int, fill_rate: float = 0.0) -> Array[ShapeData]`（含 2026-04-29 b BLOCKING-1 修订）。

**Control Manifest Rules (Core layer)**:
- Required: 状态机退出 INITIALIZING/REFRESHING 的条件是"流程结束"而非"全槽满"（R7 不死锁约束）— ADR-0007 + #7 GDD R7
- Required: 空池场景调用 `push_warning("CandidateArea: shape pool exhausted at slot %d")` — ADR-0007 + #7 GDD R7
- Required: `initialize()` 完成后必须 emit `initialized` 信号 — #7 GDD AC-10
- Forbidden: 空池场景下卡在 INITIALIZING（违反 R7 fail-safe）— ADR-0007

---

## Acceptance Criteria

*From GDD `design/gdd/candidate-area.md`，scoped to this story:*

- [ ] **AC-01** 初始填充：系统调用 `initialize()` 后 3 个槽位全部非空，且每个槽位的 shape ≠ null
- [ ] **AC-10** 初始化完成信号：`initialize()` 完成后 `initialized` 信号已触发，且 `state == State.READY`
- [ ] **AC-20** R7 空池 fail-safe（状态机不死锁）：mock ShapeLibrary `get_shapes(_, _)` 返回 `[]`（空数组）→ 调用 `initialize()` 后 (1) `state == State.READY`（**不卡 INITIALIZING**）；(2) `_slots[0..2]` 全为 `null`；(3) 至少 emit 1 次 `push_warning`（含 "shape pool exhausted"）；(4) `initialized` 信号已 emit；(5) 后续 `consume(0)` 不崩溃；(6) 后续 mock ShapeLibrary 恢复正常返回，`consume(0)` 触发的 R3 步骤 4 成功填补 Slot[0]

---

## Implementation Notes

*Derived from ADR-0007 Implementation Guidelines:*

```gdscript
## 在 CandidateArea 类中添加（依赖 Story 001 的 class skeleton）

@export var shape_library: ShapeLibrary  # GameScene._initialize_systems() 阶段注入
@export var board_state: BoardState      # 仅 Story 003+ 使用，本 Story 可允许为 null

func _ready() -> void:
    # block_placement_controller.board_cleared.connect(...) 由 Story 004 在此追加
    initialize()

func initialize() -> void:
    _state = State.INITIALIZING
    var shapes: Array[ShapeData] = shape_library.get_shapes(CANDIDATE_SLOT_COUNT, 0.0)
    for i in CANDIDATE_SLOT_COUNT:
        if i < shapes.size():
            _slots[i] = shapes[i]
        else:
            ## R7 fail-safe：形状库返回少于 3 个时槽位保持 null（TR-candidate-012）
            push_warning("CandidateArea: shape pool exhausted at slot %d" % i)
            _slots[i] = null
    _state = State.READY  # 即使空槽存在也进入 READY（R7 不死锁约束）
    initialized.emit()
```

**关键约束**：
- 状态机进入 READY 的判定是 **"填充流程结束"**（无论 shapes.size() 是 0/1/2/3）— **不要求 "_slots 全部非 null"**
- 空池下 `_slots[i]` 保持 null 后 R3 路径必须容忍（详见 Story 003 的 consume() 实现 — 空槽再次被 consume 是合法的）
- `initialized` 信号必须在 `_state = READY` **之后** emit（监听者收到信号时已可查询 state）
- `_state` 字段在 Story 001 中已声明，本 Story 实现状态转换 INITIALIZING → READY

**ShapeLibrary 接口契约**（依赖 ADR-0006 + shape-library Epic）：
- `get_shapes(count: int, fill_rate: float = 0.0) -> Array[ShapeData]`
- count < 0 返回 [] + push_error（不会发生于 CANDIDATE_SLOT_COUNT=3）
- 形状池为空时返回 []（触发 R7 fail-safe 路径）

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- **Story 003**: `consume()` R3 逐槽补位 — 本 Story 仅保证 `consume()` 在空槽下不崩溃（占位 pass 即可）
- **Story 004**: R4 全量刷新 / `block_placement_controller.board_cleared` 信号连接
- **Story 006**: `_exit_tree()` 显式 disconnect / `reset()` 实现

---

## QA Test Cases

*Logic story — automated test specs:*

- **AC-01** 初始填充
  - Given: mock ShapeLibrary `get_shapes(3, 0.0)` 返回 `[mock_a, mock_b, mock_c]`
  - When: 创建 CandidateArea 实例，注入 mock，调用 `initialize()`
  - Then: `_slots[0] is mock_a` AND `_slots[1] is mock_b` AND `_slots[2] is mock_c`；3 槽位 `is_slot_empty(0/1/2) == false`
  - Edge cases: 验证 `_slots[i].cells` / `_slots[i].color` 字段被正确赋值

- **AC-10** 初始化完成信号
  - Given: mock ShapeLibrary 正常返回；GUT signal_watcher 监听 `initialized`
  - When: 调用 `initialize()`
  - Then: `signal_watcher.assert_signal_emitted(candidate_area, "initialized")`；`state == State.READY`
  - Edge cases: 验证 `initialized` 信号在 `_state = READY` 之后 emit（监听者收到时即可查询 state）

- **AC-20** R7 空池 fail-safe
  - Given: mock ShapeLibrary `get_shapes(3, 0.0)` 返回 `[]`（空数组）；启用 push_warning 捕获
  - When: 调用 `initialize()`
  - Then:
    1. `state == State.READY`（**不卡 INITIALIZING**）
    2. `_slots[0/1/2] == null`（全空）
    3. 至少 emit 3 次 `push_warning` 含 "shape pool exhausted at slot N"（每个槽 1 次）
    4. `initialized` 信号已 emit（验证 signal_watcher）
    5. 后续 `consume(0)` 调用不抛异常（占位 pass，由 Story 003 实现实质功能）
    6. 后续 mock ShapeLibrary 改为 `get_shapes(1, _)` 返回 `[mock_x]`，调用 `consume(0)` 触发 R3 步骤 4（Story 003 实现），Slot[0] 应被填补
  - Edge cases: 部分填充（mock 返回 `[mock_a]` 长度 1）— Slot[0] 填充，Slot[1/2] null，state 仍 READY

---

## Test Evidence

**Story Type**: Logic
**Required evidence**: `tests/unit/candidate-area/initial_fill_test.gd` — must exist and pass

**Status**: [ ] Not yet created

---

## Dependencies

- **Depends on**: Story 001（class skeleton + 字段 _state / _slots / 信号 initialized）
- **Unlocks**: Story 003（consume() 实现需要 `_state == READY` 路径）/ Story 004（R4 路径需要 _state 状态机就绪）
