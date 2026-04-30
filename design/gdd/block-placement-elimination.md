# 方块放置与消除 (Block Placement & Elimination)

> **Status**: Revised（2026-04-29 — 候选区 GDD #7 第 3 次评审主修订引发的 Step 2 跨文档同步：board_cleared 信号定义 + R3.4 同帧时序契约 + R2.4/R5 刷新策略对齐 + R8 形状幽灵规格 + 下游表追加 board_cleared 接收方）
> **Author**: User + Claude Agents
> **Last Updated**: 2026-04-29（Step 2 同步修订；原 Approved 状态于 2026-04-22 第 4 次评审）
> **Implements Pillar**: 心流至上（Pillar 1）/ 每次落子都是决策（Pillar 3）/ 世界通过玩法呼吸（Pillar 2）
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
- **Pillar 2（世界通过玩法呼吸）的感知入口**：拣货感是锚点——消除燃料蓝（飞船燃料进舱）、消除齿轮红（机械零件入库），每次消除都是云海世界的实物拣货，不是抽象数字奖励；"颜色即选择"是实现这一感知的机制手段，属于 Pillar 3 的执行层
- **Pillar 3（每次落子都是决策）**：由后续 Detailed Design 承接；Player Fantasy 强调"意图"和"节奏"，不强调压力

**参照游戏**
- *Block Blast*：清行的轻响、连消加速感的节奏骨架
- *Alto's Odyssey*：不同压力状态下的饱和度控制手法
- *Spiritfarer*：每次消除都有材质属性的"选材"质感

---

## Detailed Design

### Core Rules

**R1 网格状态定义**
- R1.1 棋盘为 `GRID_WIDTH × GRID_HEIGHT`（默认 8×8），坐标原点 (0,0) 左上角，列 x∈[0,GRID_WIDTH-1]，行 y∈[0,GRID_HEIGHT-1]，共 `GRID_WIDTH × GRID_HEIGHT` 格（默认 64 格）；棋盘尺寸通过调节旋钮配置，实际值由 #1 BoardState 的 `get_width()`/`get_height()` 接口读取
- R1.2 每格持有 `CellState = {occupied: bool, color: CellState.CellColor}`；`CellColor` 枚举定义在 `CellState` 类内部（`enum CellColor { NONE=0, BLUE=1, RED=2, GOLD=3 }`），与 #1 GDD R1.2 保持一致；**不使用 Godot 内置 `Color` 类型**——颜色在此仅为资源类型标识符，渲染颜色值的映射由表现层维护
- R1.3 棋盘初始全空（occupied=false，color=CellState.CellColor.NONE）

**R2 候选区规则**
- R2.1 候选区同时持有 3 个 Slot（Slot 0/1/2），每个 Slot 持有一个 Polyomino（形状+颜色）；**候选区生命周期由 #7 candidate-area.md 拥有**——本节仅描述 #6 与候选区的交互职责
- R2.2 候选区初始填充由 #7 R2 自行执行（调用 `ShapeLibrary.get_shapes(3, 0.0)`）；本系统不参与初始填充
- R2.3 每个 Slot 放置后由本系统调用 `candidate_area.consume(slot_index)` 通知候选区置空；无法将形状放回 Slot
- R2.4 **刷新策略权威定义在 #7 R3/R4**（2026-04-29 修订对齐）：
  - **R3 逐槽补位**：每次本系统调用 `candidate_area.consume(slot_index)` 后，候选区在 R3.5 时序契约保护下立即补 1 个新形状到该槽位（除非本次放置同帧触发 board_cleared，则补位推迟由 R4 接管）
  - **R4 全量刷新**：仅在本系统 emit `board_cleared`（即本次放置导致 `BoardState.get_occupied_count() == 0`）时，候选区监听该信号执行 3 槽全量刷新
  - **本节先前的"3 个 Slot 全为 Empty 才刷新"已废弃**——理由：先前策略与 #7 R3 逐槽补位互斥，第 3 次评审裁定 #7 为权威文档（候选区生命周期所有者）
- R2.5 **颜色分配**：生成新形状时，每个 Polyomino 的颜色按以下规则分配：
  - **MVP 阶段**：从 {BLUE, RED} 各 1/2 概率独立随机选取；NONE 不作为候选区生成颜色。GOLD 在 Vertical Slice 阶段引入（与 game-concept.md MVP 定义对齐：MVP 仅含 2 种颜色资源）。
  - **Vertical Slice 及后续**：从 {BLUE, RED, GOLD} 按关卡级颜色权重配置选取。
  - **关卡颜色权重接口需求（对方块形状库 GDD #2 的约束）**：方块形状库 (#2) 必须提供关卡级颜色权重配置接口（如 `set_color_weights(weights: Dictionary[CellState.CellColor, float])`），以支持不同关卡调整各颜色出现概率——确保玩家在追求特定资源配额时有真实的能动性（Pillar 3：每次落子都是决策），不退化为纯粹等待随机分配。

**R3 放置规则**
- R3.0 **拖拽锚点（Anchor Cell）**：玩家初次触碰 Slot 内形状时，触碰点所在的 Polyomino 格（或最近的格）记为锚点格（anchor cell）；拖拽过程中，`screen_to_grid(finger_pos)` 所得坐标即为锚点格在棋盘上的映射位置，形状其余格以锚点格为基准按固定偏移渲染；若 `screen_to_grid` 返回 `(-1,-1)`（越界），锚点格保持上一帧的有效坐标不变。**坐标系说明**：`screen_to_grid` 直接将手指屏幕坐标映射到棋盘格，与候选区的 1.3× 放大显示尺寸无关——手指在哪、锚点格就在棋盘的哪一格，不做缩放补偿
- R3.1 玩家拖拽非 Empty Slot 中的形状到棋盘目标位置
- R3.2 **合法放置**：Polyomino 每格均在边界内 且 对应 Cell.occupied=false
- R3.3 **非法放置**：任意格越界或 occupied=true → 形状原路返回 Slot，不执行
- R3.4 合法放置执行顺序：(a) 写入棋盘；(b) **调用 `candidate_area.consume(slot_index)`**（候选区内部 emit `slot_consumed`，并按 #7 R3 启动逐槽补位流程，补位决定通过 `call_deferred` 推迟到信号阶段结束）；(c) 触发消除检测 R4；(d) **检查 `board_state.get_occupied_count() == 0`**——若为真，emit `board_cleared`（候选区监听此信号执行 R4 全量刷新）

  **R3.4.1 — Signal Emission Ordering Contract（同帧时序契约）**：

  本系统是 `slot_consumed` 与 `board_cleared` 同帧顺序的责任方（#7 R3.5 定义的契约由本系统实现层保证）：

  | 信号 | emit 顺序 | 实现机制 |
  |------|---------|---------|
  | `slot_consumed(slot_index)` | **第一** | R3.4 step (b) 调用 `candidate_area.consume()` 内部 emit |
  | `board_cleared` | **紧随其后**（同帧）| R3.4 step (d) 在消除结算后判定并 emit；**仅在本次放置导致棋盘清空时才 emit**（即非每次放置都 emit） |

  **违约后果**：若反序 emit（先 `board_cleared` 后 `slot_consumed`），候选区会在 R4 全量刷新后再补 1 个形状到已被覆盖的槽位，导致逻辑层"刷新-覆盖"噪声且违反 #7 R3.5 契约。**本契约由 R3.4 执行顺序的**(b)早于(d)** 的硬序保证**——并由集成测试覆盖（#7 AC-22 / 本 GDD AC-14 待补，见 Acceptance Criteria）。
- R3.5 **不持有候选区强引用**：本系统通过 `@export var candidate_area: CandidateArea` 由 GameScene 注入候选区引用；不通过场景树查找——遵循依赖注入原则（ADR-0002）。

**R4 消除触发与执行**
- R4.1 每次合法放置后立即检测全部行与列
- R4.2 消除条件：该行全部 `GRID_WIDTH` 个 Cell（或该列全部 `GRID_HEIGHT` 个 Cell）均为 occupied=true
- R4.3 收集满足消除条件的行集合 ClearRows 和列集合 ClearCols
- R4.4 **同时消除**：ClearRows 与 ClearCols 所有格在同一帧内并行结算；行列交叉格**仅计一次资源**
- R4.5 资源产出：BLUE→1 燃料，RED→1 齿轮，GOLD→1 矿石（每格各计一次）
- R4.6 执行顺序：(a) 记录消除格颜色；(b) 重置为空；(c) 发射 `elimination_occurred` 信号；(d) 播放消除动画（**不阻塞逻辑**）

**R5 候选区刷新（权威定义在 #7 R3/R4，本节描述 #6 触发职责）**
- R5.1 **逐槽补位**：在 R3.4 step (b) 调用 `candidate_area.consume(slot_index)` 时由 #7 R3 自行执行；本系统无需主动触发
- R5.2 **全量刷新**：在 R3.4 step (d) 本系统 emit `board_cleared` 时由 #7 R4 监听并执行；本系统**仅 emit 信号**，不直接刷新候选区数据
- R5.3 **进入软失败检测 R6 的时机**：
  - 普通路径（无 board_cleared）：R3.4 step (c) 消除结算完成 → 候选区已通过 R3 完成逐槽补位 → 进入 R6 检测
  - 棋盘清空路径（emit board_cleared）：R3.4 step (d) emit `board_cleared` 后等待候选区 emit `candidate_area_refreshed` 信号 → 进入 R6 检测（**确保 R4 全量刷新已完成才检测，避免在空候选区上误判软失败**）
- R5.4 **本节先前"全部 Slot Empty 才刷新"已废弃**（与 R2.4 同步），刷新职责完全转移至 #7

**R6 软失败检测**
- R6.1 触发时机：(a) 合法放置后消除结算完成；(b) 候选区刷新完成后
- R6.2 判定：对每个非 Empty Slot，遍历棋盘所有 anchor 坐标做合法性检查；**若无任何 Slot 有合法放置位** → 软失败
- R6.3 软失败后执行序列（参考 Block Blast 风格）：
  - (a) 发射 `soft_fail_triggered` 信号（无额外数据）
  - (b) 冻结全部输入
  - (c) **棋盘失败动画**（约 0.6–0.8s）：全部占用格逐行从下至上闪烁灰暗（或碎裂消散），棋盘整体渐变至深色遮罩，视觉传达"空间已满，无法继续"——由方块消除反馈（#16）实现视觉细节；本系统发射 `game_over_animation_requested` 信号触发之
  - (d) 动画结束后跳转 **Game Over 独立页面**（全屏覆盖）；发射 `game_over_screen_requested` 信号，由游戏主 HUD（#15）或专属 Game Over 界面接收并展示
  - (e) Game Over 页面最低规格：本局资源收集量统计显示 + **"重新开始"主按钮**（P0）。可选（Vertical Slice）："返回主菜单"次按钮
  - (f) 玩家点击"重新开始"后：发射外部 reset 指令 → 清空棋盘（全格重置为空）→ 清空候选区 → 触发候选区刷新（R2.4）→ 系统回到 IDLE 状态
- R6.4 **信号扩展（GAME_OVER + 候选区交互）**：
  - `game_over_animation_requested`：发射给 #16，触发棋盘失败动画；无额外数据
  - `game_over_screen_requested`：发射给 #15，请求显示 Game Over 页面；携带 `resource_stats: Dictionary`（本局各色资源收集量）
  - `board_cleared`（**2026-04-29 新增**，由 R3.4 step (d) 发射）：
    - **接收方**：#7 候选区（监听此信号触发 R4 全量刷新）
    - **触发条件**：本系统在放置结算流程末尾检查 `board_state.get_occupied_count() == 0` 为真时 emit；非每次放置都 emit，仅"本次放置导致棋盘清空"才发射
    - **携带数据**：无（候选区收到后自行调用 `_get_fill_rate()` 计算 fill_rate=0.0）
    - **同帧时序**：必须在 `slot_consumed`（候选区 emit）之后同帧 emit——见 R3.4.1 契约
    - **来源决定**：信号源是本系统而非 #1 BoardState（#1 GDD R3.5 明确 BoardState 不发射信号），ADR-0001 纯数据层定位的合规实现
  - 本系统不直接持有 #15/#16/#7 引用，所有通信经由 Godot 信号系统（`candidate_area` 是例外——通过依赖注入持有以调用 `consume()`，但消费侧的反向回调仍走信号）

### States and Transitions

| 状态 | 描述 |
|------|------|
| IDLE | 候选区显示形状，等待玩家触控 |
| DRAGGING | 形状跟随手指，棋盘高亮合法落点 |
| PLACING | 松手后执行合法性检查与放置写入 |
| CLEARING | 消除动画播放（逻辑已完成，视觉异步） |
| AWAITING_CANDIDATE_REFRESH | （**2026-04-29 新增**）emit `board_cleared` 后等待 #7 候选区 emit `candidate_area_refreshed`，再进入 CHECKING_FAIL |
| CHECKING_FAIL | 执行软失败检测 |
| GAME_OVER | 软失败触发，输入冻结 |

> **关于 REFRESHING 状态的废弃**：先前版本的 REFRESHING（"生成新一组 3 个形状"）建立在"#6 主动刷新候选区"的废弃模型上。修订后候选区刷新由 #7 自治执行（R3 逐槽补位 + R4 监听 board_cleared），#6 只是触发方。原 REFRESHING 状态拆分为：(a) 不需要等待——R3 逐槽补位为同帧操作，#6 在 R3.4 step (b) 调用后立即继续；(b) 需要等待——R4 全量刷新由 board_cleared 触发，#6 进入 `AWAITING_CANDIDATE_REFRESH` 状态等待 `candidate_area_refreshed` 信号回执后才进入 CHECKING_FAIL（避免在空候选区上误判软失败）。

| 当前状态 | 触发条件 | 目标状态 |
|----------|----------|----------|
| IDLE | 按下非 Empty Slot | DRAGGING |
| DRAGGING | 松手 + 位置合法 | PLACING |
| DRAGGING | 松手 + 位置非法 | IDLE（形状回 Slot）|
| DRAGGING | 取消（滑出屏幕等）| IDLE（形状回 Slot）|
| PLACING | R3.4 step (b) 调用 candidate_area.consume() 完成，有行/列满足消除 | CLEARING |
| PLACING | R3.4 完成，无消除，棋盘未清空 | CHECKING_FAIL |
| CLEARING | 消除结算完成，棋盘**未**清空（occupied_count > 0）| CHECKING_FAIL |
| CLEARING | 消除结算完成，棋盘**已**清空（occupied_count == 0）：emit `board_cleared` | AWAITING_CANDIDATE_REFRESH |
| AWAITING_CANDIDATE_REFRESH | 收到 `candidate_area_refreshed(BOARD_CLEARED)` 信号 | CHECKING_FAIL |
| CHECKING_FAIL | 存在合法放置位 | IDLE |
| CHECKING_FAIL | 无任何合法放置位 | GAME_OVER（触发棋盘失败动画 → Game Over 页面，输入冻结）|
| GAME_OVER | 外部 reset 指令 | IDLE |

### Interactions with Other Systems

**上游依赖（流入本系统）**

| 系统 | 接口（Provisional）| 数据方向 |
|------|-------------------|---------|
| 棋盘状态管理 | `get_cell(row, col) → CellState`<br>`set_cell(row, col, CellState)` | 本系统读写格状态 |
| 方块形状库 | `get_shapes(count: int) → Array[ShapeData]`<br>ShapeData = {cells: Array[Vector2i], color: CellState.CellColor} | 本系统请求新形状 |
| 输入处理系统 | `screen_to_grid(pos: Vector2) → Vector2i`（越界返 (-1,-1)）<br>信号：touch_drag_start/move/end | 本系统消费触控事件 |

**下游输出（本系统发射）**

| 信号 | 接收系统 | 数据 |
|------|---------|------|
| `elimination_occurred` | 颜色资源生成 | cleared_cells: Array[Dictionary]（每项含 row: int, col: int, color: CellState.CellColor，已去重）, combo_count: int |
| `cells_cleared` | 方块消除反馈 | cleared_cells + 位置信息（粒子/音效用）|
| `block_placed` | 方块消除反馈 | position: Vector2i, color: CellState.CellColor（放置音效用）|
| `soft_fail_triggered` | （#6 自包含处理，无外部接收方；#8 职责为填满率 HUD 预警，不参与此信号链）| 无额外数据 |
| `game_over_animation_requested` | 方块消除反馈（#16）| 无额外数据；触发棋盘失败动画 |
| `game_over_screen_requested` | 游戏主 HUD（#15）| resource_stats: Dictionary（本局各色资源收集量）|
| `board_cleared`（**2026-04-29 新增**）| **方块候选区（#7）** | 无额外数据；同帧顺序：在 `slot_consumed` 之后 emit（R3.4.1 契约）|
| `slot_consumed(slot_index)` | （**经由候选区发射**，本系统不直接 emit；本系统通过 `candidate_area.consume(slot_index)` 驱动 #7 emit 此信号）| slot_index: int |

所有信号均以 Godot 信号系统实现；本系统不直接持有下游系统引用（`candidate_area` 是例外，见 R6.4）。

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
T_check = S × W × H × N_cells ≤ 3 × 10 × 12 × 5 = 1800 次格读取
```
变量定义：
- `S`：非 Empty Slot 数量（1–3）
- `W × H`：棋盘尺寸（Tuning Knobs 最大配置 W=10, H=12 = 120 个 anchor 坐标；默认 8×8 = 64）
- `N_cells`：每个 Polyomino 的格数（最大形状 5 格）
- 每个 anchor 坐标需对形状所有格做边界 + occupied 检查，故乘以 N_cells

每次触发 ≤1800 次格读取（GDScript 哈希读取约 0.1ms），无性能风险。默认配置（8×8）上界为 960 次。

**F4 棋盘填满率**（调优监控指标）
```
fill_rate = occupied_cells / (GRID_WIDTH × GRID_HEIGHT)
```
fill_rate ≥ 0.85 通常预示软失败即将触发（调优参考值，非硬规则）。`occupied_cells` 通过 `BoardState.get_occupied_count()` 接口获取，分母通过 `get_width() × get_height()` 计算——与 #1 GDD F2 权威公式保持一致。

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
| 棋盘状态管理（#1）| `CellState` 读写接口 | **已 Approved** | **Provisional**（契约见 Section C Interactions）|
| 方块形状库（#2）| `get_shapes(count)` 接口、`ShapeData` 结构 | 未设计 | **Provisional**（契约见 Section C Interactions）|
| 输入处理系统（#5）| 触控拖放事件、`screen_to_grid()` 坐标映射 | 未设计 | **Provisional**（契约见 Section C Interactions）|

> 上游依赖中 #1 已 Approved，接口契约稳定；#2 和 #5 尚未设计，Provisional 接口契约是后续设计这两个系统时的约束输入——它们的 GDD 必须满足 Section C Interactions 中的接口规格。特别约束：方块形状库（#2）必须实现 R2.5 所列的关卡颜色权重配置接口。

**下游被依赖（依赖本系统的系统）**

| 系统 | 消费内容 |
|------|---------|
| 颜色资源生成（#9）| `elimination_occurred` 信号（cleared_cells, combo_count）|
| 方块消除反馈（#16）| `cells_cleared` 信号；`block_placed` 信号；`game_over_animation_requested` 信号（触发棋盘失败动画）|
| 棋盘满/软失败（#8）| `soft_fail_triggered` 信号 |
| 游戏主 HUD（#15）| `game_over_screen_requested` 信号（携带 resource_stats，请求显示 Game Over 页面）|
| 新手引导（#24）| 依赖本系统可玩状态进行教学演示（Vertical Slice 阶段）|

**与同层系统的协调关系**

| 系统 | 协调点 |
|------|-------|
| 方块候选区（#7）| **强双向耦合**（2026-04-29 修订对齐）：(1) 本系统通过 `@export` 持有 `candidate_area: CandidateArea` 引用，调用 `consume(slot_index)` 驱动 R3 逐槽补位；(2) 本系统 emit `board_cleared` 信号，候选区监听并执行 R4 全量刷新；(3) 同帧时序契约由本系统 R3.4.1 保证（`slot_consumed` 早于 `board_cleared`）；(4) 形状幽灵视觉规格遵守 #7 R8 跨 GDD 契约（见 Visual/Audio Requirements）|
| 游戏主 HUD（#15）| HUD 读取棋盘填满率做视觉反馈，不直接依赖本系统信号 |

**下游被依赖（依赖本系统的系统）**——补充：

| 系统 | 消费内容（2026-04-29 新增）|
|------|---------|
| 方块候选区（#7）| `board_cleared` 信号（触发 R4 全量刷新）；同时本系统调用 `candidate_area.consume()` 驱动 R3 |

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
- **拖拽幽灵规格**（由本系统实现，**必须遵守 #7 candidate-area.md R8 定义的跨 GDD 视觉契约**）：

  | 参数 | 值 | 来源 |
  |------|---|------|
  | 起始位置 | 触摸点（手指中心）作为幽灵锚点；幽灵几何中心对齐至触摸点 | #7 R8 |
  | 起始 alpha | 0.85 | #7 R8 |
  | 缩放 | **1.0×（与棋盘格子尺寸一致，非候选区 1.3×）** | #7 R8 — 拖到棋盘上时大小直接匹配落点格子 |
  | 跟随策略 | 实时跟随触摸点（每帧 update，无平滑插值） | #7 R8 |
  | 取消回弹 | 从当前位置 Tween 回到原 slot 几何中心，时长 **80ms**，曲线 EASE_OUT | #7 R8 — 与候选区 modulate.a 恢复同步 |
  | 释放层 | 在拖拽控制层（CanvasLayer 或专用 Node2D）渲染，**位于候选区之上** | #7 R8 — 防止被候选区遮挡 |
  | 有效位置叠加 | 原色（α=0.9） | 本节既定 |
  | 无效位置叠加 | 红色叠加（α=0.35） | 本节既定 |

  > **跨 GDD 契约说明**：候选区 GDD（#7）作为视觉规范所有者定义形状幽灵的尺寸/alpha/跟随/回弹规格；本 GDD 作为实现方必须遵守。先前版本仅描述"有效/无效位置 alpha"两项，已扩展至完整 #7 R8 契约。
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

> **测试类型说明**：`[L]` = 逻辑类，可 GUT 自动化；`[手工]` = 需在真机/模拟器上手动验证；`[混合]` = 逻辑层可自动化，视觉/性能层需手工。

| # | 前置条件 | 测试场景 | 通过条件 | 类型 | 优先级 |
|---|---------|---------|---------|------|-------|
| AC1 | 系统 IDLE；BoardState 已初始化（默认尺寸）；全部格 occupied=false；Slot 0 持有已知 Polyomino（颜色 BLUE，形状 [(0,0),(0,1)]）；目标放置位置为 (row=3, col=4)/(3,5)（合法，空格） | 将 Slot 0 形状拖入目标位置并松手 | `get_cell(3,4).occupied==true && color==BLUE`；`get_cell(3,5).occupied==true && color==BLUE`；Slot 0 变 Empty；`elimination_occurred` 未发射（无消除）；视觉层（手工）：棋盘格渲染显示 BLUE 色方块 | [混合] | P0 |
| AC2 | 系统 IDLE；(row=2,col=2) 已占用（occupied=true）；Slot 0 持有包含 (row=2,col=2) 的 Polyomino | 将 Slot 0 形状拖至 (2,2) 重叠位置并松手 | Slot 0 状态未变（非 Empty）；`get_cell(2,2)` 占用格不变；无 push_error；`elimination_occurred` 未发射 | [L] | P0 |
| AC3 | 系统 IDLE；第 3 行（row=3）前 7 列已占用（col=0-6，颜色任意）；Slot 0 持有 1×1 Polyomino（颜色 RED）可填入 (row=3,col=7) | 放置 Slot 0 使第 3 行填满 | `elimination_occurred` 发射；`cleared_cells` 数组长度 == GRID_WIDTH；所有元素 row==3；`combo_count == 1`。**断言信号内容（不依赖下游 #9）** | [L] | P0 |
| AC4 | 系统 IDLE；第 2 行（row=2）前 7 列已占用，第 5 列（col=5）前 7 行已占用，交叉格 (row=2,col=5) 未占用；Slot 0 持有可同时填满该行该列的 Polyomino | 放置后第 2 行和第 5 列同时满 | `elimination_occurred` 发射；`cleared_cells` 长度 == 2×GRID_WIDTH - 1（默认 15）；`cleared_cells` 中 row==2,col==5 的元素仅出现一次（去重验证）；`combo_count == 2` | [L] | P0 |
| AC5 | 系统 IDLE；Slot 0 和 Slot 1 已为 Empty，Slot 2 持有 Polyomino；放置后无行/列消除 | 放置 Slot 2 使候选区全空 | CLEARING_ANIM_DURATION + SOFT_FAIL_CHECK_DELAY（约 0.55s）后，三个 Slot 均为非 Empty 状态；新形状颜色 ∈ {BLUE, RED}（MVP 阶段） | [L] | P0 |
| AC6 | 系统 IDLE；BoardState 预填至无任何宽度≥2 的连续空格（使用测试 fixture 常量定义的棋盘布局，确保所有 1×2 及以上形状均无合法放置位）；mock ShapeLibrary 返回已知的 1×2 水平 Polyomino；执行候选区刷新后触发 CHECKING_FAIL | 新形状生成后无任何合法放置位 | 系统状态机 == GAME_OVER；`soft_fail_triggered` 已发射；`game_over_animation_requested` 已发射；注入一次 touch_drag_start 事件后状态机仍为 GAME_OVER（输入冻结验证） | [L] | P0 |
| AC7 | 系统 CLEARING（消除动画进行中） | CLEARING 状态下触碰候选区 | 注入 touch_drag_start 事件后状态机仍为 CLEARING（逻辑层）；动画不中止（手工目视验证） | [混合] | P1 |
| AC8 | 系统 DRAGGING（第一根手指拖拽中） | 第二根手指触碰屏幕 | 第一根手指拖拽状态不中断；系统状态机仍为 DRAGGING。**注：多点触控事件注入在 GUT headless 中受限，优先真机或 Godot Editor 手动验证** | [手工] | P1 |
| AC9 | 系统 DRAGGING；手指在棋盘区域内拖拽 | 手指滑出 DisplayServer.get_display_safe_area() 返回的安全矩形外 CANCEL_EDGE_MARGIN dp 处 | 形状返回 Slot，系统回到 IDLE。**边界验证**：刚好在安全区内不触发取消；超出 CANCEL_EDGE_MARGIN 后触发取消 | [手工] | P1 |
| AC10 | 系统 IDLE；BoardState 预填至仅差一块即可触发全盘消除（默认 8×8 配置，差 GRID_WIDTH 格） | 放置触发全棋盘消除（GRID_WIDTH × GRID_HEIGHT 格，默认配置为 64 格）| 棋盘全格 occupied=false；候选区刷新完成（三个 Slot 非 Empty）；无崩溃；`combo_count == GRID_HEIGHT + GRID_WIDTH`（8+8=16） | [L] | P2 |
| AC11 | iPhone SE 真机或 375px 宽度模拟器 | 在 iPhone SE（375px）上放置形状 | 棋盘格（约 36-40dp）和候选区形状（1.3× 放大）均可正常触控，无误触，最小触摸目标 ≥ 44×44dp。**截图存 production/qa/evidence/ac11-iphonese.png** | [手工] | P1 |
| AC12 | 中端 Android 目标设备（或等效性能模拟器） | 60fps 下连续放置 50 次（含消除） | 逻辑层（GUT 自动化）：50 次放置状态机均正确；帧率/卡顿层（手工真机）：无掉帧（≤16.6ms/frame），软失败检测不可感知卡顿 | [混合] | P1 |
| AC13 | **[Vertical Slice AC — MVP 阶段跳过]** 使用依赖注入绕过 BoardState 非法状态保护（#1 R1.3 在 MVP 阶段拒绝 occupied=true,color=NONE 写入），直接构造持有 NONE 色占用格的 mock BoardState | 消除包含 color=NONE 格的行/列 | `elimination_occurred` 信号的 `cleared_cells` 中，NONE 色格 color 字段值为 `CellState.CellColor.NONE`；通过 GUT mock 验证下游对此格的燃料/齿轮/矿石 yield 均为 0 | [L] | P1 |
| AC14 | **（2026-04-29 新增）`board_cleared` 信号触发条件**：mock CandidateArea 注入；BoardState 预填至仅差最后 1 格即满（如棋盘第 7 行 col=0~7 占用，col=7 之外的格预填特定布局使本次放置后会触发 8 行 + 8 列同时全清）；Slot 0 持有可触发该消除的形状 | 放置 Slot 0 触发全棋盘消除 | (1) `block_ctrl.elimination_occurred` 已 emit；(2) `block_ctrl.board_cleared` **已 emit**（断言信号触发次数 == 1）；(3) emit 顺序断言：`slot_consumed` 早于 `board_cleared`（用 GUT signal_watcher 记录顺序）；(4) `board_state.get_occupied_count() == 0`；(5) mock CandidateArea 收到 `board_cleared` 信号 | [L] | P0 |
| AC15 | **（2026-04-29 新增）`board_cleared` 仅在棋盘清空时 emit**：BoardState 预填非全清局面；Slot 0 持有可触发部分行/列消除（但消除后棋盘仍有占用格）的形状 | 放置 Slot 0 触发部分消除 | (1) `block_ctrl.elimination_occurred` 已 emit；(2) `block_ctrl.board_cleared` **未 emit**（断言信号未触发）；(3) `board_state.get_occupied_count() > 0`；(4) `slot_consumed` 已 emit（验证候选区补位流程仍执行）| [L] | P0 |
| AC16 | **（2026-04-29 新增）AWAITING_CANDIDATE_REFRESH 状态正确退出**：mock CandidateArea；放置触发 `board_cleared` | 等待 `candidate_area_refreshed` 信号回执 | (1) emit `board_cleared` 后状态机进入 `AWAITING_CANDIDATE_REFRESH`；(2) 在 mock 收到信号但未回执前注入 touch_drag_start，状态机不响应（输入冻结）；(3) mock emit `candidate_area_refreshed(BOARD_CLEARED)` 后状态机进入 CHECKING_FAIL；(4) 整个流程不死锁 | [L] | P0 |

---

## Open Questions

1. ~~**棋盘尺寸最终确定**~~：✅ 已解决 — #1 GDD Approved，权威值为 GRID_WIDTH=8/GRID_HEIGHT=8（可调），本文已更新为动态引用
2. ~~**颜色分配策略**~~：✅ 已解决 — MVP 阶段 BLUE/RED 各 1/2；关卡权重接口需求已写入 R2.5，待方块形状库 GDD (#2) 实现
3. ~~**候选区刷新策略**~~：✅ 已解决（2026-04-29 Step 2 修订）— 本 GDD 不再持有刷新策略；权威定义在 #7 R3 逐槽补位 + R4 全量刷新（事件驱动）；本 GDD 仅在 R3.4 step (b)/(d) 触发候选区方法 / emit board_cleared
4. ~~**`board_cleared` 信号源**~~：✅ 已解决（2026-04-29 Step 2 修订）— 本系统在 R3.4 step (d) 发射；非 #1 BoardState（#1 R3.5 纯数据层定位）
5. **连消奖励是否需要倍率**：目前 combo_count 传递给颜色资源生成，是否在该系统处理倍率，或本系统直接应用倍率？（颜色资源生成 GDD 待决）
6. **候选区形状预览尺寸**：1.3× 放大系数需原型测试验证是否足够易于触控（#7 GDD 已完成 44dp 验算 + 总宽度溢出验算）。
