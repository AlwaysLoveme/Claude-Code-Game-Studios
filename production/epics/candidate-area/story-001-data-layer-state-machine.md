# Story 001: 数据层 + 4 态状态机基础

> **Epic**: candidate-area
> **Status**: Implemented
> **Layer**: Core
> **Type**: Logic
> **Manifest Version**: 2026-04-29
> **Estimate**: S（~2 hours）— class skeleton + 5 AC Logic 单元测试，无跨系统依赖

## Context

**GDD**: `design/gdd/candidate-area.md`
**Requirement**: `TR-candidate-001` / `TR-candidate-009` / `TR-candidate-010` / `TR-candidate-014` / `TR-candidate-015`（信号定义部分）
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: ADR-0007 Candidate Area Architecture
**ADR Decision Summary**: CandidateArea 实现为 `class_name CandidateArea extends Node`；4 态状态机 INITIALIZING/READY/REFRESHING/DESTROYED；`_slots: Array[Variant]`（合法包含 null）；公开接口 `get_shape_at` / `is_slot_empty` / `get_all_shapes`（返回副本）/ `consume` / `reset`；信号 `slot_consumed(slot_index: int)` / `candidate_area_refreshed(reason: RefreshReason)` / `initialized`。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: 无 post-cutoff API 风险；GDScript Object 引用天然可为 null；`Array[Variant]` 自 Godot 4.0 起稳定。

**Control Manifest Rules (Core layer)**:
- Required: `_slots: Array[Variant]`（合法包含 null，非 `Array[ShapeData]`）— ADR-0007
- Required: `is_slot_empty(slot_index)` 实现为 `return _slots[slot_index] == null`，不维护独立 `is_empty` 布尔字段 — ADR-0007 + #7 GDD R5
- Required: `CANDIDATE_SLOT_COUNT = 3`（const，registry 锁定）— ADR-0007
- Required: 信号必须类型化参数（`signal slot_consumed(slot_index: int)`）— ADR-0002
- Forbidden: 用 `Array[ShapeData]` 替代 `Array[Variant]`（语义会让阅读者误以为 null 不可出现）— ADR-0007

---

## Acceptance Criteria

*From GDD `design/gdd/candidate-area.md`，scoped to this story:*

- [ ] **AC-07** 空槽查询：Slot[1] 为空时 `get_shape_at(1)` 返回 null，不报错
- [ ] **AC-08** 多槽位查询：Slot[0] 有形状，Slot[1] 为空，Slot[2] 有形状 → `get_all_shapes()` 返回长度为 2 的数组（已过滤 null）
- [ ] **AC-09**（部分）初始化状态保护：系统刚创建未调用 initialize() 时所有槽位为空，`get_shape_at(x)` 返回 null
- [ ] **AC-15** `get_all_shapes()` 返回副本：3 槽位全满后调用并修改返回数组内容，再次调用返回结果未被修改（长度和内容与第一次一致）
- [ ] **AC-16** `get_shape_at` 越界保护：`get_shape_at(-1/3/5/MAX_INT)` 全部返回 null + 不抛异常 + emit `push_warning` 日志 + `_slots` 内部数组未被修改

---

## Implementation Notes

*Derived from ADR-0007 Implementation Guidelines:*

```gdscript
class_name CandidateArea extends Node

const CANDIDATE_SLOT_COUNT: int = 3  # registry 锁定值（TR-candidate-001）

enum State { INITIALIZING, READY, REFRESHING, DESTROYED }
enum RefreshReason { BOARD_CLEARED }

## 内部状态
var _slots: Array[Variant] = [null, null, null]  # 合法包含 null（TR-candidate-009）
var _state: State = State.INITIALIZING

## 公开信号（TR-candidate-015 信号定义部分）
signal slot_consumed(slot_index: int)
signal candidate_area_refreshed(reason: RefreshReason)
signal initialized

## 公开查询接口（TR-candidate-010）
func get_shape_at(slot_index: int) -> ShapeData:
    if slot_index < 0 or slot_index >= CANDIDATE_SLOT_COUNT:
        push_warning("CandidateArea.get_shape_at: out of range slot_index=%d" % slot_index)
        return null
    return _slots[slot_index]  # 可能返回 null（合法）

func is_slot_empty(slot_index: int) -> bool:
    if slot_index < 0 or slot_index >= CANDIDATE_SLOT_COUNT:
        return true  # 越界视为空（不报警告，is_empty 是查询不变更状态）
    return _slots[slot_index] == null

func get_all_shapes() -> Array[ShapeData]:
    ## AC-15：返回副本（新建数组），过滤 null
    var result: Array[ShapeData] = []
    for s in _slots:
        if s != null:
            result.append(s)
    return result

## consume / reset 由后续 Story 003 + Story 006 实现，本 Story 仅占位
func consume(slot_index: int) -> void:
    pass  # Story 003 实现

func reset() -> void:
    pass  # Story 006 实现
```

**关键约束**：
- `_slots[i] == null` 是判定空槽的**唯一**真相（不维护独立布尔字段）
- `get_all_shapes()` **必须**新建数组并 append；禁止 `return _slots.filter(...)`（Array 默认共享引用）
- `get_shape_at` 越界 → push_warning（可被 GUT 捕获用于 AC-16 断言）
- `is_slot_empty` 越界 → 静默返回 true（不污染日志，越界查询是合法防御性调用）

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- **Story 002**: `initialize()` 实现 + R2 初始填充流程 + R7 空池 fail-safe（本 Story 只声明状态机字段 `_state`，不实现状态转换）
- **Story 003**: `consume()` R3 逐槽补位 call_deferred 机制
- **Story 004**: R4 全量刷新（`_on_board_cleared` / `_execute_r4_full_refresh`）
- **Story 005**: R3.5 同帧时序契约集成测试
- **Story 006**: `_exit_tree()` 显式 disconnect + 测试钩子接口 + `reset()` 实现
- **Story 007**: R8 拖拽视觉 4 阶段（DIMMED Tween / 取消恢复）

---

## QA Test Cases

*Logic story — automated test specs:*

- **AC-07** 空槽查询
  - Given: CandidateArea 实例，`_slots[1] = null`（其他槽任意）
  - When: 调用 `candidate_area.get_shape_at(1)`
  - Then: 返回值 `== null`，未抛异常，未 emit push_error
  - Edge cases: `_slots[0] = null` / `_slots[2] = null` 同样返回 null

- **AC-08** 多槽位查询
  - Given: `_slots[0] = mock_shape_a`, `_slots[1] = null`, `_slots[2] = mock_shape_c`
  - When: 调用 `candidate_area.get_all_shapes()`
  - Then: 返回数组长度 == 2，包含 mock_shape_a 和 mock_shape_c（顺序保留），不含 null
  - Edge cases: 全 null 时返回 []；全非 null 时返回长度 3

- **AC-09**（部分）初始化前状态保护
  - Given: `var ca = CandidateArea.new()` 但未调用 initialize()
  - When: 调用 `ca.get_shape_at(0/1/2)`
  - Then: 全部返回 null，不崩溃
  - Edge cases: `is_slot_empty(0/1/2)` 全部返回 true

- **AC-15** `get_all_shapes()` 副本保护
  - Given: 3 槽位全满（mock_shape_a/b/c），调用 `var first = ca.get_all_shapes()`
  - When: `first.clear()`（修改返回数组）后再次调用 `var second = ca.get_all_shapes()`
  - Then: `second.size() == 3`，内容与第一次调用前一致；`first` 与 `second` 是不同 Array 实例
  - Edge cases: append/erase 修改 first 后 second 仍正确

- **AC-16** `get_shape_at` 越界保护
  - Given: CandidateArea 已 initialize，3 槽位填充（mock）
  - When: 依次调用 `get_shape_at(-1)` / `get_shape_at(3)` / `get_shape_at(5)` / `get_shape_at(2147483647)`
  - Then: 各次调用均返回 null；不抛异常；每次越界调用 emit 一条 `push_warning` 含 slot_index 值（可通过 `gut.p` 或 `Engine.get_main_loop()` 捕获或 `assert_warning_emitted` 验证）；`_slots` 内部数组未被修改（前后状态一致）
  - Edge cases: 紧邻边界值 `get_shape_at(-1)` 与 `get_shape_at(0)`（前者越界后者合法）

---

## Test Evidence

**Story Type**: Logic
**Required evidence**: `tests/unit/candidate-area/data_layer_test.gd` — must exist and pass

**Status**: [x] Created + passing — `tests/unit/candidate-area/data_layer_test.gd`（11 测试 headless 实证通过）

---

## Completion Notes
**Completed**: 2026-06-22
**Criteria**: 5/5 passing（AC-07/08/09/15/16 全 COVERED）
**Test Evidence**: Logic — `tests/unit/candidate-area/data_layer_test.gd`（11 测试，Godot 4.7 + GdUnit4 v6.1.3 headless 全绿；全 unit 套件 93 测试无回归）
**Code Review**: APPROVED（逐字匹配 ADR-0007 骨架；_slots Array[Variant] / is_slot_empty==null / 类型化信号 / get_all_shapes 新建数组 / consume·reset 占位 全合规）
**Files**: 新建 `src/core/candidate_area/candidate_area.gd`（87 行）+ 测试目录 `tests/unit/candidate-area/`
**Deviations / Notes**:
- 加测试钩子 `_set_slots_for_test`（consume/reset 未实现前供单测填充槽位）
- ADVISORY：AC-16 push_warning 文本未断言（headless 限制，项目级 tech debt，断言行为=null 返回 + _slots 未变）
- **⚠️ CI 隐患**：新增 class_name 后须先 `godot --headless --import` 注册全局类缓存，否则测试发现报 "Could not find type CandidateArea"。CI gdUnit4-action 需确认含 import 步骤；smoke-check 前置 import
- **解锁**：Story 002/003/004/005/006/007（class skeleton 是后续所有 candidate-area stories 的基础）

---

## Dependencies

- **Depends on**: None（Foundation Story — 数据层）
- **Unlocks**: Story 002 / Story 003 / Story 004 / Story 005 / Story 006 / Story 007（本 Story 的 class skeleton 是所有后续 stories 的基础）
