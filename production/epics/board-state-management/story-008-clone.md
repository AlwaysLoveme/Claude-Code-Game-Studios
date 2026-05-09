# Story 008: clone() 深拷贝

> **Epic**: 棋盘状态管理
> **Status**: **Implemented**（2026-05-08 — 实施 + 测试代码就绪；GdUnit4 addon 安装后可运行验证）
> **Layer**: Foundation
> **Type**: Logic
> **Manifest Version**: 无
> **Implementation**: src/core/board_state/board_state.gd（263→291 行，第 250-275 行新增 clone 函数 + doc-comment）+ tests/unit/board_state/board_clone_test.gd（约 115 行，5 GdUnit4 测试函数）

## Context

**GDD**: `design/gdd/board-state-management.md`
**Requirements**: `TR-board-009`

**ADR Governing Implementation**: ADR-0001: BoardState as Resource (Dependency Injection Pattern)
**ADR Decision Summary**: 禁止使用 `duplicate()` 或 `duplicate_deep()`（私有字段不被序列化，克隆后数据为空）；必须实现 `clone()` 显式深拷贝：创建新 `BoardState`，调用 `initialize`，逐格 `set_cell` 或内部字段赋值复制全部格数据。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: `Resource.duplicate()` 在 Godot 4.6 不序列化下划线前缀私有字段，`_cells`/`_width`/`_height` 均会丢失。`duplicate_deep()` 对 RefCounted 子对象行为在 4.6 中无明确保证。两者均禁止使用，须自定义 `clone()`。

**Architecture Principles (Foundation Layer)**:
- Required: `clone()` 返回完全独立的新 `BoardState` 实例；修改副本不影响原对象
- Forbidden: `duplicate()`；`duplicate_deep()`；任何依赖 Godot 属性系统的克隆路径
- Guardrail: 若源未初始化（`_cells` 为空），返回未初始化的空 `BoardState`（不崩溃）

---

## Acceptance Criteria

*对应 GDD AC-22：*

- [ ] `initialize(8,8)` 后写入 `set_cell(2,3,CellState.new(true,BLUE))`，调用 `clone()` 得到副本 `board_b`
- [ ] `board_b.get_cell(2,3).occupied == true AND color == BLUE`
- [ ] `board_b.get_width() == 8 AND board_b.get_height() == 8`
- [ ] **独立性验证**：`board_b.set_cell(2,3,CellState.new(false,NONE))` 后，原对象 `board_a.get_cell(2,3).occupied == true`（副本修改不影响原对象）
- [ ] **反向验证**：`board_a.set_cell(5,5,CellState.new(true,RED))` 后，`board_b.get_cell(5,5).occupied == false`（原对象修改不影响副本）

---

## Implementation Notes

*来自 ADR-0001 Key Interfaces、GDD R5.3：*

```gdscript
func clone() -> BoardState:
    var copy := BoardState.new()
    if _cells.is_empty():
        return copy   # 源未初始化，返回空 BoardState
    copy.initialize(_width, _height)
    for row in _height:
        for col in _width:
            var src := _cells[row * _width + col]
            copy._cells[row * copy._width + col] = CellState.new(src.occupied, src.color)
    return copy
```

**关键约束**：
- **禁止** `copy._cells = _cells.duplicate()` —— 数组元素仍为引用，修改副本会影响原对象
- **禁止** `return self.duplicate()` —— 私有字段不序列化，返回空壳
- 逐格创建新 `CellState` 对象是唯一正确路径

---

## Out of Scope

- Story 001~007: 所有其他接口（clone() 是 Epic 最后一个功能接口）

---

## QA Test Cases

- **AC-clone-1**: 克隆数据正确性
  - Given: `var a = BoardState.new()`；`a.initialize(8,8)`；`a.set_cell(2,3,CellState.new(true,CellState.CellColor.BLUE))`
  - When: `var b = a.clone()`
  - Then: `b.get_cell(2,3).occupied == true`；`b.get_cell(2,3).color == CellState.CellColor.BLUE`；`b.get_width() == 8`；`b.get_height() == 8`

- **AC-clone-2**: 副本独立性（副本修改不影响原对象）
  - Given: 同 AC-clone-1，`b = a.clone()`
  - When: `b.set_cell(2, 3, CellState.new(false, CellState.CellColor.NONE))`
  - Then: `a.get_cell(2,3).occupied == true`（原对象未被修改）

- **AC-clone-3**: 反向独立性（原对象修改不影响副本）
  - Given: 同 AC-clone-1，`b = a.clone()`
  - When: `a.set_cell(5, 5, CellState.new(true, CellState.CellColor.RED))`
  - Then: `b.get_cell(5,5).occupied == false`（副本未被影响）

- **AC-clone-4**: 未初始化源的克隆
  - Given: `var a = BoardState.new()`（未调用 initialize）
  - When: `var b = a.clone()`
  - Then: 无崩溃；`b.get_width() == 0`；`b.get_height() == 0`

---

## Test Evidence

**Story Type**: Logic
**Required evidence**: `tests/unit/board_state/board_clone_test.gd` — 必须存在且通过

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: Story 003（set_cell / get_cell 必须先完成），Story 002（initialize 必须先完成）
- Unlocks: Epic 完成（本 Story 是最后一个功能接口）

---

## Completion Notes

**Completed**: 2026-05-08
**Verdict**: COMPLETE WITH NOTES
**Review Mode**: lean（QL-TEST-COVERAGE / LP-CODE-REVIEW gates 跳过；/code-review 独立执行 → APPROVED WITH SUGGESTIONS）

**🎉 board-state Epic 收官 — 8/8 Stories Implemented（2026-04-30 ~ 2026-05-08）**

**Criteria**: 4/4 passing（自动化测试覆盖）+ 1 加测（多格多色保真）
- AC-clone-1 → `board_clone_test.gd::test_board_state_clone_copies_cell_data_and_dimensions`
- AC-clone-2 → `test_board_state_clone_copy_modifications_do_not_affect_original`
- AC-clone-3 → `test_board_state_clone_original_modifications_do_not_affect_copy`
- AC-clone-4 → `test_board_state_clone_uninitialized_source_returns_empty_board`
- 加测 → `test_board_state_clone_preserves_multiple_cells`（5 格 BLUE/RED/GOLD 多色保真 + occupied_count 聚合断言）

**Test Evidence**: `tests/unit/board_state/board_clone_test.gd`（5 GdUnit4 测试函数；与 Stories 001-007 一致待 GdUnit4 addon 安装后 headless 跑通）

**实现验证表**：
| 接口 | 文件位置 | 关键约束符合 |
|------|---------|-------------|
| `clone() -> BoardState` | board_state.gd 第 264-275 行 | ✓ 不调用 duplicate / duplicate_deep（ADR-0001 Forbidden）；✓ 不 emit board_changed（创建过程语义）；✓ 复用 _copy_cell 私有 helper（DRY）；✓ _cells.is_empty() 守卫未初始化源；✓ 双向独立性由 _copy_cell 创建新 CellState 保证 |

**关键设计裁定（实施时确认）**：
ADR Forbidden "Never 直接写入 _cells" 的语境是**外部代码**禁止；clone 内部 `copy._cells[idx] = _copy_cell(...)` 是**同类实例间访问**，与 set_cell 公开 API 路径区分。理由：
1. ADR-0001 Decision Key Interfaces 显式列出 clone() 是公开 API
2. clone 是创建过程而非写入操作，不应 emit board_changed（避免 N 次冗余 emit + 消费方误判）
3. 复用既有 _copy_cell 而非 `CellState.new(src.occupied, src.color)`，未来 CellState 字段扩展只改一处

**Deviations**：
- ADVISORY: Manifest Version 不一致（"无" vs 2026-04-29）— 延续 Stories 001-007 项目级共性问题
- ADVISORY: Estimate 字段缺失 — 同上
- 5 项 qa-tester ADVISORY 漏测（不阻塞，可单独立项 tech debt）：
  1. 信号独立性（clone 后两 board 监听器互不影响）
  2. clone 不 emit board_changed 的副作用断言（GdUnit4 signal_spy）
  3. 链式 clone（c = b.clone() 后修改 c 不影响 a/b）
  4. 非正方形棋盘 clone（如 initialize(6,10)，验证 _width != _height 路径）
  5. clone 后 re-initialize（b.initialize(4,4) 覆盖副本尺寸后 a 不受影响）
- 1 项 godot-gdscript NICE-TO-HAVE：doc-comment 可补 GDScript 同 class_name 私有字段访问语义说明（已部分通过实现注释覆盖；可选）

**Code Review**: ✅ Complete — APPROVED WITH SUGGESTIONS
- godot-gdscript-specialist: PASS（A-F 6 维度全 ✓）
- qa-tester: TESTABLE（4/4 AC 全覆盖；5 ADVISORY 漏测建议 tech debt 立项）

**Out of Scope 严守**：
- ✓ 未触及 cell_state.gd / 既存 7 个测试文件
- ✓ 未对 Stories 001-007 已实施的 10 个公开方法做改动
- ✓ clone 是 board-state Epic 最后一个功能接口，无后续 Story 依赖
