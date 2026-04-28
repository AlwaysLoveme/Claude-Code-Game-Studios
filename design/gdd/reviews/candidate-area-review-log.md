# 候选区 (Candidate Area) — Review Log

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
