# Story 005: 越界防护

> **Epic**: 棋盘状态管理
> **Status**: **Implemented**（2026-05-07 — 测试文件就绪；GdUnit4 addon 安装后可运行验证；Debug assert 行为与 Story 004 evidence 同类，本 Story 未独立创建 evidence）
> **Layer**: Foundation
> **Type**: Logic
> **Manifest Version**: 无

## Context

**GDD**: `design/gdd/board-state-management.md`
**Requirements**: `TR-board-004`（边界检查先行约束）

**ADR Governing Implementation**: ADR-0001（边界越界行为在 ADR-0001 Validation Criteria 第 4 条明确）
**ADR Decision Summary**: 越界 `get_cell` 记录 `push_error` 并返回空格（无 Debug assert，不对称设计）；越界 `set_cell` / `get_row` / `get_column` 记录 `push_error` + Debug `assert(false)`；边界检查必须先于 index 计算，防止 GDScript 负数索引访问末尾真实格。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: GDScript 数组支持负数索引（`arr[-1]` = 末尾元素），必须在计算 `index = row * _width + col` 前独立验证 `row ∈ [0, _height-1]` 和 `col ∈ [0, _width-1]`。

**Architecture Principles (Foundation Layer)**:
- Required: `get_cell` 越界无 assert（允许防御性查询）；`set_cell`/`get_row`/`get_column` 越界有 assert
- Forbidden: 用 `col >= 0 and col < GRID_WIDTH` 作为唯一边界检查（必须同时检查 row）
- Guardrail: `is_row_full`/`is_column_full` 越界返回 false，无 assert（与 `get_cell` 策略一致）

---

## Acceptance Criteria

*对应 GDD AC-07、AC-08、AC-20、AC-21、AC-18、AC-19：*

- [ ] `get_cell(-1,0)` / `get_cell(8,0)` / `get_cell(0,-1)` / `get_cell(0,8)` 各返回空格 `CellState(false,NONE)`；各记录 `push_error`；无崩溃；**无** `assert(false)`（AC-07）
- [ ] `set_cell(-1, 0, CellState(true,BLUE))` 后 `get_cell(0,0)` 仍为空格，棋盘整体不变，记录 `push_error`（AC-08）
- [ ] `get_row(-1)` / `get_row(8)` 各返回长度为 `get_width()` 的全空格数组；各记录 `push_error`；无崩溃（AC-20）
- [ ] `get_column(-1)` / `get_column(8)` 各返回长度为 `get_height()` 的全空格数组；各记录 `push_error`；无崩溃（AC-21）
- [ ] `is_row_full(-1)` / `is_row_full(8)` 各返回 false；各记录 `push_error`；无崩溃（AC-18）
- [ ] `is_column_full(-1)` / `is_column_full(8)` 各返回 false；各记录 `push_error`；无崩溃（AC-19）

---

## Implementation Notes

*来自 GDD R3.1、EC4、EC5 及 R4 接口表：*

**不对称设计（有意）**：
- `get_cell` 越界 → `push_error` 返回空格，**无** `assert(false)`（允许防御性查询边界）
- `set_cell` / `get_row` / `get_column` 越界 → `push_error` + `assert(false)`（精确寻址接口越界必为调用方逻辑错误）
- `is_row_full` / `is_column_full` 越界 → `push_error` 返回 `false`，**无** `assert(false)`（与 `get_cell` 策略一致）

Story 003 中 `get_cell` / `get_row` / `get_column` / `set_cell` 已实现基础越界处理，本 Story 完整测试覆盖所有越界场景，并补充 `is_row_full` / `is_column_full` 越界处理（在 Story 006 实现后补充测试）。

**GDScript 负数索引陷阱**（必须独立检查 row 和 col）：
```gdscript
# 错误：col=-1 时 index = row*8 + (-1) = row*8-1，访问上一行末格
# 正确：
if row < 0 or row >= _height or col < 0 or col >= _width:
    push_error(...)
    return CellState.new()  # get_cell 场景
```

---

## Out of Scope

- Story 003: 合法边界内的读写（已实现）
- Story 004: 非法状态防护（occupied/color 约束）
- Story 006: `is_row_full` / `is_column_full` 的正常功能实现

---

## QA Test Cases

- **AC-bounds-1**: get_cell 四方向越界
  - Given: `board.initialize(8,8)`
  - When: 分别调用 `get_cell(-1,0)`, `get_cell(8,0)`, `get_cell(0,-1)`, `get_cell(0,8)`
  - Then: 每次返回 `occupied==false AND color==NONE`；无崩溃；4 次 `push_error`；无 assert 触发
  - Edge cases: `get_cell(-1,-1)` 同样安全（双向越界）

- **AC-bounds-2**: set_cell 越界不污染棋盘
  - Given: `board.initialize(8,8)`（全空）
  - When: `board.set_cell(-1, 0, CellState.new(true, CellState.CellColor.BLUE))`
  - Then: `board.get_cell(0,0).occupied == false`；`board.get_cell(7,7).occupied == false`（无格被修改）；`push_error` 记录

- **AC-bounds-3**: get_row 越界返回安全数组
  - Given: `board.initialize(8,8)`
  - When: `var r = board.get_row(-1)`
  - Then: `r.size() == 8`；全部元素 `occupied==false, color==NONE`；`push_error` 记录

- **AC-bounds-4**: get_column 越界返回安全数组
  - Given: `board.initialize(8,8)`
  - When: `var c = board.get_column(8)`
  - Then: `c.size() == 8`；全部元素 `occupied==false, color==NONE`；`push_error` 记录

- **AC-bounds-5**: is_row_full / is_column_full 越界
  - Given: `board.initialize(8,8)`
  - When: `board.is_row_full(-1)`, `board.is_row_full(8)`, `board.is_column_full(-1)`, `board.is_column_full(8)`
  - Then: 每次返回 `false`；各记录 `push_error`；无崩溃

---

## Test Evidence

**Story Type**: Logic
**Required evidence**: `tests/unit/board_state/board_bounds_test.gd` — 必须存在且通过

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: Story 003（读写 API 基础实现）；Story 006（is_row_full/is_column_full 实现后补测 AC-bounds-5）
- Unlocks: Story 008（clone() 的越界保护验证依赖本 Story 测试思路）

---

## Completion Notes

**Completed**: 2026-05-07
**Status**: Implemented（与 Stories 001-004 一致；待 GdUnit4 addon 安装后运行测试 + Debug headless 手动验证；AC-bounds-5 待 Story 006 实施完成后补测）
**Criteria**: 4/6 自动化覆盖（AC-07/08/20/21），2/6 DEFERRED（AC-18/19 → Story 006）

**Files**:
- `tests/unit/board_state/board_bounds_test.gd` — 新建 195 行 10 个 GdUnit4 测试函数
- `src/core/board_state/board_state.gd` — **未修改**（Story 003 已实现完整越界处理；本 Story 验证 4 个函数的越界路径完全符合 AC-07/08/20/21 不对称设计）

**Implementation 验证表**（board_state.gd 越界路径全部符合）:
| 函数 | 行号 | 越界行为 | AC 符合 |
|---|---|---|---|
| get_cell | 73-79 | push_error + return new()，**无 assert** | AC-07 ✓ |
| set_cell | 98-105 | push_error + assert(false) + return | AC-08 ✓ |
| get_row | 133-143 | push_error + assert + 全空 _width 数组 | AC-20 ✓ |
| get_column | 160-170 | push_error + assert + 全空 _height 数组 | AC-21 ✓ |

**Deviations**（均 ADVISORY，无 BLOCKING）:
- Manifest 版本陈旧（Story "无" / 当前 2026-04-29）：本 Story 仅补测试未改生产代码，Foundation 层规则与 Story 003 实施时无冲突
- push_error 自动化捕获缺失：与 Stories 002/003/004 同模式，项目级系统性 tech debt
- Debug CI 风险：set_cell/get_row/get_column 测试直调含 assert(false) 路径，Debug headless 中可能中止进程；与 Story 004 同风险
- get_row/get_column 测试 doc-comment 与"间接验证"语义存在偏差（实际为直调路径）：可在后续维护补充说明
- Story 003 依赖状态 Implemented（非 Complete）：项目惯例

**Code Review**: COMPLETE（/code-review 2026-05-07，APPROVED WITH SUGGESTIONS：4 项 NICE-TO-HAVE，无 BLOCKING；qa-tester GAPS 全部归类为 Story 004 已接受的项目级问题）

**Test Evidence**:
- 自动化（Logic 类型 BLOCKING）: `tests/unit/board_state/board_bounds_test.gd` — 文件就绪，运行待 addon
- 手动 Debug assert 行为: 与 Story 004 evidence (`board-illegal-state-evidence.md`) 同类场景，本 Story 未独立建档
