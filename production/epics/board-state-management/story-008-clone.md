# Story 008: clone() 深拷贝

> **Epic**: 棋盘状态管理
> **Status**: Ready
> **Layer**: Foundation
> **Type**: Logic
> **Manifest Version**: 无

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
