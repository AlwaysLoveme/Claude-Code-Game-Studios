# Architecture Traceability Index

Last Updated: 2026-04-22  
Engine: Godot 4.6  
Source: /architecture-review 2026-04-22

---

## Coverage Summary

- Total requirements: 32
- Covered: 20 (62.5%)
- Partial: 4 (12.5%)
- Gaps: 8 (25.0%)

---

## Full Matrix

### #1 棋盘状态管理

| TR-ID | GDD | 系统 | 需求摘要 | ADR 覆盖 | 状态 |
|-------|-----|------|---------|---------|------|
| TR-board-001 | board-state-management.md | 棋盘状态管理 | BoardState 为 Resource，依赖注入，禁止 Autoload | ADR-0001 | ✅ |
| TR-board-002 | board-state-management.md | 棋盘状态管理 | CellState class_name，occupied + color 两字段 | ADR-0001 | ✅ |
| TR-board-003 | board-state-management.md | 棋盘状态管理 | CellColor 枚举定义在 CellState 类内部 | ADR-0001 | ✅ |
| TR-board-004 | board-state-management.md | 棋盘状态管理 | 扁平一维数组行优先存储；边界检查先于索引计算 | ADR-0001（部分） | ⚠️ |
| TR-board-005 | board-state-management.md | 棋盘状态管理 | GRID_WIDTH/HEIGHT 私有字段，只读访问 | ADR-0001 | ✅ |
| TR-board-006 | board-state-management.md | 棋盘状态管理 | get_cell/get_row/get_column 返回副本而非引用 | ADR-0001 | ✅ |
| TR-board-007 | board-state-management.md | 棋盘状态管理 | set_cell + clear_cells(Array[Vector2i]) 写入 API | ADR-0001 | ✅ |
| TR-board-008 | board-state-management.md | 棋盘状态管理 | get_occupied_count() O(n) 全量扫描，无缓存 | ADR-0001 | ✅ |
| TR-board-009 | board-state-management.md | 棋盘状态管理 | clone() 深拷贝，禁止 duplicate() | ADR-0001 | ✅ |
| TR-board-010 | board-state-management.md | 棋盘状态管理 | board_changed 信号在任何格写入后发射 | ADR-0001 | ✅ |
| TR-board-011 | board-state-management.md | 棋盘状态管理 | 默认 8×8，可配置 6-10/6-12 | ADR-0001（部分） | ⚠️ |

### #6 方块放置与消除

| TR-ID | GDD | 系统 | 需求摘要 | ADR 覆盖 | 状态 |
|-------|-----|------|---------|---------|------|
| TR-place-001 | block-placement-elimination.md | 方块放置与消除 | screen_to_grid → Vector2i，越界返 (-1,-1) | ADR-0004 | ✅ |
| TR-place-002 | block-placement-elimination.md | 方块放置与消除 | 仅追踪第一个 finger_id，忽略第二根手指 | ADR-0004 | ✅ |
| TR-place-003 | block-placement-elimination.md | 方块放置与消除 | 锚点格语义：手指位置直接映射棋盘格 | ADR-0004 | ✅ |
| TR-place-004 | block-placement-elimination.md | 方块放置与消除 | 3 Slot 候选区管理（Empty/non-Empty + 刷新触发） | — | ❌ GAP |
| TR-place-005 | block-placement-elimination.md | 方块放置与消除 | 放置合法性验证（边界内 AND occupied=false） | ADR-0001（部分） | ⚠️ |
| TR-place-006 | block-placement-elimination.md | 方块放置与消除 | 放置后同帧检测全行列；ClearRows/ClearCols 并行结算，去重 | — | ❌ GAP |
| TR-place-007 | block-placement-elimination.md | 方块放置与消除 | 消除资源产出按颜色统计 F1 | — | ❌ GAP |
| TR-place-008 | block-placement-elimination.md | 方块放置与消除 | combo_count = |ClearRows| + |ClearCols|（F2） | — | ❌ GAP |
| TR-place-009 | block-placement-elimination.md | 方块放置与消除 | 软失败检测 ≤1800 次读取；SOFT_FAIL_CHECK_DELAY=0.30s | — | ❌ GAP |
| TR-place-010 | block-placement-elimination.md | 方块放置与消除 | 7 态状态机（IDLE/DRAGGING/PLACING/CLEARING/REFRESHING/CHECKING_FAIL/GAME_OVER） | — | ❌ GAP |
| TR-place-011 | block-placement-elimination.md | 方块放置与消除 | CLEARING_ANIM_DURATION=0.25s 异步动画不阻塞逻辑 | — | ❌ GAP |
| TR-place-012 | block-placement-elimination.md | 方块放置与消除 | GAME_OVER 状态冻结全部输入，直到 reset 指令 | ADR-0004 | ✅ |
| TR-place-013 | block-placement-elimination.md | 方块放置与消除 | elimination_occurred 信号结构（cleared_cells + combo_count） | ADR-0002 | ✅ |
| TR-place-014 | block-placement-elimination.md | 方块放置与消除 | cells_cleared 信号 → 消除反馈 | ADR-0002 | ✅ |
| TR-place-015 | block-placement-elimination.md | 方块放置与消除 | block_placed 信号：position + color | ADR-0002 | ✅ |
| TR-place-016 | block-placement-elimination.md | 方块放置与消除 | 三个 GAME_OVER 信号（soft_fail / animation / screen） | ADR-0002 | ✅ |
| TR-place-017 | block-placement-elimination.md | 方块放置与消除 | 滑出安全区外 CANCEL_EDGE_MARGIN dp 触发取消 | ADR-0004 | ✅ |
| TR-place-018 | block-placement-elimination.md | 方块放置与消除 | MVP 颜色池 BLUE/RED（各 0.5）；GOLD Vertical Slice | — | ❌ GAP |
| TR-place-019 | block-placement-elimination.md | 方块放置与消除 | 拖拽幽灵 α 值：合法 0.9，非法红叠加 0.35 | ADR-0003 | ✅ |
| TR-place-020 | block-placement-elimination.md | 方块放置与消除 | 棋盘边框拖拽时发光（α=0.4） | ADR-0003 | ✅ |
| TR-place-021 | block-placement-elimination.md | 方块放置与消除 | 不持有下游引用，所有通信通过信号 | ADR-0002 | ✅ |

---

## Known Gaps（优先级排序）

| TR-ID | 描述 | 建议 ADR | 创建时机 |
|-------|------|---------|---------|
| TR-place-009/010/011 | 7 态状态机 + 异步动画 + 软失败延迟 | Non-Blocking Animation Architecture | BlockPlacementController 编码前（P1） |
| TR-place-018 | MVP 颜色池 + 权重接口 | Shape Library & Color Weight Architecture | ShapeLibrary 编码前（P1） |
| TR-place-006/007/008 | 消除检测 + F1/F2 公式 + 去重算法 | Resource Generation Formula & Elimination Logic | #9/#10 GDD 设计后（P2） |
| TR-place-004 | 3 Slot 候选区状态管理 | Candidate Area Architecture | #7 GDD 设计后（P2） |

---

## Superseded Requirements

无（本次为首次架构评审，无已废弃需求）。
