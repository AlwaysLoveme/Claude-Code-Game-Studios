# Epic: 方块放置与消除

> **Layer**: Core
> **GDD**: design/gdd/block-placement-elimination.md（**Approved**，2026-04-22 第 4 次评审 + 2026-04-29 候选区主修订引发的 Step 2 同步）
> **Architecture Module**: BlockPlacementController (Node2D) + 7 态状态机
> **Status**: ⚠️ Partial Ready — 21 条 TR-place 中 20 ✅ + 1 ❌（TR-place-007 待 ADR-0010）+ TR-place-004 superseded
> **Stories**: Not yet created — run `/create-stories block-placement-elimination`
> **Manifest Version**: 2026-04-29
> **Engine Risk**: MEDIUM（依赖 ADR-0004 HIGH 输入路径 + ADR-0005 await 模式 SceneTreeTimer 在场景销毁边界 LOW 风险）

## Overview

实现《云海航路》核心 30 秒游戏循环的执行器：`BlockPlacementController extends Node2D`，承载 7 态状态机（IDLE / DRAGGING / PLACING / CLEARING / AWAITING_CANDIDATE_REFRESH / CHECKING_FAIL / GAME_OVER），处理玩家放置流程（写入棋盘 → consume 候选区 → 同帧消除检测 → emit board_cleared 触发候选区 R4 → 软失败检测 → IDLE/GAME_OVER）。本系统是游戏唯一的直接输入界面与下游所有反馈系统（#9 资源 / #16 反馈 / #11 配额 / #15 HUD）的事件源。

R3.4 执行顺序契约（与 #7 候选区跨 GDD 同步）：(a)写入棋盘 → (b)`candidate_area.consume(slot_index)` → (c)消除检测 + emit cells_cleared/elimination_occurred → (d)若 occupied_count==0 emit `board_cleared` → (e) CLEARING await + AWAITING_CANDIDATE_REFRESH 等待回执 → (f) CHECKING_FAIL。

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|-----------------|-------------|
| ADR-0001: BoardState as Resource | 通过 initialize() 接收 board_state；调用 set_cell / clear_cells / get_occupied_count | LOW |
| ADR-0002: Signal Orchestration | 7 信号通过 GameScene._wire_signals() 编排；Signal Emission Ordering Contracts（slot_consumed 早于 board_cleared，block_placed 早于 cells_cleared）| LOW |
| ADR-0003: Rendering Backend (Compatibility) | 拖拽幽灵 / 棋盘边框发光通过 Compatibility 渲染器 shader 实现 | MEDIUM（Glow 4.6 变更 + Texture 类型 4.4 变更）|
| ADR-0004: Touch Input Architecture | 监听 InputHandler 4 信号；GAME_OVER 输入冻结由本系统状态守卫实现 | HIGH（依赖路径，本系统无感知）|
| ADR-0005: Non-Blocking Animation（含 2026-04-29 in-place revision）| 7 态状态机（含 AWAITING_CANDIDATE_REFRESH）+ await + R3.4 执行顺序硬序 + 候选区集成 | LOW |
| ADR-0006: Shape Library & Color Weight | BlockPlacementController 不直接调 ShapeLibrary（候选区 #7 拥有形状池）；本系统消费 ShapeData 通过候选区 | LOW |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| TR-place-001 | screen_to_grid → Vector2i 越界返(-1,-1) | ADR-0004 ✅（依赖 InputHandler）|
| TR-place-002 | 仅追踪第一根手指 | ADR-0004 ✅（依赖 InputHandler）|
| TR-place-003 | 锚点格语义 | ADR-0004 ✅ |
| TR-place-004 | 3 Slot 候选区管理 | 🔁 SUPERSEDED-BY TR-candidate-001（候选区职责迁至 #7）|
| TR-place-005 | 放置合法性验证（边界 + occupied=false）| ADR-0001（部分）⚠️ — Story 直接引用 GDD R3.2 + control-manifest |
| TR-place-006 | 同帧检测全行列 + 行列并行结算 + 交叉去重 | ADR-0005（部分）⚠️ — 去重算法隐式，可在 #9 ADR-0010 完整化 |
| TR-place-007 | 资源产出 F1 公式（fuel/gear/ore yield）| ❌ 待 **ADR-0010 Resource Generation Formula**（属 #9 范畴）|
| TR-place-008 | combo_count = ClearRows + ClearCols（F2）| ADR-0005 ✅ |
| TR-place-009 | 软失败检测 ≤1800 次读取 + 0.30s 延迟 | ADR-0005 ✅ |
| TR-place-010 | 7 态状态机（AWAITING_CANDIDATE_REFRESH 改名后）| ADR-0005 ✅（含 2026-04-29 修订）|
| TR-place-011 | CLEARING_ANIM_DURATION=0.25s 异步动画 | ADR-0005 ✅ |
| TR-place-012 | GAME_OVER 输入冻结 | ADR-0004 ✅ |
| TR-place-013 | elimination_occurred 信号（cleared_cells + combo_count）| ADR-0002 ✅ |
| TR-place-014 | cells_cleared 信号 → 消除反馈 | ADR-0002 ✅ |
| TR-place-015 | block_placed 信号（position + color）| ADR-0002 ✅ |
| TR-place-016 | 三个 GAME_OVER 信号 | ADR-0002 ✅ |
| TR-place-017 | 安全区外取消 | ADR-0004 ✅（依赖 InputHandler）|
| TR-place-018 | MVP 颜色池 BLUE/RED；GOLD VS | ADR-0006 ✅（依赖候选区）|
| TR-place-019 | 拖拽幽灵 α=0.9（合法）/ 0.35（非法红叠加）| ADR-0003 ✅ |
| TR-place-020 | 棋盘边框发光 α=0.4 | ADR-0003 ✅ |
| TR-place-021 | 不持有下游引用（candidate_area 是依赖注入例外）| ADR-0002 ✅ |
| TR-place-022 | board_cleared 信号源（非 #1 BoardState）| ADR-0002 + ADR-0005 ✅（2026-04-29 新增）|
| TR-place-023 | R3.4 执行顺序硬序 (a)→(b)→(c)→(d) | ADR-0005 ✅（2026-04-29 新增）|

**总计**：23 条 TR-place — 20 ✅ + 2 ⚠️（TR-place-005/006）+ 1 ❌（TR-place-007 待 ADR-0010）+ 1 🔁 superseded（TR-place-004）。

## Definition of Done

This epic is complete when:
- **前置**：ADR-0010 Resource Generation Formula Accepted（覆盖 TR-place-007）
- All stories are implemented, reviewed, and closed via `/story-done`
- All acceptance criteria from `design/gdd/block-placement-elimination.md` (AC1~AC16，含 2026-04-29 新增 AC14/15/16) are verified
- All Logic stories have passing test files in `tests/unit/block-placement-elimination/`
- 7 态状态机：13 条状态转换全部覆盖测试用例（合法触发 + 状态守卫拒绝非法触发）
- R3.4 执行顺序契约：signal_watcher 验证 slot_consumed 早于 board_cleared 同帧 emit；block_placed 早于 cells_cleared
- AWAITING_CANDIDATE_REFRESH 状态：emit board_cleared 后状态机正确等待 candidate_area_refreshed 回执，未提前进入 CHECKING_FAIL
- await 安全：CLEARING / SOFT_FAIL_CHECK_DELAY 期间销毁场景节点不触发悬空 await 错误
- 真机验证：拖拽幽灵 + 棋盘边框发光在 Compatibility 渲染器下视觉正确（screenshot evidence）

## Cross-Epic Dependencies

| 上游 Epic | 依赖内容 | 状态 |
|----------|---------|------|
| board-state-management | BoardState 接口 + clone() | Ready（8 stories）|
| input-handler | 4 触控信号（drag_start/move/end/interrupted）+ screen_to_grid | Ready |
| shape-library | ShapeData 数据结构（通过候选区中转）| Ready |
| candidate-area | candidate_area.consume() / candidate_area_refreshed 信号 | Ready |

## Next Step

1. **优先**：Run `/architecture-decision Resource Generation Formula` — 锁定 ADR-0010（覆盖 TR-place-007 + 完整化 TR-place-006 行列去重算法）
2. After ADR-0010 Accepted: Run `/create-stories block-placement-elimination`
3. 也可先创建 stories 并标记 TR-place-007 为 Blocked，待 ADR-0010 后解锁
