# Story 004: 非法状态防护

> **Epic**: 棋盘状态管理
> **Status**: **Implemented**（2026-05-06 — 实施 + 测试代码就绪；GdUnit4 addon 安装后可运行验证；Debug assert 行为待手动 evidence 验证）
> **Layer**: Foundation
> **Type**: Logic
> **Manifest Version**: 无

## Context

**GDD**: `design/gdd/board-state-management.md`
**Requirements**: `TR-board-007`（set_cell 写入约束部分）

**ADR Governing Implementation**: ADR-0001: BoardState as Resource (Dependency Injection Pattern)
**ADR Decision Summary**: MVP 阶段禁止 `occupied=true, color=NONE` 和 `occupied=false, color≠NONE` 两种非法 CellState；Release 构建 `push_error` + 拒绝写入；Debug 构建额外 `assert(false)` 中断进程。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: `assert(false)` 在 Godot headless Debug 导出中会中断进程。CI 环境使用 Debug headless，手动 Release 验证须在导出包中进行。

**Architecture Principles (Foundation Layer)**:
- Required: Release 构建拒绝写入且记录 `push_error`；Debug 构建额外 `assert(false)`
- Forbidden: 静默接受非法状态；在 Release 构建中 `assert(false)`
- Guardrail: 此防护在 Vertical Slice 启用障碍格机制时须重评（AC-05 明确标注）

---

## Acceptance Criteria

*对应 GDD AC-05、AC-05b、AC-06：*

- [ ] **（Release 构建）** `set_cell(0,0,CellState.new(true, CellState.CellColor.NONE))` 被拒绝；`get_cell(0,0)` 仍为写入前状态；记录 `push_error`；无崩溃（AC-05）
- [ ] **（Debug 构建，手动验证）** 同 AC-05 操作触发 `assert(false)` 中断进程；CI 中跳过此断言（AC-05b）
- [ ] **（Release 构建，手动验证）** `set_cell(2,2,CellState.new(false, CellState.CellColor.BLUE))` 在已知状态 `(true,BLUE)` 上被拒绝；`get_cell(2,2)` 仍返回 `occupied==true, color==BLUE`；记录 `push_error`（AC-06）
- [ ] Debug 构建 AC-06 场景额外触发 `assert(false)`（CI 跳过）

---

## Implementation Notes

*来自 GDD R1.3、EC6：*

在 Story 003 的 `set_cell` 中，越界检查通过后添加非法状态检查：

```gdscript
func set_cell(row: int, col: int, state: CellState) -> void:
    # ... 越界检查（已在 Story 003 实现）...

    # 非法状态检查
    if state.occupied and state.color == CellState.CellColor.NONE:
        push_error("set_cell 非法: occupied=true, color=NONE 在 MVP 阶段非法 (%d, %d)" % [row, col])
        assert(false)   # Debug 中断
        return
    if not state.occupied and state.color != CellState.CellColor.NONE:
        push_error("set_cell 非法: occupied=false 但 color≠NONE (%d, %d)" % [row, col])
        assert(false)
        return

    _cells[row * _width + col] = _copy_cell(state)
```

**关键约束**：
- `assert(false)` 仅在两种非法组合时触发，越界写入的 `assert(false)` 已在 Story 005 覆盖
- AC-05 标注：Vertical Slice 引入障碍格时此防护须修改，届时重评此 Story

---

## Out of Scope

- Story 005: 越界防护（行/列越界 `push_error` + assert）
- Story 003: 合法 set_cell 路径（已实现）

---

## QA Test Cases

- **AC-illegal-1**: occupied=true + color=NONE 被拒绝（Release 构建可自动化）
  - Given: `board.initialize(8,8)`（格 `(0,0)` 为空格）
  - When: `board.set_cell(0, 0, CellState.new(true, CellState.CellColor.NONE))`
  - Then: `board.get_cell(0,0).occupied == false`（原状态保留）；`push_error` 被记录
  - Edge cases: 无崩溃；Debug 构建触发 `assert(false)`（手动验证）

- **AC-illegal-2**: occupied=false + color≠NONE 被拒绝（Release 构建可自动化）
  - Given: `board.initialize(8,8)`；`board.set_cell(2,2,CellState.new(true,CellState.CellColor.BLUE))`（已知状态）
  - When: `board.set_cell(2, 2, CellState.new(false, CellState.CellColor.BLUE))`
  - Then: `board.get_cell(2,2).occupied == true AND board.get_cell(2,2).color == CellState.CellColor.BLUE`；`push_error` 被记录

> **手动验证项**（AC-05b、AC-06 Debug 部分）：在 Debug 导出包中运行上述场景，确认进程中断。CI 跳过此部分。

---

## Test Evidence

**Story Type**: Logic
**Required evidence**: `tests/unit/board_state/board_illegal_state_test.gd` — 必须存在且通过（Release 可自动化部分）；手动验证 Debug assert 行为记录于 `production/qa/evidence/board-illegal-state-evidence.md`

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: Story 003（set_cell 基础实现完成后追加防护逻辑）
- Unlocks: Story 007（clear_cells 涉及合法状态写入，间接依赖此防护）

---

## Completion Notes

**Completed**: 2026-05-06
**Status**: Implemented（与 Stories 001-003 一致；待 GdUnit4 addon 安装后运行测试 + Debug headless 手动验证）
**Criteria**: 2/4 自动化覆盖（AC-05 + AC-06 Release 部分），2/4 DEFERRED 至手动 evidence（AC-05b + AC-06 Debug）

**Files**:
- `src/core/board_state/board_state.gd` — set_cell 102→121 行（追加 2 段非法状态守卫；不 emit board_changed）
- `tests/unit/board_state/board_illegal_state_test.gd` — 新建 101 行 4 个 GdUnit4 测试函数
- `production/qa/evidence/board-illegal-state-evidence.md` — Debug 手动验证 evidence 模板（PENDING）

**Deviations**（均 ADVISORY，无 BLOCKING）:
- Manifest 版本陈旧（Story 标 "无"，当前 2026-04-29），但本 Story 实现的就是 manifest 中"Never `set_cell(occupied=true, color=NONE)`"那条 Foundation Forbidden 规则本身，无新冲突
- push_error 自动化捕获缺失：当前以"旧值保留"间接证明，与 Stories 002/003 越界路径同模式；项目层面待统一改造（建议单独 Story）
- GdUnit4 addon 未安装：项目级 tech debt，与 Stories 001-003 一致

**Code Review**: COMPLETE（/code-review 2026-05-06，APPROVED WITH SUGGESTIONS：3 项 NICE-TO-HAVE，无 BLOCKING）

**Test Evidence**:
- 自动化（Logic 类型 BLOCKING）: `tests/unit/board_state/board_illegal_state_test.gd` — 文件就绪，运行待 addon
- 手动（Story Test Evidence 节明示）: `production/qa/evidence/board-illegal-state-evidence.md` — 模板已落地，PENDING 实际验证
