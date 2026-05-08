# Session State — 云海航路

## Current Task
**Stories 拆分推进中 2026-04-30 — ✅ candidate-area 7 stories 就绪，可启动 /dev-story 实现**
→ 下一步建议（按推荐顺序）：
  - **/story-readiness production/epics/candidate-area/story-001-data-layer-state-machine.md** → /dev-story（启动候选区实现）
  - /create-stories shape-library（11 TR 全 ✅，并行可拆分）
  - /create-stories color-resource-types（11 TR 全 ✅，并行可拆分）
  - /create-stories input-handler（17 TR 全 ✅，HIGH engine risk）
  - /architecture-decision Level Config Loading & Lifecycle（ADR-0009，解锁 level-config Epic）
  - /design-system #9 颜色资源生成 → ADR-0010 Resource Generation Formula（解锁 block-placement-elimination 完整 Stories）

## Session Extract — /architecture-review 2026-04-29
- Verdict: ⚠️ CONCERNS
- Requirements: 32 旧基线 + ~60 新 = ~92 总 — 旧基线 27 covered / 3 partial / 2 gaps（vs 上次 20/4/8 — 修复 7 项）
- New TR-IDs registered: 60+（10 shape + 10 color + 12 level + 12 input + 15 candidate + 2 place 新增）
- Superseded: TR-place-004 → TR-candidate-001（候选区职责迁移）
- GDD revision flags: None（所有 GDD 假设与 Accepted 引擎行为一致）
- Top BLOCKING items:
  1. ADR-0006 Decision get_shapes(count) 漏 fill_rate 参数（Traceability 已修，Decision 未同步）
  2. ADR-0005 状态机 REFRESHING → AWAITING_CANDIDATE_REFRESH（#6 GDD 已改名，ADR 未跟进）
  3. ADR-0005 _execute_placement 漏 candidate_area.consume() + board_cleared emit
- Required ADRs (P1): Candidate Area Architecture, RefCounted Service Pattern
- Required ADRs (P2): Level Config Loading, Resource Generation Formula
- Report: docs/architecture/architecture-review-2026-04-29.md
- Updated files: tr-registry.yaml (v3) + architecture-traceability-index.md

### 候选区 GDD 完整评审历程总结
| 轮次 | 日期 | Blocking | 状态 |
|------|------|----------|------|
| 第 1 次 | 2026-04-27 | 6 + 10 R | Revised |
| 第 2 次 | 2026-04-28 | 8 + 0 R | Revised |
| 第 3 次 | 2026-04-29 | 13 + 8 R | MAJOR REVISION → Revised（同日主修订）|
| 第 4 次 | 2026-04-29 | 5 + 4 R | NEEDS REVISION → Revised（同日主修订）|
| 第 5 次 | 2026-04-29 | 0 | **APPROVED**（轻量验证）|
| **合计** | — | **32 Blocking 全部修复** | **Approved** |

### 跨文档同步修订（已完成）
- Step 2 #6 block-placement-elimination.md（信号定义 + 时序契约 + 刷新策略对齐 + 形状幽灵规格 + 3 条新 AC）
- Step 3 #1 board-state-management.md（反向声明 board_cleared 不由本系统发射）
- Step 4 ADR-0002（_wire_signals 候选区连线 + Signal Emission Ordering Contracts 子节）
- Step 5 ADR-0006（Traceability line 249 候选区 R3/R4 接口需求）

### 候选区 GDD 最终核心架构事实
- board_cleared 信号源：#6 BlockPlacementController（非 BoardState）
- 同帧时序契约：slot_consumed 必须先于 board_cleared，由 #6 R3.4 step (b)<(d) 保证
- 刷新策略：R3 逐槽补位（默认）+ R4 全量刷新（仅 board_cleared 触发）
- _pending_supplements: Dictionary[int, bool] 幂等数据结构
- 浮点零判定：is_zero_approx() 替代 == 0.0
- Pillar：Pillar 1（心流）+ Pillar 3（决策）
- 测试钩子接口：3 个 _get_*_for_test 方法 GDD 显式定义
- AC 总数：23 条

### 第 4 次评审摘要（2026-04-29）
**4 专家 + creative-director**：13 Blocking 全部确认修复；新发现 5 Blocking + 4 Recommended + 3 Advisory（"修订引入的次级精度问题"，非设计层缺陷）。当日完成 5 Blocking 主修订：
- B1 R3.5 推导链合并（Godot 同帧执行顺序专节）
- B2 幽灵 1.3×→1.0× 切换 6 步规格表（三方独立指出）
- B3 `is_zero_approx` 浮点比较 + R3 调用时刻显式定义
- B4 `_pending_supplements` Dictionary[int,bool] 数据结构 + 幂等性
- B5 AC-19/21/22 改 headless 可执行断言 + 新增 AC-23（R3.5 C1 专项）+ R6.1 测试钩子接口

AC 演进：22 → 23 条
Recommended 4 项推迟到实现期 Sprint 1
Advisory 3 项 playtest 后回填

### Step 3-5 修订摘要（2026-04-29）
**Step 3 — #1 board-state-management.md**：
- Interactions 表追加 #7 候选区作为下游（纯查询、不监听信号）
- 追加跨 GDD 对齐注意 2：board_cleared 反向声明（不由本系统发射，由 #6 emit）
- Open Questions 新增 OQ4 ✅ 已决策（信号源裁定）

**Step 4 — ADR-0002 Signal Orchestration**：
- Status 标注 in-place revision 2026-04-29
- @onready 列表追加 candidate_area
- _wire_signals 新增 "Core ↔ Candidate Area" 双向连线（block_ctrl.board_cleared / candidate_area_refreshed）
- 新增 "Signal Emission Ordering Contracts" 子节（约束 1: slot_consumed 先于 board_cleared；约束 2: block_placed 先于 cells_cleared）
- GDD Requirements Addressed 表追加 4 条新行（R3.4.1 / R6.4 board_cleared / #7 R4 / #7 R3.5）

**Step 5 — ADR-0006 Shape Library**：
- Status 标注 in-place revision 2026-04-29
- Traceability 表 line 249 更新：废弃对 "#6 R2.4" 的引用，追加 "#7 R3/R4" 引用（get_shapes(1) + get_shapes(3)）

### Step 2 修订摘要（#6 block-placement-elimination.md, 2026-04-29）
- R2.4/R5 刷新策略对齐 #7 R3/R4（先前"3 槽全空才刷新"已废弃）
- R3.4 新增 step (b) consume() + step (d) emit board_cleared；新增 R3.4.1 同帧时序契约
- R3.5 新增依赖注入约束（@export var candidate_area）
- R6.4 信号扩展表追加 board_cleared 定义（接收方=#7，无数据，同帧时序）
- 下游输出表追加 board_cleared 接收方 = 候选区
- 状态机新增 AWAITING_CANDIDATE_REFRESH 状态（替代废弃的 REFRESHING）
- Visual/Audio Requirements 拖拽幽灵规格扩展为 #7 R8 完整契约表
- 同层协调表 #7 改为强双向耦合（4 项契约清单）
- AC14/15/16 新增（board_cleared 触发条件 + 仅清空时 emit + AWAITING_CANDIDATE_REFRESH 退出）
- Open Questions 追加 OQ3/4 ✅ 已解决（刷新策略 + 信号源）

### 第 3 次评审主修订摘要（13 Blocking 全修复，2026-04-29）
- 信号源统一：board_cleared 由 #6 BlockPlacementController 发射（Header/R3/R4/Interactions/F2/Dependencies/OQ-1 全文对齐）
- 新增 R3.5 同帧时序契约：slot_consumed 先于 board_cleared 同帧 emit
- Pillar 改为 Pillar 1（心流）+ Pillar 3（决策）
- Player Fantasy 限定"形状库正常前提"，R7 fail-safe 不再矛盾
- F3 装饰公式删除，改为按场景表述
- R4 current_fill_rate 显式定义 + assert 保护
- 状态机 R7 不死锁约束（INITIALIZING/REFRESHING 退出条件改为"流程结束"）
- 形状幽灵规格表 + R8 取消恢复 80ms
- 1.3× 容器尺寸 44dp 完整验算（SE 52pt / Pro Max 58.5pt）
- _exit_tree 注释精确化 + Array[Variant] 描述修订
- AC 17 → 22 条（5 弱化加强 + 5 新增）

### 第 3 次评审原摘要（13 Blocking + 8 Recommended）
**根因主线**（creative-director 综合）：
1. 跨系统协议事实声明缺协议另一端确认（board_cleared 信号源在本 GDD 4 处不一致且与 #1 R3.5 + ADR-0001 冲突；slot_consumed/board_cleared 同帧顺序是隐式跨 GDD 假设无契约保障）
2. Pillar 错位级联（错挂 Pillar 2 → R4 0.39s 仪式动画与 Pillar 1 量化冲突；R7 空池与 Player Fantasy "永远 3 槽" 直接矛盾）
3. AC 套件已无法承载复杂度（5 处弱化 + 5 处缺失）

**13 条 Blocking 分类**：
- 架构/跨文档（4）：board_cleared 信号源 + 时序契约 + Pillar 归属 + R7/Fantasy 矛盾
- 规则/公式（3）：F3 装饰公式 + R4 current_fill_rate 未定义 + 状态机 R7 路径死锁
- 视觉/UX（3）：形状幽灵规格 + R8 取消恢复时长 + 1.3× 容器尺寸验算
- 实现细节（1）：_exit_tree 理由 + Array[Variant] 描述
- AC（2）：5 处弱化 + 5 处缺失

**跨文档影响**：
- #1 board-state-management.md（反向声明 board_cleared 不由 BoardState 发射）
- #6 block-placement-elimination.md（形状幽灵视觉规格 + E9 路径 + 信号时序 + R2.4 对齐）
- ADR-0001（Key Interfaces 增列 board_cleared 发射/监听方）
- ADR-0002（_wire_signals 顺序规约）

详见 design/gdd/reviews/candidate-area-review-log.md（2026-04-29 条目）

---

### 历史记录（已完成）
输入处理系统 #5 — **Revised**（3B+5R 全修复，19 条 AC，等待 /design-review 确认）

## Status
- [x] /brainstorm — game-concept.md 完成
- [x] /setup-engine — Godot 4.6 + GDScript 配置完成
- [x] /art-bible — 9 节全部写入 design/art/art-bible.md
- [x] /map-systems — systems-index.md 写入 design/gdd/systems-index.md
- [x] 棋盘状态管理 GDD — **Approved**（4 次评审，共 29 条 Blocking 全解决）
- [x] 方块放置与消除 GDD — **Approved**（4 次评审，累计 17 条 Blocking 全解决，2026-04-22）
- [x] /design-review 棋盘状态管理 — APPROVED（4 次评审）
- [x] /design-review 方块放置与消除 — APPROVED（第 4 次，full review，7 项 Blocking 修复）
- [x] /consistency-check — PASS（3 个常量一致）
- [x] /review-all-gdds — FAIL（2026-04-21，6 条 Blocking，已全部修复）
- [x] /review-all-gdds — PASS（2026-04-22，2 条新 Blocking 修复，无残留冲突）
- [x] /create-architecture — 完成（2026-04-22，5 层架构，32 项 TR，4 项 P0 ADR）
- [x] /architecture-decision ADR-0001 — BoardState as Resource (Accepted)
- [x] /architecture-decision ADR-0002 — Signal Orchestration Pattern (Accepted)
- [x] /architecture-decision ADR-0003 — Rendering Backend: Compatibility (Accepted)
- [x] /architecture-decision ADR-0004 — Touch Input Architecture (Accepted)
- [x] /architecture-review — ⚠️ CONCERNS（2026-04-22，32 需求，8 缺口，1 HIGH 引擎发现）
- [x] /architecture-review 阻断项修订 — ADR-0001/0004 三处修复完成（2026-04-22）
- [x] /architecture-decision ADR-0005 — Non-Blocking Animation Architecture (Accepted, 2026-04-22)
- [x] /architecture-decision ADR-0006 — Shape Library & Color Weight Architecture (Accepted, 2026-04-22)
- [ ] game-concept.md 补充"清场模式"机制定义（Advisory，#8 GDD 设计前完成）
- [x] /gate-check pre-production — FAIL（4 项阻断，2026-04-22）
- [x] design/accessibility-requirements.md — Basic 层级创建（2026-04-22）
- [x] /test-setup — tests/ + .github/workflows/tests.yml 创建（2026-04-22）
- [x] /ux-design patterns — design/ux/interaction-patterns.md 创建（P01~P05，2026-04-22）
- [x] /ux-design main-menu — design/ux/main-menu.md 创建（2026-04-22）
- [x] /ux-design hud — design/ux/hud.md 创建（2026-04-22）
- [x] /gate-check pre-production — **PASS**（2026-04-23，13/13 制品，12/12 质量检查，4 Advisory）
- [x] production/stage.txt → Pre-Production（2026-04-23）
- [x] /prototype 核心消除+资源系统 — **PROCEED（附条件）**（2026-04-23）
- [x] REPORT.md — 已写入 prototypes/core-elimination/REPORT.md
- [x] /design-system 消除反馈系统 — **Designed**（2026-04-23，11 节全部写入）
- [x] /design-system 方块形状库 — **Approved**（2026-04-23，8 节，13 条 AC）
- [x] /design-system 颜色/资源类型定义 — **Revised**（2026-04-27 评审修订，5 Blocking + 7 Recommended 全修复，22 条 AC）
- [x] /design-system 关卡配置数据 — **Designed**（2026-04-27，8 节完整，LevelConfig+AreaConfig Resource，22 条 AC）
- [x] /design-system 输入处理系统 — **Revised**（2026-04-27，3 Blocking + 5 Recommended 全修复，19 条 AC）
- [x] /design-system 方块候选区 — **Revised**（2026-04-27 评审修订，6 Blocking + 10 Recommended 全修复，17 条 AC）
- [x] /design-review 方块候选区 第 2 次 — **NEEDS REVISION → Revised**（2026-04-28，8 Blocking 全修复）
- [x] /design-review 方块候选区 第 3 次 — **MAJOR REVISION NEEDED**（2026-04-29，13 Blocking + 8 Recommended，含跨 GDD 影响 #1/#6 + ADR-0001/0002）
- [x] 候选区 #7 Step 1-5 跨文档同步修订（candidate-area.md + #6/#1/ADR-0002/ADR-0006，2026-04-29）
- [x] /design-review 方块候选区 第 4 次 — **NEEDS REVISION → Revised**（2026-04-29，5 Blocking + 4 Recommended 全修复，AC 22→23）
- [x] /design-review 方块候选区 第 5 次轻量验证 — **APPROVED**（2026-04-29，5 Blocking 全部 fully fixed）
- [x] 候选区 #7 状态升级为 **Approved**（design/gdd/system-index.md 同步）
- [x] /architecture-review 2026-04-29 — ⚠️ CONCERNS（3 BLOCKING + ~60 新 TR 注册到 v3）
- [x] BLOCKING-1 修复：ADR-0006 Decision get_shapes(count, fill_rate) 接口签名 + smoothstep 公式归属
- [x] BLOCKING-2 修复：ADR-0005 状态机 REFRESHING → AWAITING_CANDIDATE_REFRESH 改名
- [x] BLOCKING-3 修复：ADR-0005 _execute_placement 追加 candidate_area.consume() + board_cleared emit + candidate_area_refreshed await
- [x] /architecture-decision ADR-0007 — Candidate Area Architecture (Accepted)
- [x] /architecture-decision ADR-0008 — RefCounted Service Pattern (Accepted)
- [x] /architecture-review mini-rerun — 3 BLOCKING 全部 ✅ Resolved；总覆盖率 64% → 79.6%（74/93）；剩余缺口仅 #4 level (12 TR) + TR-place-007 (#9 范畴)
- [x] /create-control-manifest — docs/architecture/control-manifest.md 写入（Manifest Version 2026-04-29，53 Required + 26 Forbidden + 6 Guardrails + Global 命名/性能/forbidden API 全集）
- [x] /create-epics — 5 Foundation Epic 更新（4 重写 Blocked→Ready + 1 轻度更新）+ 2 Core Epic 新建（block-placement / candidate-area）+ index.md 重写；7 Epic 中 5 立即可拆分 stories，2 Partial Ready（待 ADR-0009/0010）
- [x] /create-stories candidate-area — 7 stories 写入（3 Logic + 3 Integration + 1 Visual/Feel；23 AC + 15 TR-candidate 全覆盖；依赖链 001→002→003→004→005/006→007）
- [x] 候选区 7 stories Estimate 字段补充（S/S/M/M/M/S/L 合计 ~19-22 hours）
- [x] /story-readiness candidate-area Story 001 — READY（Estimate 修复后）
- [x] **P0 项目骨架建立**（2026-04-30）— project.godot 顶层 Godot 4.6 配置创建（Compatibility 渲染器 + 移动端竖屏 + 触控仿真）+ src/core/board_state/ + tests/unit/board_state/ + addons/ 目录骨架
- [x] **P1 board-state-management Story 001 Implemented**（2026-04-30）— src/core/board_state/cell_state.gd（21 行 class_name CellState extends RefCounted + 嵌套 CellColor 枚举显式整数 + 类型化字段 + ## doc comment）+ tests/unit/board_state/cell_state_test.gd（46 行 4 测试函数覆盖 AC-type-1~4）— **运行验证待 GdUnit4 addon 安装**
- [x] **P1 board-state-management Story 002 Implemented**（2026-04-30）— src/core/board_state/board_state.gd（73 行 class_name BoardState extends Resource + initialize/get_width/get_height/get_cell/get_occupied_count + 边界检查先于索引 + 越界 push_error 占位返回）+ tests/unit/board_state/board_init_test.gd（72 行 4 测试函数覆盖 AC-init-1/2/3 + headless 构造）— **范围裁定**：get_cell 和 get_occupied_count 实施最小版本满足 AC，完整越界防护和写入 API 留给 Story 003-005
- [x] **P1 board-state-management Story 003 Implemented**（2026-04-30）— board_state.gd 73→165 行（提取 _copy_cell + 新增 set_cell + get_row + get_column + signal board_changed 类型化）+ tests/unit/board_state/board_read_write_test.gd（85 行 4 测试函数覆盖 AC-rw-1/2/3/4）+ **TR-board-010 隐式覆盖**（set_cell emit board_changed Array[Vector2i]([Vector2i(row, col)])）
- [x] **P1 board-state-management Story 004 Implemented**（2026-05-06）— board_state.gd 102→121 行（set_cell 越界检查后追加 2 段非法状态守卫：occupied=true+NONE 和 occupied=false+非NONE，各含 push_error + assert(false) + return；不 emit board_changed）+ tests/unit/board_state/board_illegal_state_test.gd（101 行 4 GdUnit4 测试覆盖 AC-illegal-1/2 + 内部状态未污染检查）— TR-board-007 set_cell 写入约束完整覆盖；ADR-0001 调用方约束 #2 落地

## Session Extract — /story-done 2026-05-07 (Story 005)
- Verdict: COMPLETE WITH NOTES
- Story: production/epics/board-state-management/story-005-bounds-guard.md — 越界防护
- Status updated: Ready → Implemented（与 Stories 001-004 一致）
- AC 覆盖：4/6 自动化（AC-07/08/20/21）+ 2/6 DEFERRED（AC-18/19 待 Story 006）；UNTESTED=33% 在 ≤50% 阈值内不触发 BLOCKING
- Files updated:
  - production/epics/board-state-management/story-005-bounds-guard.md（Status + Completion Notes + 实现验证表）
- Tech debt logged: 未新增（push_error 自动化捕获 + GdUnit4 addon 安装属项目级既有 tech debt）
- 项目状态：board-state Epic 已实施 5/8 stories（001-005 Implemented），剩 006/007/008 Ready
- Next recommended: /story-readiness production/epics/board-state-management/story-006-query-api.md → /dev-story Story 006（is_row_full/is_column_full + occupied_count；完成后回填 Story 005 AC-bounds-5）

## Session Extract — /code-review 2026-05-07 (Story 005)
- Targets: tests/unit/board_state/board_bounds_test.gd（生产代码未改动）
- Verdict: APPROVED WITH SUGGESTIONS
- godot-gdscript-specialist: PASS-WITH-NOTES（4 NICE-TO-HAVE：N1 3a/3b/4a/4b doc-comment 与"间接验证"语义偏差 / N2 3b/4b 比 3a/4a 简略 / N3 AC-bounds-2 单方向 / N4 board_read_write_test 笔误）
- qa-tester: GAPS（push_error 全 AC 未自动化 / set_cell 越界仅 1/4 方向 / Debug CI 执行风险）—— 全部归类为 Stories 004 已接受的项目级问题
- ADR-0001 COMPLIANT；不对称设计（get_cell 无 assert / 其他三方法有 assert）测试覆盖一致

## Session Extract — /dev-story 2026-05-06 (Story 005)
- Story: production/epics/board-state-management/story-005-bounds-guard.md — 越界防护
- Files changed: tests/unit/board_state/board_bounds_test.gd（新建 195 行，10 测试函数）
- board_state.gd 验证：4 个函数（get_cell/set_cell/get_row/get_column）越界路径已在 Story 003 完整实现，符合 AC-07/08/20/21 不对称设计；**未修改**
- AC 覆盖（自动化）：AC-bounds-1（5 测试）+ AC-bounds-2（1 测试）+ AC-bounds-3（2 测试）+ AC-bounds-4（2 测试）= 10/10 AC-bounds-1~4
- AC-bounds-5（is_row_full/is_column_full）按用户决策 DEFERRED 至 Story 006 完成后补测
- assert 处理策略：与 Story 004 一致——get_cell 路径无 assert 直接验证；set_cell/get_row/get_column 路径含 assert，间接验证（断言副作用未发生 + 返回值结构）
- Dependency 状态：Story 003 Implemented（项目惯例 = Done 等价），按 Story 004 同模式接受
- Manifest Version：Story 标 "无"，与当前 2026-04-29 不一致；同 Stories 001-004 模式，未更新 Story 头部
- Out of Scope 严守：未触及 board_state.gd / cell_state.gd / 既存 4 个测试文件 / is_row_full / is_column_full
- Next: /code-review tests/unit/board_state/board_bounds_test.gd → /story-done Story 005 → /dev-story Story 006

## Session Extract — /story-readiness 2026-05-06 (Story 005)
- Verdict: NEEDS WORK（项目级共性问题：Estimate 缺失 + Manifest "无"，与 Stories 001-004 同模式）
- 12/14 检查通过；ADR-0001 Accepted；TR-board-004 active；6 条 AC 完整可测
- ADVISORY: AC-bounds-5 部分依赖 Story 006（is_row_full/is_column_full 待实现）
- 用户决策：选项 A — 先 Story 005 部分（AC-bounds-1~4），AC-bounds-5 DEFERRED

## Session Extract — /story-done 2026-05-06
- Verdict: COMPLETE WITH NOTES
- Story: production/epics/board-state-management/story-004-illegal-state-guard.md — 非法状态防护
- Status updated: Ready → Implemented（与 Stories 001-003 一致风格，等待 GdUnit4 addon + Debug 手动验证）
- Files updated:
  - production/epics/board-state-management/story-004-illegal-state-guard.md（Status + Completion Notes）
  - production/qa/evidence/board-illegal-state-evidence.md（新建 Debug 手动验证 evidence 模板，PENDING）
- AC 覆盖：2/4 自动化 + 2/4 DEFERRED 手动；UNTESTED=50% 但属预设 DEFERRED 不触发 BLOCKING 升级
- Tech debt logged: 项目级（GdUnit4 addon 安装、push_error 自动化捕获方案）— 已存在于 active.md 历史
- Next recommended: /story-readiness production/epics/board-state-management/story-005-bounds-guard.md → /dev-story Story 005（越界防护补全）

## Session Extract — /code-review 2026-05-06
- Targets: src/core/board_state/board_state.gd + tests/unit/board_state/board_illegal_state_test.gd
- Verdict: APPROVED WITH SUGGESTIONS
- godot-gdscript-specialist: PASS-WITH-NOTES（3 NICE-TO-HAVE：N1 Array 字面量写法 / N2 doc-comment EC6 缩写 / N3 CI Debug 模式风险提示）
- qa-tester: GAPS（push_error 未自动化捕获 + evidence 文档缺失 + 合法正路径回归测试缺失，全 ADVISORY 不阻塞）
- ADR Compliance: COMPLIANT（ADR-0001 Decision 节全部满足）
- Standards: 6/6 通过；Architecture/SOLID/Game-Specific 全 CLEAN

## Session Extract — /dev-story 2026-05-06
- Story 004: production/epics/board-state-management/story-004-illegal-state-guard.md — 非法状态防护 ✅ Implemented
- Files changed: src/core/board_state/board_state.gd（set_cell + doc-comment）, tests/unit/board_state/board_illegal_state_test.gd（新建）
- Tests written: board_illegal_state_test.gd（4 GdUnit4 测试，AC-illegal-1/2 自动化 + 内部污染检查）；运行待 GdUnit4 addon 安装
- Manifest Version：Story 标注"无"，与当前 manifest 2026-04-29 不一致；本 Story 实现内容恰好就是 manifest 中"Never set_cell(occupied=true, color=NONE)"那条 Foundation Forbidden 规则，无新冲突，未更新 Story 头部
- AC 自动化覆盖：AC-05 + AC-06（Release 拒绝写入 + 旧值保留）；AC-05b + AC-06 Debug assert 部分留待手动验证（production/qa/evidence/board-illegal-state-evidence.md，由 /story-done 触发收集）
- CI 风险：Godot Debug headless 中 assert(false) 会中止进程；与 Story 003 越界 assert 已存在的同一风险一致；Release 模板运行时无影响
- Out of Scope 严守：未触及 Story 005 越界路径、Story 003 合法路径、cell_state.gd、其他测试文件
- Next: /code-review src/core/board_state/board_state.gd tests/unit/board_state/board_illegal_state_test.gd → /story-done 该 story → /dev-story Story 005（越界防护补全）

## Session Extract — /dev-story 2026-04-30
- Story 001: production/epics/board-state-management/story-001-cell-state-type.md — CellState 类型定义 ✅ Implemented
- Story 002: production/epics/board-state-management/story-002-board-init.md — BoardState 初始化 ✅ Implemented
- Files changed: project.godot, src/core/board_state/cell_state.gd, src/core/board_state/board_state.gd, tests/unit/board_state/cell_state_test.gd, tests/unit/board_state/board_init_test.gd, addons/INSTALL-GDUNIT4.md
- Tests written: cell_state_test.gd（4 GdUnit4 测试）+ board_init_test.gd（4 GdUnit4 测试，含 AC-init-1/2/3 + headless）；运行待 addon 安装
- Blockers: GdUnit4 addon 未安装 → 测试代码已就绪但需手动从 AssetLib 安装；候选区 Story 001 实施仍 BLOCKED 直到 ShapeData class_name 创建（shape-library Epic 待 stories 拆分）
- Next: /dev-story board-state Story 003（读写 API + board_changed 信号）→ Story 004-008 完成 board-state Epic → /create-stories shape-library → /dev-story shape-library 数据层 → 最终回到候选区 Story 001
- 拐点：用户"按计划进行" 路径已稳定推进 Foundation 层（CellState ✅ + BoardState init ✅）

## Key Decisions
- 27 个系统，MVP 20 个，垂直切片 +5，Alpha +2
- CellState 用 class_name（可读性优先）+ CellColor 枚举整数（非 Godot Color）
- **CellColor 定义在 CellState 类内部**，访问路径 `CellState.CellColor.BLUE`
- BoardState 实现为 Resource（依赖注入），不用 Autoload Singleton
- **GRID_WIDTH/GRID_HEIGHT 存储为私有字段**，通过 get_width()/get_height() 只读访问
- 扁平一维数组存储，行优先索引；边界检查必须在 index 计算之前执行
- GRID_WIDTH=8/GRID_HEIGHT=8（权威值，定义在 #1 GDD）
- clear_cells 参数约定：Vector2i(row, col)
- get_cell/get_row/get_column 返回副本（R3.6）
- get_occupied_count() 使用 O(n) 全量扫描
- occupied=true, color=NONE 在 MVP 阶段非法
- duplicate() 禁止，需显式 clone() 方法
- **#6 MVP 颜色池限定为 BLUE/RED（GOLD 标记 Vertical Slice）**（已写入 R2.5）
- **Game Over 流程**：棋盘失败动画（#16）→ 独立 Game Over 页面（#15）→ 重开按钮（R6.3/R6.4）
- **关卡颜色权重配置接口需求**：方块形状库 (#2) 必须提供 `set_color_weights()` 接口（R2.5 约束）
- **#8 职责定义**：填满率 HUD 预警（fill_rate ≥ 0.85），不接收 soft_fail_triggered，不参与 GAME_OVER 流程（2026-04-22 跨文档评审裁定）
- **#3 颜色/资源定义**：资源层 `StringName` 标识符 `&"fuel"`/`&"gear"`/`&"ore"`，激活状态三阶段（Tutorial: BLUE only, MVP: BLUE/RED, VS: +GOLD），关卡级覆盖接口 `set_level_active_colors()`，`extends RefCounted`（2026-04-27 评审修订）
- **#4 关卡配置数据**：LevelConfig+AreaConfig 双层 `.tres` Resource 结构；棋盘尺寸 0=继承全局默认；配额目标格式（target amount）；颜色权重空 Dictionary=使用阶段默认；node_type 四种值（quota/treasure/boss/tutorial）；F1 验证规则（配额非空+颜色激活+ID唯一）；F2 设计期难度估算公式（T_clear）
- **#5 输入处理系统修订**：cancel_rect 窄屏保护 min_w/min_h=80px；多点触控 R4.6 定义"追踪手指松开后其他手指静默忽略"；拖拽中延迟初始化（_pending_init_params）；信号发射顺序 R6.6；`Vector2i(col, row)` 裁定为权威定义（2026-04-27）
- **#7 方块候选区**：CANDIDATE_SLOT_COUNT=3（registry 锁定）；**逐槽补位为权威策略**（#6 GDD 需修订对齐）；棋盘清空全量刷新**事件驱动**（OQ-1 方案 A，监听 board_cleared 信号）；槽位 `mouse_filter = MOUSE_FILTER_IGNORE` 穿透到 InputHandler；R8 拖拽视觉定义 touch start/drag/place/cancel 四阶段；状态机 4 状态（INITIALIZING/READY/REFRESHING/DESTROYED）；AC 17 条（含 RNG 固定 seed + 副本保护 + 越界查询）

## #6 修订摘要（2026-04-22）
- B1: CellColor 类型全文统一（R1.2, ShapeData, 信号）
- B2: 棋盘尺寸动态化（R1.1/R4.2/F3/F4）
- B3+B6: MVP 颜色池 BLUE/RED + 关卡权重接口需求（R2.5）
- B4: Pillar 2 标签修正
- B5: GAME_OVER 独立页面规格（R6.3/R6.4）
- B7: AC 全表重写（前置条件 + 断言层级 + 测试类型标注）

## Files Active
- design/gdd/color-resource-definition.md（**Designed**，2026-04-24，待独立 session /design-review）
- design/registry/entities.yaml（8 条目：5 原有 + RESOURCE_NAMES + COLOR_ACTIVATION_MVP + COLOR_RESOURCE_MAP.referenced_by 更新）
- docs/architecture/adr-0006-shape-library-color-weight.md（Accepted）
- docs/architecture/adr-0005-non-blocking-animation.md（Accepted）
- docs/architecture/architecture-review-2026-04-22.md（评审报告，CONCERNS）
- docs/architecture/architecture-traceability-index.md（可追溯性索引）
- docs/architecture/architecture.md（主架构文档，2026-04-22）
- docs/architecture/tr-registry.yaml（32 项 TR，2026-04-22）
- docs/architecture/adr-0001-boardstate-as-resource.md（Accepted）
- docs/architecture/adr-0002-signal-orchestration.md（Accepted）
- docs/architecture/adr-0003-rendering-backend.md（Accepted）
- docs/architecture/adr-0004-touch-input-architecture.md（Accepted）
- design/gdd/shape-library.md（**Approved**，2026-04-23）
- design/gdd/board-state-management.md（Approved）
- design/gdd/block-placement-elimination.md（Approved，2026-04-22 修订）
- design/gdd/systems-index.md（#1/#2/#6 Approved，#3/#5/#7 Revised，#4 Designed）
- design/gdd/level-config-data.md（**Designed**，2026-04-27，8 节完整）
- design/gdd/input-handler.md（**Revised**，2026-04-27，3B+5R 全修复，19 条 AC）
- design/gdd/reviews/input-handler-review-log.md（评审日志，2026-04-27）
- design/gdd/candidate-area.md（**Revised**，2026-04-27 评审修订，6 Blocking 全修复，17 条 AC）
- design/gdd/reviews/candidate-area-review-log.md（评审日志，2026-04-27）
