# 方块消除反馈系统

> **Status**: Designed
> **Author**: game-designer + art-director
> **Last Updated**: 2026-04-23
> **Implements Pillar**: Pillar 1（心流至上）+ Pillar 4（过关是一场仪式）
> **System Index**: #16

## Overview

方块消除反馈系统是玩家每次成功消除行/列后的**多感官奖励层**。它接收 #6 方块放置与消除系统的信号（`cells_cleared`、`block_placed`、`game_over_animation_requested`），将逻辑事件转化为视觉动画、屏幕震动和资源飞入效果。

玩家不会意识到这个系统的存在——他们只会感受到"消除的那一刻很爽"。没有这个系统，消除只是格子静默消失；有了它，消除变成一场微型烟花。它是 Pillar 4（过关是一场仪式）在每次消除中的缩影，也是 Pillar 1（心流至上）的节奏锚点——反馈必须快到不打断下一次放置，但强到让玩家想再来一次。

原型验证发现：纯逻辑消除（无反馈）被评价为"无聊"和"没有爽感"。本系统是将核心循环从"正确"提升到"好玩"的关键。

技术约束：动画不阻塞逻辑层（ADR-0005）；发光效果使用 CanvasItem shader 而非 WorldEnvironment glow（ADR-0003）。

## Player Fantasy

**每次消除都是引擎轰鸣的瞬间。**

你不是在"清理格子"——你是在给飞船注入燃料。当一整行方块同时碎裂、颜色碎片飞向仪表盘上的资源槽、数字跳动、棋盘微微震颤的那一刻，你感受到的是：**我的飞船又往前走了一步。**

combo 消除时，这种感觉翻倍——两行同时炸开，屏幕震动更强，白桦金数字弹出"×2"，资源像弹幕一样飞入。你会不自觉地想："下一次能不能凑个 ×3？"

这个系统的情感目标不是"华丽"，而是**"再来一次"**。每次消除的反馈是下一次放置的动力源。

## Detailed Design

### Core Rules

**R1 — 反馈层级体系**

本系统的所有反馈按四个层级组织，强度递增：

| 层级 | 触发事件 | 情感目标 | 强度 |
|------|---------|---------|------|
| L1 放置确认 | `block_placed` | "落子有手感" | 低 |
| L2 消除奖励 | `cells_cleared`（combo=1）| "清了一行，爽" | 中 |
| L3 连击爆发 | `cells_cleared`（combo≥2）| "大的来了！" | 高 |
| L4 失败告别 | `game_over_animation_requested` | "空间已满，旅途暂停" | 特殊（非奖励）|

**R2 — L1 放置确认**

触发：收到 `block_placed(position, color)` 信号

反馈序列（总时长 ≤ 0.15s）：
1. 放置格轻微缩放弹跳（scale 1.0→1.08→1.0，0.1s，ease-out）
2. 放置格边缘闪白（α 0→0.3→0，0.12s）
3. 触觉反馈（轻触，iOS: `.light`，Android: 10ms）— Vertical Slice 阶段实现

**R3 — L2 消除奖励（combo=1，单行或单列）**

触发：收到 `cells_cleared(cleared_cells, combo_count=1)` 信号

反馈序列（总时长 ≤ `CLEARING_ANIM_DURATION` = 0.25s）：
1. **格子碎裂**（0–0.12s）：被消除格同时播放缩放+旋转碎裂动画（scale 1.0→0.3，rotation ±15°随机，α 1.0→0），颜色保持原色
2. **闪光扫描线**（0.05–0.18s）：沿消除方向（行=水平，列=垂直）一道白色扫描线划过，宽度 3px，α 0.6→0，速度覆盖整行/列 0.13s
3. **资源碎片飞出**（0.10–0.25s）：每个被消除格生成 1 个颜色碎片粒子，从格子中心飞向屏幕顶部资源槽位置（贝塞尔曲线，0.15s）；到达时资源槽数字 +N 并弹跳
4. **屏幕微震**（0.05–0.15s）：棋盘整体偏移 2px 随机方向，0.1s 内回弹（ease-out）

**R4 — L3 连击爆发（combo≥2）**

触发：收到 `cells_cleared(cleared_cells, combo_count≥2)` 信号

在 L2 全部反馈基础上叠加：
1. **combo 标注**（0–1.2s）：棋盘上方弹出"×N 消除！"文字，白桦金色（`#CAB98A`），Bold 36px，向上漂浮 30px 后淡出
2. **增强屏幕震动**：震幅 = 2px × combo_count（上限 8px），持续 0.15s
3. **碎片数量翻倍**：每格生成 2 个碎片粒子（而非 1 个），飞行路径随机散开
4. **闪光扫描线加宽**：宽度 = 3px × combo_count（上限 9px），α 提升至 0.8

**R5 — L4 失败告别**

触发：收到 `game_over_animation_requested` 信号

反馈序列（总时长 0.6–0.8s）：
1. **逐行灰暗**（0–0.6s）：从底行到顶行，每行间隔 0.07s，占用格颜色渐变为灰色（saturation→0，brightness×0.4），持续 0.08s/行
2. **棋盘暗化遮罩**（0.4–0.8s）：整个棋盘区域叠加深色半透明遮罩（α 0→0.5，0.4s）
3. 动画结束后发射 `game_over_animation_finished` 信号（通知 #6 可以请求 Game Over 页面）

**R6 — 不阻塞原则**

所有反馈动画均为视觉层，不阻塞 #6 的逻辑状态机（ADR-0005）。具体：
- L1/L2/L3 动画播放期间，#6 已进入下一状态（CHECKING_FAIL 或 REFRESHING）
- 玩家可以在消除动画未完全结束时开始拖拽下一个形状（如果 #6 已回到 IDLE）
- L4 是唯一例外：#6 在 GAME_OVER 状态下冻结输入，等待本系统动画完成

### States and Transitions

| 状态 | 触发 | 行为 | 退出条件 |
|------|------|------|---------|
| IDLE | 无活跃动画 | 等待信号 | 收到任意触发信号 |
| PLACING_FEEDBACK | `block_placed` | 播放 L1 序列 | 0.15s 后自动回 IDLE |
| CLEARING_FEEDBACK | `cells_cleared` | 播放 L2 或 L3 序列 | `CLEARING_ANIM_DURATION` 后自动回 IDLE |
| GAME_OVER_ANIM | `game_over_animation_requested` | 播放 L4 序列 | 0.8s 后发射 `game_over_animation_finished`，回 IDLE |

状态可叠加：PLACING_FEEDBACK 和 CLEARING_FEEDBACK 可同帧触发（放置后立即消除），两者并行播放，不互斥。

### Interactions with Other Systems

| 系统 | 方向 | 接口 |
|------|------|------|
| #6 方块放置与消除 | ← 接收 | `block_placed(position: Vector2i, color: CellState.CellColor)` |
| #6 方块放置与消除 | ← 接收 | `cells_cleared(cleared_cells: Array[Dictionary], combo_count: int)` |
| #6 方块放置与消除 | ← 接收 | `game_over_animation_requested()` |
| #6 方块放置与消除 | → 发射 | `game_over_animation_finished()`（L4 动画结束通知）|
| #8 游戏主 HUD | → 通知 | 资源碎片飞入目标位置（读取 HUD 资源槽屏幕坐标）|
| #9 颜色资源生成 | 无直接交互 | 资源数值由 #9 处理，本系统只做视觉飞入动画 |
| #23 音频系统 | → 触发 | 每个反馈层级触发对应音效事件（Vertical Slice 阶段接入）|

## Formulas

**F1 — 屏幕震动强度**

`shake_amplitude = BASE_SHAKE_PX × min(combo_count, MAX_SHAKE_COMBO)`

| 变量 | 类型 | 默认值 | 范围 | 描述 |
|------|------|-------|------|------|
| BASE_SHAKE_PX | int | 2 | 1–4 | 单次消除基础震幅（像素）|
| combo_count | int | 来自 #6 | 1–8+ | 本次消除的行+列数 |
| MAX_SHAKE_COMBO | int | 4 | 2–6 | 震幅缩放上限（防止过度震动）|

输出范围：2px（combo=1）至 8px（combo≥4）
示例：combo_count=3 → shake_amplitude = 2 × min(3, 4) = 6px

**F2 — 碎片粒子数量**

`particle_count = cleared_count × PARTICLES_PER_CELL × combo_multiplier`

| 变量 | 类型 | 默认值 | 范围 | 描述 |
|------|------|-------|------|------|
| cleared_count | int | 来自 #6 | 8–15 | 本次消除的格数 |
| PARTICLES_PER_CELL | int | 1 | 1–3 | 每格生成的碎片数 |
| combo_multiplier | int | 1 (combo=1), 2 (combo≥2) | 1–2 | combo 时碎片翻倍 |

输出范围：8（单行 combo=1）至 30（行列交叉 combo=2）
示例：cleared_count=15, combo=2 → 15 × 1 × 2 = 30 个碎片

**F3 — 扫描线宽度**

`scanline_width = BASE_SCANLINE_PX × min(combo_count, 3)`

| 变量 | 类型 | 默认值 | 范围 | 描述 |
|------|------|-------|------|------|
| BASE_SCANLINE_PX | int | 3 | 2–5 | 基础扫描线宽度 |

输出范围：3px（combo=1）至 9px（combo≥3）

**F4 — 逐行灰暗间隔（L4）**

`row_delay = GAME_OVER_TOTAL_DURATION / board.get_height()`

默认：0.6s / 8 = 0.075s/行

## Edge Cases

**EC1 — 消除动画进行中收到新的 `block_placed`**
处理：L1 动画与正在播放的 L2/L3 并行播放，不中断也不排队。两者视觉层独立。

**EC2 — 连续两次消除（放置→消除→刷新→放置→消除）间隔极短**
处理：第二次 L2/L3 动画立即启动，第一次未完成的碎片粒子继续飞行直到自然消亡。不取消前一次动画。

**EC3 — combo_count 极高（≥5，理论最大 8+8=16）**
处理：震幅上限 8px（F1 MAX_SHAKE_COMBO=4）；碎片数上限 = cleared_count × 2（F2）；扫描线宽度上限 9px（F3）。防止视觉过载。

**EC4 — `game_over_animation_requested` 在 CLEARING_FEEDBACK 进行中触发**
处理：立即中断 L2/L3 动画，清除所有活跃粒子，开始 L4 序列。L4 优先级最高。

**EC5 — 棋盘尺寸非 8×8（动态尺寸，见 #1 GDD R1.1）**
处理：L4 逐行灰暗的行数 = `board.get_height()`，间隔 = `GAME_OVER_TOTAL_DURATION / board.get_height()`。不硬编码 8。

**EC6 — 资源槽屏幕坐标不可用（HUD 未加载）**
处理：碎片粒子飞向屏幕顶部中央（fallback 位置），不崩溃。

## Dependencies

| 系统 | 方向 | 硬/软 | 接口 |
|------|------|------|------|
| #6 方块放置与消除 | 上游 | 硬 | 提供 `block_placed`、`cells_cleared`、`game_over_animation_requested` 信号 |
| #1 棋盘状态管理 | 上游 | 软 | 读取 `get_height()` 用于 L4 逐行灰暗计算 |
| #8 游戏主 HUD | 下游 | 软 | 读取资源槽屏幕坐标作为碎片飞入目标 |
| #9 颜色资源生成 | 无直接交互 | — | 资源数值更新由 #9 独立处理 |
| #23 音频系统 | 下游 | 软 | 触发音效事件（Vertical Slice 阶段接入）|

双向一致性：#6 GDD 已在信号表中列出 `cells_cleared → 方块消除反馈`、`block_placed → 方块消除反馈`、`game_over_animation_requested → 方块消除反馈(#16)` ✅

## Tuning Knobs

| 参数名 | 默认值 | 安全范围 | 影响 |
|-------|-------|---------|------|
| `BASE_SHAKE_PX` | 2 | 1–4 | 消除震动基础强度；过高导致晕动感 |
| `MAX_SHAKE_COMBO` | 4 | 2–6 | 震幅缩放上限；限制极端 combo 的震动 |
| `PARTICLES_PER_CELL` | 1 | 1–3 | 每格碎片数；影响视觉密度和性能 |
| `SCANLINE_SPEED` | 0.13s | 0.08–0.20s | 扫描线划过一行/列的时长 |
| `COMBO_TEXT_DURATION` | 1.2s | 0.8–2.0s | combo 标注显示时长 |
| `COMBO_TEXT_RISE_PX` | 30 | 15–50 | combo 标注上浮距离 |
| `FRAGMENT_FLY_DURATION` | 0.15s | 0.10–0.30s | 碎片飞向资源槽的时长 |
| `GAME_OVER_TOTAL_DURATION` | 0.6s | 0.4–1.0s | L4 逐行灰暗总时长 |
| `GAME_OVER_MASK_ALPHA` | 0.5 | 0.3–0.7 | L4 棋盘暗化遮罩最终透明度 |
| `PLACE_BOUNCE_SCALE` | 1.08 | 1.03–1.15 | L1 放置弹跳最大缩放 |

## Visual/Audio Requirements

### 视觉

- 碎片粒子颜色 = 被消除格的 CellColor 对应色（BLUE→`#5A8CD9`，RED→`#D95A66`）
- combo 标注使用白桦金（`#CAB98A`），**不使用旭日金**（旭日金仅过关仪式，美术圣经原则二）
- 扫描线为纯白（`#FFFFFF`），不带颜色
- L4 灰暗效果：saturation→0，brightness×0.4
- 所有发光效果使用 CanvasItem shader additive blending（ADR-0003）
- 粒子系统使用 GPUParticles2D（Compatibility 渲染器兼容）

### 音频（Vertical Slice 阶段接入，MVP 阶段静音）

- L1：轻柔"咔嗒"放置音（< 0.1s）
- L2：清脆"叮"消除音 + 碎片飞行"嗖"音
- L3：L2 基础上叠加低频"轰"震动音 + combo 标注"铛"音
- L4：低沉"嗡——"渐弱音（0.8s，传达"引擎熄火"）

📌 **Asset Spec** — Visual/Audio requirements 已定义。Art bible 审批后运行 `/asset-spec system:elimination-feedback` 生成逐资产视觉规格。

## UI Requirements

本系统无独立 UI 屏幕。所有反馈在游戏主屏幕（棋盘区域）内渲染，叠加在 #8 HUD 之上。

- combo 标注文字位于棋盘上方，不遮挡候选区
- 碎片粒子飞行路径不穿过候选区 Slot（避免视觉干扰）
- L4 暗化遮罩仅覆盖棋盘区域，不覆盖 HUD 顶部条

## Acceptance Criteria

| # | 前置条件 | 测试场景 | 通过条件 | 类型 | 优先级 |
|---|---------|---------|---------|------|-------|
| AC1 | 系统 IDLE；放置一个形状到空棋盘 | `block_placed` 信号发射 | 放置格出现缩放弹跳动画（scale 变化可观测）；动画 ≤ 0.15s 内结束 | [视觉] | P0 |
| AC2 | 棋盘第 3 行前 7 列已占用；放置 1×1 填满第 3 行 | `cells_cleared` 信号（combo=1）| 8 格同时播放碎裂动画；白色扫描线水平划过；8 个颜色碎片飞向资源槽；棋盘微震 2px | [视觉] | P0 |
| AC3 | 棋盘第 2 行和第 5 列同时满足消除条件 | `cells_cleared`（combo=2）| L2 全部反馈 + combo 标注"×2 消除！"白桦金色弹出；震幅 4px；碎片数翻倍 | [视觉] | P0 |
| AC4 | 棋盘无合法放置位，触发 GAME_OVER | `game_over_animation_requested` | 从底行到顶行逐行灰暗（间隔约 0.075s/行）；棋盘暗化遮罩 α 达到 0.5；总时长 0.6–0.8s；动画结束后 `game_over_animation_finished` 信号发射 | [视觉] | P0 |
| AC5 | L2 消除动画播放中，#6 已回到 IDLE | 玩家开始拖拽下一个形状 | 拖拽正常响应，消除动画继续播放不中断（不阻塞验证）| [L] | P0 |
| AC6 | combo_count=5 | 极端 combo | 震幅 = 8px（不超过上限）；碎片数 = cleared_count × 2（不超过上限）；无性能卡顿（帧时间 ≤ 16.6ms）| [混合] | P1 |
| AC7 | CLEARING_FEEDBACK 进行中收到 `game_over_animation_requested` | L4 优先级测试 | L2/L3 动画立即中断；L4 序列正常播放 | [L] | P1 |

## Open Questions

1. **触觉反馈 API**：Godot 4.6 中 iOS/Android 触觉反馈的支持程度待核验（同 interaction-patterns.md Open Question #2）
2. **粒子性能预算**：30 个碎片粒子同帧生成在中端 Android 上的帧时间影响需实测
3. **资源槽坐标获取方式**：碎片飞入目标需要读取 HUD 资源槽的屏幕坐标，具体接口待 #8 HUD 实现时确定
4. **音效资产**：MVP 阶段静音，Vertical Slice 阶段需要 4 类音效资产（放置/消除/combo/失败）
