# Story 003: 读写 API 核心路径

> **Epic**: 棋盘状态管理
> **Status**: **Implemented**（2026-04-30 — 实施 + 测试代码就绪；GdUnit4 addon 安装后可运行验证）
> **Layer**: Foundation
> **Type**: Logic
> **Manifest Version**: 2026-04-29
> **Implementation**: src/core/board_state/board_state.gd（73 → 165 行）+ tests/unit/board_state/board_read_write_test.gd（85 行）

## Context

**GDD**: `design/gdd/board-state-management.md`
**Requirements**: `TR-board-004`, `TR-board-005`, `TR-board-006`, `TR-board-007`

**ADR Governing Implementation**: ADR-0001: BoardState as Resource (Dependency Injection Pattern)
**ADR Decision Summary**: `get_cell`/`get_row`/`get_column` 返回 CellState 深拷贝（非引用）；`set_cell` 单格原子写入；内部以平铺一维数组行优先存储，坐标映射 `index = row × _width + col`。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: GDScript `RefCounted` 赋值只复制引用，不复制数据。深拷贝须显式 `CellState.new()` 逐字段赋值，不能用 `_cells[i]` 直接返回，不能依赖 `Array.duplicate()`。

**Architecture Principles (Foundation Layer)**:
- Required: 返回副本；边界检查在 index 计算之前独立验证 row 和 col
- Forbidden: 返回内部对象引用；用 `col < GRID_WIDTH` 单条件替代双条件边界检查
- Guardrail: `set_cell` 为同步原子操作，无事务支持

---

## Acceptance Criteria

*对应 GDD AC-02、AC-03、AC-04、AC-12、AC-13：*

- [ ] `set_cell(3,5,CellState.new(true,BLUE))` 后 `get_cell(3,5)` 返回 `occupied==true, color==BLUE`（字段级断言）（AC-02）
- [ ] `set_cell(3,5,CellState(true,RED))` 后，`get_cell(3,5)` 返回 RED；相邻格 `(3,4)` 和 `(3,6)` 未被修改（AC-03）
- [ ] 三格独立写入（BLUE/RED/GOLD），各自 `get_cell` 返回一致，其余格不受影响（AC-04）
- [ ] `get_row(2)` 返回长度为 `get_width()` 的数组；写入格数据正确；**副本验证**：修改返回值字段后，`get_cell` 内部值不变（AC-12）
- [ ] `get_column(5)` 返回长度为 `get_height()` 的数组；写入格数据正确；**副本验证**：修改返回值字段后，`get_cell` 内部值不变（AC-13）

---

## Implementation Notes

*来自 ADR-0001 及 GDD R2、R3.1、R3.6：*

```gdscript
# 内部辅助：深拷贝单格
func _copy_cell(cell: CellState) -> CellState:
    var c := CellState.new()
    c.occupied = cell.occupied
    c.color = cell.color
    return c

func get_cell(row: int, col: int) -> CellState:
    # 边界检查必须先于 index 计算（防止负数索引访问末尾真实格）
    if row < 0 or row >= _height or col < 0 or col >= _width:
        push_error("get_cell 越界: (%d, %d)" % [row, col])
        return CellState.new()   # 返回空格，无 Debug assert（R3.1 不对称设计）
    return _copy_cell(_cells[row * _width + col])

func set_cell(row: int, col: int, state: CellState) -> void:
    if row < 0 or row >= _height or col < 0 or col >= _width:
        push_error("set_cell 越界: (%d, %d)" % [row, col])
        assert(false)   # Debug 构建中断
        return
    # 非法状态检查（EC6）在 Story 004 实现
    _cells[row * _width + col] = _copy_cell(state)

func get_row(row: int) -> Array[CellState]:
    if row < 0 or row >= _height:
        push_error("get_row 越界: %d" % row)
        assert(false)
        var empty: Array[CellState] = []
        empty.resize(_width)
        for i in empty.size(): empty[i] = CellState.new()
        return empty
    var result: Array[CellState] = []
    result.resize(_width)
    for col in _width:
        result[col] = _copy_cell(_cells[row * _width + col])
    return result

func get_column(col: int) -> Array[CellState]:
    if col < 0 or col >= _width:
        push_error("get_column 越界: %d" % col)
        assert(false)
        var empty: Array[CellState] = []
        empty.resize(_height)
        for i in empty.size(): empty[i] = CellState.new()
        return empty
    var result: Array[CellState] = []
    result.resize(_height)
    for row in _height:
        result[row] = _copy_cell(_cells[row * _width + col])
    return result
```

**关键约束**：
- `_copy_cell()` 必须每次创建新 `CellState` 对象，不可共享引用
- 边界检查顺序：先 `row < 0 or row >= _height`，再 `col < 0 or col >= _width`，缺一不可

---

## Out of Scope

- Story 004: 非法状态防护（occupied=true, color=NONE 等）
- Story 005: 越界防护的完整测试（本 Story 实现基础越界处理，Story 005 做全面测试）

---

## QA Test Cases

- **AC-rw-1**: set_cell 写入后 get_cell 读取一致
  - Given: `board.initialize(8, 8)`
  - When: `board.set_cell(3, 5, CellState.new(true, CellState.CellColor.BLUE))`
  - Then: `board.get_cell(3, 5).occupied == true AND board.get_cell(3, 5).color == CellState.CellColor.BLUE`
  - Edge cases: 相邻格 `(3,4)` 和 `(3,6)` 未被修改

- **AC-rw-2**: 多格写入互不影响
  - Given: `board.initialize(8, 8)`
  - When: 分别 `set_cell(0,0,BLUE)`, `set_cell(3,4,RED)`, `set_cell(7,7,GOLD)`
  - Then: 三格各自读回正确颜色；随机抽取另一格（如 `get_cell(4,4)`）仍为空格

- **AC-rw-3**: get_row 副本独立性
  - Given: `board.initialize(8,8)`；`board.set_cell(2, 0, CellState.new(true, CellState.CellColor.BLUE))`
  - When: `var row = board.get_row(2)`；`row[0].occupied = false`
  - Then: `board.get_cell(2, 0).occupied == true`（内部未被修改）；`row.size() == 8`

- **AC-rw-4**: get_column 副本独立性
  - Given: `board.initialize(8,8)`；`board.set_cell(0, 5, CellState.new(true, CellState.CellColor.RED))`
  - When: `var col = board.get_column(5)`；`col[0].color = CellState.CellColor.NONE`
  - Then: `board.get_cell(0, 5).color == CellState.CellColor.RED`（内部未被修改）；`col.size() == 8`

---

## Test Evidence

**Story Type**: Logic
**Required evidence**: `tests/unit/board_state/board_read_write_test.gd` — 必须存在且通过

**Status**: [x] Created（2026-04-30）— `tests/unit/board_state/board_read_write_test.gd`（85 行，4 测试函数 AC-rw-1/2/3/4 全覆盖）— **运行验证待 GdUnit4 addon 安装**

**Implementation Note（2026-04-30）**：
- 提取私有方法 `_copy_cell` 实现深拷贝（DRY，与 Story 002 的 get_cell 内联深拷贝逻辑合并）
- 新增 `signal board_changed(changed_cells: Array[Vector2i])` — ADR-0001 line 91 要求的类型化信号
- `set_cell` 实施时同步 emit `board_changed(Array[Vector2i]([Vector2i(row, col)]))` — TR-board-010 隐式覆盖；测试中未显式断言信号 emit（留给独立 signal-focused story 或 Story 006）
- 越界保护 `get_row`/`get_column`/`set_cell` 全部 push_error + assert(false) + Debug 中断；`get_cell` 越界保留 Story 002 的"返回 CellState.new() 占位"模式（与 GDD R3.1 不对称设计一致）

---

## Dependencies

- Depends on: Story 002（BoardState 必须可初始化）
- Unlocks: Story 004（非法状态防护依赖 set_cell 基础实现），Story 006（行列查询依赖读写 API）
