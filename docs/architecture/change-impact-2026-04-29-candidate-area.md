# Change Impact Report — 候选区 GDD（#7）

| Field | Value |
|-------|-------|
| **Source GDD** | design/gdd/candidate-area.md |
| **Trigger** | /design-review 第 3 次评审 — MAJOR REVISION NEEDED（13 Blocking + 8 Recommended）|
| **Date** | 2026-04-29 |
| **Review Mode** | lean（Phase 6b technical-director gate skipped）|
| **ADRs Scanned** | 6（ADR-0001 ~ ADR-0006）|
| **Verdict** | COMPLETE — 报告已生成；ADR 修订延后至候选区 GDD 主修订会话中执行 |

---

## Change Summary

候选区 GDD（git HEAD 即 committed 版本，2026-04-28）已声明的下列规约**与 Approved 上游 GDD/ADR 存在已存在但未传播的冲突**——本次第 3 次评审才识别：

1. **board_cleared 信号源**：候选区 GDD F2 直接 `board_state.board_cleared.connect(...)`，要求 BoardState 发射此信号；与 ADR-0001 Key Interfaces（仅 `board_changed`）+ #1 GDD R3.5（"本系统不发射信号、不产生游戏事件、不持有逻辑状态"）+ ADR-0001 纯数据层定位**直接冲突**。
2. **同帧信号顺序**：候选区 R3 step 3 隐式假设 BlockPlacementController 先 emit `slot_consumed` 后 emit `board_cleared`；ADR-0002 `_wire_signals()` 无候选区连线、无同帧信号顺序契约。
3. **逐槽补位 vs 全空刷新**：候选区 R3 逐槽补位（每消耗 1 槽 `get_shapes(1)`）vs #6 GDD R2.4 "3 槽全空才刷新"；ADR-0006 traceability 表 line 249 仍引用 #6 R2.4 描述"刷新时 get_shapes(3)"。

**注**：git diff 与 HEAD 唯一物理差异是状态行（NEEDS REVISION 更新），上述冲突在 committed 版本就已存在，本次评审才识别。

---

## ADR Impact Analysis

### Not Affected（Still Valid — 4 项）

#### ADR-0003: Rendering Backend
不涉及候选区。**Action**: Keep as-is.

#### ADR-0004: Touch Input Architecture
多处引用候选区（lines 33/49/94/114-115/161/164-165），均针对 1.3× 缩放与 Slot 节点 `mouse_filter`。候选区 GDD UI Requirements 设置 `MOUSE_FILTER_IGNORE` 与 ADR-0004 line 164-165 一致。**Action**: Keep as-is.

#### ADR-0005: Non-Blocking Animation
候选区 R4 step 1 "终止当前正在播放的补位动画" 与 ADR-0005 Tween-based kill 模式兼容。补位/淡入 ≤ 0.15s 不阻塞逻辑帧符合 ADR-0005 决策。**Action**: Keep as-is.

#### ADR-0001: BoardState as Resource（信号架构定位）
ADR-0001 的核心决策（Resource + 依赖注入 + 纯数据层）**应予保护**——候选区 GDD 单方面要求 BoardState 添加 `board_cleared` 信号违反此 ADR，应反向修订候选区 GDD 而非 ADR-0001。**Action**: Keep as-is. 候选区 GDD 必须改 board_cleared 信号源为 #6 BlockPlacementController。

---

### Needs Review（2 项）

#### ⚠️ ADR-0002: Signal Orchestration Pattern

**ADR 假设**（line 96-104）：
```gdscript
func _wire_signals() -> void:
    # Core → Feature
    block_ctrl.elimination_occurred.connect(resource_gen.on_elimination)
    block_ctrl.cells_cleared.connect(elimination_feedback.on_cells_cleared)
    block_ctrl.block_placed.connect(elimination_feedback.on_block_placed)
    block_ctrl.soft_fail_triggered.connect(fill_rate_monitor.on_soft_fail)
    block_ctrl.game_over_animation_requested.connect(...)
    block_ctrl.game_over_screen_requested.connect(game_hud.on_game_over)
```
@onready 列表无 candidate_area；无同帧信号顺序契约。

**候选区 GDD 现在要求**：
- `block_ctrl.board_cleared.connect(candidate_area.on_board_cleared)`（新增）
- `candidate_area.slot_consumed.connect(block_ctrl.on_slot_consumed)`（新增）
- `candidate_area.candidate_area_refreshed.connect(...)`（新增，可能下游为 HUD/BlockCtrl）
- 同帧顺序：BlockPlacementController 必须保证 `slot_consumed` emit 早于 `board_cleared`

**评估**：ADR-0002 的"GameScene 集中编排"模式仍成立，但 _wire_signals 示例不完整且缺少 emission ordering contracts。

**Recommended Action**: **Update in place（minor revision）** — 在候选区主修订会话中：
1. _wire_signals 示例追加 4-5 行候选区相关连线
2. 新增 "Signal Emission Ordering Contracts" 子节明确同帧顺序：
   - `slot_consumed` 必须先于 `board_cleared`（候选区 R3 step 3 依赖）
   - `block_placed` 必须先于 `cells_cleared`（如已存在则保留）
3. @onready 列表追加 `candidate_area: CandidateArea`

---

#### ⚠️ ADR-0006: Shape Library & Color Weight

**ADR 假设**（line 249 Traceability）：
| GDD | TR-ID | Description |
|-----|-------|-------------|
| block-placement-elimination.md | TR-place-004（部分）| 候选区 3 Slot 刷新时调用 get_shapes(3) | get_shapes(count) 接口签名与 #6 GDD R2.4 完全匹配 |

**候选区 GDD 现在要求**：
- 逐槽补位（R3）：每次 `get_shapes(count=1, fill_rate=...)`
- 清场全量刷新（R4）：`get_shapes(count=3, fill_rate=current_fill_rate)`
- `fill_rate` 必传（ADR-0006 已扩展支持）

**评估**：ADR-0006 接口本身支持任意 count，核心决策不变；仅 traceability 描述脱节。

**Recommended Action**: **Update in place** —
1. 修改 line 249 描述：`"逐槽补位调用 get_shapes(1, fill_rate)（#7 R3）+ 清场全量刷新调用 get_shapes(3, fill_rate)（#7 R4）"`
2. 追加 traceability 行引用 candidate-area.md TR-candidate-NNN（如 TR ID 已分配）
3. 移除对 #6 R2.4 的引用（待 #6 修订对齐 #7 R3 后改为引用 #7）

---

## Cross-Document Action Plan（按修订顺序）

修订必须按以下顺序进行，避免下游引用悬空：

### Step 1 — 候选区 GDD（#7）主修订
处理第 3 次评审的 13 Blocking + 8 Recommended。关键架构修订：
- **board_cleared 信号源统一为 BlockPlacementController**（4 处描述对齐：R3 step 3、R4、Dependencies、F2 代码示例）
- F3 公式与 R3 实现对齐（删除装饰公式或实装多槽刷新）
- R4 step 3 `current_fill_rate` 显式定义为"调用时刻 `_get_fill_rate()` 返回值"
- R7 空池路径下状态机退出条件补充
- Pillar 归属修订为 Pillar 1+3
- 形状幽灵视觉规格（在 #6 或本 GDD 补全）
- AC 重构（5 处弱化 + 5 处缺失）

### Step 2 — #6 block-placement-elimination.md 同步修订
- R6.4 信号扩展表追加 `board_cleared` 信号定义（在棋盘清空时由本系统发射）
- R3.4 执行顺序追加约束："候选区相关信号 `slot_consumed` 必须先于 `board_cleared` 在同一帧 emit"
- R2.4/R5 刷新策略改为引用 #7 R3 逐槽补位（替换原"3 槽全空才刷新"的描述）
- 下游输出表追加 `board_cleared`：接收方 = #7 候选区

### Step 3 — #1 board-state-management.md 反向声明
- Interactions 表或 Open Questions 追加注释："`board_cleared` 信号不由 BoardState 发射，由 BlockPlacementController（#6）发射；本系统只提供 `board_changed` 数据变更通知，符合 R3.5 纯数据层职责"

### Step 4 — ADR-0002 修订
- _wire_signals 追加候选区连线
- 新增 Signal Emission Ordering Contracts 子节

### Step 5 — ADR-0006 修订
- Traceability line 249 描述更新

### Step 6 — /architecture-review 验证
所有上述修订完成后，运行 /architecture-review 验证 traceability 矩阵仍然 coherent。

---

## Resolution Decisions（用户裁决）

| ADR | 决策 | 触发时机 |
|-----|------|---------|
| ADR-0001 | Keep as-is（不动） | — |
| ADR-0002 | Update in place（候选区主修订会话中） | Step 4 |
| ADR-0003 | Keep as-is | — |
| ADR-0004 | Keep as-is | — |
| ADR-0005 | Keep as-is | — |
| ADR-0006 | Update in place（候选区主修订会话中） | Step 5 |

**用户裁决**（2026-04-29）：现在不预标记 ADR Needs Review；待候选区主修订会话中统一更新，避免预标记后发现需要调整。

---

## Follow-Up

1. **下一步**：/clear → 新会话运行候选区 GDD 主修订（处理第 3 次评审 13 Blocking + 8 Recommended）
2. **修订过程中参考**：本报告 + design/gdd/reviews/candidate-area-review-log.md（2026-04-29 条目）
3. **修订完成后**：在同一会话或新会话执行 Step 4-5 的 ADR 修订
4. **最终验证**：所有修订完成后运行 /architecture-review

---

## Verdict

**COMPLETE** — 影响报告已生成。无需新 ADR；推荐方案下 ADR-0001 保持不变。2 个 ADR（0002/0006）需在候选区主修订会话中做 minor in-place revision。
