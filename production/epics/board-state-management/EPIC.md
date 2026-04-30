# Epic: 棋盘状态管理

> **Layer**: Foundation
> **GDD**: design/gdd/board-state-management.md（**Approved**）
> **Architecture Module**: BoardState (Resource) + CellState (class_name)
> **Status**: Ready
> **Stories**: 8 stories created
> **Manifest Version**: 2026-04-29（Stories 引用此版本；`/story-readiness` 验证一致性）

## Overview

实现《云海航路》的核心数据容器：一个 N×M 网格，为每格维护 `CellState = {occupied: bool, color: CellState.CellColor}`，并向所有依赖系统暴露同步读写接口。本 Epic 包含 `BoardState extends Resource`（依赖注入，不使用 Autoload）和 `CellState extends RefCounted`（含 CellColor 枚举）两个类型的完整实现，以及配套单元测试。本系统为纯数据层，不包含任何游戏逻辑。

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|-----------------|-------------|
| ADR-0001: BoardState as Resource (Dependency Injection Pattern) | BoardState 实现为 Resource，由 GameScene._ready() 唯一创建，通过 initialize() 方法注入给所有依赖方，禁止 Autoload | LOW |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| TR-board-001 | BoardState 实现为 Godot Resource，通过依赖注入传递，不使用 Autoload Singleton | ADR-0001 ✅ |
| TR-board-002 | CellState 使用 class_name，包含 occupied: bool 和 color: CellState.CellColor 两个字段 | ADR-0001 ✅ |
| TR-board-003 | CellColor 枚举定义在 CellState 类内部：enum CellColor { NONE=0, BLUE=1, RED=2, GOLD=3 } | ADR-0001 ✅ |
| TR-board-004 | 棋盘格以平铺一维数组行优先存储；边界检查必须在索引计算之前执行 | ❌ No ADR |
| TR-board-005 | GRID_WIDTH/GRID_HEIGHT 存储为私有字段，通过 get_width()/get_height() 只读访问 | ❌ No ADR |
| TR-board-006 | get_cell/get_row/get_column 返回副本而非引用 | ❌ No ADR |
| TR-board-007 | 写入 API：set_cell(row, col, CellState) 和 clear_cells(Array[Vector2i]) 其中 Vector2i(row, col) | ❌ No ADR |
| TR-board-008 | get_occupied_count() 使用 O(n) 全量扫描，无缓存 | ❌ No ADR |
| TR-board-009 | 提供 clone() 方法用于 BoardState 深拷贝；禁止调用 duplicate() | ADR-0001 ✅ |
| TR-board-010 | board_changed 信号在任何格写入后发射 | ❌ No ADR |
| TR-board-011 | 默认尺寸 8×8，支持配置范围 GRID_WIDTH 6-10 / GRID_HEIGHT 6-12 | ❌ No ADR |

> **注意**：TR-board-004~008、010、011 无专属 ADR，但均在 Approved GDD 中有明确规格 + Manifest Version 2026-04-29 已展开实现层规则（详见 `docs/architecture/control-manifest.md` Foundation Layer "BoardState（数据层）"节），Story 直接引用 GDD + control-manifest 条目，不阻塞实现。
>
> **2026-04-29 修订**：TR-board-010 已升级覆盖 — `signal board_changed(changed_cells: Array[Vector2i])` 类型化签名见 ADR-0001 line 91。

## Definition of Done

This epic is complete when:
- All stories are implemented, reviewed, and closed via `/story-done`
- All acceptance criteria from `design/gdd/board-state-management.md`（AC-01~AC-13）are verified
- All Logic stories have passing test files in `tests/unit/board-state/`
- `BoardState` 可通过 `initialize()` 接收依赖注入，无任何 Autoload 引用
- `CellState.CellColor` 枚举可通过 `CellState.CellColor.BLUE` 路径全局访问

## Stories

| # | Story | Type | Status | ADR / Source |
|---|-------|------|--------|-----|
| 001 | CellState 类型定义 | Logic | Ready | ADR-0001 |
| 002 | BoardState 初始化与尺寸接口 | Logic | Ready | ADR-0001 |
| 003 | 核心读写 API | Logic | Ready | GDD R3/R4 |
| 004 | 非法状态防护 | Logic | Ready | ADR-0001 |
| 005 | 越界防护 | Logic | Ready | GDD R3.1/EC4/EC5 |
| 006 | 行列满检测与占用格计数 | Logic | Ready | GDD R4 |
| 007 | clear_cells 批量清除 | Logic | Ready | GDD R4 |
| 008 | clone() 深拷贝 | Logic | Ready | ADR-0001 |
