# 方块放置与消除 (Block Placement & Elimination)

> **Status**: Approved
> **Author**: User + Claude Agents
> **Last Updated**: 2026-04-21 (Approved after 3 review cycles, 10 blockers resolved)
> **Implements Pillar**: 心流至上（Pillar 1）/ 每次落子都是决策（Pillar 3）
> **Systems Index**: #6 — MVP | Core Layer
> **File**: design/gdd/block-placement-elimination.md

---

## Overview

方块放置与消除是《云海航路》的核心 30 秒游戏循环：玩家通过触控拖放操作将多格方块形状放入 N×M 的云海棋盘，当某一行或列完全填满时，该行/列方块自动消除——消除的方块颜色决定玩家获得哪类资源（燃料/齿轮/矿石）。

本系统是游戏唯一的直接输入界面：玩家的全部策略决策经由这里执行（放在哪里、何时放、优先消除哪种颜色）。它同时作为下游资源系统（颜色资源生成）和反馈系统（方块消除反馈）的事件来源。没有此系统，游戏既无心流，也无决策——它是技术骨架与情感核心的统一体，服务于 Pillar 1（心流至上）和 Pillar 3（每次落子都是决策）。

**与未设计依赖的接口契约（Provisional）**
- 棋盘状态管理 — 提供网格占用状态读写接口
- 方块形状库 — 提供当前方块形状的格坐标偏移列表
- 输入处理系统 — 提供触控拖放事件（拖放起点/终点/当前位置）

---

## Player Fantasy

《方块放置与消除》服务于两种叠加的感受：**节奏演奏（Pillar 1）** 与 **动手拣货（Pillar 2）**。

**核心感受**
玩家不是在"解题"，是在"演奏"。放置→消除→新形状出现，这套循环有内在的节拍：每次行/列消除是一个乐句的收尾，下一块形状到来是新旋律的开头。棋盘不是谜题，是乐谱——节奏感本身让人想继续放。

消除的那一刻也是"选材"的一刻：蓝色方块消了，舱里进了燃料；红色消了，齿轮仓满了一格。玩家在云海里动手拣货——形状不是障碍，是有颜色的原料，落在哪里决定拿走什么。这个质感给每次放置加了选择的重量，哪怕决策本身只用两秒。

**情绪弧线**
- **稳定期**：棋盘空间宽裕，节奏顺畅 → 感受：行云流水
- **收紧期**：空间压缩，消除难度上升 → 感受：全神贯注，就差一块
- **释放峰**：多行/列同时消除，粒子爆发，资源闪入舱位 → 感受：对，就是这块！
- **回落**：新形状出现，节奏重置，下一周期开始

**Pillar 对齐**
- **Pillar 1（心流至上）**：节奏演奏是骨架——连续输入→即时反馈→心流维持
- **Pillar 2（颜色即选择）**：拣货感是锚点——颜色选择在放置决策里已发生，不是事后奖励
- **Pillar 3（每次落子都是决策）**：由后续 Detailed Design 承接；Player Fantasy 强调"意图"和"节奏"，不强调压力

**参照游戏**
- *Block Blast*：清行的轻响、连消加速感的节奏骨架
- *Alto's Odyssey*：不同压力状态下的饱和度控制手法
- *Spiritfarer*：每次消除都有材质属性的"选材"质感

---

## Detailed Design

### Core Rules

**R1 网格状态定义**
- R1.1 棋盘为 8×8，坐标原点 (0,0) 左上角，列 x∈[0,7]，行 y∈[0,7]，共 64 格
- R1.2 每格持有 `CellState = {occupied: bool, color: Color|null}`；Color ∈ {BLUE, RED, GOLD, NONE}
- R1.3 棋盘初始全空（occupied=false，color=null）

**R2 候选区规则**
- R2.1 候选区同时持有 3 个 Slot（Slot 0/1/2），每个 Slot 持有一个 Polyomino（形状+颜色）
- R2.2 初始及刷新时，从形状库随机抽取 3 个 Polyomino 分别填入 Slot 0-2（允许重复）
- R2.3 每个 Slot 放置后变为 Empty；无法将形状放回 Slot
- R2.4 **刷新触发**：当且仅当 3 个 Slot 全为 Empty 时，立即生成新一组 3 个形状
- R2.5 **颜色分配（Provisional）**：生成新形状时，每个 Polyomino 的颜色从 {BLUE, RED, GOLD} 等概率独立随机选取（各 1/3）；NONE 不作为候选区生成颜色。此策略为 Provisional——颜色/资源类型定义 GDD 与方块形状库 GDD 完成后，关卡级颜色权重配置将在此处替换等概率随机

**R3 放置规则**
- R3.0 **拖拽锚点（Anchor Cell）**：玩家初次触碰 Slot 内形状时，触碰点所在的 Polyomino 格（或最近的格）记为锚点格（anchor cell）；拖拽过程中，`screen_to_grid(finger_pos)` 所得坐标即为锚点格在棋盘上的映射位置，形状其余格以锚点格为基准按固定偏移渲染；若 `screen_to_grid` 返回 `(-1,-1)`（越界），锚点格保持上一帧的有效坐标不变。**坐标系说明**：`screen_to_grid` 直接将手指屏幕坐标映射到棋盘格，与候选区的 1.3× 放大显示尺寸无关——手指在哪、锚点格就在棋盘的哪一格，不做缩放补偿
- R3.1 玩家拖拽非 Empty Slot 中的形状到棋盘目标位置
- R3.2 **合法放置**：Polyomino 每格均在边界内 且 对应 Cell.occupied=false
- R3.3 **非法放置**：任意格越界或 occupied=true → 形状原路返回 Slot，不执行
- R3.4 合法放置执行顺序：(a) 写入棋盘；(b) Slot 标记 Empty；(c) 触发消除检测 R4

**R4 消除触发与执行**
- R4.1 每次合法放置后立即检测全部行与列
- R4.2 消除条件：该行/列全部 8 个 Cell occupied=true
- R4.3 收集满足消除条件的行集合 ClearRows 和列集合 ClearCols
- R4.4 **同时消除**：ClearRows 与 ClearCols 所有格在同一帧内并行结算；行列交叉格**仅计一次资源**
- R4.5 资源产出：BLUE→1 燃料，RED→1 齿轮，GOLD→1 矿石（每格各计一次）
- R4.6 执行顺序：(a) 记录消除格颜色；(b) 重置为空；(c) 发射 `elimination_occurred` 信号；(d) 播放消除动画（**不阻塞逻辑**）

**R5 候选区刷新**
- R5.1 消除结算完成后检测：若全部 Slot Empty → 执行刷新（R2.4）
- R5.2 若仍有非 Empty Slot → 不刷新，直接进入软失败检测 R6

**R6 软失败检测**
- R6.1 触发时机：(a) 合法放置后消除结算完成；(b) 候选区刷新完成后
- R6.2 判定：对每个非 Empty Slot，遍历棋盘所有 anchor 坐标做合法性检查；**若无任何 Slot 有合法放置位** → 软失败
- R6.3 软失败后：发射 `soft_fail_triggered` 信号；冻结输入；等待外部重置指令

### States and Transitions

| 状态 | 描述 |
|------|------|
| IDLE | 候选区显示形状，等待玩家触控 |
| DRAGGING | 形状跟随手指，棋盘高亮合法落点 |
| PLACING | 松手后执行合法性检查与放置写入 |
| CLEARING | 消除动画播放（逻辑已完成，视觉异步） |
| REFRESHING | 生成新一组 3 个形状 |
| CHECKING_FAIL | 执行软失败检测 |
| GAME_OVER | 软失败触发，输入冻结 |

| 当前状态 | 触发条件 | 目标状态 |
|----------|----------|----------|
| IDLE | 按下非 Empty Slot | DRAGGING |
| DRAGGING | 松手 + 位置合法 | PLACING |
| DRAGGING | 松手 + 位置非法 | IDLE（形状回 Slot）|
| DRAGGING | 取消（滑出屏幕等）| IDLE（形状回 Slot）|
| PLACING | 有行/列满足消除 | CLEARING |
| PLACING | 无消除 + 有非 Empty Slot | CHECKING_FAIL |
| PLACING | 无消除 + 全 Slot Empty | REFRESHING |
| CLEARING | 仍有非 Empty Slot | CHECKING_FAIL |
| CLEARING | 全 Slot Empty | REFRESHING |
| REFRESHING | 新形状生成完毕 | CHECKING_FAIL |
| CHECKING_FAIL | 存在合法放置位 | IDLE |
| CHECKING_FAIL | 无任何合法放置位 | GAME_OVER |
| GAME_OVER | 外部 reset 指令 | IDLE |

### Interactions with Other Systems

**上游依赖（流入本系统）**

| 系统 | 接口（Provisional）| 数据方向 |
|------|-------------------|---------|
| 棋盘状态管理 | `get_cell(row, col) → CellState`<br>`set_cell(row, col, CellState)` | 本系统读写格状态 |
| 方块形状库 | `get_shapes(count: int) → Array[ShapeData]`<br>ShapeData = {cells: Array[Vector2i], color: Color} | 本系统请求新形状 |
| 输入处理系统 | `screen_to_grid(pos: Vector2) → Vector2i`（越界返 (-1,-1)）<br>信号：touch_drag_start/move/end | 本系统消费触控事件 |

**下游输出（本系统发射）**

| 信号 | 接收系统 | 数据 |
|------|---------|------|
| `elimination_occurred` | 颜色资源生成 | cleared_cells: Array[{row,col,color}], combo_count: int |
| `cells_cleared` | 方块消除反馈 | cleared_cells + 位置信息（粒子/音效用）|
| `block_placed` | 方块消除反馈 | position: Vector2i, color: Color（放置音效用）|
| `soft_fail_triggered` | 棋盘满/软失败 | 无额外数据 |

所有信号均以 Godot 信号系统实现；本系统不直接持有下游系统引用。

---

## Formulas

**F1 单次消除资源产出**
```
fuel_yield  = |{c ∈ cleared_cells | c.color = BLUE}|
gear_yield  = |{c ∈ cleared_cells | c.color = RED}|
ore_yield   = |{c ∈ cleared_cells | c.color = GOLD}|
```
变量定义：
- `cleared_cells`：本次消除结算的格集合（行列交叉格已去重，见 R4.4）
- `|…|`：集合基数（元素数量）
- color=NONE 的格不产出任何资源（三项 yield 均计 0）

取值范围：
- 单行消除（r=1, c=0）：1×8 = 8 格
- 单列消除（r=0, c=1）：1×8 = 8 格
- r 行 + c 列同时消除：r×8 + c×8 - r×c 格
  - 典型（r=1, c=1）：8+8-1 = 15 格
  - 极端（r=8, c=8）：64+64-64 = 64 格（全盘清除，见 EC2）
- 理论最大：64 格（全盘消除，极罕见）

**F2 连消数**（传递给下游系统）
```
combo_count = |ClearRows| + |ClearCols|
```
变量定义：
- `ClearRows`：本次放置触发消除的行集合
- `ClearCols`：本次放置触发消除的列集合

取值范围：0（无消除）/ 典型 1-2 / 理论最大 16（同时清 8 行 8 列）

**F3 软失败检测复杂度**（工程参考）
```
T_check = S × W × H × N_cells ≤ 3 × 8 × 8 × 5 = 960 次格读取
```
变量定义：
- `S`：非 Empty Slot 数量（1–3）
- `W × H`：棋盘尺寸（8×8 = 64 个 anchor 坐标）
- `N_cells`：每个 Polyomino 的格数（最大形状 5 格）
- 每个 anchor 坐标需对形状所有格做边界 + occupied 检查，故乘以 N_cells

每次触发 ≤960 次格读取（GDScript 哈希读取约 0.1ms），无性能风险。

**F4 棋盘填满率**（调优监控指标）
```
fill_rate = occupied_cells / 64
```
fill_rate ≥ 0.85 通常预示软失败即将触发（调优参考值，非硬规则）。

**示例计算**
> 场景：放置后触发第 3 行和第 2 列同时消除，交叉格 (3,2) 颜色=BLUE
> - cleared_cells = 8（行）+ 8（列）− 1（交叉去重）= 15 格
> - fuel_yield = 假设 15 格均为 BLUE → 15 燃料
> - combo_count = |{3}| + |{2}| = 2

---

## Edge Cases

**EC1 放置格与消除格重叠**
场景：玩家放置的形状恰好填满某行/列，该形状的部分格属于被消除的行/列。
处理：合法。放置格先写入棋盘（R3.4a），消除检测再运行（R4.1）。形状自己的格参与消除计算，资源正常产出。

**EC2 全棋盘消除（64 格全清）**
场景：一次放置触发 8 行 + 8 列同时消除，所有 64 格被清空。
处理：合法，正常执行。消除后棋盘全空，软失败检测必然通过（空棋盘任何形状均可放置）。无需特殊处理。

**EC3 消除动画进行中玩家拖下一块**
场景：CLEARING 状态下玩家开始触控候选区。
处理：CLEARING 状态期间输入不响应；CLEARING → CHECKING_FAIL → IDLE 后恢复。理由：防止视觉层与逻辑层时序不一致；消除动画 ≤0.3s，不影响节奏。

**EC4 多点触控（第二根手指落下）**
场景：DRAGGING 状态中第二根手指触碰屏幕。
处理：忽略第二个 touch 事件；仅追踪第一个 finger_id 的 drag_move/drag_end。

**EC5 手指滑出屏幕边界**
场景：DRAGGING 状态中手指滑出屏幕边缘，系统未收到 drag_end。
处理：监听 drag_move position 是否超出 `DisplayServer.get_display_safe_area()` 返回的安全矩形（Rect2i）；超出即主动触发取消——形状返回 Slot，回到 IDLE。使用平台安全区 API 而非硬编码像素值，以正确处理刘海、Home 条及各设备分辨率差异。`CANCEL_EDGE_MARGIN` 调节旋钮用于在安全区边界外追加额外容差（默认 20dp）。

**EC6 候选区刷新与软失败时序**
场景：放置第 3 个 Slot 后消除完成，刷新生成新形状，新形状无合法落点。
处理：PLACING → CLEARING → REFRESHING → CHECKING_FAIL → GAME_OVER。软失败检测**必须在刷新完成后**执行——刷新前候选区为空，无形状可检测。

**EC7 最后 1 个 Slot 无法放置**
场景：2 个 Slot 已放置，最后 1 个 Slot 形状无法放入棋盘。
处理：R6.2 仅检测非 Empty Slot；1 个 Slot 无法放置即判定为软失败，不等候选区全空。

**EC8 形状库返回空集合**
场景：刷新时形状库无法提供形状（不应发生的防御情况）。
处理：记录错误日志，不进入 GAME_OVER（避免误判）。候选区保持当前状态，等待下次刷新尝试。

---

## Dependencies

**上游依赖（本系统依赖的系统）**

| 系统 | 依赖内容 | GDD 状态 | 接口状态 |
|------|---------|---------|---------|
| 棋盘状态管理（#1）| `CellState` 读写接口 | 未设计 | **Provisional**（契约见 Section C Interactions）|
| 方块形状库（#2）| `get_shapes(count)` 接口、`ShapeData` 结构 | 未设计 | **Provisional**（契约见 Section C Interactions）|
| 输入处理系统（#5）| 触控拖放事件、`screen_to_grid()` 坐标映射 | 未设计 | **Provisional**（契约见 Section C Interactions）|

> 三个上游依赖均未设计。本文件的 Provisional 接口契约是后续设计这三个系统时的约束输入——它们的 GDD 必须满足 Section C Interactions 中的接口规格。

**下游被依赖（依赖本系统的系统）**

| 系统 | 消费内容 |
|------|---------|
| 颜色资源生成（#9）| `elimination_occurred` 信号（cleared_cells, combo_count）|
| 方块消除反馈（#16）| `cells_cleared` 信号；`block_placed` 信号 |
| 棋盘满/软失败（#8）| `soft_fail_triggered` 信号 |
| 新手引导（#24）| 依赖本系统可玩状态进行教学演示（Vertical Slice 阶段）|

**与同层系统的协调关系**

| 系统 | 协调点 |
|------|-------|
| 方块候选区（#7）| 本系统消费候选区形状并通知 Slot Empty；候选区负责 UI 渲染 |
| 游戏主 HUD（#15）| HUD 读取棋盘填满率做视觉反馈，不直接依赖本系统信号 |

---

## Tuning Knobs

| 调节旋钮 | 默认值 | 安全范围 | 影响哪个游戏体验 |
|---------|-------|---------|--------------|
| `GRID_WIDTH` | 8 | 6–10 | 棋盘横向空间；越小越难放置 |
| `GRID_HEIGHT` | 8 | 6–12 | 棋盘纵向空间；竖屏建议 ≥ 宽度 |
| `CANDIDATE_SLOT_COUNT` | 3 | 2–4 | 玩家同时可用的形状数量；越多越有选择余地 |
| `CLEARING_ANIM_DURATION` | 0.25s | 0.1–0.5s | 消除动画时长；过短失去反馈感，过长打断节奏 |
| `DRAG_SNAP_THRESHOLD` | 24dp | 16–40dp | 手指与格中心的最大吸附距离；影响放置精准感 |
| `DRAG_GHOST_VALID_ALPHA` | 0.9 | 0.7–1.0 | 合法落点时形状预览透明度 |
| `DRAG_GHOST_INVALID_ALPHA` | 0.35 | 0.2–0.5 | 非法落点时形状预览透明度 |
| `CANCEL_EDGE_MARGIN` | 20px | 10–40px | 手指滑出屏幕边缘触发取消的阈值（见 EC5）|
| `SOFT_FAIL_CHECK_DELAY` | 0.30s | CLEARING_ANIM_DURATION + 0.05s 为下界 | 软失败检测在消除结算后延迟执行的时长；必须 ≥ CLEARING_ANIM_DURATION（0.25s）+ 0.05s 缓冲，确保消除动画完整播放后再判定 GAME_OVER；低于此值会导致 GAME_OVER 在消除动画进行中弹出 |

---

## Visual/Audio Requirements

**视觉需求**
- 空格显示轻微网格线（透明度 20%，不干扰颜色方块辨认）
- 方块颜色：BLUE = #4A9EE8（燃料蓝），RED = #E85050（齿轮红），GOLD = #F0B830（矿石金）——与 art-bible 颜色系统对齐
- 拖拽幽灵：有效位置原色（α=0.9）；无效位置红色叠加（α=0.35）
- 消除动画：行/列格从中心向两端消散，持续 0.25s；格消除后短暂闪白再恢复透明
- 消除粒子：沿消除格向上喷射，颜色匹配消除格颜色，持续 0.4s（由方块消除反馈系统实现）

**音频需求**
- 放置音效：轻质木块落下声，音量按格数线性缩放（1格低→5格高）
- 消除音效：铃声 + 齿轮混合；combo_count ≥ 2 时音调上扬一个全音
- 无效放置：低沉短促弹回声（不惩罚性）
- 候选区刷新：轻柔纸牌翻动声
- 所有音效经由音频系统路由（Vertical Slice 阶段接入）

---

## UI Requirements

- 棋盘渲染区：屏幕中央，宽度 = 屏幕宽度 × 0.9，高度自适应（8格×格尺寸）
- 每格实际尺寸：约 36-40dp（受屏幕宽度限制）；候选区形状按 1.3× 放大展示以提升可见性
- 候选区：棋盘下方，3 个 Slot 水平均分排列
- 棋盘边框：拖拽时发光，颜色跟随当前形状颜色（α=0.4）
- 拖拽取消：无专用按钮——手指滑出屏幕边缘（±20px 外）触发取消（见 EC5）

---

## Acceptance Criteria

| # | 测试场景 | 通过条件 | 优先级 |
|---|---------|---------|-------|
| AC1 | 将形状拖入空棋盘合法位置并松手 | 形状写入棋盘，Slot 变 Empty，棋盘渲染更新 | P0 |
| AC2 | 将形状拖入有重叠格的位置并松手 | 形状返回原 Slot，棋盘不变，无错误日志 | P0 |
| AC3 | 放置形状后某一行全部占满 | 该行清空，`elimination_occurred` 发射，资源计数增加 | P0 |
| AC4 | 放置后某行和某列同时满 | 两者同时清除，交叉格颜色仅计一次资源 | P0 |
| AC5 | 放置第 3 个形状（候选区全空）| 消除结算后立即生成新一组 3 个形状 | P0 |
| AC6 | 新形状生成后无任何合法放置位 | `soft_fail_triggered` 发射，输入冻结 | P0 |
| AC7 | CLEARING 状态下触碰候选区 | 无响应，CLEARING 不提前中止 | P1 |
| AC8 | 拖拽时第二根手指触碰屏幕 | 第一根手指拖拽不中断 | P1 |
| AC9 | 手指滑出屏幕边缘 | 形状返回 Slot，系统回到 IDLE | P1 |
| AC10 | 放置触发全棋盘消除（64 格）| 棋盘清空，候选区刷新，无崩溃 | P2 |
| AC11 | 在 iPhone SE（375px）上放置形状 | 棋盘格和候选区均可正常触控，无误触 | P1 |
| AC12 | 60fps 下连续放置 50 次（含消除）| 无掉帧（≤16.6ms/frame），软失败检测无卡顿 | P1 |
| AC13 | 消除包含 color=NONE 格的行/列 | `elimination_occurred` 信号的 `cleared_cells` 数组中，color=NONE 的格其 color 字段值为 NONE；下游颜色资源生成系统对这些格的燃料/齿轮/矿石 yield 计算结果均为 0；可通过 GUT 注入 mock 信号验证 | P1 |

---

## Open Questions

1. **棋盘尺寸最终确定**：本文使用 8×8 作为工作值。棋盘状态管理 GDD 完成后需对齐。
2. **颜色分配策略**：BLUE/RED/GOLD 如何分配给候选形状？是否有关卡级别的颜色权重配置？（颜色/资源类型定义 + 方块形状库 GDD 待决）
3. **连消奖励是否需要倍率**：目前 combo_count 传递给颜色资源生成，是否在该系统处理倍率，或本系统直接应用倍率？（颜色资源生成 GDD 待决）
4. **候选区形状预览尺寸**：1.3× 放大系数需原型测试验证是否足够易于触控。
