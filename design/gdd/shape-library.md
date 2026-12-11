# 方块形状库 (Shape Library)

> **Status**: Approved
> **Author**: User + Claude Agents
> **Last Updated**: 2026-04-23
> **Implements Pillar**: 心流至上（Pillar 1）/ 每次落子都是决策（Pillar 3）
> **Systems Index**: #2 — MVP | Foundation Layer
> **File**: design/gdd/shape-library.md

---

## Overview

方块形状库是《云海航路》的静态数据层，负责三件事：（1）持有 MVP 阶段全部 10 种可放置形状（Polyomino）的格坐标偏移定义；（2）维护当前关卡的颜色权重表，按加权随机分配每个 Polyomino 的 CellColor；（3）向候选区刷新流程暴露 `get_shapes(count)` 接口，一次返回 `count` 个完整 `ShapeData = { cells: Array[Vector2i], color: CellState.CellColor }` 对象。

本系统不持有棋盘引用，不发射信号，不参与放置逻辑——它只提供"拿什么形状"和"拿什么颜色"两件事的答案。架构决策由 **ADR-0006: Shape Library & Color Weight Architecture** 管辖（`ShapeLibrary extends Node`，颜色权重使用无类型 Dictionary + int 键，禁止 typed Dictionary 规避 `.tres` 反序列化 enum key 类型降级问题）。

玩家不直接与此系统交互——它是方块放置与消除（#6）和方块候选区（#7）的后台供给方，形状多样性和颜色概率分配的可调性共同支撑了"每次落子都是决策"（Pillar 3）的战略感基础。

## Player Fantasy

探险家不会知道下一片云后面藏着什么，但他们会在出发前仔细打量货仓里的存货。候选区出现的那一刻，玩家扫到的不只是几个几何形状——那是今天的补给：这一刀横的，能冲开一排燃料蓝；那个 T 形，正好卡进齿轮区的缺口。每次刷新都是一次轻微的惊喜或调整，如果手气好，三块全是你想要的颜色，脑子里就会有一种"今天的风向对了"的小满足。如果不完全合适，就要想想哪块先放能让下一轮更顺——这种低摩擦的盘算，正是让飞船保持向前的感觉。

**Pillar 对齐**：
- **Pillar 1（心流至上）**：形状多样性确保每轮刷新后都有可行路径，玩家不卡死、不被打断节奏
- **Pillar 2（世界通过玩法呼吸）**：形状携带颜色即携带世界含义——看到蓝色横条就是"今天多进燃料"，这是云海世界的存货感，不是抽象概率
- **Pillar 3（每次落子都是决策）**：颜色权重决定哪种资源更容易获得，形状多样性决定有多少种消除路径——两者叠加让每次候选区刷新既有随机惊喜，又有可评估的策略价值

## Detailed Design

### Core Rules

**R1 数据结构与初始化**

- **R1.1** `ShapeData` 为纯数据对象：`cells: Array[Vector2i]`（相对于锚点 (0,0) 的偏移列表）+ `color: CellState.CellColor`（已分配颜色，NONE 不作为生成值）
- **R1.2** 初始化顺序：节点进入场景树 `_ready()` → 构建形状池（10 种内联定义）→ 初始化默认颜色权重（MVP: BLUE=0.5 / RED=0.5）→ 初始化 `RandomNumberGenerator`
- **R1.3** 形状坐标内部以 `PackedVector2Array`（float）存储，`get_shapes()` 返回前统一转换为 `Array[Vector2i]`；调用方收到的永远是整型坐标

**R2 形状池定义（10 种 Polyomino）**

全部坐标以 (0,0) 为锚点、行优先排列：

| ID | 名称 | cells（Vector2i 列表）| 格数 |
|----|------|----------------------|------|
| 0 | 1×1 单格 | (0,0) | 1 |
| 1 | 1×2 横条 | (0,0)(1,0) | 2 |
| 2 | 2×1 竖条 | (0,0)(0,1) | 2 |
| 3 | 1×3 横条 | (0,0)(1,0)(2,0) | 3 |
| 4 | 3×1 竖条 | (0,0)(0,1)(0,2) | 3 |
| 5 | L 形 | (0,0)(0,1)(0,2)(1,2) | 4 |
| 6 | L 镜像 | (1,0)(1,1)(1,2)(0,2) | 4 |
| 7 | Z 形（横） | (0,0)(1,0)(1,1)(2,1) | 4 |
| 8 | 2×2 方块 | (0,0)(1,0)(0,1)(1,1) | 4 |
| 9 | T 形 | (0,0)(1,0)(2,0)(1,1) | 4 |

- **R2.1** MVP 阶段所有形状以固定方向出现，无旋转变体
- **R2.2** 同一次调用允许返回重复形状 ID，无去重约束

**R3 颜色权重规则**

- **R3.1** 权重表：`Dictionary`，key = `int`（CellColor 枚举整型值），value = `float`（相对权重，非归一化概率）。禁止 typed Dictionary 规避 `.tres` 反序列化类型降级（ADR-0006）
- **R3.2** MVP 默认：`{ BLUE: 0.5, RED: 0.5 }`；`NONE(=0)` 永远不出现在权重表中，若传入则静默忽略
- **R3.3** `set_color_weights(weights: Dictionary)` 约束：至少一个有效 key（1/2/3），所有 value > 0；空表或全零 → 保留旧权重 + 写入错误日志；新权重立即生效

**R4 get_shapes 接口规则**

- **R4.1** 接口签名：`get_shapes(count: int, fill_rate: float = 0.0) → Array[ShapeData]`
  - `fill_rate`：当前棋盘占用率 `[0.0, 1.0]`，由调用方传入（`BoardState.get_occupied_count() / (width * height)`）
  - `fill_rate` 省略或 = 0.0 时退化为均匀形状权重（兼容初始化阶段和测试场景）
- **R4.2** 形状大小四分类（2026-06-21 修订：细化为 4 类以独立控制 1 格与 2 格）：
  - 1 格：ID 0
  - 2 格：ID 1–2
  - 3 格：ID 3–4
  - 4 格：ID 5–9
- **R4.3** 形状大小权重由 `level_safety`（关卡难度档）× `fill_rate` 双驱动（具体公式见 F1）：`ease = level_safety × smoothstep(fill_rate)`，逐尺寸 `lerp(AGGRESSIVE, SAFE, ease)`。早期关卡（level_safety=0）大块恒主导；后期关卡满盘渐入小块救济。
- **R4.4** `level_safety` 经 `set_size_profile(level_safety: float)` 设置（关卡加载器调用，默认 0.0=早期激进；越界钳制 [0,1] + push_error，NaN→0.0）
- **R4.5** 颜色独立：每个形状颜色独立抽取，三个 Slot 颜色可相同，无多样性保障
- **R4.6** 副本保护：返回的每个 `ShapeData.cells` 为新建数组，调用方修改不影响形状池

**R5 数据流保证**

ShapeLibrary 只发出数据（`get_shapes` 返回）、只接收配置（`set_color_weights` / `set_size_profile`）。不订阅信号，不持有棋盘或候选区引用。所有调用由消费方主动发起（拉取模型）。

> **接口说明**：`get_shapes(count: int, fill_rate: float = 0.0)`（fill_rate 向后兼容，默认 0.0）+ `set_size_profile(level_safety: float)`（关卡难度档）。ADR-0006（rev c, 2026-06-21）已同步这两处接口。

### Shape Definitions

*(见 R2 形状池定义表格)*

### Color Weight System

*(见 R3 颜色权重规则)*

### States and Transitions

无状态机。此系统是纯数据提供者：

| 触发点 | 输入 | 处理 | 输出 |
|--------|------|------|------|
| 关卡加载 | `set_color_weights(weights)` | 替换颜色权重表 | 无 |
| 关卡加载 | `set_size_profile(level_safety)` | 设置关卡难度档（0=早期激进/1=后期救济）| 无 |
| 候选区刷新 | `get_shapes(3, fill_rate)` | 按 level_safety×fill_rate 调制权重抽形状 × 3，按颜色权重独立抽色 × 3 | `Array[ShapeData]`（3 元素）|
| 测试 setup | `set_rng_seed(N)` / `set_size_profile(s)` | 固定 RNG 序列 + 难度档 | 确定性输出 |

### Interactions with Other Systems

| 关联系统 | 数据流方向 | 接口 | 契约 |
|----------|-----------|------|------|
| **#6 方块放置与消除** | 消费方 | `get_shapes(3, fill_rate)` | 3 Slot 全 Empty 时调用；传入当前 fill_rate；ShapeLibrary 保证返回恰好 count 个 ShapeData |
| **#7 方块候选区**（待设计） | 消费方 | `get_shapes(3, fill_rate)` | 候选区持有 ShapeLibrary 引用；ShapeLibrary 不持有候选区引用 |
| **#1 棋盘状态管理** | 只读（无信号） | `get_occupied_count()` | 调用方在调用 `get_shapes` 前计算：`fill_rate = board.get_occupied_count() / (board.get_width() * board.get_height())` |
| **关卡加载器**（待设计） | 配置写入 | `set_color_weights(weights)` | 关卡加载时调用一次；ShapeLibrary 只存储最后一次设置的权重 |
| **CellState（ADR-0001）** | 类型引用 | `CellState.CellColor` 枚举 | 枚举权威来源为 BoardState GDD R1.2 |

## Formulas

### F1 形状大小权重（Shape Size Weighting）— 难度调制版（2026-06-21 修订）

> **修订动机**（2026-06-21，playtest 反馈驱动）：原 F1 用 fill_rate 单驱动 smoothstep，棋盘满时多发小块作"反挫败安全网"，但实测前期节奏太慢、且满盘小块导致"死不掉"（无张力）。改为**难度档（`level_safety`）× fill_rate 双驱动**：早期关卡大块主导、小块稀有（建立爽感、保留死亡张力）；后期关卡才逐步引入满盘救济（逆转空间）。详见 `docs/superpowers/specs/2026-06-21-shape-generation-difficulty-design.md`。

**四尺寸分类**（细化原 3 桶，以区分 1 格与 2 格）：1 格 = ID 0 ｜ 2 格 = ID 1–2 ｜ 3 格 = ID 3–4 ｜ 4 格 = ID 5–9。

**两套权重档**（归一化分布，Tuning Knobs）：

| 档 | w[4格] | w[3格] | w[2格] | w[1格] | 用途 |
|----|--------|--------|--------|--------|------|
| **AGGRESSIVE**（ease=0）| 0.78 | 0.12 | 0.06 | 0.04 | 大块主力，1/2 格稀有（爽感，~10% 小块作缓冲阀）|
| **SAFE**（ease=1）| 0.15 | 0.20 | 0.30 | 0.35 | 小块主力（满盘逆转救济）|

**公式**

```
s(f)        = f² × (3 - 2f)                       # smoothstep 基函数
ease        = level_safety × s(fill_rate)         # ∈ [0,1]，双驱动
w[size]     = lerp(AGGRESSIVE[size], SAFE[size], ease)   # 逐尺寸线性插值
P(size)     = w[size] / Σ w                        # 归一化（lerp 两归一化分布，Σw 恒 ≈ 1.0）
```

**变量定义**

| 符号 | 类型 | 范围 | 描述 |
|------|------|------|------|
| `fill_rate` | float | [0.0, 1.0] | 棋盘占用格数 /(GRID_WIDTH×GRID_HEIGHT)，由调用方（候选区 #7）传入 |
| `level_safety` | float | [0.0, 1.0] | 关卡难度档：0=早期激进（无安全网）/ 1=后期满救济。经 `set_size_profile()` 设置，默认 0.0 |
| `s(f)` | float | [0.0, 1.0] | smoothstep 基函数，端点一阶导为 0 |
| `ease` | float | [0.0, 1.0] | 救济强度 = level_safety × s(fill_rate)；0=纯激进，1=纯救济 |
| `w[size]` | float | (0.0, 1.0) | 某尺寸类的相对权重（AGGRESSIVE 与 SAFE 的 ease 插值）|

**设计理由**：`ease = level_safety × s(fill_rate)` 是乘积——**任一因子为 0 则 ease 为 0（激进）**。早期关卡 `level_safety=0` 时，无论棋盘多满都保持 AGGRESSIVE（小块稀有、死亡张力真实）；后期关卡 `level_safety→1` 时，空盘仍激进（s(0)=0），仅满盘 ease 升高、小块增多（逆转空间）。AGGRESSIVE 保留 ~10% 小块（1+2 格）作缓冲阀，避免纯大块死锁过度挫败。

**验证数值表**（P = 各尺寸概率 %）

| `level_safety` | `fill_rate` | `ease` | P[4格] | P[3格] | P[2格] | P[1格] | 说明 |
|------|------|------|------|------|------|------|------|
| 0.0 | 0.0 | 0.00 | 78% | 12% | 6% | 4% | 早期空盘：大块主导 |
| 0.0 | 1.0 | 0.00 | 78% | 12% | 6% | 4% | **早期满盘仍大块主导**（核心新行为，旧版此处为小块 66.7%）|
| 1.0 | 0.0 | 0.00 | 78% | 12% | 6% | 4% | 后期空盘：仍激进 |
| 1.0 | 0.5 | 0.50 | 46.5% | 16% | 18% | 19.5% | 后期半盘：救济渐入 |
| 1.0 | 1.0 | 1.00 | 15% | 20% | 30% | 35% | 后期满盘：小块主导（逆转空间）|

**抽取流程（伪代码）**

```
# 1. 计算 ease 与四类权重
s    = fill_rate² × (3 - 2·fill_rate)
ease = level_safety × s
for size in [4格, 3格, 2格, 1格]:
    w[size] = lerp(AGGRESSIVE[size], SAFE[size], ease)
# 2. 按 w 归一化抽尺寸类 → 类内 randi_range 均匀抽具体 ID
#    4格→ID5-9 ｜ 3格→ID3-4 ｜ 2格→ID1-2 ｜ 1格→ID0
# 3. 独立抽取颜色（见 F2）
```

**f = 0.0 / level_safety = 0.0 退化行为**：两者任一为 0 → AGGRESSIVE（大块 78%）。开局棋盘空旷或早期关卡均偏大块，让玩家快速铺满进入消除节奏，建立前期爽感。

---

### F2 加权颜色选取（Weighted Color Selection）

```
W_total = Σ weights[c]   （对所有 c ∈ color_keys 求和）
roll    = rng.randf() × W_total
result  = first c such that cumulative_weight[c] ≥ roll
P(c)    = weights[c] / W_total
```

**变量定义**

| 符号 | 类型 | 范围 | 描述 |
|------|------|------|------|
| `color_keys` | Array[int] | 子集 ⊆ {1, 2, 3} | 权重表中的有效颜色 key（BLUE=1 / RED=2 / GOLD=3），NONE(0) 永远不出现 |
| `weights[c]` | float | (0.0, +∞) | 颜色 `c` 的相对权重，必须 > 0 |
| `W_total` | float | (0.0, +∞) | 所有有效颜色权重之和 |
| `roll` | float | [0.0, W_total) | 随机样本 `rng.randf() × W_total` |
| `P(c)` | float | (0.0, 1.0) | 颜色 `c` 被选中的理论概率 |

**输出范围**：每种颜色概率严格处于 (0.0, 1.0) 开区间（不退化为 0 或 1）；所有颜色概率之和恒为 1.0。

**顺序不变性**：`P(c)` 仅取决于权重比例，与权重表中颜色的枚举顺序无关。

**示例计算（BLUE=0.6，RED=0.4）**

```
W_total = 0.6 + 0.4 = 1.0
P(BLUE) = 60.0%   P(RED) = 40.0%
roll ∈ [0.0, 0.6) → BLUE；roll ∈ [0.6, 1.0) → RED
```

**MVP 默认退化（BLUE=0.5，RED=0.5）**：等概率 50%/50%，与直接 `rng.randi() % 2` 概率等价；使用加权算法保证 Vertical Slice 引入 GOLD 时代码路径不变。

## Edge Cases

**E1 count 参数边界**

- **E1.1 count = 0**：返回空数组 `[]`，不报错。调用方传 0 是合法的无操作请求。
- **E1.2 count < 0**：返回 `[]` + `push_error("get_shapes: count must be >= 0, got [count]")`，负数无物理意义。
- **E1.3 count > 3**：正常返回 count 个 ShapeData，无截断，不写日志。ShapeLibrary 是通用供给方，候选区槽位数量约束由调用方负责。

**E2 fill_rate 参数边界**

- **E2.1 fill_rate < 0.0**：钳制到 0.0 + `push_error("get_shapes: fill_rate [value] out of range [0.0, 1.0], clamped to 0.0")`
- **E2.2 fill_rate > 1.0**：钳制到 1.0 + `push_error("get_shapes: fill_rate [value] out of range [0.0, 1.0], clamped to 1.0")`
- **E2.3 fill_rate = 0.0（默认值）**：`ease = level_safety × smoothstep(0) = 0` → AGGRESSIVE 档（4格78% / 3格12% / 2格6% / 1格4%），属于有意设计（棋盘空旷时鼓励快速铺满），不报错。
- **E2.4 fill_rate = NaN**：GDScript 中 `is_nan()` 检测，钳制到 0.0 + `push_error`。

**E2b level_safety 参数边界（set_size_profile，2026-06-21 新增）**

- **E2b.1 level_safety < 0.0**：钳制到 0.0 + `push_error("set_size_profile: level_safety [value] out of range [0.0, 1.0], clamped to 0.0")`
- **E2b.2 level_safety > 1.0**：钳制到 1.0 + `push_error`
- **E2b.3 level_safety = NaN**：`is_nan()` 检测，钳制到 0.0 + `push_error`
- **E2b.4 未调用 set_size_profile**：`_level_safety` 默认 0.0（早期激进），任何 fill_rate 下 ease=0 → 恒 AGGRESSIVE 档（保证 MVP 早期爽感即使关卡系统未接入也生效）。

**E3 形状池为空**

不应发生（初始化时内联定义 10 种形状），但若运行时形状池意外清空：`push_error("ShapeLibrary: shape pool is empty")` + 返回 `[]`。调用方须检查返回长度。

**E4 颜色权重边界**

| 情形 | 行为 |
|------|------|
| 传入空 Dictionary `{}` | 保留旧权重 + `push_error("set_color_weights: empty weights dictionary")` |
| 所有 value ≤ 0 | 保留旧权重 + `push_error("set_color_weights: all weights are <= 0")` |
| weights 中混入 NONE(0) key | 静默忽略该 key，其余 key 正常使用 |
| 所有颜色权重相同（如 {BLUE:1, RED:1}） | 正常运行，各 50%，无特殊处理 |
| 仅单一颜色（如 {BLUE:1}） | 合法，该颜色 100% 出现，不报错 |

**E5 GOLD 颜色在 MVP 阶段**

ShapeLibrary 透传：若调用方的颜色权重表包含 GOLD，则 GOLD 可正常出现在返回的 ShapeData 中，ShapeLibrary 不做拦截。MVP 阶段 GOLD 不出现，是因为关卡加载器调用 `set_color_weights({BLUE: 0.5, RED: 0.5})` 时未写入 GOLD key，而非 ShapeLibrary 内部过滤。Vertical Slice 引入 GOLD 时，关卡加载器只需修改权重表，代码路径不变。

**E6 并发调用**

GDScript 单线程执行，无并发场景。`get_shapes()` 在一次调用期间不会被中断，RNG 状态和权重表读取天然线程安全，无需额外保护措施。此条显式声明，防止未来移植到多线程环境时产生误判。

## Dependencies

**此系统依赖（上游）**

| 系统 | 依赖内容 | 接口 |
|------|---------|------|
| **#1 棋盘状态管理**（`BoardState`） | `CellState.CellColor` 枚举（NONE/BLUE/RED/GOLD 定义及整型值）；`get_occupied_count()`、`get_width()`、`get_height()`（由调用方计算 fill_rate 后传入，ShapeLibrary 不直接持有 BoardState 引用） | 类型引用（静态）；读取由消费方中转 |
| **ADR-0006** | `ShapeLibrary extends Node`（非 Resource）；颜色权重使用无类型 Dictionary + int key；禁止 typed Dictionary | 架构约束 |
| **ADR-0001** | `CellState.CellColor` 枚举权威来源 | 类型引用 |

**依赖此系统（下游）**

| 系统 | 期望接口 | 调用时机 |
|------|---------|---------|
| **#6 方块放置与消除** | `get_shapes(3, fill_rate)` | 候选区 3 Slot 全空时 |
| **#7 方块候选区**（待设计） | `get_shapes(3, fill_rate)` | 候选区刷新时 |
| **关卡加载器**（待设计） | `set_color_weights(weights)` | 关卡加载时调用一次 |

**无依赖**：ShapeLibrary 不订阅任何信号，不持有棋盘或候选区引用，不参与放置或消除逻辑。所有调用为拉取模型（消费方主动调用）。

## Tuning Knobs

| 旋钮名 | 当前值 | 安全范围 | 影响的游戏感 |
|--------|--------|---------|------------|
| **MVP 默认颜色权重** `BLUE: 0.5, RED: 0.5` | 各 50% | 任意正值比例；至少 1 个 key | 哪种资源更容易出现，决定玩家策略偏好（多蓝 = 多燃料局，多红 = 多齿轮局） |
| **AGGRESSIVE 尺寸档** `{4:0.78, 3:0.12, 2:0.06, 1:0.04}` | 见左 | 各 (0,1)，和=1 | 早期/激进时各尺寸概率；大块越高前期节奏越快、爽感越强；1/2格越低死亡张力越真实（playtest 校准）|
| **SAFE 尺寸档** `{4:0.15, 3:0.20, 2:0.30, 1:0.35}` | 见左 | 各 (0,1)，和=1 | 满盘救济时各尺寸概率；小块越高逆转空间越大、越防挫败 |
| **关卡难度档** `level_safety` | 0.0（默认）| [0.0, 1.0] | 0=早期激进（无安全网，大块主导）/ 1=后期满盘救济渐入（逆转空间）。经 `set_size_profile()` 按关卡设置 |
| **形状池大小** 10 种 Polyomino | 10 | MVP 固定，Vertical Slice 可扩展 | 候选区多样性基数；增加形状种数可提高每轮刷新的惊喜感，但也增加玩家学习成本 |
| **单次返回数量** `count` 传入值 | 3（由候选区定） | [1, 5]（理论值） | 候选区同时展示的选择数；越多选择感越强，但也降低每次落子的紧张感 |

**调参说明**

- **颜色权重**：关卡设计师通过关卡加载器调用 `set_color_weights()` 按关卡设置，全局旋钮由 Level Designer 控制，不在 ShapeLibrary 内部硬编码。
- **尺寸档 + level_safety**：AGGRESSIVE/SAFE 两套尺寸权重为模块级常量（Tuning Knobs，playtest 校准）；`level_safety` 由关卡加载器经 `set_size_profile()` 按关卡设置（默认 0.0=早期激进）。早期关卡 level_safety 保持低位以建立爽感，后期关卡升高以引入逆转救济。详见 F1。
- **形状池**：MVP 阶段固定 10 种，不提供运行时增删接口。Vertical Slice 如需扩展，修改 `_ready()` 中的内联定义即可。

## Visual/Audio Requirements

无。ShapeLibrary 是纯数据提供层，不持有任何视觉或音频资源，不触发任何渲染或音效调用。形状的视觉呈现由候选区（#7）和放置系统（#6）负责。

## Acceptance Criteria

**AC-01 — 形状池初始化**
`ShapeLibrary._ready()` 调用后，内部形状池包含恰好 10 种 Polyomino。每种形状的 `cells` 数组长度与 R2 表格格数列一致（1/2/2/3/3/4/4/4/4/4）。

**AC-02 — 默认颜色权重**
未调用 `set_color_weights()` 时，`get_shapes(1000)` 返回的 1000 个 ShapeData 中，BLUE 占比在 45%–55% 之间（统计容差 ±5%，RNG seed 固定为 0 时可确定性验证）。

**AC-03 — 颜色权重生效**
调用 `set_color_weights({CellState.CellColor.BLUE: 0.7, CellState.CellColor.RED: 0.3})`，随后 `get_shapes(1000)` 返回的 ShapeData 中 BLUE 占比在 63%–77% 之间。

**AC-04 — 早期激进，大块主导（空盘与满盘一致）**（难度调制版，替代旧 fill_rate 单驱动）
`set_size_profile(0.0)` 后，`get_shapes(1000, 0.0)` 与 `get_shapes(1000, 1.0)` 中 4 格形状（ID 5–9）占比均 ≥ 72%，1 格形状（ID 0）占比均 ≤ 8%（理论 78%/4%，±7%）。**早期关卡满盘也不涌现小块**——与旧 GDD F1 的核心差异。

**AC-05 — 后期满盘救济激活**
`set_size_profile(1.0)` 后，`get_shapes(1000, 1.0)` 中 1 格+2 格形状（ID 0–2）合计占比 ≥ 55%（小块主导，逆转空间）；而 `get_shapes(1000, 0.0)` 仍 4 格 ≥ 72%（空盘仍激进，因 smoothstep(0)=0）。

**AC-06 — 难度过渡单调**
`set_size_profile(1.0)` 下，fill_rate 0.0→0.5→1.0：4 格占比单调下降、1 格占比单调上升（ease=level_safety×smoothstep(fill_rate) 渐入救济）。

**AC-07 — 返回数量正确**
`get_shapes(3)` 恰好返回 3 个元素；`get_shapes(1)` 返回 1 个；`get_shapes(0)` 返回 `[]`。

**AC-08 — 副本保护**
取 `result = get_shapes(1)`，修改 `result[0].cells.append(Vector2i(99, 99))`，再次调用 `get_shapes(1)`，新返回的形状 cells 长度与 R2 表格定义一致（未被污染）。

**AC-09 — count < 0 错误处理**
`get_shapes(-1)` 返回 `[]`，且 GDScript 错误日志中包含 `"count must be >= 0"` 字样。

**AC-10 — fill_rate 越界钳制**
`get_shapes(1, -0.5)` 和 `get_shapes(1, 1.5)` 均正常返回 1 个 ShapeData（不崩溃），错误日志包含 `"out of range"` 字样。

**AC-11 — 无效颜色权重被拒绝**
`set_color_weights({})` 和 `set_color_weights({CellState.CellColor.BLUE: -1.0})` 均不修改当前权重表，错误日志各自包含对应的错误描述，`get_shapes(10)` 仍返回正常结果。

**AC-12 — NONE key 被静默忽略**
`set_color_weights({0: 99.0, CellState.CellColor.BLUE: 1.0, CellState.CellColor.RED: 1.0})`，随后 `get_shapes(1000)` 返回的 ShapeData 中不出现 `NONE` 颜色，BLUE/RED 各约 50%。

**AC-13 — RNG 确定性**
固定 `rng.seed = 42` 后连续调用 `get_shapes(3)` 两次（中间不重置 seed），两次结果不同（RNG 状态已推进）；两个独立 ShapeLibrary 实例均设置 `rng.seed = 42`，各自的第一次 `get_shapes(3)` 返回相同结果。

## Open Questions

无未解决问题。ADR-0006 需在实现阶段更新以反映 `get_shapes` 新增可选参数 `fill_rate: float = 0.0`（向后兼容扩展，已在 Section C R4 说明）。
