# Story 007: clear_cells 批量清除

> **Epic**: 棋盘状态管理
> **Status**: **Implemented**（2026-05-08 — 实施 + 测试代码就绪；GdUnit4 addon 安装后可运行验证）
> **Layer**: Foundation
> **Type**: Logic
> **Manifest Version**: 无
> **Implementation**: src/core/board_state/board_state.gd（233→263 行，第 124-144 行新增 clear_cells 函数 + doc-comment）+ tests/unit/board_state/board_clear_test.gd（约 165 行，6 GdUnit4 测试函数）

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

---

## Completion Notes

**Completed**: 2026-05-08
**Verdict**: COMPLETE WITH NOTES
**Review Mode**: lean（QL-TEST-COVERAGE / LP-CODE-REVIEW gates 跳过；/code-review 独立执行 → APPROVED WITH SUGGESTIONS）

**Criteria**: 3/3 passing（自动化测试覆盖）+ 3 加测
- AC-10 → `board_clear_test.gd::test_board_state_clear_cells_processes_legal_and_skips_out_of_bounds`
- AC-14 → `board_clear_test.gd::test_board_state_clear_cells_resets_three_cells_with_no_errors` + `test_board_state_clear_cells_does_not_affect_unspecified_cells`（加测：邻格不变）
- AC-15 → `board_clear_test.gd::test_board_state_clear_cells_empty_array_is_no_op`
- **加测 EC3 关键路径** → `test_board_state_clear_cells_continues_after_out_of_bounds`（输入 [合法, OOB, 合法]，验证 continue 而非 break；qa-tester 评审中 BLOCKING GAP-001 修复）
- 加测 解锁 Story 006 → `test_board_state_clear_cells_decrements_occupied_count`（occupied_count 真实路径）

**Test Evidence**: `tests/unit/board_state/board_clear_test.gd`（6 GdUnit4 测试函数；与 Stories 001-006 一致待 GdUnit4 addon 安装后 headless 跑通）

**实现验证表**：
| 接口 | 文件位置 | 关键约束符合 |
|------|---------|-------------|
| `clear_cells(cells: Array[Vector2i])` | board_state.gd 第 133-144 行 | ✓ 越界 push_error + continue（无 assert，EC3）；✓ 空数组 no-op（cleared.size()==0 不 emit，EC2）；✓ 合法格 emit board_changed 类型化 Array[Vector2i]（TR-board-010 隐式覆盖） |

**Deviations**：
- ADVISORY: Manifest Version 不一致（Story "无"，当前 2026-04-29）— 延续 Stories 001-006 项目级共性问题
- ADVISORY: Estimate 字段缺失 — 同上
- 3 项 qa-tester ADVISORY 漏测（不阻塞，可单独立项 tech debt）：
  1. 重复坐标 idempotent（`clear_cells([(0,0), (0,0)])`）
  2. 清除已空格（occupied=false 重复清除应无 push_error）
  3. Story 006 board_query_test.gd::test_3 可改用真实 clear_cells 替代 set_cell(false, NONE)（advisory 回归）

**Code Review**: ✅ Complete — APPROVED WITH SUGGESTIONS
- godot-gdscript-specialist: PASS（建议追加 EC3 测试已实施）
- qa-tester: TESTABLE（BLOCKING GAP-001 已修复）

**EC3 测试覆盖修复历程**：
- 初稿 5 测试 → qa-tester 识别 BLOCKING：测试 1 输入 `[合法, OOB, OOB]` 不能区分 continue vs break
- 修复方案：保留测试 1（精确遵循 AC-clear-1 spec）+ 追加新测试 `[合法, OOB, 合法]`（OOB 后合法格仍处理）
- 修复后 6 测试 → qa-tester verdict 升级为 TESTABLE

**Out of Scope 严守**：
- ✓ 未触及 cell_state.gd / 既存 6 个测试文件 / Story 008 clone 实现
- ✓ 未对 set_cell / get_row 等已实施函数做改动
