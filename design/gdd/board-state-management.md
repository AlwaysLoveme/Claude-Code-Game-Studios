# 棋盘状态管理 (Board State Management)

> **Status**: Approved — 经 4 次评审，共 29 条 Blocking 全部解决（第三次 5 条 + 第四次 3 条）
> **Author**: User + Claude Agents
> **Last Updated**: 2026-04-21（/design-review 第四次评审修订版，正式 Approved）
> **Implements Pillar**: 基础设施层（服务 Pillar 1/3 的数据基础）
> **Systems Index**: #1 — MVP | Foundation Layer
> **File**: design/gdd/board-state-management.md

---

## Overview

棋盘状态管理是《云海航路》核心数据层的基础：一个 N×M 的格状态容器，为每格维护 `CellState = {occupied: bool, color: CellState.CellColor}`，并向所有依赖系统提供同步的读写接口（`get_cell` / `set_cell`）。它不包含任何游戏逻辑——不判断是否消除，不检测失败，不产生事件。它是整个棋盘系统的单一数据源：方块放置与消除写入格状态，软失败检测读取格状态，HUD 查询填满率——全部通过同一接口、同一数据。棋盘尺寸（默认 8×8）通过调节旋钮配置，不硬编码于调用方。

---

## Player Fantasy

**本系统为纯基础设施层，无直接玩家幻想。**

玩家感受到的是它所支撑的系统所产生的效果：方块放置的即时响应（Pillar 1）、颜色决策的策略感（Pillar 3）。棋盘状态管理本身对玩家透明——它的成功定义是"玩家感受不到它的存在"。

---

## Detailed Design

### Core Rules

**R1 CellState 数据结构**
- R1.1 `CellState` 为 GDScript 自定义类型（`class_name CellState extends RefCounted`），持有两个字段：
  - `occupied: bool`（该格是否被占用）
  - `color: CellColor`（占用格的颜色标识符）
  - **构造函数签名**：`func _init(p_occupied: bool = false, p_color: CellColor = CellColor.NONE)`（支持无参与带参两种调用形式；AC 中出现的 `CellState.new(true, CellState.CellColor.BLUE)` 依赖此签名）
- R1.2 `CellColor` 枚举：`enum CellColor { NONE=0, BLUE=1, RED=2, GOLD=3 }`，**定义在 `CellState` 类内部**。调用方通过 `CellState.CellColor.BLUE` 等路径引用，无需单独文件。**不使用 Godot 内置 `Color` 类型**——颜色在此仅是资源类型标识符，与渲染颜色值的映射由表现层维护
- R1.3 合法状态约束：
  - `occupied=false` → `color` **必须**为 `CellState.CellColor.NONE`（空格无颜色）
  - `occupied=true, color=BLUE/RED/GOLD` → 有色格，产出对应资源
  - `occupied=true, color=NONE` → **MVP 阶段非法**（该状态保留为 Vertical Slice 特性预留，如障碍格机制；MVP 阶段 `set_cell` 通过以下规则拒绝此写入）
  - **错误处理规则（适用于所有非法状态）：**
    - **Debug 构建**：`set_cell` 对 `occupied=false, color≠NONE` 和 `occupied=true, color=NONE` 均执行 `push_error` + `assert(false)` + 拒绝写入，进程中断，暴露调用方 bug
    - **Release 构建**：`set_cell` 对同类非法状态执行 `push_error` + 拒绝写入（非法状态的拒绝是全构建约束，不仅限于 Debug）

**R2 内部存储结构**
- R2.1 内部以扁平化一维数组存储：`_cells: Array[CellState]`，长度 = `GRID_WIDTH × GRID_HEIGHT`
- R2.2 坐标映射：`index = row × GRID_WIDTH + col`

| 符号 | 类型 | 范围 | 说明 |
|------|------|------|------|
| `row` | `int` | `0–GRID_HEIGHT-1` | 行（y 轴，从上到下） |
| `col` | `int` | `0–GRID_WIDTH-1` | 列（x 轴，从左到右） |
| `GRID_WIDTH` | `int` | 6–10（默认 8）| 列数，初始化时固定 |
| `GRID_HEIGHT` | `int` | 6–12（默认 8）| 行数，初始化时固定 |

示例：`row=3, col=5, GRID_WIDTH=8` → `index = 3×8+5 = 29`

**R3 核心规则**
- R3.1 **边界约束**：越界 `get_cell` 记录 `push_error` 并返回 `CellState(false, NONE)`（不崩溃，**无** Debug assert）；越界 `set_cell` 记录 `push_error` 并忽略（Debug 模式另行 `assert(false)`）。**不对称设计说明（有意）**：`get_cell` 不触发 Debug assert，因为调用方可能对边界格做防御性查询；`assert(false)` 仅用于 `get_row`/`get_column`/`set_cell` 等精确寻址接口——这些接口越界说明调用方逻辑错误，值得立即暴露；`get_cell` 越界同样是错误，但更可能是边界探测场景，故只记录错误不中断进程。**推荐做法**：调用方在批量探测时应先校验坐标（`0 ≤ row < get_height() AND 0 ≤ col < get_width()`）而非依赖 `get_cell` 的越界降级。**实现注意**：GDScript 数组支持负数索引（`_cells[-n]` 等价于 `_cells[_cells.size()-n]`），下列三类越界情形均会产生静默访问真实格数据的 bug：(1) `row < 0`（如 `row=-1` → `index=-8` → `_cells[-8]` 访问末尾真实格）；(2) `col < 0`（如 `col=-1` → `index=-1` → `_cells[-1]` 访问最后一格）；(3) `col = GRID_WIDTH`（如 `col=8, W=8` → `index=8`，合法索引，但访问第 1 行第 0 列，返回错误数据而非越界保护）。**边界检查必须在 index 计算之前独立验证 row 和 col 两个条件：`0 ≤ row < GRID_HEIGHT AND 0 ≤ col < GRID_WIDTH`，二者缺一不可。**
- R3.2 **初始状态**：`initialize(width, height)` 唯一初始化入口；所有格填充 `CellState(false, NONE)`
- R3.3 **原子性**：`set_cell` 单格原子写入；批量写入（放置、消除）由调用方循环调用，本系统不提供事务
- R3.4 **尺寸固定性**：运行期间 `GRID_WIDTH`/`GRID_HEIGHT` 不可变；调整尺寸须重新 `initialize()`（全盘重置）
- R3.5 **无副作用**：本系统不发射信号、不产生游戏事件、不持有逻辑状态；全部接口同步完成
- R3.6 **返回副本**：`get_cell`、`get_row`、`get_column` 均返回 `CellState` 的深拷贝，而非内部对象的引用。调用方对返回值的字段修改**不影响**内部 `_cells` 存储；如需修改格状态，必须通过 `set_cell`。**GDScript 实现要点**：`RefCounted` 赋值（`var copy = _cells[i]`）只复制引用，不复制数据。实现深拷贝须显式创建新对象并逐字段赋值：`var copy := CellState.new(); copy.occupied = _cells[i].occupied; copy.color = _cells[i].color`。不得使用 `_cells[i]` 直接返回，亦不得依赖 `Array.duplicate()`（数组元素仍为引用）。

**R4 公开接口**

| 接口 | 签名 | 说明 |
|------|------|------|
| 初始化 | `initialize(width: int, height: int) → void` | 创建/重置格数组 |
| 读棋盘宽度 | `get_width() → int` | 返回当前列数（GRID_WIDTH）；私有字段 `_width` 的只读访问 |
| 读棋盘高度 | `get_height() → int` | 返回当前行数（GRID_HEIGHT）；私有字段 `_height` 的只读访问 |
| 读单格 | `get_cell(row: int, col: int) → CellState` | 越界记录 push_error 并返回空格（无 Debug assert，见 R3.1）|
| 写单格 | `set_cell(row: int, col: int, state: CellState) → void` | 越界忽略 |
| 读整行 | `get_row(row: int) → Array[CellState]` | 长度 = get_width() |
| 读整列 | `get_column(col: int) → Array[CellState]` | 长度 = get_height() |
| 批量清除 | `clear_cells(cells: Array[Vector2i]) → void` | **Vector2i(row, col)**；重置为空格（与 get_cell/set_cell 顺序一致）|
| 行满检测 | `is_row_full(row: int) → bool` | 该行所有格 occupied=true 时返回 true；越界返回 false + 记录 push_error（无 Debug assert，与 get_cell 越界策略一致）|
| 列满检测 | `is_column_full(col: int) → bool` | 该列所有格 occupied=true 时返回 true；越界返回 false + 记录 push_error（无 Debug assert，与 get_cell 越界策略一致）|
| 占用格数 | `get_occupied_count() → int` | 返回当前所有 occupied=true 的格总数（0–W×H）；**实现规定：O(n) 全量扫描**（不维护计数器，避免 initialize/重复写入/clear 的脱节风险）|
| 棋盘深拷贝 | `clone() → BoardState` | 返回新建 BoardState，尺寸与原相同（`get_width()`/`get_height()`），全部格数据深拷贝（独立的 CellState 对象，修改副本不影响原）；若源未初始化（`_cells` 为空），返回未初始化的空 BoardState |

> **架构约束**：`GRID_WIDTH`/`GRID_HEIGHT` 存储为私有字段 `_width`/`_height`（防止外部意外写入破坏 R3.4 不可变性），对外仅通过 `get_width()`/`get_height()` 暴露只读访问。**GDScript 没有 `readonly` 关键字**，私有字段是唯一可靠的不可变保证。
>
> `is_row_full`/`is_column_full` 的消费方契约待 #8 GDD 设计完成后确认。注意：#6（方块放置与消除）自行实现消除检测遍历，不依赖这两个接口；`get_occupied_count()` 供 #15（HUD）计算 fill_rate，`get_width()`/`get_height()` 为 fill_rate 分母提供权威值。
>
> **clear_cells 循环的 Debug assert 规则**：循环内对越界坐标只使用 `push_error`，**不使用 `assert(false)`**；Debug assert 只在循环外的前置检查（如无效 state 写入）中使用，确保 EC3 "不中断后续元素"承诺在 Debug 构建下也成立。

**R5 架构定位**
- R5.1 `BoardState` 实现为 `Resource`（依赖注入），不使用 Autoload Singleton。调用方通过构造函数或 `@export` 接收引用，支持 GUT 单元测试隔离
- R5.2 本系统无状态机（纯数据层，无 IDLE/DRAGGING 等状态）
- R5.3 **禁止 `duplicate()` 浅拷贝**：`_cells`/`_width`/`_height` 均为私有字段（下划线前缀），Godot Resource 属性系统不序列化私有字段；`Resource.duplicate()` 后新对象的 `_cells` 为空数组、`_width`/`_height` 为 0——比"浅拷贝"更危险，新对象完全失去棋盘数据。`duplicate_deep()` 对 `RefCounted` 子对象在 Godot 4.6 中同样无明确序列化保证，不应依赖。如需复制棋盘状态，必须使用 `clone()` 接口（见 R4）：新建 `BoardState`，调用 `initialize(get_width(), get_height())`，逐格用 `set_cell` 或内部字段赋值复制全部格数据

---

### States and Transitions

本系统无状态机。所有接口均为无状态的同步数据操作。

---

### Interactions with Other Systems

**上游依赖（本系统依赖的系统）**
无（Foundation 层，不依赖任何其他系统）

**下游输出（其他系统读写本系统）**

| 系统 | 操作 | 说明 |
|------|------|------|
| 方块放置与消除（#6）| `set_cell`（写）、`get_cell` / `get_row` / `get_column`（读）、`clear_cells`（消除）| 核心使用方 |
| 棋盘满/软失败（#8）| `is_row_full` / `is_column_full`（行列满检测），消费契约待 #8 GDD 设计时确认 | 检测全行/列占用 |
| 游戏主 HUD（#15）| `get_occupied_count()`（读），`get_width()` × `get_height()` 作为 fill_rate 分母 | fill_rate 显示 |
| 方块候选区（#7）| `get_occupied_count()` / `get_width()` / `get_height()`（读，用于 `_get_fill_rate()` 计算）| 候选区通过 `@export` 注入 BoardState 引用做纯查询；**不监听本系统信号**（本系统不发射信号 — R3.5）|

> **跨 GDD 对齐注意 1**：下游 GDD #6 中的 `color: Color|null` 符号已被本 GDD 重新定义为 `CellColor` 枚举整数（R1.2）。`color=null` 的语义由 `CellColor.NONE` 取代。架构阶段同步修订 #6 GDD 符号。

> **跨 GDD 对齐注意 2 — `board_cleared` 信号反向声明**（2026-04-29 候选区 GDD #7 第 3 次评审 Step 3 同步）：`board_cleared` 信号**不由 BoardState 发射**——本系统遵循 R3.5 纯数据层定位（不发射信号、不产生游戏事件、不持有逻辑状态），与 ADR-0001（BoardState as Resource）一致。`board_cleared` 由 **#6 BlockPlacementController** 在放置结算流程末尾判定 `get_occupied_count() == 0` 时 emit（详见 #6 GDD R3.4 step (d) + R6.4 信号扩展表）。候选区（#7）作为信号监听方触发 R4 全量刷新。本节追加此声明以防止未来开发者误以为应在 BoardState 添加 `board_cleared` 信号。

---

## Formulas

**F1 坐标映射（核心）**
```
index = row × GRID_WIDTH + col
```

| 符号 | 类型 | 范围 | 说明 |
|------|------|------|------|
| `row` | int | 0–GRID_HEIGHT-1 | 行索引，从上到下 |
| `col` | int | 0–GRID_WIDTH-1 | 列索引，从左到右 |
| `GRID_WIDTH` | int | 6–10（默认 8）| 列数，初始化时固定 |
| `index` | int | 0–(W×H−1) | `_cells` 数组下标 |

反向公式：`row = index ÷ GRID_WIDTH`（整除）；`col = index % GRID_WIDTH`
边界验证：`is_valid = (0 ≤ row < GRID_HEIGHT) AND (0 ≤ col < GRID_WIDTH)`
示例：row=3, col=5, W=8 → index=29；反向：29÷8=3, 29%8=5 ✓

---

**F2 棋盘填满率（调用方实现的参考规格）**
```
fill_rate = occupied_cells / (GRID_WIDTH × GRID_HEIGHT)
```

| 符号 | 类型 | 范围 | 说明 |
|------|------|------|------|
| `occupied_cells` | int | 0–W×H | 通过 `get_occupied_count()` 接口获取 |
| `GRID_WIDTH × GRID_HEIGHT` | int | 36–120（默认 64）| 总格数，通过 `get_width() × get_height()` 计算 |
| `fill_rate` | float | 0.0–1.0 | 已占用比例，供 HUD 显示 |

输出范围：[0.0, 1.0]，无需 clamp。
> **本系统通过 `get_occupied_count()` 接口提供占用格数。** 下游 #15 HUD 调用此接口计算 fill_rate，无需自持计数器。此公式为调用方的参考规格。

示例：8×8 中 40 格占用 → fill_rate = 40/64 = 0.625

---

**F3 内存占用（工程参考）**
```
memory_bytes = GRID_WIDTH × GRID_HEIGHT × sizeof(CellState)
```

| 符号 | 类型 | 范围 | 说明 |
|------|------|------|------|
| `sizeof(CellState)` | int | ~200 bytes | GDScript RefCounted 对象含对象头（~64B）+ 两字段 |
| 默认 8×8 | — | ~12.8KB | 远低于 256MB 预算 |
| 最大 10×12 | — | ~24KB | 仍可忽略 |

若内存成为瓶颈可改用 `PackedByteArray`（2 字节/格），届时修订此公式。

---

## Edge Cases

**EC1 运行期 initialize 重复调用**
场景：游戏运行中调用方再次调用 `initialize(w, h)`（如关卡重置或棋盘尺寸变更）。
处理：立即重建全空格数组，`GRID_WIDTH`/`GRID_HEIGHT` 更新为新参数。原数据无法恢复，调用方负责在调用前保存需要的状态。

**EC2 clear_cells 传入空数组**
场景：`clear_cells([])` 被调用（消除系统在无消除格时仍调用此接口）。
处理：零次循环，静默返回；不记录错误，不修改任何格状态。结果与未调用等价。

**EC3 clear_cells 含越界坐标的混合数组**
场景：`clear_cells` 传入数组中混合合法坐标与越界坐标（如 `[Vector2i(2,3), Vector2i(-1,0), Vector2i(9,9)]`）。
处理：逐项处理；合法坐标正常清除为空格；越界坐标 `push_error` 并跳过，不中断后续元素。所有合法格均被清除。

**EC4 get_row 传入越界行号**
场景：`get_row(-1)` 或 `get_row(GRID_HEIGHT)` 被调用。
处理：返回长度为 `GRID_WIDTH` 的全空格数组；`push_error` 记录错误；Debug 模式 `assert(false)`。调用方收到合法结构的空数据，不崩溃。

**EC5 get_column 传入越界列号**
场景：`get_column(-1)` 或 `get_column(GRID_WIDTH)` 被调用。
处理：与 EC4 对称——返回长度为 `GRID_HEIGHT` 的全空格数组；`push_error`；Debug 模式 `assert(false)`。

**EC6 set_cell 写入 occupied=true, color=NONE**
场景：调用方尝试写入无色占用格（MVP 阶段此状态非法，R1.3 已明确）。
处理：**Release 构建**：`push_error` + 拒绝写入，格保持原有状态不变。**Debug 构建**：额外触发 `assert(false)` 中断进程。本系统在 MVP 阶段不接受此状态；障碍格等需要 NONE 色占用格的功能留待 Vertical Slice 阶段重新评估。

**EC7 initialize 传入零或负数尺寸**
场景：`initialize(0, 8)`、`initialize(-1, -1)` 或 `initialize(8, 0)` 被调用（配置错误）。
处理：任意维度 ≤ 0 时，`push_error` 记录参数非法，提前返回；`_cells` 和尺寸字段保持上次有效初始化的状态不变；Debug 模式 `assert(false)` 使调用方立即暴露配置错误。

**EC8 set_cell 后立即 get_cell 读同格**
场景：`set_cell(r, c, state_A)` 后同帧同线程 `get_cell(r, c)` 读取。
处理：`set_cell` 为同步原子写入，`get_cell` 必然返回 `state_A`。写后即读一致性由 GDScript 单线程执行模型保证，调用方可依赖此行为。

---

## Dependencies

**上游依赖（本系统依赖的系统）**
无。棋盘状态管理是 Foundation 层第一系统，不依赖任何其他游戏系统。

**下游被依赖（依赖本系统的系统）**

| 系统 | 消费接口 | 接口状态 |
|------|---------|---------|
| 方块放置与消除（#6）| `get_cell`, `set_cell`, `get_row`, `get_column`, `clear_cells`, `get_width`, `get_height` | **已 Approved**（接口契约见 Section C）|
| 棋盘满/软失败（#8）| `is_row_full`, `is_column_full`（行列满检测）；`get_width`, `get_height`（棋盘尺寸） | 未设计（GDD 待创建）；消费接口为预期清单，待 #8 GDD 确认 |
| 游戏主 HUD（#15）| `get_occupied_count()`, `get_width()`, `get_height()`（fill_rate 分母） | 未设计（GDD 待创建）|

> 本系统的接口契约是 #6、#8、#15 系统 GDD 的约束输入——它们的设计必须与 Section C R4 的接口规格对齐。

---

## Tuning Knobs

| 调节旋钮 | 默认值 | 安全范围 | 影响哪个游戏体验 |
|---------|-------|---------|--------------|
| `GRID_WIDTH` | 8 | 6–10 | 棋盘横向格数；越小放置空间越少，难度上升 |
| `GRID_HEIGHT` | 8 | 6–12 | 棋盘纵向格数；竖屏建议 ≥ GRID_WIDTH |

> **与下游 GDD 的旋钮关系**：`GRID_WIDTH`/`GRID_HEIGHT` 以本 GDD 为权威定义（Foundation 层是唯一数据源）。下游 #6 GDD（方块放置与消除）中同名旋钮是引用——架构阶段统一为单一常量来源，下游不得重复定义独立数值。

---

## Visual/Audio Requirements

本系统为纯数据层，无视觉或音频要求。视觉反馈（格颜色渲染、消除粒子）由方块消除反馈（#16）实现；HUD 填满率显示由游戏主 HUD（#15）实现。

---

## UI Requirements

本系统为纯数据层，无 UI 要求。

---

## Acceptance Criteria

| # | 测试场景 | 通过条件 | 优先级 |
|---|---------|---------|-------|
| AC-01 | 调用 `initialize(8, 8)` 后逐格读取全部 64 格 | 全部格满足 `occupied==false AND color==CellState.CellColor.NONE`（字段断言）；`get_occupied_count()` 返回 0 | P0 |
| AC-02 | `set_cell(3, 5, CellState.new(true, CellState.CellColor.BLUE))` 后立即 `get_cell(3, 5)` | 返回对象满足 `occupied==true AND color==CellState.CellColor.BLUE`（字段级断言，不使用 `==` 对象引用比较）| P0 |
| AC-03 | `set_cell(3, 5, CellState(true, RED))` 后通过公开接口验证 | `get_cell(3,5)` 返回 `occupied=true, color=RED`；相邻格 `get_cell(3,4)` / `get_cell(3,6)` 仍为空格或原有值（未被修改）| P0 |
| AC-04 | 写入 `set_cell(0,0,CellState(true,BLUE))`、`set_cell(3,4,CellState(true,RED))`、`set_cell(7,7,CellState(true,GOLD))` | 三格各自 `get_cell` 返回与写入完全一致；其余格未被影响；无报错，无 assert 触发 | P0 |
| AC-05 | **（MVP：非法状态拒绝）**（Release 构建）尝试 `set_cell(0, 0, CellState.new(true, CellState.CellColor.NONE))` | `get_cell(0,0)` 仍为写入前状态（写入被拒绝）；记录 `push_error`；无崩溃。**此 AC 在 Vertical Slice 启用障碍格机制时重评，届时行为将从"拒绝"改为"合法写入"** | P0-Manual |
| AC-05b | **（仅 Debug 构建手动验证）** 同 AC-05 操作 | 触发 `assert(false)`，进程中断；CI 中跳过此项 | P0-Manual |
| AC-06 | **（仅手动验证）** Release + Debug 构建均尝试写入 `set_cell(2,2,CellState.new(false, CellState.CellColor.BLUE))`，前置先写入 `set_cell(2,2,CellState.new(true, CellState.CellColor.BLUE))` 作为已知状态 | Release 构建：`get_cell(2,2)` 仍返回 `occupied==true, color==BLUE`（拒绝写入）；`push_error` 被调用；无崩溃。Debug 构建：额外触发 `assert(false)` 进程中断（CI 跳过 Debug 断言部分）。**无法在标准 CI（Debug headless 构建）中全自动执行，须手动在 Release 导出包中验证** | P0-Manual |
| AC-07 | 调用 `get_cell(-1,0)` / `get_cell(8,0)` / `get_cell(0,-1)` / `get_cell(0,8)` 各一次 | 每次返回 `CellState(false, NONE)`；无崩溃；各记录 `push_error` | P0 |
| AC-08 | `set_cell(-1, 0, CellState(true, BLUE))`，随后读取 `get_cell(0, 0)` | `get_cell(0,0)` 仍为空格；棋盘其余格不变；记录 `push_error` | P0 |
| AC-09 | 成功 `initialize(8,8)` 后，先写入 `set_cell(0,0,CellState.new(true, CellState.CellColor.GOLD))` 作为已知状态，再调用 `initialize(0,8)` 和 `initialize(-1,-1)` | 两次均记录 push_error；`get_width()` 返回 8，`get_height()` 返回 8（尺寸不变）；`get_cell(0,0)` 仍返回 `occupied==true, color==GOLD`（原格数据未被覆盖）；Debug 触发 assert | **P0** |
| AC-10 | `clear_cells([Vector2i(3,2), Vector2i(0,-1), Vector2i(9,9)])` | `get_cell(3,2)` 变为空格（即 row=3, col=2）；其他合法格不变；越界坐标各记录 push_error 且不中断处理 | P1 |
| AC-11 | 已初始化 8×8 后调用 `initialize(6,10)` | 重置前 W=8,H=8；重置后 `get_width()==6 AND get_height()==10`，遍历全部 60 格（row 0–9, col 0–5）每格满足 `occupied==false AND color==CellState.CellColor.NONE`（或等价：`get_occupied_count()==0`）；`get_cell(0,7)` 返回越界保护空格 | P1 |
| AC-12 | `initialize(8,8)` 后向第 2 行（row=2）写入 `set_cell(2,0,CellState.new(true, CellState.CellColor.BLUE))`，再调用 `get_row(2)` | 返回长度为 8 的数组；`result[0].occupied==true AND result[0].color==CellState.CellColor.BLUE`；其余 7 元素为空格。**副本验证**：执行 `result[0].occupied = false`，再调用 `get_cell(2,0)`，断言 `occupied==true`（内部存储未被修改）| P0 |
| AC-13 | 向第 5 列（col=5）写入 `set_cell(0,5,CellState.new(true, CellState.CellColor.RED))` 后调用 `get_column(5)` | 返回长度为 8 的数组；`result[0].color==CellState.CellColor.RED`。**副本验证**：执行 `result[0].color = CellState.CellColor.NONE`，再调用 `get_cell(0,5)`，断言 `color==CellState.CellColor.RED`（内部存储未被修改）| P0 |
| AC-14 | 前置：先调用 `set_cell(1,1,CellState.new(true,CellState.CellColor.BLUE))`、`set_cell(3,4,CellState.new(true,CellState.CellColor.RED))`、`set_cell(7,7,CellState.new(true,CellState.CellColor.GOLD))` 建立已知占用状态，再调用 `clear_cells([Vector2i(1,1), Vector2i(3,4), Vector2i(7,7)])` | 三格均变为 `occupied=false, color=NONE`；其余格不变；无 push_error | P0 |
| AC-15 | `clear_cells([])` 被调用 | 无崩溃；无 push_error；所有格状态不变；返回正常 | P1 |
| AC-16 | 向 row=4 写满 8 格（全部 occupied=true），检查 `is_row_full(4)` 和 `is_column_full(4)` | `is_row_full(4)` 返回 true；`is_column_full(4)` 返回 false（未写满该列）| P0 |
| AC-17 | `initialize(8,8)` 后写入 10 格，调用 `get_occupied_count()` | 返回 10；再 `clear_cells([Vector2i(0,0)])` 后调用 `get_occupied_count()` 返回 9 | P0 |
| AC-18 | 对越界行调用 `is_row_full(-1)` 和 `is_row_full(8)` | 两次均返回 `false`；各记录一次 `push_error`；无崩溃 | P0 |
| AC-19 | 对越界列调用 `is_column_full(-1)` 和 `is_column_full(8)` | 两次均返回 `false`；各记录一次 `push_error`；无崩溃 | P0 |
| AC-20 | 调用 `get_row(-1)` 和 `get_row(8)` | 各返回长度为 8 的数组，全部元素满足 `occupied==false AND color==CellState.CellColor.NONE`；各记录一次 `push_error`；无崩溃 | P1 |
| AC-21 | 调用 `get_column(-1)` 和 `get_column(8)` | 各返回长度为 8 的数组，全部元素满足 `occupied==false AND color==CellState.CellColor.NONE`；各记录一次 `push_error`；无崩溃 | P1 |
| AC-22 | `initialize(8,8)` 后写 `set_cell(2,3,CellState.new(true,CellState.CellColor.BLUE))`，调用 `clone()` 得到副本 `board_b` | `board_b.get_cell(2,3).occupied==true AND color==CellState.CellColor.BLUE`；`board_b.get_width()==8 AND board_b.get_height()==8`。**独立性验证**：对 `board_b` 执行 `board_b.set_cell(2,3,CellState.new(false,CellState.CellColor.NONE))`，再对原对象调 `get_cell(2,3)`，断言 `occupied==true`（副本修改不影响原对象内部状态）| P0 |

**测试文件建议路径：** `tests/unit/board_state/board_state_management_test.gd`

---

## Open Questions

1. **GRID_WIDTH/GRID_HEIGHT 常量归属**：本 GDD 定义为权威值（存储为私有字段 `_width`/`_height`，通过 `get_width()`/`get_height()` 对外暴露），下游 #6 GDD 通过依赖注入访问，不重复定义。架构阶段创建 ADR 确认依赖注入模式。
2. **`sizeof(CellState)` 实测值**：F3 使用约 200 字节估算。在目标设备（中端 Android）上原型阶段需实测 GDScript RefCounted 开销；若 > 500 字节考虑改用 `PackedByteArray` 重构。
3. ✅ **已决策 — CellColor 枚举归属（2026-04-21）**：`CellColor` 枚举定义在 `CellState` 类内部（`class_name CellState extends RefCounted`），调用方通过 `CellState.CellColor.BLUE` 等路径引用，无需单独文件。此方案符合 GDScript 4.x 惯例，避免单独枚举文件的循环依赖风险。
4. ✅ **已决策 — `board_cleared` 信号源（2026-04-29 候选区 GDD 第 3 次评审 Step 3 同步）**：本系统**不发射** `board_cleared` 信号。该信号由 #6 BlockPlacementController 在放置结算后 emit；候选区（#7）监听 #6 而非本系统。理由：本系统遵循 R3.5 纯数据层定位，添加信号违反 ADR-0001 BoardState as Resource 决策（见 Interactions 表跨 GDD 对齐注意 2）。
