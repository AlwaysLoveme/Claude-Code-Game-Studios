# Control Manifest

> **Engine**: Godot 4.6
> **Last Updated**: 2026-04-29
> **Manifest Version**: 2026-04-29
> **ADRs Covered**: ADR-0001 / ADR-0002 / ADR-0003 / ADR-0004 / ADR-0005 / ADR-0006 / ADR-0007 / ADR-0008
> **Status**: Active — regenerate with `/create-control-manifest update` when ADRs change

`Manifest Version` 是本 manifest 的生成日期。Story 文件创建时嵌入此日期；`/story-readiness` 通过比对 story 嵌入版本与本字段，识别针对过期规则编写的 story。`Manifest Version` 与 `Last Updated` 始终一致，是同一日期为不同消费方提供的两个视角。

本 manifest 是程序员的快速参考——从所有 Accepted ADR、技术偏好和引擎参考文档抽取。规则背后的"为什么"参见所引用的 ADR。

---

## Foundation Layer Rules

*Applies to: scene management, event architecture, save/load, engine initialisation, dependency injection, query services*

### Required Patterns

#### BoardState（数据层）
- **BoardState 必须实现为 `class_name BoardState extends Resource`** — source: ADR-0001
- **BoardState 唯一创建点是 `GameScene._ready()` 中 `BoardState.new()`** — source: ADR-0001
- **所有需要 BoardState 的系统通过 `initialize()` 方法接收注入** — source: ADR-0001
- **`get_cell` / `get_row` / `get_column` 必须返回深拷贝**（手动 `var copy := CellState.new(); copy.occupied = ...; copy.color = ...`，不得直接返回内部对象引用，亦不得依赖 `Array.duplicate()`）— source: ADR-0001
- **边界检查必须先于索引计算**（`row ∈ [0, height-1] AND col ∈ [0, width-1]`，调用 `get_cell` / `set_cell` 前验证）— source: ADR-0001
- **BoardState 写入仅通过 `set_cell` 或 `clear_cells(Array[Vector2i])` 接口** — source: ADR-0001
- **BoardState 深拷贝仅通过自定义 `clone()`**（新建 BoardState + initialize() + 逐格 set_cell 复制）— source: ADR-0001
- **`board_changed` 信号必须类型化为 `signal board_changed(changed_cells: Array[Vector2i])`** — source: ADR-0001（2026-04-29 修订）

#### Signal Orchestration（信号编排）
- **信号连线由 `GameScene._ready()` 的 `_wire_signals()` 集中编排**（一处查看所有连线）— source: ADR-0002
- **GameScene 通过 `@onready var %X` 持有所有系统引用**（包括 candidate_area，依赖注入例外）— source: ADR-0002
- **所有信号必须使用类型化参数**（typed callable，遵循 GDScript 4.x 规范）— source: ADR-0002
- **信号 emit 顺序契约 C1：`slot_consumed(slot_index)` 必须早于 `board_cleared` 同帧 emit** — source: ADR-0002 + #6 GDD R3.4.1
- **信号 emit 顺序契约 C2：`block_placed(position, color)` 必须早于 `cells_cleared(cleared_cells)` 同帧 emit** — source: ADR-0002
- **消费方信号处理函数命名约定：`on_[signal_name]`** — source: ADR-0002
- **`_initialize_systems()` 必须在 `_wire_signals()` 之前调用**（确保所有系统已就绪）— source: ADR-0002

#### RefCounted Service Pattern（无状态查询服务）
- **无状态查询服务（如 ColorResourceDefinition）必须实现为 `class_name X extends RefCounted`** — source: ADR-0008
- **服务唯一创建点是 `GameScene._ready()`，通过 `initialize()` 或构造函数注入** — source: ADR-0008
- **资源 key 必须使用 `StringName`**（`&"fuel"` / `&"gear"` / `&"ore"`，O(1) 指针比较）— source: ADR-0008
- **颜色 → 资源映射必须使用 `match` 语句**（编译期 exhaustiveness）— source: ADR-0008
- **关卡卸载流程必须显式调用 `clear_level_override()`**（LevelLoader 责任，否则状态污染下一关）— source: ADR-0008

### Forbidden Approaches

- **Never 调用 `set_cell(occupied=true, color=NONE)`**（MVP 阶段非法状态）— source: ADR-0001
- **Never 调用 `duplicate()` 或 `duplicate_deep()` 复制 BoardState**（私有字段不被 Resource 序列化机制识别，必须用 `clone()`）— source: ADR-0001
- **Never 把 BoardState 注册为 Autoload Singleton**（违反 CLAUDE.md "依赖注入优于单例"，且测试无法 mock）— source: ADR-0001
- **Never 直接写入 `_cells` / `_width` / `_height` 私有字段**（必须通过 set_cell / set_clear / initialize API）— source: ADR-0001
- **Never 把 BoardState 实现为 Node2D**（路径查找脆弱，重构易断；纯数据不需要 Node 生命周期）— source: ADR-0001
- **Never 创建 EventBus / SignalBus Autoload 替代 GameScene 编排**（违反 ADR-0001 + 调试复杂度高）— source: ADR-0002
- **Never 系统间用 `get_node()` 或 `export var` 持有下游系统引用**（candidate_area 由 GameScene 注入是唯一例外）— source: ADR-0002 / GDD TR-place-021
- **Never 使用字符串信号连接 `connect("signal_name", obj, "method")`**（深 deprecated 自 4.0）— source: ADR-0002 + deprecated-apis.md
- **Never 把 RefCounted 查询服务注册为 Autoload Singleton** — source: ADR-0008
- **Never 用 `String` 类型替代 `StringName` 作资源 key**（性能损失，全项目 key 比较 O(n) 而非 O(1)）— source: ADR-0008
- **Never 用 `const Dictionary` 替代 `match` 做颜色映射**（GDScript const Dictionary 运行时仍可被修改）— source: ADR-0008
- **Never 持有 `ColorResourceDefinition` 的副本**（多副本会致 set_stage 状态不同步）— source: ADR-0008

### Performance Guardrails

- **BoardState 实例化 + clone() 同步执行**：默认 8×8 网格内存约 1 KB；clone 操作 O(W×H)，无异步加载 — source: ADR-0001

---

## Core Layer Rules

*Applies to: core gameplay loop, main player systems (BlockPlacementController, InputHandler, ShapeLibrary, CandidateArea), state machines, animation*

### Required Patterns

#### Touch Input（ADR-0004）
- **InputHandler 必须实现为 `class_name InputHandler extends Node2D`** — source: ADR-0004
- **InputHandler 必须使用 `_unhandled_input(event)` 而非 `_input(event)`**（候选区 Button 消费事件不会再到达 InputHandler）— source: ADR-0004
- **InputHandler 必须挂载于 GameScene 直接子节点**（不在 CanvasLayer / SubViewport，确保 _unhandled_input 路径完整）— source: ADR-0004 + #5 GDD R1.4
- **`screen_to_grid(screen_pos: Vector2) → Vector2i`，越界返回 `Vector2i(-1, -1)`** — source: ADR-0004
- **`initialize(board_rect: Rect2, grid_width: int, grid_height: int)` 三参数注入网格信息**（不依赖 board_state） — source: ADR-0004
- **`DisplayServer.get_display_safe_area()` 在 `initialize()` 中缓存**（避免每帧调用）— source: ADR-0004
- **`_cancel_rect: Rect2` 在 `initialize()` 中预计算**（消除每帧 Rect2i→Rect2 转换开销）— source: ADR-0004
- **F2 边缘检测必须使用 `_get_safe_area_in_viewport_coords()`**（screen px → viewport logical px，DPI≥2 设备关键）— source: ADR-0004 + #5 GDD F2
- **多点触控仅追踪第一根手指（`_tracked_finger_id`），第二根手指静默忽略** — source: ADR-0004
- **拖拽中重新 `initialize()`：新参数存入 `_pending_init_params`**，在 touch_drag_end 后应用 — source: #5 GDD R2.6
- **同帧 ScreenTouch + ScreenDrag：`touch_drag_start` 必须先于 `touch_drag_move` emit**（GDScript 单线程同步保证）— source: #5 GDD R6.6
- **候选区 Slot 必须设置 `mouse_filter = MOUSE_FILTER_IGNORE`**（让 _unhandled_input 接收触摸）— source: ADR-0004 + #5 GDD R1.2
- **触控信号定义统一规格**：`touch_drag_start(finger_id: int, grid_pos: Vector2i)` / `touch_drag_move(...)` / `touch_drag_end(...)` / `touch_drag_interrupted(reason: StringName)`，MVP 不含 source_slot 参数 — source: #5 GDD R6

#### State Machine + Non-Blocking Animation（ADR-0005）
- **BlockPlacementController 状态机使用 `enum PlacementState`**（GDScript 惯用法）— source: ADR-0005
- **7 态状态机：`IDLE / DRAGGING / PLACING / CLEARING / AWAITING_CANDIDATE_REFRESH / CHECKING_FAIL / GAME_OVER`** — source: ADR-0005（2026-04-29 修订）
- **异步等待必须使用 `await get_tree().create_timer(duration).timeout`**（不阻塞帧循环）— source: ADR-0005
- **所有 `await` 调用后必须紧接 `if not is_instance_valid(self): return` 守卫**（防止场景销毁后悬空 await）— source: ADR-0005
- **R3.4 执行顺序硬序：(a)写入棋盘 → (b)`candidate_area.consume(slot_index)` → (c)消除检测 + emit cells_cleared/elimination_occurred → (d)若 occupied_count==0 emit `board_cleared`** — source: ADR-0005 + #6 GDD R3.4
- **棋盘清空时进入 `AWAITING_CANDIDATE_REFRESH` 状态，await `candidate_area.candidate_area_refreshed`**（避免空候选区上误判软失败）— source: ADR-0005
- **`SOFT_FAIL_CHECK_DELAY ≥ CLEARING_ANIM_DURATION + 0.05s`**（在 initialize() 中 assert）— source: ADR-0005
- **`candidate_area: CandidateArea` 通过 `@export` 由 GameScene 注入**（依赖注入例外，反向回调仍走信号）— source: ADR-0005 / #6 GDD R3.5
- **GAME_OVER 状态：BlockPlacementController 忽略 InputHandler 信号**（输入冻结，InputHandler 无感知）— source: ADR-0004 + ADR-0005
- **行/列消除同帧并行结算，行列交叉格仅计一次资源**（去重）— source: #6 GDD R4.4

#### ShapeLibrary（ADR-0006）
- **ShapeLibrary 必须实现为 `class_name ShapeLibrary extends Node`** — source: ADR-0006
- **`get_shapes(count: int, fill_rate: float = 0.0) -> Array[ShapeData]` 公开接口**（fill_rate 钳制 [0.0, 1.0]，count<0 返 [] + push_error）— source: ADR-0006（2026-04-29 b 修订）
- **`_color_weights` 类型为 *无类型* `Dictionary`**（key=int CellColor 枚举值，value=float；规避 .tres 反序列化 enum key 类型降级）— source: ADR-0006
- **MVP 默认权重：`{int(CellColor.BLUE): 0.5, int(CellColor.RED): 0.5}`**（GOLD 在 VS 阶段引入）— source: ADR-0006 + #6 GDD R2.5
- **形状大小权重必须使用 smoothstep 公式**：`s(f)=f²(3-2f)`；`w_large=1.0+3.0(1-s)`；`w_medium=1.0+2.0·s(4f(1-f))`；`w_small=1.0+3.0s` — source: ADR-0006 + #2 GDD F1
- **`set_color_weights(weights: Dictionary)` 接收无类型 Dictionary，空表 push_error 并保持上次有效权重** — source: ADR-0006
- **加权随机选色浮点兜底**：返回迭代到的最后一个 key（`last_color`），不依赖 `keys().back()` — source: ADR-0006
- **形状池内存储用 `PackedVector2Array`，返回前转为 `Array[Vector2i]`**（GDScript 不支持 Array[Array[Vector2i]] 嵌套泛型）— source: ADR-0006
- **测试支持：暴露 `set_rng_seed(seed: int)`** — source: ADR-0006

#### CandidateArea（ADR-0007）
- **CandidateArea 必须实现为 `class_name CandidateArea extends Node`** — source: ADR-0007
- **`CANDIDATE_SLOT_COUNT = 3`**（const，registry 锁定）— source: ADR-0007 + #7 GDD R1
- **`_slots` 类型为 `Array[Variant]`**（合法包含 null，非 `Array[ShapeData]`）— source: ADR-0007 + #7 GDD R5
- **`_pending_supplements: Dictionary` 数据结构**（key=slot_index，value=占位 bool；选 Dictionary 是为幂等性）— source: ADR-0007 + #7 GDD R3
- **`consume(slot_index)` 必须使用 `call_deferred("_resolve_pending_supplements")` 推迟到帧末**（不立即补位）— source: ADR-0007
- **`_on_board_cleared()` 必须**同步**调用 `_pending_supplements.clear()`**（非 call_deferred；R3.5 C3 契约）— source: ADR-0007
- **`_resolve_pending_supplements()` 仅由 `call_deferred` 路径调用**（R3.5 C4 契约）— source: ADR-0007
- **`_exit_tree()` 必须显式 `disconnect` `block_placement_controller.board_cleared`**（候选区与 controller 是兄弟节点，生命周期不绑定）— source: ADR-0007 + #7 GDD F2
- **R4 步骤 1 必须 `tween.kill()` 切断进行中的 R3 补位 Tween**（避免新旧形状叠加）— source: ADR-0007
- **R4 fill_rate 断言必须使用 `is_zero_approx(_get_fill_rate())`**（容差 1e-5；禁止 `== 0.0` 浮点直比）— source: ADR-0007
- **测试钩子接口必须暴露 `_get_dim_tween_for_test` / `_get_supplement_tween` / `_get_pending_supplements_for_test`**（最后一个返回 `dict.duplicate()` 副本）— source: ADR-0007 + #7 GDD R6.1

### Forbidden Approaches

#### Touch Input
- **Never 使用 `_input(event)` 处理触控**（候选区 Button 节点会消费事件，导致每次形状拾取触发 touch_drag_start(-1,-1)）— source: ADR-0004
- **Never 在触控响应逻辑中调用 `grab_focus()`**（Godot 4.6 Dual-focus 系统，触控焦点与键盘焦点已分离）— source: ADR-0004
- **Never 使用 `Input.is_action_pressed()` 处理连续拖放坐标**（Input Actions 为离散事件设计，不适合坐标流）— source: ADR-0004
- **Never 让 BlockPlacementController 自己实现 `_input()`**（违反单一职责，screen_to_grid 应独立可测试）— source: ADR-0004

#### State Machine
- **Never 使用状态类层次（每状态一个 GDScript 类）**（7-10 态状态机用 enum + match 是 GDScript 惯用法，类层次为过度设计）— source: ADR-0005
- **Never 使用 `_process(delta)` 手动计时器替代 `await`**（SceneTreeTimer/await 是 Godot 4.x 惯用定时模式）— source: ADR-0005
- **Never 使用 AnimationPlayer Method Track 驱动状态转换**（违反逻辑-视觉分离原则）— source: ADR-0005
- **Never 跳过 `await` 后的 `is_instance_valid(self)` 守卫**（场景切换时会触发野指针错误）— source: ADR-0005

#### ShapeLibrary
- **Never 使用 typed `Dictionary[CellColor, float]` 作 `_color_weights` 类型**（enum key 在 .tres 反序列化后类型降级为 int）— source: ADR-0006
- **Never 让 ShapeLibrary 持有 BoardState 或下游系统引用**（零耦合原则，发射 0 个信号）— source: ADR-0006
- **Never 让 ShapeLibrary 发射信号**（纯函数风格服务）— source: ADR-0006

#### CandidateArea
- **Never 立即补位（`consume()` 中同步调用 `get_shapes(1, ...)`）**（违反 R3.5 时序契约 — 同帧 board_cleared 来时 R4 会覆盖刚补的形状）— source: ADR-0007
- **Never `_on_board_cleared` 用 `call_deferred` 清空 `_pending_supplements`**（违反 R3.5 C3 契约 — 帧末 _resolve 执行时队列必须已空）— source: ADR-0007
- **Never 外部代码直接调用 `_resolve_pending_supplements()`**（违反 R3.5 C4 契约）— source: ADR-0007
- **Never 在候选区数据层使用 EventBus 替代依赖注入**（与 ADR-0008 一致）— source: ADR-0007

### Performance Guardrails

- **CLEARING 状态等待时长**：`CLEARING_ANIM_DURATION = 0.25s`（可调旋钮 0.1–0.5s）— source: ADR-0005 + #6 GDD Tuning Knobs
- **软失败检测延迟**：`SOFT_FAIL_CHECK_DELAY = 0.30s`（下界 = CLEARING_ANIM_DURATION + 0.05s）— source: ADR-0005
- **软失败检测复杂度上界**：`S × W × H × N_cells ≤ 1800` 次格读取（默认 8×8 上界 960 次）— source: ADR-0005 + #6 GDD F3
- **候选区数据补位 ≤ 1 帧（16.6ms @ 60fps）**；视觉淡入 ≤ 0.15s 异步播放，不阻塞数据 — source: ADR-0007 + #7 GDD F1
- **候选区 R8 拖拽视觉过渡时长**：touch start DIMMED 80ms / 取消恢复 80ms / 放置成功瞬间 0ms — source: #7 GDD R8

---

## Feature Layer Rules

*Applies to: secondary mechanics, AI systems, secondary features (resource generation, quota, victory, save/load, level loading)*

**当前 Feature 层无 Accepted ADR 直接覆盖**。规则将在以下 ADR 创建后填充：
- **ADR-0009 Level Config Loading & Lifecycle**（覆盖 #4 LevelLoader / .tres 加载 / F1 验证 / Stage 注入时序 / clear_level_override 调用纪律）— P2
- **ADR-0010 Resource Generation Formula**（覆盖 #9 颜色资源生成 F1 fuel/gear/ore yield 公式 / 行列去重算法）— P2

**Feature 层临时规则**（GDD 已 Approved 但 ADR 未创建，引用 GDD 作为权威）：
- **关卡配置存储为 `.tres` Resource 文件**（不使用 JSON）— source: #4 GDD R1
- **关卡加载器在反序列化后必须执行 F1 验证规则**（配额非空 + 颜色激活 + ID 唯一）— source: #4 GDD F1
- **颜色权重使用 `PackedFloat32Array`（4 元素，索引对应 [NONE, BLUE, RED, GOLD]）**，加载器转为 Dictionary 后传给 ShapeLibrary — source: #4 GDD R2.3
- **关卡 ID 在同一 AreaConfig 内必须唯一**（重复 ID 报错拒绝加载）— source: #4 GDD R3.2

---

## Presentation Layer Rules

*Applies to: rendering, audio, UI, VFX, shaders, animations, EliminationFeedback (#16), GameHUD (#15)*

### Required Patterns

- **渲染后端选择 Compatibility（OpenGL 3.3 / GLES3）**（移动端中端 Android 60fps 稳定）— source: ADR-0003
- **shader uniform 纹理类型用 `sampler2D`**（Compatibility 与 Forward+ 着色器语法差异）— source: ADR-0003
- **GDScript 向 shader 传纹理时，参数类型用 `Texture` 基类**（Godot 4.4+ 变更，非 `Texture2D`）— source: ADR-0003 + deprecated-apis.md

### Forbidden Approaches

- **Never 依赖 WorldEnvironment glow 的后处理效果**（Compatibility 渲染器下受限；4.6 处理顺序变更）— source: ADR-0003
- **Never 使用 SubsurfaceScattering / SDFGI / Volumetric Fog**（这些是 Forward+ 限定特性，Compatibility 不支持）— source: ADR-0003

### Performance Guardrails

- **Compatibility 渲染器在中端 Android 目标设备上 60fps 稳定**（Verification Required）— source: ADR-0003

---

## Global Rules (All Layers)

### Naming Conventions

| 元素 | 约定 | 示例 |
|------|------|------|
| Classes | PascalCase | `BlockGrid`, `ResourceSlot`, `ShapeLibrary`, `CandidateArea` |
| Variables / Functions | snake_case | `move_speed`, `clear_row()`, `get_shape_at(slot_index)` |
| Signals | snake_case 过去式 | `block_cleared`, `slot_consumed`, `board_cleared`, `candidate_area_refreshed` |
| Files | snake_case 匹配类名 | `block_grid.gd`, `candidate_area.gd`, `shape_library.gd` |
| Scenes | PascalCase 匹配根节点 | `BlockGrid.tscn`, `CandidateArea.tscn` |
| Constants | UPPER_SNAKE_CASE | `MAX_RESOURCE`, `GRID_WIDTH`, `CANDIDATE_SLOT_COUNT`, `CLEARING_ANIM_DURATION` |

source: `.claude/docs/technical-preferences.md`

### Performance Budgets

| 指标 | 值 |
|------|---|
| Target framerate | 60 fps |
| Frame budget | 16.6 ms |
| Draw calls | ≤ 100（2D 移动端） |
| Memory ceiling | ≤ 256 MB（中端 Android） |

source: `.claude/docs/technical-preferences.md`

### Approved Libraries / Addons

- **GUT (Godot Unit Testing)** — approved for unit + integration testing — source: `.claude/docs/technical-preferences.md`

### Forbidden APIs (Godot 4.6)

These APIs are deprecated and **MUST be replaced** with the alternative listed.
Source: `docs/engine-reference/godot/deprecated-apis.md`

#### Methods & Properties

| Deprecated | Use Instead | Since |
|------------|-------------|-------|
| `yield()` | `await signal` | 4.0 |
| `connect("signal", obj, "method")` | `signal.connect(callable)` | 4.0 |
| `instance()` / `PackedScene.instance()` | `instantiate()` | 4.0 |
| `get_world()` | `get_world_3d()` | 4.0 |
| `OS.get_ticks_msec()` | `Time.get_ticks_msec()` | 4.0 |
| `duplicate()` for nested resources | `duplicate_deep()`（项目 BoardState 用自定义 `clone()`，见 ADR-0001）| 4.5 |
| `Skeleton3D.bone_pose_updated` | `skeleton_updated` | 4.3 |
| `AnimationPlayer.method_call_mode` | `AnimationMixer.callback_mode_method` | 4.3 |
| `AnimationPlayer.playback_active` | `AnimationMixer.active` | 4.3 |

#### Nodes & Classes（项目当前未使用，预防引用）

| Deprecated | Use Instead | Since |
|------------|-------------|-------|
| `TileMap` | `TileMapLayer` | 4.3 |
| `VisibilityNotifier2D` / `VisibilityNotifier3D` | `VisibleOnScreenNotifier2D` / `VisibleOnScreenNotifier3D` | 4.0 |
| `YSort` | `Node2D.y_sort_enabled` | 4.0 |
| `Navigation2D` / `Navigation3D` | `NavigationServer2D` / `NavigationServer3D` | 4.0 |

#### Patterns（不仅是 API，是模式级 forbidden）

| Deprecated Pattern | Use Instead | 理由 |
|--------------------|-------------|-----|
| 字符串 `connect()` | 类型化信号连接 | 类型安全、重构友好 |
| `$NodePath` in `_process()` | `@onready var` 缓存引用 | 性能：每帧路径查找开销 |
| 无类型 `Array` / `Dictionary` | `Array[Type]`，类型化变量 | GDScript 编译器优化 |
| GDScript 端 `Texture2D` 作 shader 参数类型 | `Texture` 基类 | 4.4+ 变更 |
| 手动 viewport post-process 链 | `Compositor` + `CompositorEffect` | 结构化后处理（4.3+）|

**典型项目例外**：ADR-0006 的 `_color_weights` 显式使用 *无类型* `Dictionary`（理由有 ADR 文档记录：enum key 在 .tres 反序列化降级为 int）— 此例外不可推广到其他场景。

### Cross-Cutting Constraints

#### 移动端触控（technical-preferences.md）

- **Target Platforms**：iOS / Android
- **Input Methods**：纯触控（无键盘 / 手柄 / 鼠标）
- **最小触摸目标**：44 × 44 dp（移动端可访问性标准）
- **方向**：竖屏（Portrait）
- **设备适配范围**：iPhone SE（375 px）至 Pro Max（430 px）宽度
- **禁止 hover-only 交互**

source: `.claude/docs/technical-preferences.md` + #5 GDD R1.4 + #7 GDD UI Requirements

#### 测试纪律

- **核心系统必须有 GUT 测试**（资源计算 / 方块放置逻辑 / 关卡配额判定）— source: `.claude/docs/technical-preferences.md`
- **测试必须确定性**（无随机种子无时间依赖；ShapeLibrary 必须 `set_rng_seed`，ColorResourceDefinition 必须 `set_stage_for_testing`）— source: ADR-0006 / ADR-0008
- **测试必须隔离**（每个测试 setup/teardown 自管理状态；ColorResourceDefinition 测试 teardown 必须恢复 `Stage.MVP`）— source: ADR-0008

#### 数据驱动配置

- **关卡参数（配额 / 颜色权重 / 棋盘尺寸）必须外部配置**（`.tres`），禁止硬编码 — source: #4 GDD + CLAUDE.md Coding Standards
- **形状池可在 MVP 阶段内联，VS 阶段迁移到 .tres 时 `get_shapes` / `set_color_weights` 接口不变** — source: ADR-0006 Migration Plan

#### 可访问性

- **色盲玩家可辨识**：空槽位需虚线边框或内部 `+` 图标，对比度 ≥ 3:1 — source: #7 GDD Visual/Audio Requirements
- **#25 色盲辅助模式（VS 阶段）**：通过形状/图标差异化补充颜色信息 — source: design/accessibility-requirements.md

---

## ADR Reference Index

| ADR | 标题 | 主要约束层 | Status |
|-----|------|----------|--------|
| ADR-0001 | BoardState as Resource | Foundation | Accepted |
| ADR-0002 | Signal Orchestration Pattern | Foundation | Accepted（含 2026-04-29 in-place revision）|
| ADR-0003 | Rendering Backend (Compatibility) | Presentation | Accepted |
| ADR-0004 | Touch Input Architecture | Core (Input) | Accepted |
| ADR-0005 | Non-Blocking Animation (CLEARING State) | Core (State Machine) | Accepted（含 2026-04-29 in-place revision）|
| ADR-0006 | Shape Library & Color Weight | Core (Domain Service) | Accepted（含 2026-04-29 a/b in-place revisions）|
| ADR-0007 | Candidate Area Architecture | Core (Gameplay) | Accepted |
| ADR-0008 | RefCounted Service Pattern | Foundation (Pattern) | Accepted |

---

## 维护说明

- **新增 ADR Accepted 后**：运行 `/create-control-manifest update`（重新生成本文件）
- **现有 ADR 修订后**：同上
- **本文件被 Story 文件嵌入版本时使用**：每个 story 创建时记录 `Manifest Version: 2026-04-29`，`/story-readiness` 比对识别过期 story
- **不要手工编辑本文件**：所有规则必须通过 ADR 流程引入；本文件是 ADR 库的扁平视图
