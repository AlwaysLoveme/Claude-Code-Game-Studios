# Story 007: clear_cells 批量清除

> **Epic**: 棋盘状态管理
> **Status**: Ready
> **Layer**: Foundation
> **Type**: Logic
> **Manifest Version**: 无

## Context

**GDD**: `design/gdd/board-state-management.md`
**Requirements**: `TR-board-007`（clear_cells API 约定）

**ADR Governing Implementation**: GDD 直接规格（无专属 ADR，以 Approved GDD 为权威来源）
**ADR Decision Summary**: N/A — 以 GDD R4 clear_cells 接口定义为规格；Vector2i(row, col) 语义（与 get_cell / set_cell 顺序一致）。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: `Array[Vector2i]` 在 Godot 4.x 中可用，无已知兼容风险。

**Architecture Principles (Foundation Layer)**:
- Required: `clear_cells` 接受 `Array[Vector2i]`，每个 `Vector2i(row, col)`；合法格重置为空格；越界格记录 `push_error` 并跳过，不中断后续
- Forbidden: 在 `clear_cells` 循环内使用 `assert(false)`（EC3 承诺不中断后续元素）
- Guardrail: 空数组调用静默返回，不报错（EC2）

---

## Acceptance Criteria

*对应 GDD AC-10、AC-14、AC-15：*

- [ ] `clear_cells([Vector2i(3,2), Vector2i(0,-1), Vector2i(9,9)])` 后，`get_cell(3,2)` 变为空格；越界坐标 `(0,-1)` 和 `(9,9)` 各记录 `push_error` 且不中断处理（AC-10）
- [ ] 前置写入三格（BLUE/RED/GOLD），`clear_cells([Vector2i(1,1), Vector2i(3,4), Vector2i(7,7)])` 后三格均变为空格；其余格不变；无 `push_error`（AC-14）
- [ ] `clear_cells([])` 调用后无崩溃、无 `push_error`、所有格状态不变（AC-15）

---

## Implementation Notes

*来自 GDD R4、EC2、EC3：*

```gdscript
func clear_cells(cells: Array[Vector2i]) -> void:
    for coord in cells:
        var row: int = coord.x   # Vector2i.x = row
        var col: int = coord.y   # Vector2i.y = col
        if row < 0 or row >= _height or col < 0 or col >= _width:
            push_error("clear_cells 越界: (%d, %d)" % [row, col])
            # 注意：此处不使用 assert(false)，确保越界坐标不中断后续合法格处理（EC3）
            continue
        _cells[row * _width + col] = CellState.new()   # 重置为空格
```

**关键约束**：
- `Vector2i(row, col)` 语义：`x = row`，`y = col`（与 `get_cell(row, col)` 顺序一致）
- 循环内**不得**使用 `assert(false)`（EC3：混合数组中合法格必须被处理）
- 空数组 `[]` 导致零次循环，静默返回（EC2）

---

## Out of Scope

- Story 004: 非法状态防护（clear_cells 写入的是空格，合法状态，无需防护）
- Story 006: `get_occupied_count()` 在 clear 后的变化（在 Story 006 AC-query-3 中测试）

---

## QA Test Cases

- **AC-clear-1**: 混合合法/越界数组
  - Given: `board.initialize(8,8)`；`board.set_cell(3,2,CellState.new(true,CellState.CellColor.BLUE))`
  - When: `board.clear_cells([Vector2i(3,2), Vector2i(0,-1), Vector2i(9,9)])`
  - Then: `board.get_cell(3,2).occupied == false`；2 次 `push_error` 记录；无崩溃；其他格未被影响

- **AC-clear-2**: 全合法批量清除
  - Given: `board.initialize(8,8)`；写入 `set_cell(1,1,BLUE)`, `set_cell(3,4,RED)`, `set_cell(7,7,GOLD)`
  - When: `board.clear_cells([Vector2i(1,1), Vector2i(3,4), Vector2i(7,7)])`
  - Then: 三格均 `occupied==false AND color==NONE`；`board.get_occupied_count() == 0`；无 `push_error`

- **AC-clear-3**: 空数组安全
  - Given: `board.initialize(8,8)`；写入一格 `set_cell(0,0,BLUE)`
  - When: `board.clear_cells([])`
  - Then: 无崩溃；无 `push_error`；`board.get_cell(0,0).occupied == true`（未被清除）

---

## Test Evidence

**Story Type**: Logic
**Required evidence**: `tests/unit/board_state/board_clear_test.gd` — 必须存在且通过

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: Story 003（set_cell 和 get_cell 实现）
- Unlocks: Story 006 AC-17 的 clear_cells 部分可完整测试
