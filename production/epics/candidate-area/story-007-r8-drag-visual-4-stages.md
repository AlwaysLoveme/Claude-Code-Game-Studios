# Story 007: R8 拖拽视觉 4 阶段 + 形状幽灵跨 GDD 契约

> **Epic**: candidate-area
> **Status**: Ready
> **Layer**: Core / Presentation 边界
> **Type**: Visual/Feel
> **Manifest Version**: 2026-04-29
> **Estimate**: L（~4-6 hours）— R8 视觉 4 阶段 + 自动化 Tween 状态断言（5 子 AC）+ 手动验证（3 manual checks）+ 跨 GDD 形状幽灵契约 evidence 收集

## Context

**GDD**: `design/gdd/candidate-area.md`（R8 视觉规格 + 跨 GDD 契约）+ `design/gdd/block-placement-elimination.md`（#6 GDD Visual/Audio Requirements 形状幽灵规格）
**Requirement**: `TR-candidate-013`
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: ADR-0007 Candidate Area Architecture（数据层支持）+ #7 GDD R8（视觉规格）+ #6 GDD Visual/Audio Requirements（幽灵实现侧契约）
**ADR Decision Summary**: R8 拖拽视觉 4 阶段 — touch start (alpha 1.0→0.3, 80ms EASE_OUT) / drag (DIMMED 不变) / 放置成功 (DIMMED→EMPTY 瞬间 0ms) / 取消恢复 (alpha 0.3→1.0, 80ms EASE_OUT)；形状幽灵起始 1.0× 缩放（与棋盘格同尺寸，**不**实现 1.3×→1.0× 过渡）；幽灵 alpha 渐显（0→0.85, 80ms EASE_OUT）与 slot 的 DIMMED 过渡同步（同 80ms 时长，无跨系统同步机制）；R3 补位形状视觉淡入 ≤ 0.15s 异步播放（不阻塞数据层）。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: Godot 4 `Tween` API 自 4.0 起稳定；`tween.set_ease(Tween.EASE_OUT)` / `tween.set_trans(Tween.TRANS_QUAD)` 是惯用法；`tween.tween_property(node, "modulate:a", 0.3, 0.08)` 启动 80ms alpha Tween；headless GdUnit4 下 Tween 时间不可靠，AC 通过 `tween.set_speed_scale(1000)` 加速完成或 `await tween.finished` 验证终态。

**Control Manifest Rules (Core layer)**:
- Required: R8 touch start DIMMED 80ms / 取消恢复 80ms / 放置成功瞬间 0ms（过渡时长权威值）— ADR-0007 + #7 GDD R8
- Required: 幽灵 1.0× 起始缩放（不实现 1.3×→1.0× 过渡）— #7 GDD R8 + #6 GDD Visual/Audio Requirements
- Required: 幽灵渐显 alpha 0→0.85 同 80ms EASE_OUT，与 slot DIMMED 过渡同步触发（独立 Tween，时长一致即视觉同步）— #7 GDD R8
- Forbidden: 实现 1.3×→1.0× 尺寸过渡动画（违反 #7 R8 "实物从展品中浮现"心智模型）— #7 GDD R8

---

## Acceptance Criteria

*From GDD `design/gdd/candidate-area.md`，scoped to this story:*

- [ ] **AC-19** R8 拖拽视觉 4 阶段 — Tween **终态 + 状态机**断言（不采样中间值）：候选区可视化 Slot UI 节点；mock InputHandler emit `touch_drag_start(finger_id, grid_pos_in_slot_0)`。**重要**：headless GdUnit4 下 Tween 时间不可靠，因此本 AC 仅断言 Tween 启动事实 + 终态值，禁止采样中间帧 alpha → 断言 (1) **touch start 后立即**：Slot[0] 的 _dim_tween 已创建且 `tween.is_running() == true`（CandidateArea 暴露 `_get_dim_tween_for_test(slot_index)` 测试钩子）；(2) **使用 `tween.set_speed_scale(1000)` 加速完成**或 `await tween.finished`：完成后 `Slot[0].modulate.a == 0.3`（终态断言）；(3) Slot[1/2] 的 modulate.a 保持 1.0（无 Tween 启动）；(4) **放置成功路径**：mock 调用 `consume(0)` → `_slots[0] == null`，断言 R3 补位 Tween 已启动（`_get_supplement_tween(0).is_running() == true`）；(5) **取消恢复路径**：mock emit `touch_drag_canceled` → 取消 Tween 启动（`_get_dim_tween_for_test(0).is_running() == true`）→ `await tween.finished` → `Slot[0].modulate.a == 1.0` 且 `_slots[0]` 数据未变

---

## Implementation Notes

*Derived from #7 GDD R8 + ADR-0007 Implementation Guidelines:*

```gdscript
## 在 CandidateArea 类中添加（依赖 Story 001/002/003/004/006 — 全部前序基础）

## Slot UI 节点引用（候选区可视化层；通常为 HBoxContainer 子节点 Control 或 Panel）
@export var slot_ui_nodes: Array[Control]  # [Slot 0 UI, Slot 1 UI, Slot 2 UI]

## 视觉常量（#7 GDD R8 权威值）
const DIM_DURATION: float = 0.08            # 80ms
const DIM_ALPHA_LOW: float = 0.3            # DIMMED 状态 alpha
const DIM_ALPHA_NORMAL: float = 1.0
const SUPPLEMENT_FADE_DURATION: float = 0.15  # R3 补位淡入（≤ 0.15s）

## ─────────── R8 阶段 1：touch start DIMMED ───────────

## 由 InputHandler 信号驱动；在 GameScene._wire_signals 中：
##   input_handler.touch_drag_start.connect(candidate_area._on_touch_drag_start)
func _on_touch_drag_start(finger_id: int, grid_pos: Vector2i) -> void:
    if _state != State.READY:
        return
    var slot_index: int = _hit_test_slot(grid_pos)  # 由 BlockPlacementController 主导 slot hit-test；候选区可作为辅助路径
    if slot_index < 0 or _slots[slot_index] == null:
        return
    _start_dim_tween(slot_index)

func _start_dim_tween(slot_index: int) -> void:
    var ui_node: Control = slot_ui_nodes[slot_index]
    ## 终止前一个 DIMMED Tween（如有）
    if _dim_tweens[slot_index] != null and _dim_tweens[slot_index].is_valid():
        _dim_tweens[slot_index].kill()
    var tween: Tween = create_tween()
    tween.set_ease(Tween.EASE_OUT)
    tween.tween_property(ui_node, "modulate:a", DIM_ALPHA_LOW, DIM_DURATION)
    _dim_tweens[slot_index] = tween

## ─────────── R8 阶段 4：取消恢复 ───────────

## 由 InputHandler 的 touch_drag_interrupted 或 touch_drag_end (grid_pos == (-1,-1)) 驱动
func _on_touch_drag_canceled(slot_index: int) -> void:
    if _state != State.READY:
        return
    _start_restore_tween(slot_index)

func _start_restore_tween(slot_index: int) -> void:
    var ui_node: Control = slot_ui_nodes[slot_index]
    if _dim_tweens[slot_index] != null and _dim_tweens[slot_index].is_valid():
        _dim_tweens[slot_index].kill()
    var tween: Tween = create_tween()
    tween.set_ease(Tween.EASE_OUT)
    tween.tween_property(ui_node, "modulate:a", DIM_ALPHA_NORMAL, DIM_DURATION)
    _dim_tweens[slot_index] = tween

## ─────────── R3 补位淡入（≤ 0.15s 异步）───────────

## 在 Story 003 `_resolve_pending_supplements` 中：
##   _slots[slot_index] = shapes[0]
##   _start_supplement_fade_in(slot_index)  ← 本 Story 实现
func _start_supplement_fade_in(slot_index: int) -> void:
    var ui_node: Control = slot_ui_nodes[slot_index]
    ui_node.modulate.a = 0.0  # 初始透明
    if _supplement_tweens[slot_index] != null and _supplement_tweens[slot_index].is_valid():
        _supplement_tweens[slot_index].kill()
    var tween: Tween = create_tween()
    tween.set_ease(Tween.EASE_OUT)
    tween.tween_property(ui_node, "modulate:a", DIM_ALPHA_NORMAL, SUPPLEMENT_FADE_DURATION)
    _supplement_tweens[slot_index] = tween

## ─────────── 阶段 3：放置成功（DIMMED → EMPTY 瞬间）───────────
## 由 consume() 调用驱动；slot 数据置 null 后视觉立即变 EMPTY（无 Tween）
## 槽位空态视觉由 R3 补位淡入接管，无独立 EMPTY 视觉过渡
## 实现位置：Story 003 consume() 已置 _slots[i] = null；视觉立即变化由 ui_node.modulate.a = 1.0 + _slots[i] = null 的渲染逻辑处理（Slot UI 节点观察 _slots 数据）
```

**关键约束**：
- 4 阶段 Tween 时长 80ms 是**权威值**（#7 GDD R8 + Tuning Knobs 不允许微调；100ms 是用户感知"即时"阈值）
- DIMMED Tween 与 取消恢复 Tween 共用 `_dim_tweens[slot_index]` 字段（同时只有一个活跃，新启动前 kill 旧的）
- R3 补位淡入 Tween 与 R4 全量刷新淡入需要**独立**字段（`_supplement_tweens` 已在 Story 004/006 中声明 — 本 Story 启动它）
- `Tween` 自动随节点 free 释放（不需要手动 disconnect）；但 R4 步骤 1 / `reset()` / `_exit_tree` 显式 kill 是工程清晰性保证
- 形状幽灵（drag preview）由 **#6 BlockPlacementController** 实现 — 本 Story 只通过 #7 GDD R8 跨 GDD 契约约束 #6 实现侧（幽灵 1.0× 起始 + 0.85 alpha + 80ms 渐显）
- AC-19 在 headless GdUnit4 下使用 `tween.set_speed_scale(1000)` 或 `await tween.finished` 加速验证终态；**禁止**采样中间帧 alpha（headless 下不可靠）

**与 #6 跨 GDD 契约提示**（实现 #6 `block-placement-elimination` Epic 时遵守）：
- 幽灵起始位置：触摸点（手指中心）作为锚点，幽灵几何中心对齐至触摸点
- 幽灵起始 alpha：0.85（不是 1.0 — 让玩家看到棋盘网格）
- 幽灵起始缩放：**1.0×**（与棋盘格子尺寸一致，**不**从 1.3× 缩到 1.0×）
- 幽灵创建时立即渲染为 1.0× alpha=0（不可见），80ms 内 alpha 渐显为 0.85（与 slot DIMMED 同步）
- 取消回弹：从当前位置 Tween 回到原 slot 几何中心，时长 80ms EASE_OUT，与 slot 恢复同步

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- **Story 003**: `_resolve_pending_supplements()` 的数据层逻辑（本 Story 在该路径中追加 `_start_supplement_fade_in(slot_index)` 调用，是视觉触发点）
- **Story 004**: R4 全量刷新数据层（本 Story 在 R4 步骤 4 后追加交错淡入视觉，由 _start_full_refresh_fade_in 实现，建议交错延迟 0.08s 间隔，由 SceneTreeTimer 控制）
- **#6 BlockPlacementController 实现幽灵**：跨 GDD 契约，由 block-placement-elimination Epic 的对应 Story 实现；本 Story 仅记录契约要求，不实现
- **slot hit-test 在 BlockPlacementController 主导**（#5 GDD 决议）— 本 Story 的 `_on_touch_drag_start` 是辅助路径，主路径由 #6 InputHandler 信号 + slot hit-test
- **空槽位视觉占位符**（灰色 + 虚线边框 + "+" 图标）— 由 Slot UI 节点的 _ready / _draw 实现，不在本 Story（属于 Slot UI 子组件 Epic 范围）

---

## QA Test Cases

*Visual/Feel story — manual verification + automated Tween state assertions（mixed）:*

- **AC-19**（自动化部分）R8 Tween 启动 + 终态断言
  - **AC-19 (1)** touch start Tween 启动
    - Setup: 候选区 add_child；mock InputHandler；3 槽位非空；调用 `slot_ui_nodes[0].modulate.a == 1.0`（前置）
    - When: `_on_touch_drag_start(0, hit_pos_in_slot_0)`（或直接 `_start_dim_tween(0)`）
    - Verify (立即):
      1. `var t = candidate_area._get_dim_tween_for_test(0)` 返回非 null
      2. `t.is_running() == true`
      3. `t.is_valid() == true`
    - Pass condition: 3 项断言全部通过
  - **AC-19 (2)** touch start Tween 终态
    - Setup: 续 (1) 的 Tween；用 `t.set_speed_scale(1000)` 加速 **或** `await t.finished` 等待自然完成
    - When: Tween 完成
    - Verify: `slot_ui_nodes[0].modulate.a == 0.3`（DIMMED 终态）
    - Pass condition: 终态 alpha 严格 == 0.3（容差 0.001）
  - **AC-19 (3)** 其他槽位无 Tween 启动
    - Setup: 续 (1)
    - Verify: `slot_ui_nodes[1].modulate.a == 1.0` AND `slot_ui_nodes[2].modulate.a == 1.0`；`_get_dim_tween_for_test(1) == null` AND `_get_dim_tween_for_test(2) == null`
    - Pass condition: 仅 Slot[0] 受影响
  - **AC-19 (4)** 放置成功路径 — R3 补位 Tween 启动
    - Setup: 续 (2)；mock ShapeLibrary `get_shapes(1, _)` 返回 [mock_x]
    - When: 调用 `consume(0)` → `await get_tree().process_frame`（推进 _resolve_pending_supplements）
    - Verify:
      1. `_slots[0] is mock_x`（数据补位完成）
      2. `_get_supplement_tween(0).is_running() == true`（视觉淡入 Tween 已启动）
      3. `await _get_supplement_tween(0).finished` 后 `slot_ui_nodes[0].modulate.a == 1.0`
    - Pass condition: 数据 + 视觉双断言通过
  - **AC-19 (5)** 取消恢复路径
    - Setup: 重置场景；3 槽位非空；触发 touch_drag_start (Slot 0) → `await _get_dim_tween_for_test(0).finished`（DIMMED 完成 alpha=0.3）
    - When: 调用 `_on_touch_drag_canceled(0)`（或 mock InputHandler emit touch_drag_interrupted / touch_drag_end((-1,-1))）
    - Verify:
      1. `_get_dim_tween_for_test(0).is_running() == true`（恢复 Tween 启动）
      2. `await _get_dim_tween_for_test(0).finished`
      3. `slot_ui_nodes[0].modulate.a == 1.0`（恢复终态）
      4. `_slots[0]` 数据未变（仍是原 ShapeData 实例）
    - Pass condition: alpha 恢复 + 数据保留双断言通过

- **AC-19**（手动验证部分）跨 GDD 形状幽灵契约视觉一致性
  - Manual check 1: 幽灵 1.0× 起始尺寸
    - Setup: 启动游戏 → 加载关卡 → 在候选区拖拽任意形状到棋盘
    - Verify: 幽灵从手指接触点立即以 1.0× 尺寸（匹配棋盘格大小）渲染，**不**从 1.3× 缩放过渡
    - Pass condition: 截图存 `production/qa/evidence/r8-drag-visual-evidence.md` 含 (1) 触摸瞬间幽灵 1.0× 截图 (2) 候选区 slot 形状 1.3× 截图（对比验证）
  - Manual check 2: 幽灵渐显 + slot DIMMED 同步
    - Setup: 续上；慢动作录屏（≥ 60fps capture）
    - Verify: touch start 后 80ms 内幽灵 alpha 0→0.85 平滑渐显，与 slot alpha 1.0→0.3 DIMMED 同步完成
    - Pass condition: 视频证据存 evidence.md，标注 80ms 时间戳两 Tween 终态同步
  - Manual check 3: 取消回弹 80ms 同步
    - Setup: 拖拽形状到非法位置（如棋盘外）→ 松手取消
    - Verify: 幽灵从当前位置 Tween 回到原 slot 几何中心 80ms EASE_OUT；slot alpha 0.3→1.0 同步 80ms EASE_OUT；两动画在 80ms 内同步结束
    - Pass condition: 视频证据 + 帧分析图（标注两动画起止时间戳）

---

## Test Evidence

**Story Type**: Visual/Feel
**Required evidence**:
- `tests/integration/candidate-area/r8_tween_state_test.gd`（自动化 Tween 状态断言）— must exist and pass
- `production/qa/evidence/r8-drag-visual-evidence.md`（手动验证截图 + 视频证据 + 跨 GDD 形状幽灵对比）— must include lead sign-off

**Status**: [ ] Not yet created

---

## Dependencies

- **Depends on**: Story 001（class skeleton + 信号定义）/ Story 002（state == READY）/ Story 003（_resolve_pending_supplements 是补位淡入 Tween 启动点）/ Story 004（_supplement_tweens 字段 + R4 步骤 1 kill() 逻辑）/ Story 006（_get_dim_tween_for_test / _get_supplement_tween 测试钩子接口）
- **Soft depends**: #6 block-placement-elimination Epic（幽灵实现侧契约）— 本 Story 提交后通知 #6 Epic 实现者遵守跨 GDD 契约（候选区 EPIC.md Cross-Epic Dependencies 已记录）
- **Unlocks**: 本 Story 是候选区 Epic 终点（Visual/Feel 通常最后实现），无下游 stories 依赖此处
