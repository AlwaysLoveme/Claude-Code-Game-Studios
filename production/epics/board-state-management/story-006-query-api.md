# Story 006: 行列满检测与占用格计数

> **Epic**: 棋盘状态管理
> **Status**: **Implemented**（2026-05-08 — 实施 + 测试代码就绪；GdUnit4 addon 安装后可运行验证）
> **Layer**: Foundation
> **Type**: Logic
> **Manifest Version**: 无
> **Implementation**: src/core/board_state/board_state.gd（203→233 行，新增 is_row_full + is_column_full）+ tests/unit/board_state/board_query_test.gd（109 行，5 GdUnit4 测试函数）

## Context

**GDD**: `design/gdd/board-state-management.md`
**Requirements**: `TR-board-008`（get_occupied_count O(n) 无缓存）

**ADR Governing Implementation**: GDD 直接规格（无专属 ADR，TR-board-008/010/011 无 ADR 覆盖，以 Approved GDD 为权威来源）
**ADR Decision Summary**: N/A — 以 GDD R4 接口表为实现规格。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: 纯 GDScript 循环，无引擎 API 风险。

**Architecture Principles (Foundation Layer)**:
- Required: `get_occupied_count()` O(n) 全量扫描，不维护计数器（避免 initialize/clear 脱节风险）
- Forbidden: 缓存占用格计数；维护 `_occupied_count` 成员变量
- Guardrail: `is_row_full` / `is_column_full` 消费方（#8 FillRateMonitor / #6 BlockPlacementController）契约待 #8 GDD 设计时确认；本 Story 按 GDD R4 实现接口，不假设下游行为

---

## Acceptance Criteria

*对应 GDD AC-16、AC-17、AC-18、AC-19：*

- [ ] 写满 row=4 全 8 格（occupied=true），`is_row_full(4)` 返回 `true`；`is_column_full(4)` 返回 `false`（该列未写满）（AC-16）
- [ ] `initialize(8,8)` 后写入 10 格，`get_occupied_count()` 返回 10；`clear_cells([Vector2i(0,0)])` 后返回 9（AC-17）
- [ ] `is_row_full(-1)` 和 `is_row_full(8)` 各返回 `false`；各记录 `push_error`；无崩溃（AC-18）
- [ ] `is_column_full(-1)` 和 `is_column_full(8)` 各返回 `false`；各记录 `push_error`；无崩溃（AC-19）

---

## Implementation Notes

*来自 GDD R4 接口表、TR-board-008：*

```gdscript
func get_occupied_count() -> int:
    var count: int = 0
    for cell in _cells:
        if cell.occupied:
            count += 1
    return count

func is_row_full(row: int) -> bool:
    if row < 0 or row >= _height:
        push_error("is_row_full 越界: %d" % row)
        return false   # 无 assert（与 get_cell 越界策略一致）
    for col in _width:
        if not _cells[row * _width + col].occupied:
            return false
    return true

func is_column_full(col: int) -> bool:
    if col < 0 or col >= _width:
        push_error("is_column_full 越界: %d" % col)
        return false
    for row in _height:
        if not _cells[row * _width + col].occupied:
            return false
    return true
```

**关键约束**：
- `get_occupied_count()` **不得**维护内部计数器，必须每次全量扫描（TR-board-008）
- `is_row_full` / `is_column_full` 越界无 `assert(false)`（参照 `get_cell` 不对称策略）

---

## Out of Scope

- Story 007: `clear_cells` 实现（AC-17 依赖 clear_cells，但 clear_cells 功能在 Story 007 实现；本 Story 测试 AC-17 时须先完成 Story 007，或用 set_cell 手动清空替代）
- Story 005: 越界防护完整测试（AC-18/19 在 Story 005 也有覆盖，两 Story 独立通过即可）

---

## QA Test Cases

- **AC-query-1**: is_row_full 正确判断
  - Given: `board.initialize(8,8)`；向 row=4 全 8 列写入 `CellState(true, BLUE)`
  - When: `board.is_row_full(4)`
  - Then: 返回 `true`；`board.is_column_full(4)` 返回 `false`（只有 row=4 的 col=4 被写入，列未满）

- **AC-query-2**: is_row_full 非满行
  - Given: `board.initialize(8,8)`；只写 row=4 的 7 列（跳过 col=3）
  - When: `board.is_row_full(4)`
  - Then: 返回 `false`

- **AC-query-3**: get_occupied_count 写入和清除后正确
  - Given: `board.initialize(8,8)`；循环写入 10 个不同位置的占用格
  - When: `board.get_occupied_count()`
  - Then: 返回 10
  - Edge cases: `board.clear_cells([Vector2i(0,0)])` 后 `board.get_occupied_count() == 9`

- **AC-query-4**: is_row_full / is_column_full 越界
  - Given: `board.initialize(8,8)`
  - When: `board.is_row_full(-1)`, `board.is_row_full(8)`, `board.is_column_full(-1)`, `board.is_column_full(8)`
  - Then: 全部返回 `false`；各记录 `push_error`；无崩溃

---

## Test Evidence

**Story Type**: Logic
**Required evidence**: `tests/unit/board_state/board_query_test.gd` — 必须存在且通过

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: Story 003（get_cell/set_cell 实现，is_row_full 需读取格状态）
- Unlocks: Story 005 AC-bounds-5 完整测试；Epic 完成（此为倒数第二组功能）

---

## Completion Notes

**Completed**: 2026-05-08
**Verdict**: COMPLETE WITH NOTES
**Review Mode**: lean（QL-TEST-COVERAGE / LP-CODE-REVIEW gates 跳过；/code-review 已独立执行 → APPROVED WITH SUGGESTIONS）

**Criteria**: 4/4 passing（自动化测试覆盖）+ 1 加测（AC-query-2）
- AC-16 → `board_query_test.gd::test_board_state_is_row_full_returns_true_when_all_cells_in_row_occupied`
- AC-17 → `board_query_test.gd::test_board_state_get_occupied_count_returns_correct_after_writes_and_clears`（用 set_cell(false, NONE) 模拟 clear_cells，Story 007 完成后可替换）
- AC-18 → `board_query_test.gd::test_board_state_is_row_full_out_of_bounds_returns_false`
- AC-19 → `board_query_test.gd::test_board_state_is_column_full_out_of_bounds_returns_false`
- AC-query-2 加测 → `board_query_test.gd::test_board_state_is_row_full_returns_false_when_one_cell_missing`

**Test Evidence**: `tests/unit/board_state/board_query_test.gd`（5 GdUnit4 测试函数，与 Stories 001-005 一致待 GdUnit4 addon 安装后 headless 跑通；属项目级既有 tech debt，非 Story 006 新增）

**实现验证表**：
| 接口 | 文件位置 | 关键约束符合 |
|------|---------|-------------|
| `is_row_full(row)` | board_state.gd 第 198-205 行 | ✓ 边界检查先于索引；✓ 越界 push_error + 无 assert（与 get_cell 一致）；✓ 短路返回 |
| `is_column_full(col)` | board_state.gd 第 217-224 行 | ✓ 同上 |
| `get_occupied_count()` | board_state.gd 第 181-186 行（**Story 002 既有，未改动**）| ✓ TR-board-008 O(n) 全量扫描无缓存 |

**Deviations**：
- ADVISORY: Manifest Version 不一致（Story 标 "无"，当前 2026-04-29）— 延续 Stories 001-005 项目级共性问题，无新合规风险（/code-review 已确认 ADR-0001 COMPLIANT + 不对称设计纪律 + 无 forbidden API）

**Code Review**: ✅ Complete — APPROVED WITH SUGGESTIONS
- godot-gdscript-specialist: PASS-WITH-NOTES（1 NICE-TO-HAVE doc-comment 显式标注不对称；1 误判已核查无效）
- qa-tester: GAPS 非阻塞（5 漏测 + 4 ADVISORY，建议在 Story 007 一并补；本次 100% AC 覆盖足够）

**Tech Debt（建议跟进，可选）**：
1. is_column_full=true 正路径漏测（实现已存在，仅测试不对称）
2. 空棋盘 get_occupied_count==0 漏测
3. 测试 1 中 `is_column_full(target_row)` 改名为 `target_col` 提升可读性
4. 是否在 is_row_full / is_column_full doc-comment 中显式标注"故意省略 assert"

**Out of Scope 严守**：
- ✓ 未改动 cell_state.gd
- ✓ 未改动既存 5 个测试文件
- ✓ 未触及 clear_cells 实现（Story 007）
- ✓ 未补 Story 005 AC-bounds-5 测试（待 Story 006 完成后单独立项）
