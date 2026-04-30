# Story 002: BoardState 初始化与尺寸接口

> **Epic**: 棋盘状态管理
> **Status**: **Implemented**（2026-04-30 — 实施 + 测试代码就绪；GdUnit4 addon 安装后可运行验证）
> **Layer**: Foundation
> **Type**: Logic
> **Manifest Version**: 2026-04-29（dev-story 时由 lean 模式自动升级）
> **Implementation**: src/core/board_state/board_state.gd + tests/unit/board_state/board_init_test.gd

## Context

**GDD**: `design/gdd/board-state-management.md`
**Requirements**: `TR-board-001`, `TR-board-005`, `TR-board-011`

**ADR Governing Implementation**: ADR-0001: BoardState as Resource (Dependency Injection Pattern)
**ADR Decision Summary**: BoardState 实现为 `class_name BoardState extends Resource`，由 `GameScene._ready()` 通过 `initialize(width, height)` 唯一初始化，私有字段 `_width`/`_height` 通过 `get_width()`/`get_height()` 只读访问，禁止 Autoload。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: `class_name X extends Resource` 在 Godot 4.6 可通过 `X.new()` 直接实例化。私有字段（下划线前缀）不会被 Godot 属性系统序列化，需验证 `ResourceSaver.save()` 不会意外写磁盘。

**Architecture Principles (Foundation Layer)**:
- Required: `extends Resource`；`initialize()` 为唯一初始化入口；尺寸字段私有
- Forbidden: Autoload；直接外部读写 `_width`/`_height`
- Guardrail: 运行期 `GRID_WIDTH`/`GRID_HEIGHT` 不可变，调整须重新 `initialize()`

---

## Acceptance Criteria

*对应 GDD AC-01、AC-09、AC-11：*

- [ ] `initialize(8, 8)` 后，`get_width()==8` 且 `get_height()==8`；全部 64 格满足 `occupied==false AND color==CellState.CellColor.NONE`（AC-01）
- [ ] `get_occupied_count()` 在全空棋盘时返回 0（AC-01 附带验证）
- [ ] `initialize(0, 8)` 和 `initialize(-1, -1)` 均记录 `push_error`，尺寸字段保持上次有效值不变，已写入数据不被覆盖（AC-09）
- [ ] 已 `initialize(8,8)` 后再 `initialize(6, 10)`，`get_width()==6 AND get_height()==10`，遍历 60 格均为空格；`get_cell(0, 7)` 返回越界保护空格（AC-11）
- [ ] `BoardState.new()` 在 GUT headless（无场景树）中可创建，无场景树依赖

---

## Implementation Notes

*来自 ADR-0001 及 GDD R2、R3、R5：*

```gdscript
class_name BoardState extends Resource

var _cells: Array[CellState] = []
var _width: int = 0
var _height: int = 0

func initialize(width: int, height: int) -> void:
    if width <= 0 or height <= 0:
        push_error("BoardState.initialize: 尺寸必须 > 0，收到 (%d, %d)" % [width, height])
        assert(false)   # Debug 构建中断
        return
    _width = width
    _height = height
    _cells.clear()
    _cells.resize(width * height)
    for i in _cells.size():
        _cells[i] = CellState.new()

func get_width() -> int:
    return _width

func get_height() -> int:
    return _height
```

文件路径：`src/core/board_state/board_state.gd`（与 `cell_state.gd` 同目录）

**关键约束**：
- `_width`/`_height` 为私有，外部不可直接赋值（GDScript 约定，无 `private` 关键字）
- `initialize()` 支持重复调用（关卡重置场景），旧数据随 `_cells.clear()` 丢弃

---

## Out of Scope

- Story 001: CellState 类型定义（必须先完成）
- Story 003: get_cell / set_cell 读写操作
- Story 005: 越界防护（`get_cell` 越界在本 Story 中无需完整实现，先实现初始化和尺寸接口即可）

---

## QA Test Cases

- **AC-init-1**: 正常初始化全空格
  - Given: `var board = BoardState.new()`
  - When: `board.initialize(8, 8)`
  - Then: `board.get_width() == 8`, `board.get_height() == 8`；遍历所有 `(r, c)` 对确认 `board._cells[r*8+c].occupied == false`（通过内部接口或 `get_cell` 验证）；`board.get_occupied_count() == 0`

- **AC-init-2**: 零尺寸初始化被拒绝
  - Given: `board.initialize(8, 8)` 已成功并写入 `set_cell(0,0,CellState.new(true, CellState.CellColor.GOLD))`
  - When: `board.initialize(0, 8)`，再 `board.initialize(-1, -1)`
  - Then: 各触发 `push_error`；`board.get_width() == 8`；`board.get_height() == 8`；`board.get_cell(0,0).occupied == true`（已有数据未被清除）
  - Edge cases: Debug 构建触发 `assert(false)`（CI 中跳过此断言部分）

- **AC-init-3**: 重新初始化不同尺寸
  - Given: `board.initialize(8, 8)` 已完成
  - When: `board.initialize(6, 10)`
  - Then: `board.get_width() == 6`, `board.get_height() == 10`；`board.get_occupied_count() == 0`；`board.get_cell(0, 7)` 返回越界保护空格（`push_error` 记录，`occupied==false`）

---

## Test Evidence

**Story Type**: Logic
**Required evidence**: `tests/unit/board_state/board_init_test.gd` — 必须存在且通过

**Status**: [x] Created（2026-04-30）— `tests/unit/board_state/board_init_test.gd`（72 行，4 测试函数 AC-init-1/2/3 + headless 构造全覆盖）— **运行验证待 GdUnit4 addon 安装**

**Implementation Note（2026-04-30）**：实施范围裁定 — Story 002 实施了 `get_cell` 和 `get_occupied_count` 的最小版本（满足 AC-init-1/3 验证），完整越界防护扩展留给 Story 005，写入 API（set_cell/clear_cells/board_changed 信号/get_row/get_column/clone）留给 Story 003+。AC-init-2 因无 set_cell 路径退化为"width/height/occupied_count 不变"验证。

---

## Dependencies

- Depends on: Story 001（CellState 类型必须先定义）
- Unlocks: Story 003（读写 API 需要 BoardState 可初始化）
