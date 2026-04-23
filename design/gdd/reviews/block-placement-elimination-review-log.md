# Review Log: 方块放置与消除

## Review — 2026-04-22 — Verdict: APPROVED
**第四次评审（full review，5 名专家 + 修订）**

**Scope signal:** L
**Specialists:** game-designer, systems-designer, ux-designer, qa-lead, creative-director
**Blocking items:** 7 → 0（全部修复）| Recommended: 8
**Prior verdict resolved:** 是 — 触发原因为 /review-all-gdds 跨文档评审发现 6 项 Blocking（C-B1/C-B2/C-B3/C-B4/D-B1/D-B2），本次同时解决 2 项新 Blocking（B6 颜色供给可达性、B7 AC 前提条件）

**Summary:** GDD 机制骨架成熟，经 4 轮评审累计解决 17 个 Blocking。本次核心修复：(1) 全文 CellColor 类型统一为 `CellState.CellColor` 枚举；(2) R1.1/R4.2/F3/F4 从硬编码 8/64 改为动态引用 `get_width()/get_height()`；(3) R2.5 MVP 颜色池限定为 BLUE/RED 并补充关卡颜色权重接口需求；(4) Pillar 2 标签修正；(5) R6.3 扩展为 Game Over 独立页面流（棋盘失败动画 → 全屏 Game Over 页）；(6) AC 全表重写，补充前置条件、断言层级、测试类型标注。

---

## Review — 2026-04-21 — Verdict: APPROVED
**第三次评审（lean re-review）**

**Scope signal:** L
**Specialists:** 无（lean 模式，单会话分析）
**Blocking items:** 0 | Recommended: 5
**Prior verdict resolved:** 是 — 第二次评审 5 项 BLOCKING 全部解决

**Summary:** 全部 10 项阻断（两轮评审累计）均已正确写入文件。SOFT_FAIL_CHECK_DELAY=0.30s 数值正确；F1 多行多列公式 `r×W+c×H−r×c` 无负数；F3 补充 N_cells 系数至 960；R3.0 坐标系语义明确；AC13 字段引用修正。GDD 具备实现级精度，8/8 节完整，所有接口契约以 Provisional 明确标注。可交付程序员实现。

---

## Review — 2026-04-21 — Verdict: NEEDS REVISION
**第二次评审（re-review）**

**Scope signal:** L  
**Specialists:** game-designer, systems-designer, ux-designer, gameplay-programmer, qa-lead, creative-director  
**Blocking items:** 5 | **Recommended:** 6  
**Prior verdict resolved:** 部分 — 原 5 项阻断中 2 项未彻底解决（阻断 3 数值错误、阻断 5 AC13 字段引用错误），另新暴露 3 项（F1 负数公式、F3 系数错误、R3.0 坐标系语义）

**Summary:** GDD 整体方向正确，Pillar 对齐清晰，8/8 节完整。本次 5 个阻断均为精确可修项：SOFT_FAIL_CHECK_DELAY 从 0.05s 改为 0.30s（原阻断 3 未解决）；F1 取值范围公式多行多列时产生负数（新发现）；F3 公式漏乘 N_cells 系数（新发现）；R3.0 坐标系跳变语义缺失（原阻断 1 未完全解决）；AC13 引用不存在的字段 yield（原阻断 5 未完全解决）。Advisory 层面：颜色随机与 Pillar 3 的设计张力、情绪弧线为 Emergent Target 非设计保证、多条 AC 可测性待提升。CD 裁定修复 5 项后可进入 APPROVED。

**Blocking items:**
1. SOFT_FAIL_CHECK_DELAY 改为 0.30s（≥ CLEARING_ANIM_DURATION + 0.05s）
2. F1 取值范围 `8+8-N_cross` 改为 `r×W + c×H - r×c`（多行多列时原公式得负数）
3. F3 公式补充 N_cells 系数：实际 ≤960 次而非 192
4. R3.0 补充坐标系转换语义（与候选区 1.3× 放大无关，直接 screen_to_grid 映射）
5. AC13 去除对不存在字段 yield 的引用，改为 cleared_cells color 字段 + 下游 mock 验证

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
