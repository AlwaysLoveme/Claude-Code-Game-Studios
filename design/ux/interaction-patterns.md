# Interaction Pattern Library

> **Status**: Approved
> **Author**: ux-designer
> **Last Updated**: 2026-04-23
> **Template**: Interaction Pattern Library
> **Platform**: 移动端（iOS / Android）— 仅触控，无 Gamepad
> **Accessibility Tier**: Basic

---

## Overview

本规范库记录云海航路所有可复用的触控交互模式。每个模式定义输入事件、视觉/触觉反馈、结果状态及无障碍要求。新屏幕和新 GDD 设计时应优先引用此库中已有的模式，而非重新发明。

**平台约束**：仅触控，竖屏，最小触摸目标 44×44dp，无 hover-only 交互。

**使用方式**：UX spec 中通过模式名称引用（如"使用 DRAG-TO-PLACE 模式"），不重复定义细节。模式名称大写以便识别。

---

## Pattern Catalog

| ID | 模式名称 | 分类 | 简述 | 使用场景 |
|----|---------|------|------|---------|
| P01 | DRAG-TO-PLACE | 输入 | 从候选区拖动形状至棋盘并放置 | 核心游戏循环 |
| P02 | GHOST-PREVIEW | 反馈 | 拖拽中显示半透明目标预览，合法/非法视觉区分 | 拖拽放置流程 |
| P03 | DRAG-CANCEL-EDGE | 输入 | 手指滑出安全区边缘触发拖拽取消 | 拖拽放置流程 |
| P04 | BOARD-HIGHLIGHT | 反馈 | 拖拽时棋盘边框发光，颜色跟随当前形状 | 拖拽放置流程 |
| P05 | TAP-ACTION | 输入 | 单次轻触触发操作（按钮/菜单项/确认）| 所有 UI 屏幕 |

---

## Patterns

---

### P01 — DRAG-TO-PLACE

**分类**: 输入  
**使用场景**: 游戏主屏幕 — 从候选区 Slot 拖动 Polyomino 形状至棋盘格  
**GDD 来源**: #6 方块放置与消除（TR-place-001~003、TR-place-012、TR-place-017）

**触控事件序列**:
1. `touch_drag_start` — 在候选区 Slot 区域按下
2. `touch_drag_move`（持续）— 手指移动，更新幽灵预览位置（见 P02）
3. `touch_drag_end` — 松手，执行放置或取消

**规范**:
- 仅追踪第一个 `finger_id`；第二根手指忽略
- 锚点语义：`screen_to_grid(finger_pos) → Vector2i`；越界返回 `(-1, -1)`
- 放置条件：锚点格及形状所有格均在边界内 AND `occupied == false`
- 放置结果：Slot 变 Empty，BoardState 写入，进入 PLACING 状态
- 非法松手：形状返回原 Slot，系统回到 IDLE

**无障碍**:
- 候选区 Slot 最小触摸目标 44×44dp
- 触觉反馈（放置成功）推荐实现，不强制（Basic 层级）

**When to Use**: 玩家需要将一个对象从固定存储区（候选区/装备栏/卡牌手牌）拖到目标区域（棋盘/装备槽）时使用。

**When NOT to Use**: 简单点击选择 + 再点击放置时不用（优先 TAP-ACTION P05）；自由绘制/连线操作时不用（需另立模式）。

**使用方式**: 在 UX spec 中写"使用 DRAG-TO-PLACE 模式（P01）"

---

### P02 — GHOST-PREVIEW

**分类**: 反馈  
**使用场景**: DRAG-TO-PLACE（P01）拖拽过程中  
**GDD 来源**: #6 TR-place-019

**规范**:
- **合法位置**: 形状半透明叠加，`α = 0.9`，颜色与形状一致
- **非法位置**: 形状半透明叠加，`α = 0.35` + 红色叠加
- **棋盘外**: 幽灵不显示，或折叠至棋盘边缘（实现时选一）
- 每帧跟随手指位置实时更新

**无障碍**:
- α 差异（0.9 vs 0.35）提供非颜色编码，色盲用户可通过透明度区分合法/非法
- 符合 accessibility-requirements.md B2（颜色非唯一信息载体）

**When to Use**: 配合 DRAG-TO-PLACE（P01）使用，提供拖拽中的实时视觉反馈。

**When NOT to Use**: 非拖拽交互（点击选择、菜单导航）不需要幽灵预览。棋盘外区域无意义时不显示幽灵。

---

### P03 — DRAG-CANCEL-EDGE

**分类**: 输入  
**使用场景**: DRAG-TO-PLACE（P01）进行中  
**GDD 来源**: #6 EC5、TR-place-017

**规范**:
- **触发条件**: `touch_drag_move.position` 超出 `DisplayServer.get_display_safe_area()` 返回安全矩形 + `CANCEL_EDGE_MARGIN`（默认 20dp，可调）
- **结果**: 形状返回原 Slot，系统回到 IDLE
- 无专用取消按钮；滑出边缘是唯一取消路径
- 使用平台安全区 API（非硬编码像素），正确处理刘海 / Home 条

**When to Use**: 配合 DRAG-TO-PLACE（P01）使用，为移动端拖拽操作提供可靠的取消路径（移动端无 Escape 键）。

**When NOT to Use**: 非拖拽场景不适用。若游戏提供专用"取消"按钮，此模式可退化为辅助路径而非唯一路径。

---

### P04 — BOARD-HIGHLIGHT

**分类**: 反馈  
**使用场景**: DRAG-TO-PLACE（P01）拖拽进行中（DRAGGING 状态）  
**GDD 来源**: #6 TR-place-020

**规范**:
- 棋盘整体边框发光，颜色跟随当前拖拽形状的 `CellColor`，`α = 0.4`
- 进入 DRAGGING 状态时启用；放置成功、取消或 GAME_OVER 时关闭

**引擎注意**:
- Godot 4.6 Glow 效果在 tonemapping 前处理，强度须重新校准（ADR-0003 HIGH RISK 标注）
- 在首个 milestone 验证实际 Glow 表现，避免过亮或不可见

**When to Use**: 拖拽进行中需要向玩家传达"棋盘已激活/可接受放置"的状态信息时。适合棋盘边框等周边装饰元素。

**When NOT to Use**: 游戏 GAME_OVER 或 CLEARING 状态时关闭（棋盘非活跃）。全屏遮罩/弹窗出现时关闭。勿将此效果用于非棋盘的 UI 元素（会与 TAP-ACTION 的缩放反馈混淆）。

---

### P05 — TAP-ACTION

**分类**: 输入  
**使用场景**: 所有 UI 屏幕 — 按钮、菜单项、确认框

**规范**:
- 触控事件：`InputEventScreenTouch` 释放（`pressed == false`）时触发操作
- **防误触**: 按下到抬起期间手指移动超过 10dp 则不触发（视为滑动）
- **最小目标**: 44×44dp（与 accessibility-requirements.md B1 一致）
- **按下视觉反馈**: `scale = 0.95`（补间 80ms）→ 抬起回弹 `scale = 1.0`

**无障碍**:
- 所有 TAP-ACTION 元素须有视觉按下状态
- 不得仅用颜色区分可点击与不可点击元素（符合 B2）

**When to Use**: 所有离散的点击/轻触操作：按钮、菜单项、列表行、图标按钮、确认框选项。

**When NOT to Use**: 拖拽起点（用 DRAG-TO-PLACE P01）；持续滑动手势（用 MAP-SCROLL P10，待定）；多点触控操作。

---

## Animation Standards

| 类别 | 时长范围 | 缓动类型 | 适用场景 |
|------|---------|---------|---------|
| 即时反馈 | < 100ms | Linear | TAP-ACTION 按下缩放（80ms）|
| 短动画 | 100–250ms | ease-out | 屏幕转场、幽灵预览跟随、节点点击放大 |
| 中动画 | 250–400ms | ease-in-out | 屏幕淡入淡出、发光激活、连击标注弹出 |
| 长动画 | 400–800ms | ease-in-out | 相机平移、节点解锁序列、过关返回平移 |
| 持续循环 | 1.5–2s 周期 | sine / ease-in-out | 脉冲呼吸光晕（节点、预警细线）|

> **规则**：同一帧内超过 3 个独立动画同时播放时，按优先级依次播放而非叠加（避免视觉噪音）。

---

## Sound Standards

> 本表定义**交互层声音意图**（何时响、传达什么）。具体混音电平、音频资源规格与
> 实现归 audio-director / sound-designer 职责，详见各音效 GDD。

| 类别 | 触发交互 | 音效意图 | 时机 | 无障碍 / 备注 |
|------|---------|---------|------|-------------|
| UI 轻触 | TAP-ACTION（P05）按钮/菜单/图标 | 短促清脆 click（≤80ms）| 抬起触发操作时 | 与 scale 0.95 按下反馈同步 |
| 拖拽拾取 | DRAG-TO-PLACE（P01）`touch_drag_start` | 轻柔"吸附"起音 | 在 Slot 按下、形状被拾起时 | — |
| 放置成功 | P01 合法 `touch_drag_end` | 满足感"落位"音 | BoardState 写入瞬间 | 可叠加触觉反馈（Basic 非强制）|
| 放置失败 / 取消 | P01 非法松手 / DRAG-CANCEL-EDGE（P03）| 低沉"回弹"否定音 | 形状返回原 Slot 时 | 声音作为非颜色冗余反馈，补强 B2 |
| 消除 | `elimination_occurred` | 上扬"清除"音；`combo_count` 递增时音高递升 | 消除判定触发 | 详细规格待 P07 ELIMINATION-FEEDBACK（#16）|
| 配额达成 | 某资源量首达目标 | 金色"达成"提示音 | 与 E1 金色脉冲同帧，单次不重复 | — |
| 填充率预警 | `fill_rate ≥ 0.85` | 低频"警报"脉冲（是否启用待定）| E4 呼吸动画激活时 | 待 #8 游戏 HUD GDD 确认是否启用音频预警 |

> **规则**：同一交互的视觉与声音反馈须同帧触发（如 TAP-ACTION 缩放与 click 音同步），
> 避免音画分离的廉价感。多事件并发时声音遵循与动画一致的优先级队列，避免叠加噪音。

---

## Gaps & Patterns Needed

以下交互场景在现有 GDD 中已提及，但尚未设计对应 GDD/UX spec，届时需补充规范库：

| # | 模式名称（预留）| 触发 GDD/系统 | 优先级 |
|---|----------------|--------------|-------|
| P06 | SLOT-REFRESH-ANIMATION | #7 候选区系统 GDD 设计后 | P2 |
| P07 | ELIMINATION-FEEDBACK | #16 消除反馈系统 GDD 设计后 | P1 |
| P08 | SOFT-FAIL-WARNING | #8 游戏 HUD GDD 设计后 | P1 |
| P09 | GAME-OVER-TRANSITION | #15 游戏结束屏幕 GDD 设计后 | P1 |
| P10 | MAP-SCROLL | #14 线性地图导航 GDD / 主菜单地图浏览 | P2 |

---

## Open Questions

1. **P04 Glow 强度** — Godot 4.6 tonemapping 前处理的 Glow 效果须在 Vertical Slice milestone 实机校准，确认 α=0.4 是否可见。
2. **P01 触觉反馈** — iOS/Android 触觉 API（`HapticFeedback`）在 Godot 4.6 中的支持程度待核验（引擎参考文档尚未覆盖此模块）。
3. **Player Journey** — `design/player-journey.md` 尚未创建。创建后须回检本规范库中各模式的"情感时机"是否与玩家旅程吻合。
