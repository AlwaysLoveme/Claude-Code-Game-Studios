# Review Log — 输入处理系统 (Input Handler)

## Review — 2026-04-28 — Verdict: APPROVED（第 3 次，精益复核）
Scope signal: M
Specialists: lean（单人分析，无专项代理）
Blocking items: 5 处过时引用 | Recommended: 0
Summary: B6（source_slot 移除）遗漏的 5 处过时引用全部修复：R7.1 _slot_rects→_pending_init_params；Interactions 表移除 set_candidate_slot_rect()；两处下游表 source_slot 注释更正；E5 替换为 reset() 中途 _pending_init_params 清空边界场景。前 8 条 Blocking 全部已验证通过。文档内部无矛盾，升级为 Approved。
Prior verdict resolved: Yes — 第 3 次复核，5 处残留过时引用 → APPROVED (2026-04-28)

## Review — 2026-04-28 — Verdict: NEEDS REVISION → Revised
Scope signal: M
Specialists: game-designer, systems-designer, qa-lead, ux-designer, godot-gdscript-specialist, performance-analyst, creative-director
Blocking items: 8 | Recommended: 9+
Summary: 8 个 Blocking 全部修复：AC-14 参数顺序颠倒（修正）；AC-19 Godot 3 yield 语法（改为 Array 同步断言）；AC-04b 新增右下角精确边界测试；DisplayServer 坐标系不一致（新增 viewport 逻辑像素转换函数说明，所有单位统一为 logical px）；source_slot 从 touch_drag_start 移除（BlockPlacementController 自行做 hit-test，OQ-2 裁定完成）；新增 touch_drag_interrupted 信号 + R4.6「完全松手」判定步骤明确化；InputHandler 挂载位置明确为 GameScene 直接子节点；Dependencies 新增 Pillar 1 信号消费时序契约段落。
Prior verdict resolved: Yes — 第 2 次评审，NEEDS REVISION → Revised (2026-04-28)

## Review — 2026-04-27 — Verdict: NEEDS REVISION → Revised
Scope signal: M
Specialists: game-designer, systems-designer, ux-designer, qa-lead, creative-director
Blocking items: 3 | Recommended: 5

**Blocking items resolved:**
- B1 — `cancel_rect` 在 iPhone SE 上切割棋盘 → F2 公式增加 `min_w/min_h=80px` 保护，窄屏时居中裁剪
- B2 — 多点触控死锁 → 新增 R4.6 明确定义"追踪手指松开后其他手指静默忽略，需重新触摸"
- B3 — `initialize()` 在拖拽中途导致 shape 跳变 → 新增 R2.6 拖拽中延迟初始化（`_pending_init_params`）

**Recommended items resolved:**
- R4 — 信号发射顺序 → 新增 R6.6 明确"同帧内 touch_drag_start 先于 touch_drag_move"
- R2/R3 — AC 精确化 → AC 扩展到 19 条，新增 AC-17（延迟初始化）、AC-18（窄屏 cancel_rect）、AC-19（信号顺序）
- OQ-1 — `Vector2i(col, row)` 约定 → creative-director 裁定与 #6 GDD 一致，保留为权威定义

**Remaining Advisory:**
- R1 — Player Fantasy 章节可进一步丰富感受描述（非阻塞）
- R5 — headless 测试 `_unhandled_input` 不触发（实现时通过直接调用内部方法规避）

Prior verdict resolved: Yes — First review, NEEDS REVISION → Revised (2026-04-27)
