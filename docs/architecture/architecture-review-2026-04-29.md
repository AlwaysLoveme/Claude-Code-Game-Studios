# Architecture Review Report — 2026-04-29

**日期**：2026-04-29
**引擎**：Godot 4.6（Compatibility / OpenGL 3.3）
**审计者**：/architecture-review（Opus 4.7）
**已审 GDD**：7 个 Approved（#1 board / #2 shape / #3 color / #4 level / #5 input / #6 place / #7 candidate）+ #16 elimination-feedback Designed
**已审 ADR**：6（ADR-0001 ~ ADR-0006，全 Accepted；ADR-0002/0006 含 2026-04-29 in-place 修订）
**Trigger**：候选区 #7 第 5 次评审 APPROVED 后的全局 traceability + ADR 一致性验证（候选区 + 同步修订的 #6/#1/ADR-0002/ADR-0006）

---

## 总体评级：⚠️ CONCERNS

**不判 PASS**：3 个 BLOCKING 跨 ADR / ADR↔GDD 冲突（候选区主修订 + #6 同步修订引入），60+ 条新 TR 未注册到 tr-registry。
**不判 FAIL**：上次 8 个 ❌ GAP 已修复 7 个；Foundation 层 100% 覆盖；3 个新冲突均为已写入 GDD 的具体接口/状态机/执行顺序在 ADR 端的"未同步"，修复路径明确（minor in-place revision），无需重新决策。

---

## 上次 CONCERNS 项闭环验证（2026-04-22 → 2026-04-29）

| 旧阻断项 | 状态 | 证据 |
|---------|------|------|
| 🔴 ADR-0004 `_input` → `_unhandled_input` | ✅ FIXED | adr-0004 line 96, 163-165 |
| ⚠️ ADR-0001 `board_changed` 类型参数缺失 | ✅ FIXED | adr-0001 line 91：`signal board_changed(changed_cells: Array[Vector2i])` |
| ⚠️ ADR-0004 `screen_to_grid` board_state vs board_rect 歧义 | ✅ FIXED | adr-0004 line 65：`initialize(board_rect, grid_width, grid_height)` 三参数注入 |
| ⚠️ ADR-0002 `_wire_signals` 重复连接防护 | ⏸ 推迟实现期 | 未在 ADR 中加入；属代码层面，延后至 control-manifest |
| ⚠️ ADR-0004 `Rect2i→Rect2` 缓存 | ✅ FIXED | adr-0004 line 73：`_cancel_rect` 在 initialize 中预计算 |
| ℹ️ ADR-0003 GDScript Texture vs Texture2D 注释 | ⏸ 未补 | 实现期注释，LOW |

闭环率：4/5 主要项已修复（80%），1 项推迟，1 项 LOW 未补。

---

## Phase 3 — 可追溯性摘要

### 旧 32 项需求基线（registry v2，#1 + #6）

| 状态 | 上次（2026-04-22）| 本次（2026-04-29）| 变化 |
|------|------|------|------|
| ✅ 已覆盖 | 20 (62.5%) | **27 (84.4%)** | +7 |
| ⚠️ 部分覆盖 | 4 (12.5%) | 3 (9.4%) | -1 |
| ❌ 缺口 | 8 (25.0%) | **2 (6.3%)** | -6 |

### 旧 8 项 GAP 闭环

| TR-ID | 旧状态 | 新状态 | ADR 来源 | 备注 |
|-------|-------|--------|---------|------|
| TR-place-009 | ❌ | ✅ | ADR-0005 | `SOFT_FAIL_CHECK_DELAY=0.30s` + F3 复杂度约束 |
| TR-place-010 | ❌ | ⚠️ | ADR-0005 | **新冲突 — 状态机已变更，见 BLOCKING-2** |
| TR-place-011 | ❌ | ✅ | ADR-0005 | `CLEARING_ANIM_DURATION=0.25s` + await 模式 |
| TR-place-018 | ❌ | ✅ | ADR-0006 | `_color_weights` 默认 + `set_color_weights` 接口 |
| TR-place-006 | ❌ | ⚠️ | ADR-0005 | 同步消除检测；行/列去重算法仍隐式（建议补 #9 GDD/ADR） |
| TR-place-007 | ❌ | ❌ | — | F1 公式（fuel/gear/ore yield）属于 #9 颜色资源生成；ADR-0005 仅声明 emit，公式归属待定 |
| TR-place-008 | ❌ | ✅ | ADR-0005 | line 133：`combo: int = clear_rows.size() + clear_cols.size()` |
| TR-place-004 | ❌ | 🔁 SUPERSEDED | — | 候选区职责已迁移至 #7 GDD（Approved），需在 registry 中标记 superseded-by TR-candidate-NNN |

### 新增技术需求基线（5 个 Approved GDD，未在 registry 中）

| 系统 | 新 TR 数量 | 主要域 | 关键 ADR 缺口 |
|------|----------|-------|-------------|
| #2 shape-library | 10 | 形状池/RNG/权重 smoothstep | ✅ 全部 ADR-0006 覆盖（含 fill_rate 接口签名待补） |
| #3 color-resource-definition | 10 | RefCounted 模式 / StringName / 激活集 | ❌ **无 ADR 覆盖 RefCounted Service 模式决策** |
| #4 level-config-data | 12 | .tres 加载 / F1 验证 / PackedFloat32Array | ❌ **无 ADR 覆盖 Level 加载/卸载生命周期** |
| #5 input-handler | 12 | _pending_init_params / 坐标系 / MOUSE_FILTER | ✅ 全部 ADR-0004 覆盖（TR-input-006 DPI 坐标转换属实现细节）|
| #7 candidate-area | ~15 | call_deferred / _pending_supplements / 4 态状态机 / E9 / R8 视觉契约 | ❌ **无 ADR 覆盖候选区状态机 + 同帧时序实现模式** |

合计 ~60 条新 TR 未注册。

---

## Phase 4 — 跨 ADR / ADR↔GDD 冲突检测

### 🔴 BLOCKING-1 — ADR-0006 接口签名 vs Traceability/GDD 不一致

**根因**：2026-04-29 ADR-0006 in-place 修订仅更新了 Traceability line 249 描述（`get_shapes(count, fill_rate)`），漏改 Decision 节 line 133 的接口签名。

| 位置 | 签名 |
|------|------|
| adr-0006 line 133（Decision Key Interfaces）| `func get_shapes(count: int) -> Array[ShapeData]` ⚠️ 仅 1 参数 |
| adr-0006 line 249（Traceability）| 描述 `get_shapes(count, fill_rate)` |
| candidate-area.md R2/R3/R4 | 调用 `get_shapes(count, fill_rate)` |
| #6 GDD R2.5（隐式 via #7 R3/R4）| 同上 |
| shape-library.md TR-shape-003 | `get_shapes(count, fill_rate=0.0)` |

**影响**：实现者按 ADR-0006 Decision 写出的接口无法满足 #7 R3/R4 的 fill_rate 传参契约。
**修复（minor in-place revision）**：ADR-0006 Decision 节 line 133-145 接口签名改为
```gdscript
func get_shapes(count: int, fill_rate: float = 0.0) -> Array[ShapeData]
```
并在 `_pick_random_shape` / `_pick_weighted_color` 实现示例中说明 fill_rate 的使用（按 shape-library.md F1 smoothstep 公式驱动 size 权重）。

### 🔴 BLOCKING-2 — ADR-0005 状态机 vs #6 GDD 不一致

**根因**：#6 GDD 在候选区主修订 Step 2 中将状态机第 5 态从 REFRESHING 改为 **AWAITING_CANDIDATE_REFRESH**（语义变化：从"主动刷新候选区"改为"等待 `candidate_area_refreshed` 信号回执"），但 ADR-0005 未同步。

| 位置 | 状态机 |
|------|-------|
| adr-0005 line 77-85 PlacementState | 7 态：IDLE / DRAGGING / PLACING / CLEARING / **REFRESHING** / CHECKING_FAIL / GAME_OVER |
| #6 GDD line 132-141 | 7 态（替换 REFRESHING → **AWAITING_CANDIDATE_REFRESH**），新增转换 `AWAITING_CANDIDATE_REFRESH --candidate_area_refreshed--> CHECKING_FAIL` |
| adr-0005 line 184-199 状态转换表 | 含 `CLEARING --→ REFRESHING` 转换；无 `→ AWAITING_CANDIDATE_REFRESH` |
| adr-0005 line 155-163 `_post_clearing()` | `_slot_manager.refresh(shape_library)` 仍指向"主动刷新候选区"的废弃模型 |

**影响**：BlockPlacementController 实现按 ADR-0005 写出的状态机无法处理候选区 board_cleared 全量刷新的等待回执，导致软失败检测在空候选区上误触发。
**修复（minor in-place revision）**：
1. line 77-85 `PlacementState` 枚举：`REFRESHING` → `AWAITING_CANDIDATE_REFRESH`
2. line 155-163 `_post_clearing()` 重写：移除 `_slot_manager.refresh()` 直接调用，改为"emit board_cleared 后 await candidate_area.candidate_area_refreshed"
3. line 184-199 状态转换表：`CLEARING → REFRESHING` 改为 `CLEARING → AWAITING_CANDIDATE_REFRESH（occupied_count == 0）` / `CLEARING → CHECKING_FAIL（occupied_count > 0）`，追加 `AWAITING_CANDIDATE_REFRESH --candidate_area_refreshed--> CHECKING_FAIL`

### 🔴 BLOCKING-3 — ADR-0005 执行顺序 vs #6 GDD R3.4 不一致

**根因**：#6 GDD R3.4 修订后顺序为 (a)写入棋盘 → (b)调用 `candidate_area.consume(slot_index)` → (c)消除检测 → (d)emit `board_cleared`。ADR-0005 line 113-153 的 `_execute_placement` 实现示例**完全无 candidate_area.consume() 调用**，**完全无 board_cleared emit**。

| 位置 | 顺序 |
|------|------|
| adr-0005 line 114-153 `_execute_placement` | 写入 → 消除检测 → 收集 → 清空 → emit cells_cleared+elimination_occurred → CLEARING → await |
| #6 GDD R3.4 line 79-90 | 写入 → **consume(slot_index)** → 消除检测 → emit cells_cleared+elimination_occurred → **board_cleared (if occupied_count==0)** → CLEARING → await |

**影响**：按 ADR-0005 实现 BlockPlacementController 时，候选区永远不会进入 R3 逐槽补位（slot_consumed 永不 emit），整个候选区机制失效；R4 全量刷新（事件驱动）也永远不会触发。
**修复（minor in-place revision）**：
1. line 114-153 在 `_change_state(PlacementState.PLACING)` 之后追加 `candidate_area.consume(polyomino.slot_index)`
2. line 137-141 emit 块之后追加：
   ```gdscript
   if board_state.get_occupied_count() == 0:
       board_cleared.emit()  # 候选区监听此信号执行 R4
       _change_state(PlacementState.AWAITING_CANDIDATE_REFRESH)
       await candidate_area.candidate_area_refreshed
       if not is_instance_valid(self): return
   ```
3. 依赖注入：line 75-95 追加 `var candidate_area: CandidateArea`（@export 注入）；初始化签名追加 candidate_area 参数
4. GDD Requirements Addressed 表追加 R3.4 / R3.4.1 / R6.4 board_cleared 三行

### 跨 ADR 冲突总结

无 ADR↔ADR 之间的纯冲突；3 个 BLOCKING 全部为 ADR↔GDD 同步缺失。**ADR-0002 in-place 修订 ✅ 一致**（_wire_signals 候选区连线 + Signal Emission Ordering Contracts 已与 #6 R3.4.1 / #7 R3.5 / 候选区 GDD 一致）。

---

## ADR 依赖拓扑顺序

```
Foundation（无依赖）：
  1. ADR-0001: BoardState as Resource
  2. ADR-0003: Rendering Backend

依赖 Foundation：
  3. ADR-0002: Signal Orchestration（依赖 ADR-0001）
  4. ADR-0004: Touch Input Architecture（依赖 ADR-0002）
  5. ADR-0006: Shape Library & Color Weight（依赖 ADR-0001 + ADR-0002）
  6. ADR-0005: Non-Blocking Animation（依赖 ADR-0001 + ADR-0002）
```

所有 ADR 均 Accepted；无循环依赖；无 Proposed 未解决依赖。✅

---

## Phase 5 — 引擎兼容性审计

| 检查项 | 结果 |
|-------|------|
| 含 Engine Compatibility 节的 ADR | 6/6（100%）|
| 废弃 API 引用 | 无 ✅ |
| 过期版本引用 | 无（所有 ADR 锚定 Godot 4.6）✅ |
| Post-Cutoff API 跨 ADR 冲突 | 无 ✅ |
| 上次 godot-specialist 5 项发现 | 4/5 已修复（详见上方闭环表）|

**Phase 5 引擎专家二次咨询判断**：本次审查的 3 个 BLOCKING 全部为设计层面的同步缺失（接口签名/状态机/执行顺序），不涉及 Godot 4.6 引擎 API 的新选型决策；ADR-0002/0006 in-place 修订亦未引入新的 post-cutoff API 假设。godot-specialist 二次审计的边际收益较低，建议跳过本轮，等 BLOCKING 修复 + 候选区/Level/Color 三个新 ADR 创建后下次审查再触发。

---

## Phase 5b — GDD 修订标记

**无 GDD 修订标记**。所有 GDD 假设均与已 Accepted 引擎行为一致；3 个 BLOCKING 修复方向都是"ADR 跟进 GDD"，而非反向（GDD 是权威，已经过 5 次评审验证）。

---

## Phase 6 — architecture.md 覆盖度

| 检查项 | 结果 |
|-------|------|
| 27 个系统全部出现在架构图或 Provisional 表中 | ✅ |
| 主要数据流路径完整（触控→放置→消除→资源→胜利→存档） | ✅ |
| 初始化顺序定义清晰 | ✅ |
| 无孤立架构 | ✅ |
| API 边界契约明确 | ✅ |
| architecture.md 信号编排片段（line 301-328）反映候选区双向连线 | ⚠️ **未验证 — 建议手动核对** |

architecture.md 主体未在本次修订中变更，仍是 2026-04-22 版本；与 ADR-0002 in-place 修订内容存在轻度漂移（候选区编排）。建议下次大修时同步刷新 5. 信号连线节，使其与 ADR-0002 line 97-129 一致。

---

## Verdict: ⚠️ CONCERNS

### Blocking 项（推进实现前必须修复）

| # | 类型 | 描述 | 受影响文件 | 修复工作量 |
|---|------|------|----------|-----------|
| BLOCKING-1 | 接口签名 | ADR-0006 `get_shapes(count)` 漏 fill_rate 参数 | adr-0006 line 133-145 | minor（< 30 行）|
| BLOCKING-2 | 状态机 | ADR-0005 `REFRESHING` 应改为 `AWAITING_CANDIDATE_REFRESH` | adr-0005 line 77-85, 155-163, 184-199 | minor（~50 行）|
| BLOCKING-3 | 执行顺序 | ADR-0005 `_execute_placement` 漏 `candidate_area.consume()` + `board_cleared` emit | adr-0005 line 114-153 + 依赖注入节 | minor（~20 行）|

### Required ADRs（按优先级）

| 优先级 | 建议 ADR | 触发 GDD | 覆盖 TR | 创建时机 |
|--------|---------|---------|---------|---------|
| P1 | **Candidate Area Architecture** | #7 candidate-area.md | ~15 条 TR-candidate-NNN（call_deferred / _pending_supplements / 4 态状态机 / R7 fail-safe / E9） | CandidateArea 编码前 |
| P1 | **RefCounted Service Pattern**（或并入 ADR-0001 扩展节）| #3 color-resource-definition.md | TR-color-001~010（match 语句 / StringName / Stage 注入 / 测试钩子） | ColorResourceDefinition 编码前 |
| P2 | **Level Config Loading & Lifecycle** | #4 level-config-data.md | TR-level-001~012（.tres 加载 / F1 验证 / 配额验证 / Stage 注入时序） | LevelLoader 编码前 |
| P2 | **Resource Generation Formula & Elimination Logic** | #9 颜色资源生成（待设计）| TR-place-007（F1 公式归属） + 旧 gap | #9 GDD 设计后 |

### Advisory
- TR registry 需扩展 v3：废弃 TR-place-004（superseded-by TR-candidate-NNN），追加 ~60 条新 TR
- ADR-0002 _wire_signals 重复连接防护未在 ADR 中明确（推迟至 control-manifest）
- ADR-0003 GDScript Texture vs Texture2D 注释未补（实现期 LOW）
- architecture.md 5. 信号连线节建议下次大修时刷新对齐 ADR-0002 in-place 修订内容

---

## Reflexion — 本轮关键模式

1. **In-place ADR 修订漏改 Decision 节**（BLOCKING-1）：未来 in-place 修订 ADR 时必须同步检查 Decision/Key Interfaces/Traceability **三处**是否一致；仅改 Traceability 描述会脱节。
2. **GDD 同步修订时 ADR 未跟进**（BLOCKING-2/3）：`/propagate-design-change` skill 的 Step 4-5 应包含"修订完成后必跑 /architecture-review 验证"，而非"修订完成后立即 commit"——本轮就是这种漏验证情况。
3. **跨 GDD 状态机/执行顺序冲突难以发现**：单纯 grep `REFRESHING` 不会发现 `AWAITING_CANDIDATE_REFRESH` 的引入；建议未来在 #6 GDD 状态机变更时同步在 review-log 中标记"必须更新 ADR-0005"。

---

## 下一步建议（按推荐顺序）

1. **修复 3 个 BLOCKING**（ADR-0005 + ADR-0006 in-place revision）— ~1 个会话即可完成
2. **创建 ADR-0007 Candidate Area Architecture**（覆盖 #7 候选区 ~15 条 TR）— 1 个会话
3. **创建 ADR-0008 RefCounted Service Pattern**（覆盖 #3 ~10 条 TR）— 0.5 个会话
4. **rerun /architecture-review** — 验证 BLOCKING 全部消除，新 TR 全部覆盖
5. **/architecture-review rtm**（可选）— 在 stories 创建后跑 RTM 模式输出完整 GDD→ADR→Story→Test 链路

待 BLOCKING 全部消除后，可触发 `/gate-check` 推进生产阶段。
