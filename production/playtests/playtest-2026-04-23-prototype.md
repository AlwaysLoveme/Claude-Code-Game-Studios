# Playtest Report — 核心消除垂直切片（原型验证）

## Session Info
- **Date**: 2026-04-23（原型游玩 session；报告编纂 2026-06-21）
- **Build**: 原型 `prototypes/core-elimination/` v5.1（独立 Godot 4.6，`_draw()` 渲染）
- **Duration**: 约 1 个 session（6 次拖拽交互迭代 v1→v5.1）
- **Tester**: 开发自测（self-playtest）
- **Platform**: 桌面 Godot 编辑器（鼠标模拟触控）
- **Session Type**: Targeted test — 核心机制验证（非 src/ 生产构建，生产构建尚未可玩）

## Test Focus
验证假设：Block Blast 式方块放置 + 行列消除在 8×8 棋盘上是否有足够手感与策略深度；颜色资源系统（"消除即导航"）是否让放置有目的感。

## First Impressions（前 5 分钟）
- **Understood the goal?** Partially — 放置/消除直觉清晰，但"颜色为何重要"无目标驱动，未传达
- **Understood the controls?** Yes（v5.1 后）— 拖拽手指跟随 + 棋盘幽灵吸附
- **Emotional response**: Engaged（拖拽手感）→ Bored（前期节奏 + 消除反馈不足）
- **Notes**: 拖拽坐标对齐经 6 次迭代才丝滑，暴露 InputHandler 生产复杂度

## Gameplay Flow

### What worked well
- **拖拽手感**：v5.1 后丝滑，< 1 帧延迟（~16ms @ 60fps），形状跟手、网格吸附位置一致
- **基础消除机制**：行列满消除逻辑正确，combo 检测正确
- **双色资源统计**：蓝/红分别计数，显示正确，技术可行

### Pain points
- **消除爽感严重不足** — Severity: High — 仅 0.3s 闪白，缺粒子/震动/音效，玩家反馈"清除没有爽感"
- **前期节奏太慢** — Severity: High — 约 8-12 次放置才接近首次消除，玩家感觉"无聊"
- **颜色决策感未验证** — Severity: High — 无配额目标，双色仅装饰，不影响任何结果

### Confusion points
- 玩家不理解为何要关注方块颜色（缺配额目标牵引）

### Moments of delight
- v5.1 拖拽吸附瞬间的"跟手"感是当前唯一明确正反馈点

## Bugs Encountered
| # | Description | Severity | Reproducible |
|---|-------------|----------|-------------|
| 1 | 拖拽坐标对齐错位（v1–v5 历史）| 已修复（v5.1）| 否（已解决）|
| 2 | Game Over 后重启异常 | 已修复 | 否（已解决）|

*（本 session 无遗留未修复 bug）*

## Feature-Specific Feedback

### 核心放置 + 消除
- **Understood purpose?** Yes
- **Found engaging?** Partially（机制对，反馈弱）
- **Suggestions**: 多层消除动画（格子缩放→闪白→粒子→资源飞入→屏幕微震）+ 音效

### 颜色资源系统（"消除即导航"差异化钩子）
- **Understood purpose?** No — 未验证
- **Found engaging?** No — 0 次观察到玩家主动选择颜色
- **Suggestions**: 必须与 #10 关卡配额系统联合验证，否则双色无意义

## Quantitative Data
- **拖拽响应**：< 1 帧（~16ms）✅
- **消除动画时长**：0.3s 闪白 — 太弱，建议 0.5–0.8s 多层
- **前期首次消除**：约 8-12 次放置 — 太慢
- **颜色主动决策**：0 次观察 — 未验证
- **Features discovered vs missed**：放置/消除/combo 发现；颜色决策意义 missed

## Overall Assessment
- **Would play again?** Maybe — 机制基础扎实，但缺爽感与目标
- **Difficulty**: Too Easy（前期）/ 无配额压力
- **Pacing**: Too Slow（前期节奏）
- **Session length preference**: Good（机制循环时长合理）

## Top 3 Priorities from this session
1. **消除反馈系统（#16）必须独立 GDD + 多层动画 + 音效** — Pillar 4（过关是一场仪式）的核心
2. **前期节奏需关卡设计介入** — 教学关预填棋盘（前 3 关差 1-2 格即可消除），不靠随机
3. **颜色决策感需配额系统（#10/#12）驱动验证** — "消除即导航"差异化钩子尚未验证，建议专项原型

---

## 发现分类（Phase 3 路由）

| 类别 | 发现 | 建议路由 |
|------|------|---------|
| **Design changes** | 消除反馈不足需独立 #16 GDD；前期节奏需关卡设计；"消除即导航"钩子未验证 | `/propagate-design-change design/gdd/block-placement-elimination.md` |
| **Balance** | 前期形状分布过慢（8-12 放置才消除）；fill_rate 加权需调 | `/balance-check shape-library` |
| **Bugs** | 无遗留（拖拽/重启已修复）| — |
| **Polish** | 消除动画时长 0.3s→0.5-0.8s；粒子/震动/音效 | 加入 polish backlog（Polish 阶段）|

---

## 备注

- **来源**：本报告 analyze 模式结构化自 `prototypes/core-elimination/REPORT.md` 的真实游玩观察（2026-04-23 原型 session），非新游玩会话。
- **生产构建状态**：`src/` 目前仅 Foundation 数据层（board-state 8/8 + shape-library 进行中），尚无可玩的垂直切片构建。本报告满足 Pre-Production gate 的 ≥1 次垂直切片验证要求；Polish gate 要求的 ≥3 次 playtest 须在生产构建可玩后补充（含新玩家体验 / 中期系统 / 难度曲线）。
- **Review Mode**: lean — CD-PLAYTEST creative-director gate 跳过。
