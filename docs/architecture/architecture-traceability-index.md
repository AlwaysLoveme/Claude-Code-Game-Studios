# Architecture Traceability Index

Last Updated: 2026-04-29（BLOCKING 修复 + ADR-0007/0008 创建后 mini-rerun）
Engine: Godot 4.6
Source: /architecture-review 2026-04-22 + /propagate-design-change 2026-04-29 + /architecture-review 2026-04-29 + BLOCKING-1/2/3 修复 + ADR-0007/0008 创建

---

## Superseded / Pending Requirements

| Date | GDD | Issue | ADRs Affected | Resolution |
|------|-----|-------|---------------|------------|
| 2026-04-29 | candidate-area.md (#7) | board_cleared 信号源在本 GDD 内 4 处描述不一致 | ADR-0001（Keep）/ ADR-0002（Update ✅） | ✅ Resolved |
| 2026-04-29 | candidate-area.md (#7) | R3 逐槽补位 vs #6 R2.4 全空刷新 | ADR-0006（Update Traceability ✅） | ✅ Resolved |
| 2026-04-29 | candidate-area.md (#7) | slot_consumed/board_cleared 同帧顺序无契约 | ADR-0002（Add Signal Emission Ordering Contracts ✅） | ✅ Resolved |
| 2026-04-29 | block-placement-elimination.md (#6) | 状态机 REFRESHING → AWAITING_CANDIDATE_REFRESH | ADR-0005 in-place revision ✅ | ✅ Resolved（BLOCKING-2）|
| 2026-04-29 | block-placement-elimination.md (#6) | R3.4 执行顺序追加 candidate_area.consume() + board_cleared emit | ADR-0005 in-place revision ✅ | ✅ Resolved（BLOCKING-3）|
| 2026-04-29 | candidate-area.md (#7) | get_shapes(count, fill_rate) 接口签名 | ADR-0006 Decision in-place revision ✅ | ✅ Resolved（BLOCKING-1）|
| 2026-04-22 | block-placement-elimination.md (#6) | TR-place-004 候选区职责已迁移至 #7 GDD | — | ✅ SUPERSEDED-BY TR-candidate-001（v3 已注册）|

**所有 BLOCKING 全部 ✅ Resolved。**

---

## Coverage Summary（旧 32 项基线 — BLOCKING 修复后）

- Total requirements: 32（含 1 项 superseded）
- ✅ Covered: **28** (87.5%) — 上次 27
- ⚠️ Partial: 3 (9.4%)
- ❌ Gaps: 1 (3.1%) — 仅 TR-place-007（属 #9 范畴）
- 🔁 Superseded: 1 — TR-place-004

**进展**：BLOCKING-2 修复后 TR-place-010 由 ⚠️ → ✅；新增 TR-place-022/023 已 ✅；旧基线覆盖率从 84.4% 升至 87.5%。

---

## Coverage Summary（含新增 5 系统 TR — 总览）

| 系统 | TR 数量 | ✅ Covered | ⚠️ Partial | ❌ Gap | 主要 ADR |
|------|--------|-----------|------------|--------|---------|
| #1 board | 11 | 9 | 2 | 0 | ADR-0001 |
| #6 place | 23 | 18 | 2 | 1 (TR-007) | ADR-0001/0002/0003/0004/0005/0006 |
| #2 shape | 10 | 10 | 0 | 0 | ADR-0006（含 fill_rate 修订）|
| #3 color | 10 | 10 | 0 | 0 | **ADR-0008（新创建）** |
| #4 level | 12 | 0 | 0 | 12 | ❌ 待 ADR-0009 |
| #5 input | 12 | 12 | 0 | 0 | ADR-0004 |
| #7 candidate | 15 | 15 | 0 | 0 | **ADR-0007（新创建）** |
| **总计** | **93** | **74** | **4** | **13** | — |

- 总覆盖率：**74/93 = 79.6%**（vs 上次 32 项基线 64% → 现在 93 项基线 79.6%）
- 主要剩余缺口：#4 level-config-data 12 条 TR 需要 ADR-0009 Level Config Loading & Lifecycle（P2）

---

## Full Matrix

### #1 棋盘状态管理（11 条）

| TR-ID | 需求摘要 | ADR | 状态 |
|-------|---------|-----|------|
| TR-board-001 | BoardState 为 Resource 依赖注入 | ADR-0001 | ✅ |
| TR-board-002 | CellState class_name | ADR-0001 | ✅ |
| TR-board-003 | CellColor 枚举定义在 CellState 内 | ADR-0001 | ✅ |
| TR-board-004 | 扁平一维数组行优先 | ADR-0001 | ⚠️ |
| TR-board-005 | GRID_W/H 私有字段 | ADR-0001 | ✅ |
| TR-board-006 | get_* 返回副本 | ADR-0001 | ✅ |
| TR-board-007 | set_cell + clear_cells | ADR-0001 | ✅ |
| TR-board-008 | get_occupied_count O(n) | ADR-0001 | ✅ |
| TR-board-009 | clone() 禁止 duplicate | ADR-0001 | ✅ |
| TR-board-010 | board_changed 类型化信号 | ADR-0001 | ✅ |
| TR-board-011 | 默认 8×8 可配置 | ADR-0001 | ⚠️ |

### #6 方块放置与消除（23 条）

| TR-ID | 需求摘要 | ADR | 状态 |
|-------|---------|-----|------|
| TR-place-001 | screen_to_grid 越界返(-1,-1) | ADR-0004 | ✅ |
| TR-place-002 | 仅追踪第一个 finger_id | ADR-0004 | ✅ |
| TR-place-003 | 锚点格语义 | ADR-0004 | ✅ |
| TR-place-004 | 3 Slot 候选区管理 | — | 🔁 SUPERSEDED-BY TR-candidate-001 |
| TR-place-005 | 放置合法性验证 | ADR-0001（部分）| ⚠️ |
| TR-place-006 | 放置后同帧检测 | ADR-0005（去重隐式）| ⚠️ |
| TR-place-007 | F1 资源产出公式 | — | ❌（属 #9）|
| TR-place-008 | combo_count 公式 | ADR-0005 | ✅ |
| TR-place-009 | 软失败检测 + 0.30s 延迟 | ADR-0005 | ✅ |
| TR-place-010 | 状态机（含 AWAITING_CANDIDATE_REFRESH）| ADR-0005（已修订）| ✅ |
| TR-place-011 | CLEARING_ANIM_DURATION=0.25s | ADR-0005 | ✅ |
| TR-place-012 | GAME_OVER 输入冻结 | ADR-0004 | ✅ |
| TR-place-013 | elimination_occurred 信号 | ADR-0002 | ✅ |
| TR-place-014 | cells_cleared 信号 | ADR-0002 | ✅ |
| TR-place-015 | block_placed 信号 | ADR-0002 | ✅ |
| TR-place-016 | GAME_OVER 三信号 | ADR-0002 | ✅ |
| TR-place-017 | CANCEL_EDGE_MARGIN | ADR-0004 | ✅ |
| TR-place-018 | MVP 颜色池 BLUE/RED | ADR-0006 | ✅ |
| TR-place-019 | 拖拽幽灵 α 值 | ADR-0003 | ✅ |
| TR-place-020 | 棋盘边框发光 | ADR-0003 | ✅ |
| TR-place-021 | 不持有下游引用 | ADR-0002 | ✅ |
| TR-place-022 | board_cleared 信号源 | ADR-0002 + ADR-0005（已修订）| ✅ |
| TR-place-023 | R3.4 执行顺序契约 | ADR-0005（已修订）| ✅ |

### #2 方块形状库（10 条 — ADR-0006 全覆盖）

| TR-ID | 需求摘要 | ADR | 状态 |
|-------|---------|-----|------|
| TR-shape-001~010 | 详见 tr-registry.yaml | ADR-0006（含 fill_rate + smoothstep 修订） | 全部 ✅ |

### #3 颜色/资源类型定义（10 条 — ADR-0008 全覆盖）

| TR-ID | 需求摘要 | ADR | 状态 |
|-------|---------|-----|------|
| TR-color-001~010 | 详见 tr-registry.yaml | **ADR-0008（新创建）** | 全部 ✅ |

### #4 关卡配置数据（12 条 — 待 ADR-0009）

| TR-ID | 需求摘要 | ADR | 状态 |
|-------|---------|-----|------|
| TR-level-001~012 | 详见 tr-registry.yaml | ❌ 无 ADR | 全部 ❌ |

### #5 输入处理系统（12 条 — ADR-0004 全覆盖）

| TR-ID | 需求摘要 | ADR | 状态 |
|-------|---------|-----|------|
| TR-input-001~012 | 详见 tr-registry.yaml | ADR-0004 | 全部 ✅ |

### #7 方块候选区（15 条 — ADR-0007 全覆盖）

| TR-ID | 需求摘要 | ADR | 状态 |
|-------|---------|-----|------|
| TR-candidate-001~015 | 详见 tr-registry.yaml | **ADR-0007（新创建）** | 全部 ✅ |

---

## ADR 依赖拓扑顺序（含 ADR-0007/0008）

```
Foundation（无依赖）：
  1. ADR-0001: BoardState as Resource
  2. ADR-0003: Rendering Backend

依赖 Foundation：
  3. ADR-0002: Signal Orchestration（依赖 ADR-0001）
  4. ADR-0004: Touch Input Architecture（依赖 ADR-0002）
  5. ADR-0006: Shape Library & Color Weight（依赖 ADR-0001 + ADR-0002）
  6. ADR-0008: RefCounted Service Pattern（依赖 ADR-0001 类比模式）

依赖 Core ADR：
  7. ADR-0005: Non-Blocking Animation（依赖 ADR-0001 + ADR-0002 + ADR-0006）
  8. ADR-0007: Candidate Area Architecture（依赖 ADR-0001 + ADR-0002 + ADR-0005 + ADR-0006）
```

所有 8 个 ADR 均 Accepted；无循环依赖；无 Proposed 未解决依赖。✅

---

## Known Gaps（优先级排序）

| Gap | 描述 | 建议 ADR | 创建时机 |
|-------|------|---------|---------|
| #4 关卡配置 12 TR 无 ADR | .tres 加载 / F1 验证 / Stage 注入时序 / clear_level_override 调用纪律 | **ADR-0009 Level Config Loading & Lifecycle** | LevelLoader 编码前（P2）|
| TR-place-007 | F1 资源产出公式（fuel/gear/ore yield）| **ADR-0010 Resource Generation Formula** | #9 颜色资源生成 GDD 设计后（P2）|
| TR-place-006（部分覆盖）| 行/列消除去重算法 | 可并入 ADR-0010 | 同 ADR-0010 |
| TR-place-005（部分覆盖）| 放置合法性验证逻辑 | 可由 ADR-0005 在 _execute_placement 前置验证步骤补充（实现期注释即可，无需新 ADR） | 实现期 |
| TR-board-004（部分覆盖）| 存储结构 | 实现期由代码注释引用 GDD R2.1 即可，无需独立 ADR | 实现期 |
| TR-board-011（部分覆盖）| 配置范围 | 可由 ADR-0009 LevelConfig 一并覆盖 | 同 ADR-0009 |

---

## History

| Date | Verdict | Coverage | Notes |
|------|---------|---------|-------|
| 2026-04-22 | ⚠️ CONCERNS | 20/4/8（旧 32 基线 62.5%）| 首次 architecture review |
| 2026-04-29（rev 1）| ⚠️ CONCERNS | 27/3/2（旧 32 基线 84.4%）| 候选区 #7 APPROVED 后全局重审；3 BLOCKING 发现 |
| 2026-04-29（rev 2）| ⚠️ CONCERNS（缩小到 #4 单系统）| 74/4/13（93 总 79.6%）| BLOCKING 全部修复 + ADR-0007/0008 创建；剩余缺口仅 #4 + TR-place-007 |
