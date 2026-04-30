# Story 006: _exit_tree 信号断连 + 测试钩子接口

> **Epic**: candidate-area
> **Status**: Ready
> **Layer**: Core
> **Type**: Integration
> **Manifest Version**: 2026-04-29
> **Estimate**: S（~2 hours）— _exit_tree disconnect + reset() + 3 测试钩子方法 + 2 AC（AC-14/18）

## Context

**GDD**: `design/gdd/candidate-area.md`
**Requirement**: `TR-candidate-011` / `TR-candidate-015`（_exit_tree disconnect 部分）+ `reset()` 实现
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: ADR-0007 Candidate Area Architecture
**ADR Decision Summary**: `_exit_tree()` 必须显式 `disconnect` `block_placement_controller.board_cleared`（候选区与 controller 是兄弟节点，生命周期不绑定，显式 disconnect 是工程清晰性约束）；测试钩子接口 `_get_dim_tween_for_test(slot_index)` / `_get_supplement_tween(slot_index)` / `_get_pending_supplements_for_test()`（最后一个返回 `dict.duplicate()` 副本）；`reset()` 用于游戏重开 — 清空槽位 + 重置状态为 INITIALIZING + 重新调用 initialize()。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: Godot 4 信号 `disconnect` 后 `is_connected()` 返回 false；`Tween.is_valid()` 在完成后自动返回 false（Godot 自动失效）；`OS.is_debug_build()` 在 Debug 构建返回 true，Release 构建返回 false（构建脚本可剥离测试钩子）。

**Control Manifest Rules (Core layer)**:
- Required: `_exit_tree()` 显式 disconnect `block_placement_controller.board_cleared` — ADR-0007 + #7 GDD F2
- Required: 测试钩子返回**当前活跃**的 Tween 实例引用，**不持有跨帧状态** — ADR-0007
- Required: `_get_pending_supplements_for_test()` 必须返回 `dict.duplicate()` 副本（防止测试代码意外修改）— ADR-0007
- Forbidden: 测试钩子被生产代码调用（命名约束 `_for_test` 后缀作工程约束；代码审查阶段拦截）— ADR-0007

---

## Acceptance Criteria

*From GDD `design/gdd/candidate-area.md`，scoped to this story:*

- [ ] **AC-14** 游戏重开：调用重置方法 → 所有槽位清空后重新填充，状态回归 READY
- [ ] **AC-18** `_exit_tree` 显式 disconnect：mock #6 BlockPlacementController；CandidateArea `_ready()` 后断言 `block_ctrl.board_cleared.is_connected(candidate_area._on_board_cleared) == true`；调用 `candidate_area.queue_free()` 后等待一帧；再 emit `board_cleared` → 断言 (1) `queue_free` 后 `block_ctrl.board_cleared.is_connected(...) == false`（disconnect 成功）；(2) 后续 emit `board_cleared` 不触发任何 Callable invalid 警告（验证显式 disconnect 工程清晰性）；(3) 测试不崩溃

---

## Implementation Notes

*Derived from ADR-0007 Implementation Guidelines:*

```gdscript
## 在 CandidateArea 类中添加（依赖 Story 001/002/003/004）

## DIMMED Tween 缓存（Story 007 R8 视觉层将启动 Tween；本 Story 仅声明字段 + 钩子）
var _dim_tweens: Array[Tween] = [null, null, null]

## ─────────── _exit_tree 显式 disconnect（TR-candidate-015）───────────

func _exit_tree() -> void:
    ## 候选区与 block_placement_controller 是兄弟节点，生命周期不绑定；
    ## 若候选区先于 controller 释放（局部 queue_free 而非整体场景切换），
    ## controller 仍持有指向已释放 Node 方法的 Callable，下次 board_cleared
    ## emit 时引擎打印 Callable invalid 警告（不崩溃但污染日志）。
    ## 显式 disconnect 是工程清晰性契约。
    if block_placement_controller != null \
       and block_placement_controller.board_cleared.is_connected(_on_board_cleared):
        block_placement_controller.board_cleared.disconnect(_on_board_cleared)
    _state = State.DESTROYED

## ─────────── reset() 游戏重开（TR-candidate-010）───────────

func reset() -> void:
    ## 清空槽位（释放 ShapeData 引用）
    for i in CANDIDATE_SLOT_COUNT:
        _slots[i] = null
    ## 终止任何进行中的 Tween（与 R4 步骤 1 相同模式）
    for i in CANDIDATE_SLOT_COUNT:
        if _supplement_tweens[i] != null and _supplement_tweens[i].is_valid():
            _supplement_tweens[i].kill()
            _supplement_tweens[i] = null
        if _dim_tweens[i] != null and _dim_tweens[i].is_valid():
            _dim_tweens[i].kill()
            _dim_tweens[i] = null
    ## 清空 _pending_supplements
    _pending_supplements.clear()
    ## 重新初始化（重置状态为 INITIALIZING + 重新填充）
    initialize()  # Story 002 实现 — 内部 _state = INITIALIZING → READY，emit initialized

## ─────────── 测试钩子接口（TR-candidate-011）───────────

## 仅供测试代码调用，不属于公开 API
## OS.is_debug_build() 下可用；Release 构建可通过预处理或构建脚本剥离

func _get_dim_tween_for_test(slot_index: int) -> Tween:
    if slot_index < 0 or slot_index >= CANDIDATE_SLOT_COUNT:
        return null
    return _dim_tweens[slot_index]

func _get_supplement_tween(slot_index: int) -> Tween:
    if slot_index < 0 or slot_index >= CANDIDATE_SLOT_COUNT:
        return null
    return _supplement_tweens[slot_index]

func _get_pending_supplements_for_test() -> Dictionary:
    ## 必须返回副本（防止测试代码意外修改内部字段）
    return _pending_supplements.duplicate()
```

**关键约束**：
- `_exit_tree` 中 `block_placement_controller != null` 检查是必要的：测试场景下可能未注入 controller
- `_state = State.DESTROYED` 设置在 disconnect 之后（顺序保证：先 disconnect 后标记销毁）
- `reset()` 清空 _pending_supplements **必须**在 initialize() **之前**（避免重新 initialize 时遇到陈旧队列）
- `reset()` 的 `initialize()` 调用会重新 set `_state = INITIALIZING → READY` 并 emit `initialized` 信号
- 测试钩子的 `_get_pending_supplements_for_test()` 返回 `duplicate()` 副本是 R3.5 C4 契约的兼容设计 — 测试代码无法绕过 _resolve_pending_supplements 路径修改 _pending_supplements
- 测试钩子在 Release 构建保留**不影响**生产逻辑（仅占少量代码空间）；命名 `_for_test` / `_get_*_test` 是约束项目代码审查的标记

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- **Story 003**: `_pending_supplements` 字段（本 Story 仅暴露测试钩子访问）
- **Story 004**: `_on_board_cleared` + `_supplement_tweens` 字段声明（本 Story 仅暴露测试钩子访问；R4 步骤 1 kill() 已在 Story 004 实现）
- **Story 007**: R8 拖拽视觉 4 阶段实际启动 `_dim_tweens` Tween（本 Story 仅声明字段 + 暴露测试钩子，Tween 启动逻辑由 Story 007）
- **构建脚本剥离测试钩子**：超出当前 Epic 范围（属于 DevOps/构建管线，未来 Release 阶段处理）

---

## QA Test Cases

*Integration story — automated test specs:*

- **AC-14** 游戏重开
  - Given: mock ShapeLibrary 第 1 次返回 [s0,s1,s2]，第 2 次返回 [s3,s4,s5]；CandidateArea initialize 后 3 槽满
  - When: 调用 `consume(0)` → `await process_frame`（_pending_supplements 入队 + 帧末补位）；调用 `candidate_area.reset()`
  - Then:
    1. `_slots[0..2]` 全部为 [s3,s4,s5]（重新填充结果）
    2. `state == State.READY`
    3. `_pending_supplements.is_empty() == true`
    4. `_supplement_tweens[i] == null`（被 reset 的 kill() 切断）
    5. `initialized` 信号在 reset 过程中 emit（验证 signal_watcher）
  - Edge cases: reset 时正在 R3 补位 Tween 中 → kill() 切断不报错；reset 时 _state == REFRESHING → reset 强制回到 INITIALIZING → READY

- **AC-18** `_exit_tree` 显式 disconnect
  - Given: mock #6 BlockPlacementController；CandidateArea 已 add_child + initialize；通过 `add_child(candidate_area)` 注册到测试场景树
  - When:
    1. **第 1 次断言（_ready 后）**：`mock_block_ctrl.board_cleared.is_connected(candidate_area._on_board_cleared) == true`
    2. 调用 `candidate_area.queue_free()`
    3. `await get_tree().process_frame` 等待节点释放
    4. **第 2 次断言（释放后）**：`mock_block_ctrl.board_cleared.is_connected(...) == false`
    5. mock_block_ctrl emit `board_cleared`（节点已释放）
  - Then:
    1. 第 1 次断言通过：connect 已建立
    2. 第 2 次断言通过：disconnect 成功
    3. 第 5 步 emit 不触发任何 "Callable invalid" 警告（通过 push_error / Engine.get_main_loop() 监听捕获）
    4. 测试不崩溃
  - Edge cases:
    - block_placement_controller 在 _exit_tree 时已 null（场景同步销毁）→ if 检查防止崩溃
    - 多次调用 `_exit_tree`（Godot 不会多次调用，但作为契约 idempotency）— 第 2 次 is_connected 已 false，disconnect 跳过

---

## Test Evidence

**Story Type**: Integration
**Required evidence**: `tests/integration/candidate-area/lifecycle_hooks_test.gd` — must exist and pass

**Status**: [ ] Not yet created

---

## Dependencies

- **Depends on**: Story 001（class skeleton + _slots / _state / 信号定义）/ Story 003（_pending_supplements 字段）/ Story 004（_on_board_cleared + _supplement_tweens 字段）
- **Unlocks**: Story 005（`_get_pending_supplements_for_test` 钩子）/ Story 004 测试切换（用 `_get_supplement_tween` 钩子替代直接访问内部字段）/ Story 007（`_get_dim_tween_for_test` 钩子）
