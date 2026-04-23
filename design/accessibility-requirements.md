# Accessibility Requirements: 云海航路

> **Status**: Committed
> **Author**: ux-designer / producer
> **Last Updated**: 2026-04-22
> **Accessibility Tier Target**: Basic
> **Platform(s)**: iOS / Android
> **External Standards Targeted**:
> - WCAG 2.1 Level A
> - Apple / Google Accessibility Guidelines: Partial
> **Accessibility Consultant**: None engaged
> **Linked Documents**: `design/gdd/systems-index.md`, `design/ux/interaction-patterns.md`

---

## Accessibility Tier Definition

**Basic** — 按键重映射 + 字幕。针对移动端益智游戏最低投入路径。

| 层级 | 功能描述 |
|------|---------|
| **Basic（本项目）** | 触控目标尺寸合规 + 颜色不作为唯一信息传递手段 |
| Standard | Basic + 色盲模式 + 可缩放 UI |
| Comprehensive | Standard + 运动隐影限制 + 全功能设置菜单 |
| Exemplary | Comprehensive + 外部审计 |

> **为什么选 Basic**：云海航路是单人移动益智游戏，无复杂操控或密集时间压力机制。Basic 层级可覆盖核心无障碍风险（色觉/视力），同时保持开发成本可控。后续版本可升级至 Standard（需增加色盲模式）。

---

## 核心承诺（Basic 层级）

### B1 — 触控目标尺寸

- 所有可交互元素最小触摸目标：**44×44 dp**
- 棋盘格单元格尺寸须满足此要求（8×8 网格在最小支持设备 375px 宽时，单格约 40dp — 需在 UX spec 中确认）
- **例外**：装饰性元素（非交互）不适用此规则

### B2 — 颜色非唯一信息载体

- 不得仅靠颜色区分游戏关键信息（方块合法/非法放置反馈须同时有形状/透明度变化）
- 拖拽反馈：合法放置用 α=0.9 半透明 + 绿色叠加；非法放置用 α=0.35 + 红色叠加（已在 GDD #6 TR-place-019 定义）
- 颜色含义须有视觉形式上的冗余编码

### B3 — 文字对比度

- 游戏界面文字与背景对比度 ≥ **4.5:1**（WCAG 2.1 AA 标准）
- 大文字（≥18dp 常规 / ≥14dp 粗体）对比度 ≥ **3:1**

### B4 — 触控无 Hover-Only 交互

- **禁止**任何仅通过悬停触发的交互（移动端无 hover）
- 所有信息披露必须通过点击、长按或拖拽触发

---

## 系统级无障碍注解

| 系统 | # | 无障碍相关要求 | 优先级 |
|------|---|--------------|-------|
| 棋盘状态管理 | #1 | 棋盘格视觉反馈不得仅依赖颜色（形状/图案辅助区分）| P2 |
| 方块放置与消除 | #6 | 拖拽合法/非法反馈：透明度 + 颜色双重编码（已在 GDD 定义）| P1 |
| 游戏 HUD | #8 | HUD 文字对比度 ≥4.5:1；无障碍字号最小 12sp | P1 |
| 设置界面 | #20 | Basic 层仅需触控目标合规；不要求完整设置菜单 | P3 |
| 所有 UI 屏幕 | — | 最小触摸目标 44×44dp | P1 |

---

## 超出 Basic 范围（明确排除）

以下功能在本版本中**不作承诺**（列入以防范围蔓延）：

- 色盲模式（Standard 层级）
- 可缩放 UI 文字（Standard 层级）
- 运动隐影限制（Comprehensive 层级）
- 屏幕阅读器支持（Comprehensive 层级）
- 外部无障碍审计（Exemplary 层级）
- 字幕/旁白（本游戏无对话，不适用）

---

## 豁免记录

以下交互元素经明确设计审议，豁免标准 Basic 层级的 44×44dp 最小触摸目标要求：

| 元素 | 豁免理由 | 审议来源 |
|------|---------|---------|
| 棋盘格（8×8 网格中的单格）| 棋盘格是 DRAG-TO-PLACE（P01）的**悬停目标**，不是独立的触摸起点。拖拽操作始终从候选区 Slot（≥44×44dp）发起，棋盘格仅接收悬停/释放，无需独立满足最小触摸目标。| design/ux/hud.md Accessibility 节 + ux-review 2026-04-23 |

> **注意**：此豁免仅适用于棋盘格作为 P01 拖拽目标的场景。如未来为棋盘格添加独立点击功能（如格子选择/标记），须重新评估 44dp 要求。

---

## 测试计划

| 检查项 | 测试方法 | 阶段 |
|--------|---------|------|
| 触摸目标尺寸 | 在 375px 设备（iPhone SE）截图测量 | UI 实现后 |
| 颜色对比度 | 使用 Colour Contrast Analyser 工具检测 | 视觉设计后 |
| 非颜色信息冗余 | 人工核查：将屏幕转为灰度后游戏可玩 | Beta 测试前 |
| Hover-only 交互 | 代码审查：grep `mouse_entered`/`hover` | 每个 Sprint |

---

## 修订历史

| 日期 | 版本 | 变更 |
|------|------|------|
| 2026-04-22 | 1.0 | 初始创建，Basic 层级承诺，/gate-check pre-production 阶段 |
