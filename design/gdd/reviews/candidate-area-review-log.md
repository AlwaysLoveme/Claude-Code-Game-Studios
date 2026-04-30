# 候选区 (Candidate Area) — Review Log

## Verification — 2026-04-29 — Verdict: APPROVED（第 5 次轻量修订验证）
Scope: 仅核对第 4 次评审 5 条 Blocking 修订点，不做全文重审
Specialist: creative-director
Outcome: 5 / 5 Blocking **fully fixed**（B1 R3.5 推导链合并 / B2 幽灵 6 步切换规格 / B3 is_zero_approx + 调用时刻 / B4 _pending_supplements Dictionary[int,bool] / B5 AC-19/21/22 改写 + AC-23 + R6.1 测试钩子）
Verdict: **APPROVED — 候选区 GDD 设计层已收敛，可进入实现阶段**
前置条件（已完成）: Step 2 #6 GDD / Step 3 #1 GDD / Step 4 ADR-0002 / Step 5 ADR-0006 全部已同步修订（详见 docs/architecture/change-impact-2026-04-29-candidate-area.md）
后续建议: 1) /architecture-review 全局 traceability 验证；2) /create-epics + /create-stories 推进候选区进入实现 Sprint
Prior verdict resolved: Yes — 第 4 次评审 5 Blocking 全部修复

---

## Review — 2026-04-29 — Verdict: NEEDS REVISION → Revised（第 4 次评审 + 主修订完成）
Scope signal: M
Specialists: game-designer, systems-designer, ux-designer, qa-lead, creative-director
Blocking items resolved: 5 / 5 | Recommended addressed: 0（推迟到实现期 Sprint 1）
Summary: 第 4 次评审验证第 3 次 13 Blocking 全部确认修复（game-designer 逐项核查），但发现 5 条新 Blocking + 4 Recommended + 3 Advisory。新发现属于"主修订过程引入的次级精度问题"而非设计层缺陷。creative-director 综合裁定 NEEDS REVISION（轻量级，4-5 小时一次性扫尾后即可进入实现）。当日完成 5 条 Blocking 主修订：

**B1 — R3.5 跳过补位机制规则文本不自洽（game FINDING-1）**：
原 R3 步骤 3 引用的 `call_deferred + _pending_supplements.clear()` 机制分散在 R3 与 R3.5 两处描述。重写 R3 步骤 3-5 为完整推导链（入队 → 信号窗口 → 帧末统一执行 → R7 处理），R3.5 简化为契约清单（C1-C4）+ 违约后果。Godot 同帧执行顺序保证以专门小节描述。

**B2 — 形状幽灵 1.3× → 1.0× 切换缺规格（game F2 + systems R-02 + ux F1 三方独立指出）**：
新增"尺寸切换规格"6 步表（touch start 前 → drag 中 → 放置/取消），明确：(1) 候选区 slot 形状保持 1.3× 不缩小；(2) 幽灵以 1.0× alpha=0 起始，80ms 内 alpha 渐显至 0.85；(3) 玩家心智模型："1.3× 是橱窗预览，1.0× 是手中实物"——两个独立视觉对象，无尺寸过渡。

**B3 — 浮点比较 + R3 调用时刻（systems B-01 + B-02）**：
- `assert(_get_fill_rate() == 0.0)` 改为 `assert(is_zero_approx(_get_fill_rate()))`（Godot 4 内置浮点零判定，容差 0.00001）
- R3 调用时刻显式定义为"棋盘状态写入完成之后"（依据 #6 R3.4 执行顺序），fill_rate 反映"放置后 + 消除前"的占用率
- `_get_fill_rate()` 增加 total <= 0 防御分支

**B4 — `_pending_supplements` 数据结构与多重入保护（systems B-03）**：
明确 `Dictionary[int, bool]` 类型（key 为 slot_index，value 占位）；幂等性（同帧多次入队同一 slot_index 仅补位一次）；唯一允许的清空路径是 `_on_board_cleared` 同步调用 `clear()`；帧末 `_resolve_pending_supplements()` 执行后必须清空（包含与 B1 合并修订）。

**B5 — AC-19/21/22 改写为 headless 可执行断言（qa F-01/F-02/F-03 + ux F6）**：
- AC-19 改为 Tween 终态 + 状态机断言（`tween.is_running()` + `tween.set_speed_scale(1000)` 加速完成 + `await tween.finished` 终态值），不采样中间帧 alpha
- AC-21 用 `is_instance_valid(test_ref)` 替代不存在的 `get_reference_count()` API；新增"行为断言"——#6 mock 收到 candidate_area_refreshed 后调用 cancel_drag()
- AC-22 改为"下一帧触发"（`await get_tree().process_frame` 推进 1 帧后立即 emit board_cleared），不依赖精确 t=80ms
- 新增 R6.1 测试钩子接口（`_get_dim_tween_for_test` / `_get_supplement_tween` / `_get_pending_supplements_for_test`）GDD 显式定义
- 新增 AC-23（R3.5 同帧时序契约 C1 专项断言）

**AC 演进**：22 → 23 条；3 条修改（AC-19/21/22）+ 1 条新增（AC-23）

**剩余 Recommended（推迟到实现期 Sprint 1，不阻塞）**：
- R1 AC-04 多样性阈值参数化
- R2 80ms 过渡时长平台标准 review
- R3 玩家心智模型管理（R4 视觉预期）
- R4 AC-05/17/20 测试钩子语义补全

**剩余 Advisory（playtest 后回填）**：
- A1 三层 alpha 色盲对比度
- A2 总宽度未扣安全区
- A3 R4 0.39s 心流容忍度量化

**下一步**：建议轻量第 5 次"修订验证"（仅核对 5 条 Blocking 修复点，不做全文重审）；若验证通过 → APPROVED → 候选区进入实现阶段。

Prior verdict resolved: Yes — 第 4 次评审 5 Blocking 全部修复

---

## Revision — 2026-04-29 — Verdict: NEEDS REVISION → Revised（主修订完成，Step 1 of 6）
Scope signal: L
Specialists (修订): design-system skill 主导，按 change-impact-2026-04-29-candidate-area.md Step 1 执行
Blocking items resolved: 13 / 13 | Recommended addressed: 待 /design-review 第 4 次评审识别（评审日志原条目仅列 8 Recommended 总数未细列）
Summary: 第 3 次评审 13 Blocking 全部当场修复，候选区 GDD 升级为 Revised。重大变更如下：

**架构/跨文档（4 项）**：
- B1 — `board_cleared` 信号源全文统一为 #6 BlockPlacementController（Header Pillar 重定向、R3 step 3、R4、Interactions 表、F2 代码示例、Dependencies 表、OQ-1 信号源裁定全部对齐）。明确"#1 BoardState 不发射信号"（R3.5 定位），候选区只通过注入引用查询数据。
- B2 — 新增 R3.5 同帧信号时序契约：`slot_consumed` 必须先于 `board_cleared` 同帧 emit，由 #6 实现层保证；候选区使用 `call_deferred` 推迟补位决定。该契约在 ADR-0002 Step 4 修订中作为 "Signal Emission Ordering Contracts" 明示。
- B3 — Pillar 归属改为 **Pillar 1（心流至上）+ Pillar 3（每次落子都是决策）**，移除错挂的 Pillar 2 标签。0.39s 仪式动画与 Pillar 1 的潜在冲突由 R4 视觉描述明确（节奏不打断）。
- B4 — Player Fantasy "永远 3 槽" 限定为"形状库正常工作前提下"，R7 空池作为 fail-safe 不再矛盾。

**规则/公式（3 项）**：
- B5 — F3 装饰公式 `min(SLOT_COUNT, available_empty)` 删除，改为按场景表述（initialize=3, R3=1, R4=3）反映实际代码调用。
- B6 — R4 step 3 `current_fill_rate` 显式定义为 "调用时刻 `_get_fill_rate()` 返回值"，并增加 `assert(_get_fill_rate() == 0.0)` 契约保护。
- B7 — 状态机 R7 空池路径死锁修复：READY 状态语义改为"不在 INITIALIZING/REFRESHING/DESTROYED"，**允许存在空槽**；INITIALIZING/REFRESHING 退出条件改为"流程结束"（即使空池导致 0 个形状写入仍退出）。状态转换图新增 R7 不死锁约束行。

**视觉/UX（3 项）**：
- B8 — 形状幽灵规格在 R8 中以表格补全（起始位置 / alpha 0.85 / 缩放 1.0× / 跟随策略 / 取消回弹 80ms / 渲染层）。明确"#6 实现 + 本 GDD 规格所有"的跨 GDD 视觉契约。
- B9 — R8 取消恢复时长补全为 80ms，与 touch start 过渡同步；新增 4 阶段过渡时长权威值表。
- B10 — 1.3× 容器尺寸完整 44dp 验算（SE 52pt / Pro Max 58.5pt），追加总宽度防溢出验算（SE 188pt ≤ 375pt / Pro Max 207.5pt ≤ 430pt）。

**实现细节（1 项）**：
- B11 — F2 `_exit_tree` disconnect 注释由"防崩溃"改为"工程清晰性"（Godot 4 引擎已隐式管理，但兄弟 Node 生命周期不绑定时显式契约更清晰）；R5 `Array[Variant]` 描述由"类型化数组不允许 null"改为"意图明示——可读性约束而非编译合法性"。

**AC（2 项 → 重构 5 处弱化 + 补全 5 处缺失）**：
- B12 — AC-04（确定性 + 多样性双断言）/ AC-05（实例 + 内容双断言）/ AC-13（call_log 顺序敏感）/ AC-16（push_warning 验证）/ AC-17（数据保留时序断言）全部加强。
- B13 — 新增 5 条 AC：AC-18（_exit_tree disconnect）/ AC-19（R8 4 阶段视觉）/ AC-20（R7 空池 fail-safe）/ AC-21（E9 拖拽中 board_cleared）/ AC-22（R4 step 1 终止 R3 补位动画）。AC 总数 17 → **22 条**。

**跨文档修订挂起项**（按 change-impact 报告 Step 2-5 顺序）：
- Step 2: #6 block-placement-elimination.md（R6.4 信号扩展、R3.4 时序约束、R2.4/R5 刷新策略、R8 形状幽灵规格）
- Step 3: #1 board-state-management.md（反向声明 board_cleared 不由 BoardState 发射）
- Step 4: ADR-0002（_wire_signals 候选区连线 + Signal Emission Ordering Contracts）
- Step 5: ADR-0006（Traceability line 249 描述更新）
- Step 6: /architecture-review 验证

**下一步**：候选区 GDD 主修订完成，进入 Step 2-5 跨文档同步修订（仍可在本会话或新会话）；最终运行 /design-review 第 4 次评审验证候选区 + /architecture-review 验证全局一致性。

Prior verdict resolved: Yes — 第 3 次评审 13 Blocking 全部修复

---

## Review — 2026-04-29 — Verdict: MAJOR REVISION NEEDED
Scope signal: L
Specialists: game-designer, systems-designer, ux-designer, qa-lead, godot-gdscript-specialist, creative-director
Blocking items: 13 | Recommended: 8
Summary: 第3次全量评审发现机制规则已稳定，但跨 GDD 接口契约缺口已超出本 GDD 单文档可解决范围。三条根因主线：(1) 跨系统协议事实声明缺协议另一端确认 — board_cleared 信号源在本 GDD 4 处描述不一致且与 #1 GDD R3.5（禁止信号）+ ADR-0001 Key Interfaces 冲突；slot_consumed/board_cleared 同帧顺序是隐式跨 GDD 假设无契约保障。(2) Pillar 错位级联 — 错挂 Pillar 2，导致 R4 0.39s 仪式动画与 Pillar 1 心流量化冲突，R7 空池与 Player Fantasy 永远 3 槽承诺直接矛盾。(3) AC 套件已无法承载复杂度 — 5 处 AC 严重弱化（AC-04/05/13/16/17）+ 5 处关键 AC 缺失（_exit_tree disconnect / R8 视觉 4 阶段 / R7 空池 / E9 拖拽中 board_cleared / R4 step 1 终止动画）。系统层缺陷：F3 公式与 R3 实现不一致（装饰文字）；R4 step 3 current_fill_rate 未定义；状态机在 R7 空池路径下死锁。视觉层缺陷：形状幽灵规格完全缺失；R8 取消恢复无时长；1.3× 容器尺寸未验算 44dp。实现层注释错误：_exit_tree 防崩溃理由不准确（Godot 4 自动 invalidate Callable）；Array[Variant] 描述夸大类型错误。Creative-director 裁定：MAJOR REVISION NEEDED — 必须协同修订 #1/#6 GDD + ADR-0001/0002 后再进入实现。
Prior verdict resolved: Yes — 第 1+2 次共 14 条 Blocking 已修复，但本次发现的问题主要是跨文档协议层，是新维度

**Blocking 概要（13 项）**：
- 架构/跨文档（4）：board_cleared 信号源不一致 + 与 #1 R3.5 冲突；slot_consumed/board_cleared 时序契约缺失；Pillar 归属错位；Player Fantasy vs R7 矛盾
- 规则/公式（3）：F3 装饰公式与 R3 实现不一致；R4 current_fill_rate 未定义；状态机 R7 路径死锁
- 视觉/UX（3）：形状幽灵规格缺失；R8 取消恢复时长缺；1.3× 容器尺寸未验算
- 实现细节（1）：_exit_tree disconnect 理由 + Array[Variant] 类型错误描述夸大
- AC（2）：5 处弱化 + 5 处缺失

**跨文档影响**：
- #1 board-state-management.md：明确 board_cleared 不由 BoardState 发射的反向声明
- #6 block-placement-elimination.md：补全形状幽灵视觉规格、E9 拖拽清场路径、slot_consumed/board_cleared 同帧顺序、R2.4 与本 GDD R3 对齐
- ADR-0001：Key Interfaces 增列 board_cleared 发射方与监听方
- ADR-0002：_wire_signals 顺序规约更新

**用户决策**：停止此会话 → /clear 后新会话修订；先通过 /propagate-design-change 评估跨 GDD 影响

## Review — 2026-04-28 — Verdict: NEEDS REVISION → Revised
Scope signal: M
Specialists: game-designer, systems-designer, ux-designer, qa-lead, godot-gdscript-specialist, creative-director
Blocking items: 8 | Recommended: 0
Summary: 第2次全量评审发现8条Blocking：source_slot 同步（B1）；R3/R4 同帧冲突（B2，creative-director裁定 R3 不执行）；REFRESHING 退出条件（B3，数据完成即退出）；缺失1.3×缩放依据（B4，creative-director裁定）；缺少 BoardState 强依赖（B5）；READY 不变量过严（B6）；Array[ShapeData] 不能持 null（B7，改为 Array[Variant]）；board_cleared 信号内存泄漏（B8，新增 _exit_tree disconnect）。8 条全部当场修复，升级为 Revised，待 /design-review 全量重审确认。
Prior verdict resolved: Yes — 第1次评审 NEEDS REVISION → 第2次评审已全部修复，等待重审 (2026-04-28)

## Review — 2026-04-27 — Verdict: NEEDS REVISION → Revised
Scope signal: M
Specialists: game-designer, systems-designer, ux-designer, qa-lead, creative-director
Blocking items: 6 | Recommended: 10
Summary: 候选区 GDD 与 #6 GDD 存在刷新策略互斥（R2.4 vs R3 逐槽补位），F2 公式与 E6 时序矛盾，状态机仅有 2 个状态不足描述有视觉动画的系统，is_empty 字段冗余，拖拽视觉未定义，AC-04/AC-05 不可验证。修订后采用逐槽补位为权威策略，全刷新改为事件驱动（OQ-1 方案 A），状态机扩展至 4 状态，新增 R8 拖拽视觉规则，AC 扩展至 17 条并修复 RNG 测试性。
Prior verdict resolved: N/A — first review

**Blocking 修复清单**：

| # | 阻塞项 | 修复方式 |
|---|--------|---------|
| R1 | #6/#7 刷新策略互斥 | R3 逐槽补位确认为权威，R4 中注明 #6 GDD 需修订对齐 |
| R2 | F2/E6 矛盾 | F2 改为事件驱动（board_cleared 信号），E6 重写为事件时序 |
| R3 | 状态机仅 2 状态 | 扩展至 INITIALIZING/READY/REFRESHING/DESTROYED 4 状态 |
| R4 | is_empty 与 shape==null 冗余 | R5 移除 is_empty 字段，改为派生属性 |
| R5 | 拖拽视觉未定义 | 新增 R8 定义 touch start/drag/place/cancel 四阶段视觉 |
| R6 | AC-04/AC-05 RNG 不可验证 | 增加固定 RNG seed 前置条件，AC-13 拆分为纯逻辑测试 |
