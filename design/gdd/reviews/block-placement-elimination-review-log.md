# Review Log: 方块放置与消除

## Review — 2026-04-21 — Verdict: NEEDS REVISION

**Scope signal:** L  
**Specialists:** game-designer, systems-designer, gameplay-programmer, ux-designer, qa-lead, creative-director  
**Blocking items:** 5 | **Recommended:** 7  
**Prior verdict resolved:** N/A — First review

**Summary:** GDD 设计方向正确，Player Fantasy B+C 框架有效，Pillar 对齐清晰。两个关键阻断：(1) 拖拽锚点完全未定义，多格形状放置代码无法实现；(2) Pillar 2 核心差异化（颜色选择即资源决策）依赖尚未设计的颜色分配策略，Player Fantasy 中的"动手拣货"幻象无机制支撑。此外：消除动画异步 + 软失败检测立即执行导致视觉撕裂（GAME_OVER 在消散动画中弹出）；屏幕边缘取消机制与 iOS/Android 平台安全区硬冲突；F1 公式对 NONE 色格的静默丢失行为无 AC 覆盖。Creative-director 裁定：修复 5 项阻断后即可进入 APPROVED。

**Blocking items:**
1. 拖拽锚点未定义 — 新增 R3.x 定义多格形状拖拽锚点坐标语义
2. 颜色分配策略未设计 — 补充 Provisional 策略（至少：随机权重/可配关卡权重）
3. SOFT_FAIL_CHECK_DELAY=0s 视觉撕裂 — 默认值改为 ≥ CLEARING_ANIM_DURATION + 0.05s
4. EC5 边缘取消与平台安全区冲突 — 改用 DisplayServer.get_display_safe_area() API
5. F1 NONE 色格静默丢失无 AC — 补充显式说明和验收标准
