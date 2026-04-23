---
name: 游戏项目平台约束 — 云海航路
description: 云海航路的核心技术与 UX 约束，所有设计决策必须符合这些基线
type: project
---

**Why:** 这些约束来自 technical-preferences.md，是所有 UX 规格的硬性边界。

**How to apply:** 每次做交互设计或规格评审时，首先对照这些约束做合法性检查。

---

- 平台：移动端（iOS/Android），竖屏优先
- 输入：触控唯一，无 hover 交互，无 gamepad
- 最小触摸目标：44×44dp（来自 Apple HIG）
- 设备宽度范围：375px（iPhone SE）到 430px（Pro Max）
- 引擎：Godot 4.6，GDScript
- 帧率目标：60fps，16.6ms 帧预算
- Pillar 1：心流至上（每次交互必须有即时可感知的反馈）
- Pillar 3：每次落子都是决策（操作结果必须可预期，而非盲选）
