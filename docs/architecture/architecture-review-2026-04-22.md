# Architecture Review Report

**日期**：2026-04-22  
**引擎**：Godot 4.6（Compatibility / OpenGL 3.3）  
**审计者**：/architecture-review 技能（Opus 4.6）+ godot-specialist 引擎专家  
**已审 GDD**：2（board-state-management.md, block-placement-elimination.md）  
**已审 ADR**：4（ADR-0001 ~ ADR-0004，全 Accepted）

---

## 总体评级：⚠️ CONCERNS

CONCERNS 原因：
- 32 条技术需求中 8 条无 ADR 覆盖（25% Gap），均为 Core 层
- 1 条 HIGH 级引擎反模式发现（`_input` vs `_unhandled_input`）
- 4 条 MEDIUM/LOW 级引擎专家新增发现

不判 FAIL 的原因：Foundation 层所有需求（TR-board-001~011）已 100% 覆盖；缺口系统对应 GDD 尚未设计，尚未进入实现阶段；无阻断性跨 ADR 冲突。

---

## 可追溯性摘要

| 状态 | 数量 | 占比 |
|------|------|------|
| ✅ 已覆盖 | 20 | 62.5% |
| ⚠️ 部分覆盖 | 4 | 12.5% |
| ❌ 缺口 | 8 | 25.0% |
| **合计** | **32** | **100%** |

---

## 全量可追溯性矩阵

### #1 棋盘状态管理

| TR-ID | 需求 | ADR 覆盖 | 状态 |
|-------|------|---------|------|
| TR-board-001 | BoardState 为 Resource，依赖注入，禁止 Autoload | ADR-0001（核心决策） | ✅ |
| TR-board-002 | CellState class_name，occupied + color 两字段 | ADR-0001（Key Interfaces） | ✅ |
| TR-board-003 | CellColor 枚举定义在 CellState 类内部 | ADR-0001（Key Interfaces） | ✅ |
| TR-board-004 | 扁平一维数组行优先存储；边界检查先于索引计算 | ADR-0001（接口定义，存储实现未显式决策） | ⚠️ |
| TR-board-005 | GRID_WIDTH/HEIGHT 私有字段，只读访问 | ADR-0001（Key Interfaces） | ✅ |
| TR-board-006 | get_cell/get_row/get_column 返回副本而非引用 | ADR-0001（Key Interfaces） | ✅ |
| TR-board-007 | set_cell + clear_cells(Array[Vector2i]) 写入 API | ADR-0001（Key Interfaces） | ✅ |
| TR-board-008 | get_occupied_count() O(n) 全量扫描，无缓存 | ADR-0001（Key Interfaces） | ✅ |
| TR-board-009 | clone() 深拷贝，禁止 duplicate() | ADR-0001（核心决策 + 调用方约束） | ✅ |
| TR-board-010 | board_changed 信号在任何格写入后发射 | ADR-0001（Key Interfaces） | ✅ |
| TR-board-011 | 默认 8×8，可配置 GRID_WIDTH 6-10 / GRID_HEIGHT 6-12 | ADR-0001（隐式，无配置值显式决策） | ⚠️ |

### #6 方块放置与消除

| TR-ID | 需求 | ADR 覆盖 | 状态 |
|-------|------|---------|------|
| TR-place-001 | screen_to_grid → Vector2i，越界返 (-1,-1) | ADR-0004（Key Interfaces） | ✅ |
| TR-place-002 | 仅追踪第一个 finger_id，忽略第二根手指 | ADR-0004（多点触控处理） | ✅ |
| TR-place-003 | 锚点格语义：手指位置直接映射棋盘格 | ADR-0004（坐标映射原理） | ✅ |
| TR-place-004 | 3 Slot 候选区管理（Empty/non-Empty + 刷新触发） | **—** | ❌ |
| TR-place-005 | 放置合法性验证（边界内 AND occupied=false） | ADR-0001（提供 get_cell 副本读取；验证逻辑未独立决策） | ⚠️ |
| TR-place-006 | 放置后同帧检测全行列；ClearRows/ClearCols 并行结算，交叉格去重 | **—** | ❌ |
| TR-place-007 | 消除资源产出按颜色统计 F1（BLUE→fuel, RED→gear, GOLD→ore） | **—** | ❌ |
| TR-place-008 | combo_count = |ClearRows| + |ClearCols|（F2） | **—** | ❌ |
| TR-place-009 | 软失败检测 ≤1800 次读取；SOFT_FAIL_CHECK_DELAY=0.30s | **—** | ❌ |
| TR-place-010 | 7 态状态机：IDLE/DRAGGING/PLACING/CLEARING/REFRESHING/CHECKING_FAIL/GAME_OVER | **—** | ❌ |
| TR-place-011 | CLEARING_ANIM_DURATION=0.25s 异步动画不阻塞逻辑 | **—** | ❌ |
| TR-place-012 | GAME_OVER 状态冻结全部输入，直到 reset 指令 | ADR-0004（BlockPlacementController 行为） | ✅ |
| TR-place-013 | elimination_occurred 信号结构（cleared_cells + combo_count） | ADR-0002（_wire_signals 定义） | ✅ |
| TR-place-014 | cells_cleared 信号 → 消除反馈 | ADR-0002 | ✅ |
| TR-place-015 | block_placed 信号：position + color | ADR-0002 | ✅ |
| TR-place-016 | 三个 GAME_OVER 信号（soft_fail / animation / screen） | ADR-0002 | ✅ |
| TR-place-017 | 滑出安全区外 CANCEL_EDGE_MARGIN dp 触发取消 | ADR-0004（边缘取消逻辑） | ✅ |
| TR-place-018 | MVP 颜色池 BLUE/RED（各 0.5）；GOLD Vertical Slice 引入 | **—** | ❌ |
| TR-place-019 | 拖拽幽灵 α 值：合法 0.9，非法红叠加 0.35 | ADR-0003（CanvasItem shader） | ✅ |
| TR-place-020 | 棋盘边框拖拽时发光（α=0.4） | ADR-0003（CanvasItem additive blending） | ✅ |
| TR-place-021 | 不持有下游引用，所有通信通过信号 | ADR-0002（核心决策） | ✅ |

---

## 覆盖缺口（❌ 无 ADR）

按实现影响优先级排列：

### 缺口 1（P1，Core 第一批编码前必须）
**❌ TR-place-009 / TR-place-010 / TR-place-011**：7 态状态机 + CLEARING 异步动画 + 软失败延迟

- 建议 ADR：`/architecture-decision Non-Blocking Animation Architecture（CLEARING State Pattern）`
- 覆盖：TR-place-009（软失败检测复杂度 + 延迟）、TR-place-010（完整状态机转换表）、TR-place-011（异步动画不阻塞逻辑的实现模式）
- 已在 architecture.md Required ADRs P1 列表中

### 缺口 2（P1，ShapeLibrary 编码前必须）
**❌ TR-place-018**：MVP 颜色池 BLUE/RED；GOLD Vertical Slice 引入

- 建议 ADR：`/architecture-decision Shape Library & Color Weight Architecture`
- 覆盖：颜色池定义、权重接口（`set_color_weights`）、MVP vs Vertical Slice 阶段切换策略

### 缺口 3（P2，#9/#10 GDD 设计后）
**❌ TR-place-006 / TR-place-007 / TR-place-008**：消除检测 + 资源产出 + 连消计数

- 建议 ADR：`/architecture-decision Resource Generation Formula & Elimination Logic`
- 覆盖：同帧消除检测算法、F1/F2 公式、交叉格去重实现

### 缺口 4（P2，CandidateArea GDD 设计后）
**❌ TR-place-004**：3 Slot 候选区管理

- 建议 ADR：`/architecture-decision Candidate Area Architecture`
- 覆盖：Slot 状态机、刷新触发条件、与 ShapeLibrary 的接口

### 部分覆盖项（⚠️ 建议在实现时明确）
- **TR-board-004**（存储结构）：ADR-0001 已约束接口，实现时可在代码注释中引用 GDD R2.1 而无需单独 ADR
- **TR-board-011**（配置范围）：同上，可在 LevelConfig ADR 中一并覆盖
- **TR-place-005**（合法性验证）：逻辑明确（GDD R3.2），可由 Non-Blocking Animation ADR 一并覆盖

---

## 跨 ADR 冲突检测

**无 🔴 CONFLICT**。

四个 ADR 间无数据所有权冲突、接口契约矛盾、性能预算冲突、依赖循环或状态管理冲突。

**⚠️ 轻微歧义（实现前需澄清，非阻断）**：

ADR-0004 的 `screen_to_grid` 代码示例（第 73-74 行）引用了 `board_state.get_width()` / `board_state.get_height()`，但 `InputHandler.initialize(board_rect: Rect2)` 接口签名中仅注入 `board_rect`，无 `board_state` 参数。实现 InputHandler 前需明确：网格格数从 `board_rect.size / cell_size` 推导（无需 board_state 注入），还是需要额外依赖。

---

## ADR 依赖拓扑顺序

```
Foundation（无依赖，最先实现）：
  1. ADR-0001: BoardState as Resource
  2. ADR-0003: Rendering Backend

依赖 Foundation：
  3. ADR-0002: Signal Orchestration（依赖 ADR-0001）
  4. ADR-0004: Touch Input Architecture（依赖 ADR-0002）
```

所有 ADR 均 Accepted，无 Proposed 未解决依赖，无循环依赖。✅

---

## GDD 修订标记

**无** — 所有 Approved GDD 的假设与验证后引擎行为一致。
两个 Approved GDD（board-state-management.md、block-placement-elimination.md）无需修订。

---

## 引擎兼容性审计

**引擎**：Godot 4.6 | Compatibility 渲染器  
**含 Engine Compatibility 节的 ADR**：4 / 4（100%）  
**废弃 API 引用**：无  
**过期版本引用**：无  
**Post-Cutoff API 冲突**：无  

### 引擎专家发现（godot-specialist 二次审计）

**🔴 HIGH — ADR-0004：`_input()` 应改为 `_unhandled_input()`**  
候选区 Button 节点点击会触发 InputHandler 的 `_input(event)`，将每次形状拾取动作同时处理为棋盘触控事件（以 (-1,-1) 坐标发射 touch_drag_start 信号）。改用 `_unhandled_input()` 可确保 UI Control 节点已消费的事件不被 InputHandler 重复处理。

**⚠️ MEDIUM — ADR-0001：`board_changed` 信号无参数类型，违反 ADR-0002 typed signal 规范**  
当前声明为 `signal board_changed`（无参），ADR-0002 要求所有信号使用类型化参数。建议改为 `signal board_changed(changed_cells: Array[Vector2i])`，使消费方无需主动轮询即可知道哪些格发生变化。

**⚠️ MEDIUM — ADR-0002：`_wire_signals()` 无重复连接防护**  
场景热重载或 GUT 测试中多次调用 `_ready()` 时，`signal.connect(callable)` 不自动去重，会导致同一事件触发多次回调。建议在 Risks 节补充：测试中每次 `_ready()` 后需断开信号，或在 `_wire_signals()` 中加连接存在性检查。

**⚠️ LOW — ADR-0004：`Rect2i→Rect2` 转换应在 `initialize()` 中缓存**  
`_handle_drag()` 中每次事件都执行 `Rect2(safe_rect).grow(-CANCEL_EDGE_MARGIN)` 构造，建议在 `initialize()` 一次性缓存为 `_cancel_rect: Rect2`。

**⚠️ LOW — ADR-0003：GDScript 侧向 shader 传入纹理的类型应为 `Texture`（基类），非 `Texture2D`**  
ADR shader 模板的 GLSL `sampler2D` 正确，但未说明 GDScript `ShaderMaterial.set_shader_parameter()` 调用时传入值应为 `Texture`（4.4+ 变更），可能导致实现时混淆。

**ℹ️ 说明 — ADR-0003：WorldEnvironment glow 4.6 变更不影响本项目**  
Glow 处理顺序变更仅影响依赖 WorldEnvironment glow 的 Forward+/Mobile 管线，本项目已决策用 CanvasItem shader 替代，Verification Required 项中的 glow 验证优先级可降低。

---

## architecture.md 覆盖度

| 检查项 | 结果 |
|-------|------|
| 27 个系统全部出现在架构图或 Provisional 表中 | ✅ |
| 主要数据流路径完整（触控→放置→消除→资源→胜利→存档） | ✅ |
| 初始化顺序（9 步）定义清晰 | ✅ |
| 无孤立架构（无对应 GDD 的孤立模块） | ✅ |
| API 边界契约（BoardState/BlockPlacementController/InputHandler/ShapeLibrary）明确 | ✅ |

---

## 阻断项（推进实现前必须解决）

| 优先级 | 描述 | 受影响文件 |
|--------|------|----------|
| 🔴 HIGH | ADR-0004 修订：将 `_input()` 改为 `_unhandled_input()` | docs/architecture/adr-0004-touch-input-architecture.md |
| ⚠️ MEDIUM | ADR-0004 修订：澄清 screen_to_grid 的 board_state vs board_rect 歧义 | docs/architecture/adr-0004-touch-input-architecture.md |
| ⚠️ MEDIUM | ADR-0001 修订：board_changed 信号添加类型参数 | docs/architecture/adr-0001-boardstate-as-resource.md |

---

## 下一步推荐 ADR（优先级排序）

| 优先级 | 建议 ADR | 覆盖 TR-ID | 创建时机 |
|--------|---------|-----------|---------|
| P1 | Non-Blocking Animation Architecture | TR-place-009/010/011 | BlockPlacementController 编码前 |
| P1 | Shape Library & Color Weight Architecture | TR-place-018 | ShapeLibrary 编码前 |
| P2 | Resource Generation Formula & Elimination Logic | TR-place-006/007/008 | #9/#10 GDD 设计后 |
| P2 | Candidate Area Architecture | TR-place-004 | #7 GDD 设计后 |
| P2 | Save/Load Pattern（已在 Required ADRs 列表） | TR-save-* | #13 GDD 设计后 |
