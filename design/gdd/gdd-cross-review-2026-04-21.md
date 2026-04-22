# Cross-GDD Review Report — 《云海航路》

**Date:** 2026-04-21
**GDDs Reviewed:** 2
**Systems Covered:** 棋盘状态管理（Foundation #1）、方块放置与消除（Core #6）
**Entity Registry:** 3 constants checked (GRID_WIDTH / GRID_HEIGHT / CellColor)
**Verdict:** ❌ FAIL — 6 Blocking issues must be resolved before architecture begins

---

## Consistency Issues

### Blocking（架构前必须解决）

**C-B1: CellColor 类型符号全面冲突**

- #1 GDD R1.2: 定义 `CellColor` 枚举（`enum CellColor { NONE=0, BLUE=1, RED=2, GOLD=3 }`），明确"不使用 Godot 内置 `Color` 类型"
- #6 GDD R1.2: `每格持有 CellState = {occupied: bool, color: Color|null}`，使用 Godot Color 类型 + null

影响链：
1. `elimination_occurred` 信号的 `color` 字段类型未定义
2. F1 资源产出公式比较语义不明
3. `ShapeData.color` 类型与 #1 不一致
4. `block_placed` 信号 `color: Color` 需要未定义的类型转换层

→ 修订：#6 全文将 `Color|null` 替换为 `CellState.CellColor`；`color=null` → `CellState.CellColor.NONE`

---

**C-B2: #6 硬编码 8×8 使 #1 的 GRID_WIDTH/HEIGHT 调节旋钮实质失效**

- #1 Tuning Knobs: GRID_WIDTH 6-10, GRID_HEIGHT 6-12（可配置承诺）
- #6 硬编码位置:
  - R1.1: "棋盘为 8×8，共 64 格"
  - R4.2: "全部 **8 个** Cell occupied=true"
  - F4: `fill_rate = occupied_cells / 64`
  - F3: `3 × **8 × 8** × 5 = 960`

→ 修订：将硬编码的 8、64 替换为动态引用（`get_width()`/`get_height()`）

---

**C-B3: fill_rate 公式分母不一致（#6 用 64，#1 用 W×H）**

- #1 F2: `fill_rate = occupied_cells / (GRID_WIDTH × GRID_HEIGHT)`
- #6 F4: `fill_rate = occupied_cells / 64`

若棋盘调整为 6×8（48 格），#6 公式最大值 48/64 = 0.75，软失败阈值 0.85 永远不触发。

→ 修订：#6 F4 改为 `fill_rate = occupied_cells / (GRID_WIDTH × GRID_HEIGHT)`

---

**C-B4: GOLD 颜色在 MVP 中已激活，与 game-concept.md MVP 定义冲突**

- game-concept.md MVP 不含: "第 3 种资源类型（金色矿石）"；MVP 仅含 2 种颜色
- #1 CellColor 枚举: GOLD=3 已定义；AC-04/AC-14 包含 GOLD 操作
- #6 R2.5: 颜色从 {BLUE, RED, GOLD} 等概率随机（1/3）
- #6 R4.5: GOLD→1 矿石（非 Provisional 标注）

结果：MVP 中约 1/3 消除产出矿石，但矿石无 Sink，产生无声资源黑洞，违反 Pillar 1。

→ 修订方案 A（推荐）：#6 R2.5 改为"MVP 阶段颜色从 {BLUE, RED} 各 1/2；GOLD 在 Vertical Slice 引入"；#1 枚举保持不变（数据层预留）

---

### Warnings

**C-W1**: #6 Interactions 接口列表缺少 get_row/get_column/clear_cells（实际被 R4 使用）

**C-W2**: 坐标系符号不一致（#1 用 row/col，#6 用 x/y），Vector2i(row,col) vs Vector2i(col,row) 存在静默错误风险

**C-W3**: #6 Tuning Knobs 中 GRID_WIDTH/HEIGHT 未注明引用 #1 权威值

**C-W4**: #6 Dependencies 将 #1 状态标注为"未设计"，实际已 Approved

---

## Game Design Issues

### Blocking

**D-B1: Pillar 2 命名冲突**

- game-concept.md Pillar 2: "世界通过玩法呼吸——天空之城的世界感必须从机制本身渗透出来"
- #6 Player Fantasy: "Pillar 2（颜色即选择）：拣货感是锚点"

"颜色即选择"是机制描述（Pillar 3 的子集），不是独立支柱。后续 GDD 作者将继承此错误标签，造成设计漂移（关注"颜色机制是否清晰"而非"是否体现云海世界感"）。

→ 修订：#6 Pillar 对齐章节中，将"颜色即选择"作为 Pillar 3 实现手段，说明其如何服务 Pillar 2（世界通过玩法呼吸）

---

**D-B2: game-concept "清场模式/轻惩罚" 与 #6 GAME_OVER 行为断层**

- game-concept.md: "棋盘满了触发**清场模式，轻惩罚，快速重试**"
- #6 R6.3: "软失败后：冻结输入；等待外部重置指令"

"清场"的具体内容（清除什么格、轻惩罚是什么、如何重试）无任何 GDD 定义。GAME_OVER 状态的玩家可见行为（UI、视觉、入口）完全缺失。

→ 修订：game-concept.md 补充"清场模式"机制定义；#6 GAME_OVER 补充最低玩家可见行为规格

---

### Warnings

**D-W1**: DRAGGING 状态存在 3 项隐性认知负担（消除预览缺失、颜色→资源记忆、形状策略），对休闲受众可能过重。后续 #16 GDD 设计时明确是否提供消除行/列高亮预览。

**D-W2**: 等概率随机颜色 + 固定配额目标存在受挫感风险。后续 #11 GDD 设计时配合颜色权重系统。

**D-W3**: CLEARING → REFRESHING 时序不明确（立即触发 vs 等待动画），可能导致新形状在消除动画中出现。

**D-W4**: 候选区"囤积策略"无成本，消解节奏感。

---

## Cross-System Scenario Issues

**Walked:** 最后一块放置触发链 / 软失败体验 / GOLD 在 MVP

**🔴 Scenario 3 (BLOCKER): GOLD 方块在 MVP 产生无声资源黑洞** — 与 C-B4 同根

**⚠️ Scenario 1 (WARNING): CLEARING → REFRESHING 时序** — 与 D-W3 同根

**⚠️ Scenario 2 (WARNING): GAME_OVER 状态玩家可见行为未定义** — 与 D-B2 同根

---

## GDDs Flagged for Revision

| GDD | 原因 | 类型 | 优先级 |
|-----|------|------|--------|
| `block-placement-elimination.md` | CellColor 符号冲突 | Consistency | Blocking |
| `block-placement-elimination.md` | 硬编码 8×8（R1.1/R4.2/F4/F3） | Consistency | Blocking |
| `block-placement-elimination.md` | fill_rate F4 分母 64 → GRID_WIDTH×GRID_HEIGHT | Consistency | Blocking |
| `block-placement-elimination.md` | GOLD/MVP 范围冲突（R2.5 颜色池限定 BLUE/RED） | Consistency+Design | Blocking |
| `block-placement-elimination.md` | Pillar 2 命名修订 | Design | Blocking |
| `block-placement-elimination.md` | GAME_OVER 最低玩家可见行为规格 | Design | Warning |
| `block-placement-elimination.md` | Interactions 接口列表补充 | Consistency | Warning |
| `block-placement-elimination.md` | 坐标系符号统一为 (row, col) | Consistency | Warning |
| `block-placement-elimination.md` | Tuning Knobs 注明引用 #1 权威值 | Consistency | Warning |
| `block-placement-elimination.md` | Dependencies 更新 #1 状态为 Approved | Consistency | Warning |
| `game-concept.md` | 补充"清场模式"机制定义 | Design | Blocking |

---

## Verdict: FAIL

6 个 Blocking 问题必须在架构开始前解决。

### 架构前必须完成的动作

1. **#6 CellColor 类型统一**: 全文 `Color|null` → `CellState.CellColor`
2. **#6 动态尺寸对齐**: 硬编码 8/64 → 动态引用；fill_rate F4 修订
3. **#6 MVP 颜色池限定**: R2.5 改为 BLUE/RED 各 1/2，GOLD 标记 Vertical Slice
4. **#6 Pillar 2 对齐修订**: 修正错误的支柱标签
5. **game-concept.md 清场模式**: 补充机制定义作为 #8 的约束输入
6. **#6 GAME_OVER 最低规格**: 补充玩家可见行为（与 #5 同时处理）

### Recommended Next Steps

- 运行 `/design-review design/gdd/block-placement-elimination.md` 修订 #6 的所有 Blocking 问题
- 更新 game-concept.md 的"清场模式"定义
- 重新运行 `/review-all-gdds` 确认无残留冲突后，运行 `/create-architecture`
