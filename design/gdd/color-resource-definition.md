# 颜色/资源类型定义 (Color & Resource Type Definition)

> **Status**: Designed（Revised — 2026-04-27 review）
> **Author**: User + Claude Agents
> **Last Updated**: 2026-04-27
> **Implements Pillar**: 世界通过玩法呼吸（Pillar 2）/ 每次落子都是决策（Pillar 3）
> **Systems Index**: #3 — MVP | Foundation Layer
> **File**: design/gdd/color-resource-definition.md

---

## Overview

颜色/资源类型定义是《云海航路》的基础语义层，负责把棋盘上的 `CellState.CellColor` 枚举值稳定映射为玩家可理解、可追踪、可用于关卡目标的资源类型：`BLUE→燃料 (fuel)`、`RED→齿轮 (gear)`、`GOLD→矿石 (ore)`，其中 `NONE` 仅表示空格，不对应任何可收集资源。它一方面是 Foundation 层的数据契约——为后续颜色资源生成、资源计数追踪、HUD 显示提供统一的权威词典；另一方面也是玩家感知层的翻译器——玩家看到的不是抽象的蓝红金，而是飞船补给、机械零件和古代遗物。

本系统不负责资源生成、计数、消耗或胜负判定；它只回答三个基础问题："某种颜色代表什么资源？"、"该资源在当前阶段是否可用？"和"当前关卡是否覆盖了默认激活状态？"实现层面使用 `match` 语句而非 Dictionary——GDScript 的 `const Dictionary` 运行时仍可被修改，`match` 语句天然支持 exhaustive matching 且处理越界输入。资源 key 使用 `StringName` 而非 `String`——资源 key 在全项目被高频用作 Dictionary key 和比较操作，`StringName` 提供 O(1) 指针比较而非逐字符比较。受 ADR-0001 约束：`CellColor` 枚举定义在 `CellState` 类内部；受 ADR-0006 约束：关卡级颜色权重接口和下游 ShapeLibrary 的颜色分配协议必须使用这些既定枚举值。

本系统实现为 `class_name ColorResourceDefinition extends RefCounted`——无节点生命周期开销，通过依赖注入传递，与 BoardState 的架构模式一致。

## Player Fantasy

颜色/资源类型定义是玩家感知层的第一道门。玩家不会直接"使用"这个系统——他们只是在某一刻，看着蓝色方块消失、燃料数字跳动，忽然明白了：**蓝色是飞船的血液**。这个认知不需要教程，它在第一次消除时自然发生。

本系统只提供语义锚点（`BLUE→fuel→燃料`）。情感层的具体传递由下游系统完成：#16 消除反馈传递颜色的运动质感、#23 音频系统传递音效色彩、#15 HUD 传递计数反馈。当这些下游系统基于本系统定义的语义锚点一致地表达时，颜色就开始有了重量。蓝色是液态的、流动的；红色是锋利的、机械的；金色是沉甸甸的。玩家感受到的不是"+3 燃料"的数字，而是货仓里真实增加了某种东西。

当这种质感稳定下来，策略感自然浮现：候选区出现一块宽大的红色 L 形，玩家的视线扫过棋盘，迅速找到那个能让整行消除的空隙——不是因为规则要求，而是这关她缺齿轮。颜色不再是随机变量，是她在追逐的东西。"今天打蓝关"是一种轻量的航行计划，不是压力，是目的感。

**Pillar 对齐**：
- **Pillar 2（世界通过玩法呼吸）**：颜色是云海世界的货物语言，不是 UI 标签——蓝色属于引擎舱，红色属于机械甲板，金色属于遗物库
- **Pillar 3（每次落子都是决策）**：当玩家开始主动"追色"，消除动作从反应变成意图——这是策略层的最小可见单元

## Detailed Design

### Core Rules

**R1 颜色→资源类型映射（核心语义，只读全局契约）**

颜色→资源映射使用 `match` 语句实现，不使用 Dictionary——GDScript 的 `const Dictionary` 运行时仍可被修改（`const_map[key] = value` 编译通过），无法保证"运行时不可修改"的不变性。`match` 语句在编译期覆盖所有枚举值，天然处理 out-of-range 输入（`_` catchall），且性能等价于小型字典查找：

```gdscript
func resolve_resource(c: CellState.CellColor) -> StringName:
    match c:
        CellState.CellColor.BLUE: return &"fuel"
        CellState.CellColor.RED:  return &"gear"
        CellState.CellColor.GOLD: return &"ore"
        CellState.CellColor.NONE:
            # assert 仅在 Debug 构建中终止进程；Release 构建返回 &""
            assert(false, "resolve_resource: NONE is not a resource color")
            return &""
        _:
            push_error("resolve_resource: invalid CellColor value %d" % c)
            return &""
```

映射关系总表（含玩家可见显示名）：

| CellColor | 整型值 | 资源 key | 中文显示名 | 世界含义 |
|-----------|--------|---------|-----------|---------|
| `NONE` | 0 | 无（不参与资源映射） | — | 空格，不是资源 |
| `BLUE` | 1 | `fuel` | 燃料 | 飞船推进燃料 |
| `RED` | 2 | `gear` | 齿轮 | 机械零件 |
| `GOLD` | 3 | `ore` | 矿石 | 古代矿石/遗物 |

- **R1.1** 映射为**一对一双射（bijection）**：每种激活颜色对应唯一资源 key；每种资源由唯一颜色代表。MVP+VS 范围内不存在两种颜色映射到同一资源，也不存在一种颜色映射到多种资源。
- **R1.2** 资源 key 使用 `StringName` 类型，字面量为 `&"fuel"`/`&"gear"`/`&"ore"`。全项目统一使用此 `StringName` 作为内部资源 key（不使用枚举整数值或中文名）。下游系统比较时直接使用 `== &"fuel"` 语法，`StringName` 与 `String` 可互操作比较但推荐始终使用 `StringName`。
- **R1.3** 颜色层（`CellColor` 枚举）和资源层（`fuel`/`gear`/`ore`）是两个独立的标识符集合，跨层引用必须经过本系统的映射定义，不得直接以 `CellColor` 值代替资源名。
- **R1.4** 中文显示名（燃料/齿轮/矿石）为本系统的权威定义。HUD（#15）及其他面向玩家的显示必须使用本表中的中文名，不得自行翻译。

**R2 `NONE` 的语义边界**

- **R2.1** `CellColor.NONE` 不是"零资源"，而是"不属于资源域"——它根本不参与资源映射。
- **R2.2** 任何下游系统在调用颜色→资源转换前，**必须先检查** `color != NONE`。将 `NONE` 传入资源查询是调用方违约，本系统不承诺返回有意义的结果。
- **R2.3** 消除含 `NONE` 颜色的格不产生任何资源收集事件。

**R3 颜色激活状态（阶段默认 + 关卡覆盖）**

本系统定义 `enum Stage { Tutorial, MVP, VerticalSlice }`，每种阶段有默认的激活颜色集：

| CellColor | Tutorial 阶段 | MVP 阶段 | Vertical Slice 阶段 |
|-----------|---------|---------|-------------------|
| `NONE` | 永远可用（空格语义） | 永远可用 | 永远可用 |
| `BLUE` | **激活** | **激活** | **激活** |
| `RED` | 未激活 | **激活** | **激活** |
| `GOLD` | 未激活 | 未激活 | **激活** |

- **R3.1** 激活状态查询是本系统的职责。下游 #9（颜色资源生成）**必须通过本系统查询**颜色是否激活，不得自行硬编码激活判断。
- **R3.2** 激活状态返回 `false` 表示：该颜色不应出现在棋盘生成流程中（即不应分配给 ShapeData）。若某颜色意外出现在棋盘上（如旧存档兼容场景），消除时仍按 R1 映射产生资源，不产生崩溃。
- **R3.3 关卡级激活覆盖**：本系统提供可选的 per-level 覆盖接口。关卡加载时可调用 `set_level_active_colors(override: Array[CellState.CellColor])` 覆盖当前关卡的激活颜色集（不改变阶段默认值）。覆盖仅在单次关卡生命周期内有效——进入下一关卡时自动恢复为阶段默认值。若未调用此接口，使用阶段默认激活集。
- **R3.4** 覆盖约束：覆盖数组必须为 `{BLUE, RED, GOLD}` 的非空子集。传入空数组或含 `NONE` 时，保留阶段默认值 + `push_error`。
- **R3.5** 覆盖生效时机：`set_level_active_colors` 在关卡加载时调用一次，此后本关卡内所有颜色查询使用覆盖后的集合。关卡结束时覆盖自动清除。
- **R3.6 新手引导路径**：Tutorial 阶段默认只激活 BLUE（1 种颜色），前 3 关使用 Tutorial 阶段默认配置。第 4 关起切换至 MVP 阶段（BLUE+RED）。后续关卡按 stage 配置决定激活集。
- **R3.7 阶段设置接口**：本系统持有 `_current_stage` 可变字段。关卡加载器在加载关卡时调用 `set_stage(LevelConfig.stage)` 设置当前阶段。此方法为内部接口，仅由关卡加载流程调用。
- **R3.8 测试专用阶段覆写**：本系统提供 `set_stage_for_testing(stage: Stage) → void` 方法，仅供 GUT 测试调用。功能与 `set_stage()` 相同但标记为测试专用（方法名区分，防止游戏运行时误用）。测试 teardown 须调用 `set_stage_for_testing(Stage.MVP)` 恢复默认，确保测试隔离。

**R4 颜色类型集合封闭性**

- **R4.1** 颜色类型集合是封闭的：MVP→VS 路径内不新增颜色类型；扩展机制是通过 `set_color_weights()` 调整颜色出现概率，而不是添加新枚举值。
- **R4.2** 新增颜色类型需要同时修改 `CellColor` 枚举（ADR-0001 范围）、颜色权重协议（ADR-0006 范围）、HUD 显示槽位（#15）和关卡配置格式（#4），须经全系统协同评审，不在本 GDD 设计范围内。

**R5 系统职责边界（不是什么）**

本系统只回答两个问题："颜色代表什么资源？"和"该颜色在当前阶段是否激活？" 以下职责**明确不属于本系统**：
- 资源数量的生成与累加（→ #9、#10）
- 资源配额的判定（→ #11、#12）
- HUD 颜色/图标的视觉渲染（→ #15）
- 色盲替代视觉方案的具体实现（→ #25）
- 颜色出现概率/权重控制（→ #2 方块形状库，通过 `set_color_weights()`）

### States and Transitions

本系统核心映射关系（resolve_resource、阶段默认激活集）为**无状态映射**，由 `match` 语句和阶段常量固化。但系统持有**瞬态关卡覆盖状态**，用于支持 per-level 颜色覆盖：

| 内部字段 | 类型 | 初始值 | 说明 |
|---------|------|--------|------|
| `_current_stage` | Stage | `Stage.MVP`（或编译期默认） | 当前阶段，决定默认激活集 |
| `_level_override` | `Array[CellState.CellColor]` 或 `null` | `null` | 关卡级覆盖；`null` = 使用阶段默认 |

状态转换：

| 阶段 | `_level_override` | `is_color_active` 行为 | 触发条件 |
|------|-------------------|----------------------|---------|
| **默认** | `null` | 读取 `_current_stage` 的激活集 | 系统初始化 / 覆盖清除后 |
| **覆盖激活** | 非空数组 | 读取覆盖数组中的颜色 | `set_level_active_colors()` 调用后 |
| **覆盖清除** | `null` | 恢复读取 `_current_stage` 的激活集 | `clear_level_override()` 调用后 |

状态转换约束：
- 默认 → 覆盖激活：通过 `set_level_active_colors()`，须通过 R3.4 验证
- 覆盖激活 → 默认：通过 `clear_level_override()`
- 覆盖激活 → 覆盖激活：第二次调用 `set_level_active_colors()` 覆盖前一次，旧数据丢弃

**调用方契约（BLOCKING-3 解决）**：
- `set_level_active_colors()` 由关卡加载器在验证 LevelConfig 后调用一次。
- `clear_level_override()` 由关卡管理器（LevelManager / GameScene）在关卡结束信号中调用。具体时机：关卡胜利/失败/场景卸载时。**如果关卡管理器跳过此调用，下一关卡将继承上一关的覆盖状态**——这是跨系统契约，必须在关卡管理器的初始化流程中显式编码。
- 测试场景：每个测试的 teardown 须调用 `clear_level_override()` 确保测试隔离。

本系统不发射信号，不订阅外部事件。所有状态变更由调用方主动触发。

### Interactions with Other Systems

| 关联系统 | 数据流方向 | 本系统提供的契约 | 消费内容 |
|----------|-----------|----------------|---------|
| **#1 棋盘状态管理** | 上游（类型引用） | 仅消费 `CellState.CellColor` 枚举定义（ADR-0001 权威来源） | `CellColor` 枚举值类型定义 |
| **#9 颜色资源生成** | 下游直接消费者 | 颜色→资源名映射；激活状态查询 | 消除 `BLUE` 格产出 `fuel`；生成前验证颜色激活状态 |
| **#10 资源计数追踪** | 下游间接消费者 | 资源名字符串集合（`&"fuel"`/`&"gear"`/`&"ore"`）权威定义 | 用资源名初始化计数器槽位 |
| **#11 资源配额目标** | 下游间接消费者 | 资源名字符串集合 | 关卡设计者用资源名声明配额目标 |
| **#15 游戏主 HUD** | 下游 UI 消费者 | 颜色→资源名映射；阶段激活状态（MVP 不显示矿石槽） | HUD 槽位标签和可见性 |

## Formulas

本系统不包含连续数学公式，但定义以下离散映射函数作为下游系统的权威查询接口：

### F1 颜色→资源名映射（`resolve_resource`）

本函数使用 `match` 语句实现（见 R1 代码示例），不使用 Dictionary 查找——原因见 R1。

```
resolve_resource(c: CellColor) → StringName
```

**变量表**

| 变量 | 类型 | 合法值 | 描述 |
|------|------|--------|------|
| `c` | CellColor 枚举 | {NONE=0, BLUE=1, RED=2, GOLD=3} | 输入颜色 |
| 返回值 | StringName | {&"fuel", &"gear", &"ore", &""} | 输出资源 key；NONE 或越界输入返回 `&""` |

**输出范围**：`{&"fuel", &"gear", &"ore"}` 三值为正常映射；`&""` 为错误返回（NONE 或越界输入）。

**示例**：
```
resolve_resource(BLUE) = &"fuel"
resolve_resource(RED)  = &"gear"
resolve_resource(GOLD) = &"ore"
resolve_resource(NONE) = &""       (违约调用，错误日志)
resolve_resource(4 as CellColor)   = &""       (越界输入，错误日志)
```

---

### F2 颜色激活状态查询（`is_color_active`）

```
is_color_active(c: CellColor) → bool
```

本函数读取当前阶段的默认激活集（如关卡调用了 `set_level_active_colors` 覆盖，则使用覆盖后的集合）。

**实现注意**：GDScript 的 `match` 语句 `_` catchall 无法区分 `NONE`（需要静默返回 `false`）和真正的越界值（需要 `push_error`）。因此**必须在 match 之前进行范围检查**：

```gdscript
func is_color_active(c: CellState.CellColor) -> bool:
    var ci := int(c)
    if ci < 0 or ci > int(CellState.CellColor.GOLD):
        push_error("is_color_active: invalid CellColor value %d" % ci)
        return false
    # 此处 ci ∈ [0, 3]，NONE=0 落在范围内
    match c:
        CellState.CellColor.NONE: return false   # 静默，NONE 不参与激活域
        CellState.CellColor.BLUE: return _is_blue_active()
        CellState.CellColor.RED:  return _is_red_active()
        CellState.CellColor.GOLD: return _is_gold_active()
        _: return false  # 理论上不可达（范围检查已拦截）
```

激活判定逻辑：
```
ACTIVATION_TABLE = {
  (BLUE,  Tutorial)         → true,
  (RED,   Tutorial)         → false,
  (GOLD,  Tutorial)         → false,
  (BLUE,  MVP)              → true,
  (RED,   MVP)              → true,
  (GOLD,  MVP)              → false,
  (BLUE,  VerticalSlice)    → true,
  (RED,   VerticalSlice)    → true,
  (GOLD,  VerticalSlice)    → true,
}
```

- `NONE` 不属于激活域：传入 `NONE` 返回 `false`，不记录错误日志（下游系统可能在遍历枚举时合法查询 `NONE`）。
- 越界输入（`< 0` 或 `> 3`）：返回 `false` + `push_error("is_color_active: invalid CellColor value")`。

**变量表**

| 变量 | 类型 | 合法值 | 描述 |
|------|------|--------|------|
| `c` | CellColor 枚举 | {NONE=0, BLUE=1, RED=2, GOLD=3} | 查询颜色 |
| 返回值 | bool | {true, false} | 该颜色是否应被生成/显示 |

**输出范围**：`bool`，`true` = 激活，`false` = 未激活。对 `NONE` 输入静默返回 `false`；越界输入返回 `false` + 错误日志。

---

### F3 获取当前阶段所有激活颜色（`get_active_colors`）

本接口为下游系统提供一次性遍历入口，避免手动遍历所有 `CellColor` 枚举值：

```
get_active_colors() → Array[CellColor]

Tutorial        → [BLUE]
MVP             → [BLUE, RED]
VerticalSlice   → [BLUE, RED, GOLD]
(关卡覆盖后)    → 按覆盖集合返回
```

**变量表**

| 变量 | 类型 | 合法值 | 描述 |
|------|------|--------|------|
| 返回值 | Array[CellColor] | 非空子集 ⊆ {BLUE, RED, GOLD} | 当前阶段/覆盖下的所有激活颜色 |

**输出范围**：非空数组。返回值为每次调用新创建的数组，调用方修改不影响内部状态。

---

### F4 关卡级激活覆盖（`set_level_active_colors`）

```
set_level_active_colors(override: Array[CellState.CellColor]) → void
```

- 覆盖集合必须为 `{BLUE, RED, GOLD}` 的非空子集。以下情况拒绝覆盖，保留阶段默认值 + `push_error`：
  - 空数组 → `push_error("set_level_active_colors: override array is empty")`
  - 包含 `NONE` → `push_error("set_level_active_colors: override contains NONE")`
  - 包含越界值（`< 0` 或 `> GOLD`）→ `push_error("set_level_active_colors: override contains invalid color value")`
  - 包含重复值 → `push_error("set_level_active_colors: override contains duplicate colors")`
- 覆盖在关卡加载时调用一次，关卡结束时通过 `clear_level_override()` 清除（调用方契约见 States and Transitions）。
- 未调用覆盖接口时，`is_color_active` 和 `get_active_colors` 返回阶段默认值。

**变量表**

| 变量 | 类型 | 合法值 | 描述 |
|------|------|--------|------|
| `override` | Array[CellState.CellColor] | 非空子集 ⊆ {BLUE, RED, GOLD} | 关卡级覆盖的激活颜色集 |

## Edge Cases

- **如果 `resolve_resource(NONE)` 被调用**：`match` 语句进入 NONE 分支。Debug 构建下 `assert(false, "resolve_resource: NONE is not a resource color")` 触发中断；Release 构建下返回 `&""` 并调用 `push_error` 写入错误日志。不返回 null 以避免空值传播。

- **如果 `resolve_resource` 传入越界值**（如 `4`、`-1`、`999`）：在 GDScript 中 `CellColor` 枚举本质是 `int` 别名，传入越界整数可绕过静态类型检查（需使用 `as CellState.CellColor` 强制转换）。`match` 语句进入 `_` catchall 分支，返回 `&""` + `push_error("resolve_resource: invalid CellColor value [value]")`。Debug 构建不 assert（越界不中断进程，因可能是外部存档数据），但记录错误。

- **如果 `is_color_active(NONE)` 被调用**：NONE 不参与激活域。静默返回 `false`，不记录错误日志（下游系统可能在遍历 `CellColor` 枚举时合法查询 `NONE`）。

- **如果 `is_color_active` 传入越界值**：返回 `false` + `push_error("is_color_active: invalid CellColor value")`。防御性默认，防止未来新增枚举值时旧代码产生未定义行为。

- **如果在 MVP 阶段调用 `resolve_resource(GOLD)`**：`resolve_resource` 不检查激活状态，仅返回映射值 `&"ore"`。激活判断是调用方职责（须先调用 `is_color_active`）；两个函数职责分离，不合并。**实现陷阱（#9 颜色资源生成注意）**：下游系统不得使用 `resolve_resource` 返回值是否为空来判断颜色是否激活——`resolve_resource(GOLD)` 在 MVP 中返回 `&"ore"` 而非 `&""`。调用方必须先调用 `is_color_active(color)` 验证，仅对激活颜色触发资源计数事件。

- **如果 GOLD 方块因旧存档意外出现在 MVP 棋盘上**：消除时仍按 R1 映射产生 `ore` 资源（不崩溃，不忽略）。此属于存档兼容场景，资源是否被正确计入由 #9 颜色资源生成负责：#9 在每次消除产出资源前**必须先调用 `is_color_active(color)`**，仅对激活颜色触发资源计数事件。此契约由本系统定义，#10 资源计数追踪不执行激活过滤——它只接收 #9 已过滤后的资源事件。

- **如果两个下游系统用不同字符串引用同一资源**（如 #10 用 `&"Fuel"`，#15 用 `&"fuel"`）：属于下游实现错误。本系统的权威性在于定义唯一合法 key（全小写 `StringName`：`&"fuel"`/`&"gear"`/`&"ore"`）和唯一合法中文显示名（燃料/齿轮/矿石）；任何不匹配的引用均为 bug，QA 测试须验证字符串一致性。

- **如果未来增加第四种颜色**：须触发全系统评审（R4.2），本系统单独无法容纳——修改枚举会影响 ADR-0001/ADR-0006，本系统 GDD 不提供扩展路径。

- **如果关卡调用了 `set_level_active_colors` 覆盖**：覆盖仅在单次关卡生命周期内有效。`is_color_active` 和 `get_active_colors` 使用覆盖后的集合。关卡结束时覆盖自动清除，恢复为阶段默认值。调用方须在关卡加载时调用 `set_level_active_colors`，在关卡结束时调用 `clear_level_override()`（或依赖关卡管理器的自动清理）。

- **如果 `set_level_active_colors` 传入含 NONE 或空数组**：保留阶段默认值 + `push_error("set_level_active_colors: invalid override (empty or contains NONE)")`。覆盖不生效，关卡使用阶段默认激活集。

- **如果 `set_level_active_colors` 传入含重复值**（如 `[BLUE, BLUE, RED]`）：保留阶段默认值 + `push_error("set_level_active_colors: override contains duplicate colors")`。覆盖不生效。

- **如果 `set_level_active_colors` 传入含越界值**（如 `[BLUE, 99 as CellColor]`）：保留阶段默认值 + `push_error("set_level_active_colors: override contains invalid color value")`。覆盖不生效。

## Dependencies

**此系统依赖（上游）**

| 系统 | 依赖内容 | 接口 |
|------|---------|------|
| **#1 棋盘状态管理**（`BoardState`） | `CellState.CellColor` 枚举（NONE/BLUE/RED/GOLD 定义及整型值权威来源）| 类型引用（静态，编译期，ADR-0001 约束）|

无运行时上游依赖。本系统不订阅信号，不持有任何系统引用。

**依赖此系统（下游）**

| 系统 | 期望的契约 | 调用时机 |
|------|-----------|---------|
| **#9 颜色资源生成** | `resolve_resource(color) → &"fuel"/&"gear"/&"ore"`；`is_color_active(color) → bool` | 每次方块消除时查询资源名；**消除产出资源前必须先调用 `is_color_active(color)` 验证激活状态**，仅对激活颜色触发资源计数事件 |
| **#10 资源计数追踪** | 资源 key `StringName` 集合（`&"fuel"`/`&"gear"`/`&"ore"`）+ 中文显示名（燃料/齿轮/矿石）权威定义 | 初始化时建立计数器槽位；**不负责激活过滤**——只接收 #9 已过滤后的资源事件 |
| **#11 资源配额目标** | 资源 key `StringName` 集合 + 中文显示名 | 关卡配置解析时将目标数量绑定到资源名 |
| **#15 游戏主 HUD** | 颜色→资源 key 映射 + 中文显示名（燃料/齿轮/矿石）；激活颜色集（MVP 不显示矿石槽） | HUD 初始化时决定显示哪几种资源槽及其标签；**中文显示名必须使用本表定义** |

**双向一致性说明**：#9、#15 的 GDD 编写时，须在其各自的 Dependencies 节引用本系统，保证双向一致。

**实现陷阱（#9 颜色资源生成必读）**：`resolve_resource` 不检查激活状态——在 MVP 阶段调用 `resolve_resource(GOLD)` 返回 `&"ore"` 而非 `&""`。下游系统不得使用返回值是否为空来判断激活状态，必须先调用 `is_color_active(color)` 验证。此陷阱将在 #9 GDD 的 Acceptance Criteria 中增加测试覆盖。

## Tuning Knobs

本系统是纯语义映射层，大多数值是设计约束而非可调旋钮。但有两个维度设计师需要知道：

| 旋钮名 | 当前值 | 安全范围 | 影响 |
|--------|--------|---------|------|
| **阶段默认激活集** | Tutorial: {BLUE}；MVP: {BLUE, RED}；VS: {BLUE, RED, GOLD} | 从 {BLUE, RED, GOLD} 的非空子集中选择 | 关卡中出现哪些颜色/资源类型 |
| **关卡级激活覆盖** | 无覆盖（使用阶段默认） | 任意 {BLUE, RED, GOLD} 的非空子集 | 单关卡可覆盖默认激活集（如 tutorial 关只激活 BLUE，特种关只激活 RED） |
| **资源 key 命名**（`ResourceKey`） | `&"fuel"`/`&"gear"`/`&"ore"` | 一旦确定不可修改（改名影响所有下游系统） | 若在发布前重命名，须同步更新 #9/#10/#11/#15 及所有关卡配置文件 |
| **中文显示名**（`DisplayNameZH`） | 燃料/齿轮/矿石 | 一旦确定不可修改（影响玩家认知） | 若重命名须同步更新 #15 HUD 的所有玩家可见文字 |

**不属于调节旋钮的内容**（常见误解）：
- 颜色→资源映射关系本身：不可调，是语义约束而非参数
- 各颜色的出现概率：属于 #2 方块形状库的 `set_color_weights()`，不在本系统
- 资源的数量/积累速度：属于 #9、#10 系统

## Visual/Audio Requirements

本系统是纯语义映射层，不持有任何视觉或音频资源，不触发任何渲染或音效调用。颜色的视觉呈现（方块颜色、粒子效果、资源飞入动画）由 #6 方块放置与消除、#16 方块消除反馈和 #15 游戏主 HUD 负责；音效由 #23 音频系统负责。本 GDD 定义的是颜色的"语义含义"，而非视觉外观。

## UI Requirements

本系统不拥有独立 UI 元素。它为 UI 层提供语义基础：
- **HUD 资源槽标签**：`&"fuel"`/`&"gear"`/`&"ore"` 是内部资源 key（`StringName`）；中文显示名（"燃料"/"齿轮"/"矿石"）由本系统 R1 映射表权威定义（R1.4）。HUD（#15）在渲染时**必须使用本表的中文名**，不得自行翻译。图标选择和颜色视觉值由美术圣经管辖。
- **Tutorial 阶段 UI 约束**：Tutorial 阶段 HUD 只显示 `fuel` 一个槽位，`gear` 槽位在 MVP 引入 RED 后出现，`ore` 槽位在 Vertical Slice 引入 GOLD 后才出现。
- **内部 key 防泄露**（R1.5）：资源 key（`&"fuel"`/`&"gear"`/`&"ore"`）仅出现在代码和配置文件中，不得出现在任何面向玩家的文本、日志 overlay、或运行时调试显示中。如需调试显示，必须使用中文显示名。

## Acceptance Criteria

所有 AC 均属 **Logic 类型**，须有对应自动化单元测试（`tests/unit/color-resource/`），测试通过为 Story Done 的硬性门控。

**测试基础设施说明**：
- 多个 AC 要求验证 `push_error` 被调用。GUT/GdUnit4 无内置 `push_error` 捕获机制。这些 AC 的自动化断言为"返回正确值 + 不崩溃"；错误消息内容通过代码审查保证，不在自动化测试中断言字串。
- Debug/Release 构建分拆的 AC（如 AC-05a/05b）需要独立的 CI 配置。标记为 Manual 的 AC 须手动验证。
- 越界输入测试使用 `as CellState.CellColor` 强制转换绕过 GDScript 静态类型检查。

---

**AC-01（F1 正常路径 — BLUE）**
GIVEN 颜色参数为 `CellState.CellColor.BLUE`，WHEN 调用 `resolve_resource(BLUE)`，THEN 返回值等于 `&"fuel"`（`StringName` 精确匹配）。

**AC-02（F1 正常路径 — RED）**
GIVEN 颜色参数为 `CellState.CellColor.RED`，WHEN 调用 `resolve_resource(RED)`，THEN 返回值等于 `&"gear"`。

**AC-03（F1 正常路径 — GOLD）**
GIVEN 颜色参数为 `CellState.CellColor.GOLD`，WHEN 调用 `resolve_resource(GOLD)`，THEN 返回值等于 `&"ore"`。

**AC-04（F1 双射不变量 — 三种颜色返回值互不相同）**
GIVEN 对 BLUE、RED、GOLD 三个颜色分别调用 `resolve_resource`，WHEN 比较三次返回值，THEN 三者互不相等（`blue_val != red_val AND red_val != gold_val AND blue_val != gold_val`）。此 AC 验证 R1.1 的双射约束。

**AC-05a（F1 违约调用 — NONE，仅 Debug 构建，Manual）**
GIVEN Debug 构建 + 颜色参数为 `CellState.CellColor.NONE`，WHEN 调用 `resolve_resource(NONE)`，THEN 触发 `assert(false)` 失败，进程中断。此 AC 须手动在 Debug 导出包中验证，CI 中跳过。

**AC-05b（F1 违约调用 — NONE，Release 构建）**
GIVEN Release 构建 + 颜色参数为 `CellState.CellColor.NONE`，WHEN 调用 `resolve_resource(NONE)`，THEN 返回 `&""`（不等于 `null`，不崩溃）。验证错误日志被写入（不验证消息内容）。

**AC-06（F1 越界输入处理）**
GIVEN 使用强制转换传入越界值 `4 as CellState.CellColor`，WHEN 调用 `resolve_resource(4 as CellState.CellColor)`，THEN 返回 `&""`，不崩溃。`push_error` 被调用（代码审查保证消息内容）。

**AC-07（F1 越界负数输入处理）**
GIVEN 使用强制转换传入越界值 `-1 as CellState.CellColor`，WHEN 调用 `resolve_resource(-1 as CellState.CellColor)`，THEN 返回 `&""`，不崩溃。

**AC-07b（F1 越界正数输入处理）**
GIVEN 使用强制转换传入越界值 `99 as CellState.CellColor`，WHEN 调用 `resolve_resource(99 as CellState.CellColor)`，THEN 返回 `&""`，不崩溃。`push_error` 被调用（代码审查保证消息内容）。

**AC-08（F2 正常路径 — MVP 激活颜色）**
GIVEN 当前阶段为 `Stage.MVP`，WHEN 分别调用 `is_color_active(BLUE)` 和 `is_color_active(RED)`，THEN 两次调用均返回 `true`。

**AC-09（F2 正常路径 — MVP 未激活颜色）**
GIVEN 当前阶段为 `Stage.MVP`，WHEN 调用 `is_color_active(GOLD)`，THEN 返回 `false`。

**AC-10（F2 正常路径 — VS 全激活）**
GIVEN 当前阶段为 `Stage.VerticalSlice`，WHEN 分别调用 `is_color_active(BLUE)`、`is_color_active(RED)`、`is_color_active(GOLD)`，THEN 三次调用均返回 `true`。

**AC-11（F2 正常路径 — Tutorial 仅 BLUE 激活）**
GIVEN 当前阶段为 `Stage.Tutorial`，WHEN 分别调用 `is_color_active(BLUE)`、`is_color_active(RED)`、`is_color_active(GOLD)`，THEN `BLUE` 返回 `true`，`RED` 和 `GOLD` 均返回 `false`。

**AC-12（F2 NONE 静默返回）**
GIVEN 颜色参数为 `CellState.CellColor.NONE`，WHEN 调用 `is_color_active(NONE)`，THEN 返回 `false`，不崩溃，不写入错误日志（NONE 是合法枚举成员，遍历查询不应产生噪声）。

**AC-13（F2 越界输入防御性默认）**
GIVEN 使用强制转换传入越界值 `4 as CellState.CellColor`（超出 GOLD=3），WHEN 调用 `is_color_active(4 as CellState.CellColor)`，THEN 返回 `false`，不崩溃。`push_error` 被调用（代码审查保证消息内容，见 F2 实现规范的显式范围检查）。

**AC-13b（F2 越界负数输入防御性默认）**
GIVEN 使用强制转换传入越界值 `-1 as CellState.CellColor`，WHEN 调用 `is_color_active(-1 as CellState.CellColor)`，THEN 返回 `false`，不崩溃。`push_error` 被调用。

**AC-14（F1/F2 职责分离 — resolve_resource 不检查激活状态）**
GIVEN 当前阶段为 `Stage.MVP`（GOLD 未激活），WHEN 调用 `resolve_resource(GOLD)`，THEN 返回 `&"ore"`，不返回错误、不返回空字符串——激活状态不影响映射查询结果。

**AC-15（F3 正常路径 — MVP 激活颜色列表）**
GIVEN 当前阶段为 `Stage.MVP`，WHEN 调用 `get_active_colors()`，THEN 返回数组长度为 2，且包含 `CellState.CellColor.BLUE` 和 `CellState.CellColor.RED`（顺序不限），不包含 `CellState.CellColor.GOLD` 或 `CellState.CellColor.NONE`。

**AC-16（F3 正常路径 — VS 激活颜色列表）**
GIVEN 当前阶段为 `Stage.VerticalSlice`，WHEN 调用 `get_active_colors()`，THEN 返回数组长度为 3，且包含 `CellState.CellColor.BLUE`、`CellState.CellColor.RED`、`CellState.CellColor.GOLD`（顺序不限）。

**AC-17（F3 正常路径 — Tutorial 激活颜色列表）**
GIVEN 当前阶段为 `Stage.Tutorial`，WHEN 调用 `get_active_colors()`，THEN 返回数组长度为 1，且仅包含 `CellState.CellColor.BLUE`。

**AC-18（F3 返回值不可变性）**
GIVEN 调用 `get_active_colors()` 得到数组 `arr_a`，WHEN 修改 `arr_a`（如 `arr_a.append(CellState.CellColor.GOLD)`），再调用 `get_active_colors()` 得到数组 `arr_b`，THEN `arr_b` 不包含 `GOLD`，长度仍为阶段默认值。验证返回值是新创建的数组而非缓存引用。

**AC-19（F4 关卡级覆盖 — 正常路径）**
GIVEN 当前阶段为 `Stage.MVP`，WHEN 调用 `set_level_active_colors([CellState.CellColor.BLUE])`，THEN 随后调用 `is_color_active(BLUE)` 返回 `true`，`is_color_active(RED)` 和 `is_color_active(GOLD)` 均返回 `false`（覆盖阶段默认激活集）。

**AC-20（F4 关卡级覆盖 — 清除恢复）**
GIVEN 已调用 `set_level_active_colors` 覆盖激活集，WHEN 调用 `clear_level_override()`，THEN 随后调用 `get_active_colors()` 返回阶段默认激活集（MVP: [BLUE, RED]）。

**AC-21（F4 关卡级覆盖 — 无效输入）**
GIVEN 调用 `set_level_active_colors([])`（空数组），WHEN 调用后检查 `is_color_active(RED)`（MVP 默认应为 true），THEN 返回 `true`——覆盖被拒绝，阶段默认值保持不变。`push_error` 被调用。

**AC-22（F4 关卡级覆盖 — 含 NONE 被拒绝）**
GIVEN 调用 `set_level_active_colors([CellState.CellColor.BLUE, CellState.CellColor.NONE])`，WHEN 调用后检查激活状态，THEN 返回阶段默认值（覆盖被拒绝）。`push_error` 被调用。

**AC-23（F4 关卡级覆盖 — 含越界值被拒绝）**
GIVEN 调用 `set_level_active_colors([CellState.CellColor.BLUE, 99 as CellState.CellColor])`，WHEN 调用后检查激活状态，THEN 返回阶段默认值（覆盖被拒绝）。`push_error` 被调用。

**AC-24（F4 关卡级覆盖 — 含重复值被拒绝）**
GIVEN 调用 `set_level_active_colors([CellState.CellColor.BLUE, CellState.CellColor.BLUE])`，WHEN 调用后检查激活状态，THEN 返回阶段默认值（覆盖被拒绝）。`push_error` 被调用。

**AC-25（R3.7/R3.8 阶段转换 — Tutorial→MVP）**
GIVEN 当前阶段为 `Stage.Tutorial`（RED 未激活），WHEN 调用 `set_stage_for_testing(Stage.MVP)`，THEN `is_color_active(RED)` 返回 `true`，`is_color_active(GOLD)` 仍返回 `false`。

**AC-26（R3.7/R3.8 阶段设置 — 正常路径）**
GIVEN 当前阶段为 `Stage.MVP`，WHEN 调用 `set_stage_for_testing(Stage.VerticalSlice)`，THEN `is_color_active(GOLD)` 返回 `true`。

**AC-27（R3.8 测试隔离 — teardown 恢复默认）**
GIVEN 测试中调用 `set_stage_for_testing(Stage.Tutorial)`，WHEN 测试 teardown 调用 `set_stage_for_testing(Stage.MVP)`，THEN 后续测试看到 MVP 默认激活集（BLUE+RED）。

**AC-28（F3 返回值 NONE 排除）**
GIVEN 对任意阶段调用 `get_active_colors()`，THEN 返回值不包含 `CellState.CellColor.NONE`。

---

**测试文件建议路径：** `tests/unit/color-resource/color_resource_definition_test.gd`

## Open Questions

1. **Tutorial → MVP 过渡的玩家引导**：第 4 关首次出现 RED 时，新资源槽（齿轮）的出现是否需要有引导动画或文字说明？（属于 #15 HUD 和关卡设计范畴，不影响本系统接口。）
2. **MVP → VS 过渡的玩家引导**：Vertical Slice 引入 GOLD/ore 时，HUD 从 2 槽变 3 槽。在 375px 设备上顶部 HUD 条高度是否需要从 56dp 扩展？需要 #15 HUD 详细设计时验证布局约束。

本系统的核心决策（枚举值、映射关系、资源 key `StringName`、中文显示名、阶段默认激活集、关卡级覆盖接口）均已确立，无残留冲突。

GOLD 资源（矿石）的具体玩法设计（产出量、配额权重、关卡类型影响）将在 #9 颜色资源生成和 #11 资源配额目标 GDD 中详细设计，不在本系统职责范围内。
