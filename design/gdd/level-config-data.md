# 关卡配置数据 (Level Configuration Data)

> **Status**: In Design
> **Author**: User + Claude Agents
> **Last Updated**: 2026-04-27
> **Implements Pillar**: 心流至上（Pillar 1）/ 世界通过玩法呼吸（Pillar 2）
> **Systems Index**: #4 — MVP | Foundation Layer
> **File**: design/gdd/level-config-data.md

---

## Overview

关卡配置数据是《云海航路》的外部配置层，负责为每个关卡定义可设计师调整的参数集：资源配额目标、棋盘尺寸、颜色权重、阶段分配（Tutorial/MVP/VS）和地图节点类型。它以数据驱动的格式（推荐 `.tres` Resource 或 JSON 文件）存储这些参数，在关卡加载时被运行时系统读取并注入到对应的游戏系统中。本系统不包含任何运行时逻辑——它只是设计者意图的结构化表达：第 5 关应该比第 1 关难、Tutorial 关只需要一种颜色、某个岛屿节点是宝藏关而非配额关。通过把关卡参数外部化，调整难度不需要修改代码，只需编辑配置文件。

## Player Fantasy

本系统是纯基础设施层，玩家不会直接与之交互。但他们每一关都在感受它的效果——以一种被世界包装过的方式。

关卡开始时的配额数字不是随机生成的任务目标——是今天这趟飞行的气象预报。"需要 40 燃料，因为下一站很远。""只要 15 齿轮？看来目的地就在附近。"玩家看到的不是"收集 40 fuel / 25 gear"，而是一份航行简报：这个云海世界在对飞行员说，今天需要带什么回来。

配置的终极目标是让玩家从"完成关卡"的机械心态，过渡到"准备起航"的使命感。当新手引导的前三关只用一种颜色，玩家感受到的是温和的风——学习感受气流。当第 4 关突然需要两种资源，玩家感受到的是风向变了。当里程碑关卡的配额陡然升高，玩家深吸一口气——不是怕输，而是"今天这关有感觉"。

这种变化不应该被感知为"系统切换"或"难度曲线"——它应该是云海天气的自然起伏。玩家不需要知道"配置数据"的存在。他们只需要知道：今天的飞行和昨天不一样，而这种不一样是有理由的。

**Pillar 对齐**:
- **Pillar 2（世界通过玩法呼吸）**：配额是世界在说话，不是 UI 表格
- **Pillar 3（每次落子都是决策）**：任务简报给了决策以意义——"我需要燃料"不是计算，是航行意图

> **MVP 委托说明**：本系统的 Player Fantasy（"航行气象预报"）由下游系统实现——#15 HUD 将配额值包装为航行简报格式，#19 场景转换系统呈现天气意象。本系统仅提供原始配额数据，MVP 阶段不添加 `flavor_hint` 等叙事字段。Vertical Slice 阶段可评估添加。

## Detailed Design

### Core Rules

**R1 数据格式与基类**

关卡配置数据实现为 Godot `.tres` Resource 文件。每个关卡一个 `.tres` 文件，包含该关卡的全部可设计师调整参数。使用 Godot 内置的 `Resource` 而非 `.json`——Godot 编辑器原生支持 Resource 编辑、类型检查、`.tres` 序列化/反序列化，且无需自定义解析器。

**R2 LevelConfig 数据结构（单关卡配置）**

每个关卡由一个 `LevelConfig` Resource 实例描述：

```gdscript
class_name LevelConfig extends Resource

@export var level_id: int = 0
@export var level_name: String = ""
@export var board_width: int = 0       # 0 = 继承全局默认
@export var board_height: int = 0      # 0 = 继承全局默认
@export var stage: ColorResourceDefinition.Stage = ColorResourceDefinition.Stage.MVP
@export var quota_fuel: int = 0
@export var quota_gear: int = 0
@export var quota_ore: int = 0
@export var color_weights: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
@export var node_type: StringName = &"quota"
@export var tutorial_override: bool = false
```

| 字段 | 类型 | 默认值 | 描述 |
|------|------|--------|------|
| `level_id` | int | 0 | 关卡唯一标识符（从 1 开始递增）|
| `level_name` | String | "" | 关卡显示名（如 "风息港"、"锈钉码头"）|
| `board_width` | int | 0 | 棋盘宽度；`0` 表示继承全局默认值 |
| `board_height` | int | 0 | 棋盘高度；`0` 表示继承全局默认值 |
| `stage` | Stage 枚举 | MVP | 本关所属构建阶段，决定默认激活颜色集 |
| `quota_fuel` | int | 0 | 本关燃料配额目标（0 = 无此目标）|
| `quota_gear` | int | 0 | 本关齿轮配额目标（0 = 无此目标）|
| `quota_ore` | int | 0 | 本关矿石配额目标（0 = 无此目标）|
| `color_weights` | PackedFloat32Array | `[0.0, 0.0, 0.0, 0.0]` | 本关颜色权重表，按 CellColor 枚举顺序索引：`[0]=NONE(保留), [1]=BLUE, [2]=RED, [3]=GOLD`。**ADR-0006 约束**：使用 `PackedFloat32Array` 而非 Dictionary，确保 `.tres` Inspector 可编辑且避免 enum key 反序列化类型降级；全零表示"不覆盖"，使用阶段默认权重。关卡加载器须在注入前转换为 Dictionary 格式传给 #2 ShapeLibrary 的 `set_color_weights()` |
| `node_type` | StringName | `&"quota"` | 地图节点类型：`&"quota"` = 配额关、`&"tutorial"` = 教程关。**MVP 行为**：`&"quota"` 正常配额关；`&"tutorial"` 仅当 `stage=Tutorial` 时生效，其他 stage 下视为 `&"quota"`。**Vertical Slice 扩展**：`&"treasure"`（宝藏关，配额降低）、`&"boss"`（Boss 关，高配额）在此阶段不实现具体行为，当前按 `&"quota"` 处理。#11 GDD 完成后修订具体规则 |
| `tutorial_override` | bool | false | 是否覆盖 Tutorial 阶段的 3 关限制（用于设计期调试，发布构建忽略）|

- **R2.1 棋盘尺寸继承**：`board_width` 和 `board_height` 为 `0` 时，加载方使用全局默认值（`GRID_WIDTH=8, GRID_HEIGHT=8`，定义于 #1 棋盘状态管理）。MVP 阶段所有关卡均使用默认值 `0`（即 8×8），Vertical Slice 如需变化再设具体值。
- **R2.2 配额目标格式**：配额为"目标资源量"（target amount），非"净收集量"或"百分比"。玩家需在关卡结束前消除出至少该数量的对应资源。配额值≥0；`0` 表示该资源无配额要求。至少一种资源的配额值 > 0，否则关卡无胜负条件。
- **R2.3 颜色权重格式**：`color_weights` 为 `PackedFloat32Array`，长度 4，索引对应 `[NONE, BLUE, RED, GOLD]`。全零（所有元素 = 0.0）= 使用当前 `stage` 的默认权重。关卡加载器须将非零权重转换为 Dictionary 格式（`{int(CellColor): weight}`）后传入 #2 ShapeLibrary 的 `set_color_weights()`。转换逻辑示例：
  ```gdscript
  var w := level_cfg.color_weights
  var weights := {}
  if w[1] > 0.0: weights[int(CellState.CellColor.BLUE)] = w[1]
  if w[2] > 0.0: weights[int(CellState.CellColor.RED)] = w[2]
  if w[3] > 0.0: weights[int(CellState.CellColor.GOLD)] = w[3]
  if not weights.is_empty(): shape_library.set_color_weights(weights)
  ```
- **R2.4 至少一个配额目标**：每个关卡必须至少有一个非零配额目标（`quota_fuel > 0 OR quota_gear > 0 OR quota_ore > 0`）。全零配置无意义，加载方须报错。
- **R2.5 配额颜色必须激活**：配额中非零的资源对应的颜色必须在当前 `stage` 的激活集中（如 MVP 阶段不能有 `quota_ore > 0`，因为 GOLD 未激活）。加载方校验此约束，违规须报错。

**R3 AreaConfig 数据结构（地图/区域配置）**

多个 LevelConfig 组合为一个 AreaConfig（代表一张地图/一个区域）：

```gdscript
class_name AreaConfig extends Resource

@export var area_id: int = 0
@export var area_name: String = ""
@export var levels: Array[LevelConfig] = []
```

| 字段 | 类型 | 默认值 | 描述 |
|------|------|--------|------|
| `area_id` | int | 0 | 区域唯一标识符 |
| `area_name` | String | "" | 区域显示名（如 "初风群岛"、"锈钉海峡"）|
| `levels` | Array[LevelConfig] | [] | 本区域包含的关卡列表，按数组顺序排列 |

- **R3.1 区域文件**：每个 `.tres` 文件对应一个 AreaConfig，内含该区域的全部 LevelConfig。MVP 阶段至少一个 AreaConfig、5 个 LevelConfig。
- **R3.2 关卡 ID 唯一性**：同一 AreaConfig 内 `level_id` 必须唯一。跨 AreaConfig 的 `level_id` 允许重复（不同地图可以有各自的第 1 关），但 MVP 阶段只有一个区域，因此全局唯一。

**R4 全局默认值**

不在配置文件中定义的全局默认值，从 #1 棋盘状态管理和 #3 颜色/资源类型定义读取：

| 默认项 | 值 | 来源 |
|--------|-----|------|
| `GRID_WIDTH` | 8 | #1 棋盘状态管理 |
| `GRID_HEIGHT` | 8 | #1 棋盘状态管理 |
| 默认颜色权重 | `{BLUE: 0.5, RED: 0.5}` | #2 方块形状库 |
| 阶段默认激活集 | Tutorial: {BLUE}, MVP: {BLUE, RED}, VS: {BLUE, RED, GOLD} | #3 颜色/资源类型定义 |

- **R4.1 全局默认不可变（MVP 阶段）**：MVP 阶段全局默认值不通过配置文件覆盖。Vertical Slice 如需全局调整（如棋盘扩至 10×10），修改 #1 棋盘状态管理的常量即可，不需要新增"全局配置 Resource"。

### States and Transitions

本系统为**静态数据层**，无运行时状态机。配置文件在磁盘上是惰性的 `.tres` 文件，在关卡加载时被读取、验证、注入到对应系统。配置数据的生命周期分为四个阶段：

| 阶段 | 描述 | 触发条件 | 产出 |
|------|------|---------|------|
| **磁盘存储** | `.tres` 文件存在于 `assets/data/levels/` | 文件已保存 | 无 |
| **加载** | Godot `ResourceLoader.load()` 反序列化 | 关卡管理器请求加载 | `AreaConfig` 实例 |
| **验证** | 检查配额非全零、配额颜色在激活集内、level_id 唯一 | 加载完成后立即 | 通过/失败 + 错误日志 |
| **注入** | 将 color_weights 传给 #2、将 stage 传给 #3、将配额传给 #11 | 验证通过后 | 各下游系统就绪 |

状态转换约束：
- 磁盘 → 加载：始终允许（Godot ResourceLoader 处理）
- 加载 → 验证：始终执行（不可跳过）
- 验证 → 注入：仅当验证全部通过；任一验证失败 → 中止注入 + `push_error`
- 注入完成后：配置数据不可修改（运行时只读）

### Interactions with Other Systems

| 关联系统 | 数据流方向 | 本系统提供的契约 | 消费内容 |
|----------|-----------|----------------|---------|
| **#2 方块形状库** | 配置注入 | `LevelConfig.color_weights`（PackedFloat32Array → Dictionary 转换） | 关卡加载时调用 `set_color_weights(converted_dict)` |
| **#3 颜色/资源类型定义** | 配置注入 | `LevelConfig.stage`（Stage 枚举）| 关卡加载时决定默认激活颜色集；若关卡有 `set_level_active_colors` 覆盖，stage 仍用于决定兜底权重 |
| **#11 资源配额目标** | 配置注入 | `LevelConfig.quota_fuel/gear/ore`（int）| 关卡加载时设置配额目标值 |
| **#12 胜利条件判定** | 间接消费 | 通过 #11 中转 | 读取 #11 的配额完成状态判定胜利 |
| **#14 线性地图导航** | 配置读取 | `AreaConfig.levels` 列表 + 每关 `node_type`、`level_name` | 构建地图节点列表；按 `node_type` 决定节点视觉表现 |
| **#15 游戏主 HUD** | 间接消费 | 通过 #11 中转（配额值）| 显示当前关卡的配额目标数字 |

双向一致性说明：#2 已声明 `set_color_weights` 接口（由关卡加载器调用），与本系统的注入时机一致。LevelConfig 使用 `PackedFloat32Array` 存储（ADR-0006），关卡加载器负责转换为 Dictionary 后注入。

## Formulas

本系统为配置数据层，不包含运行时连续数学公式。但定义以下验证规则和关卡设计辅助公式：

### F1 关卡配置验证（加载期）

```
has_quota = (quota_fuel > 0) OR (quota_gear > 0) OR (quota_ore > 0)
quota_colors_active = (quota_fuel == 0 OR is_color_active(BLUE))
                   AND (quota_gear == 0 OR is_color_active(RED))
                   AND (quota_ore == 0 OR is_color_active(GOLD))
level_ids_unique = len(set(level_ids)) == len(levels)
```

**验证规则表**

| 规则 | 公式 | 失败行为 |
|------|------|---------|
| 至少一个配额 | `has_quota == true` | `push_error("LevelConfig [level_id]: no quota targets set")` |
| 配额颜色已激活 | `quota_colors_active == true` | `push_error("LevelConfig [level_id]: quota references inactive color")` |
| level_id 唯一 | `level_ids_unique == true` | `push_error("AreaConfig [area_id]: duplicate level_id [id]")` |
| 棋盘尺寸合法 | `board_width ≥ 0` 且 `board_height ≥ 0`；`0` = 继承默认值 | 负数 → `push_error` |
| 颜色权重非负 | 所有 `color_weights[i] ≥ 0`（i=1,2,3）；`color_weights[0]`（NONE）忽略 | 负数 → 跳过该索引 + `push_warning` |
| 配额总量上限 | `quota_fuel + quota_gear + quota_ore ≤ board_area × MAX_QUOTA_FILL_RATIO`（默认 `MAX_QUOTA_FILL_RATIO = 0.8`，`board_area = board_width × board_height`） | 超出 → `push_warning("LevelConfig [level_id]: total quota [total] exceeds board capacity [capacity] × [ratio]")`，继续加载（不中止，设计师可能有意为之） |

---

### F2 配额难度估算（设计期辅助公式）

关卡设计师用此公式估算配额的相对难度，帮助平衡难度曲线。此公式**不是运行时代码**，是设计期参考：

```
T_clear ≈ Q_total / (cells_per_clear × avg_color_ratio)
```

**变量定义**

| 符号 | 类型 | 典型范围 | 描述 |
|------|------|---------|------|
| `Q_total` | int | [5, 80] | 总配额 = quota_fuel + quota_gear + quota_ore（仅计算非零配额之和） |
| `cells_per_clear` | float | [1.0, 8.0] | 每次消除的平均格数（MVP 期望 2.0–4.0）|
| `avg_color_ratio` | float | [0.2, 0.5] | 消除格中目标颜色的平均占比（单色局 ~0.4，混色局 ~0.3）|
| `T_clear` | float | [1, 400] | 预计需要的消除次数（典型游戏值范围 [5, 50]；极值 [1.25, 400] 由变量边界推导） |

**示例计算**
```
关卡：quota_fuel=40, quota_gear=0 → Q_total=40
cells_per_clear=3.0, avg_color_ratio=0.4
T_clear ≈ 40 / (3.0 × 0.4) = 40 / 1.2 ≈ 33.3
→ 预计需要约 33 次消除才能完成配额
```

**设计参考值**：
- 新手引导关（Tutorial）：`T_clear ≈ 5–10`（轻松完成）
- MVP 前 3 关：`T_clear ≈ 15–25`（适度挑战）
- MVP 第 4–5 关：`T_clear ≈ 25–35`（需要策略）
- Vertical Slice Boss 关：`T_clear ≈ 35–50`（高压）

**多资源拆分修正**（设计期参考，非运行时）：当关卡有多个非零配额时，实际感知难度高于同 Q_total 的单配额关卡，因为玩家需同时追逐多种颜色。经验修正：
```
D_effective ≈ T_clear × (1 + 0.3 × (N_active_quotas - 1))
```
其中 `N_active_quotas` = 非零配额颜色数（1-3）。例：`quota_fuel=20 + quota_gear=20`（Q_total=40, N=2）→ `D_effective ≈ 33.3 × 1.3 ≈ 43.3`。单配额 `quota_fuel=40` → `D_effective ≈ 33.3`。

---

### F3 颜色权重归一化

```
W_total = Σ color_weights[key]    （对所有有效 key 求和）
P(color_i) = color_weights[key_i] / W_total
```

此公式与 #2 ShapeLibrary 的 F2 公式相同——LevelConfig 的 `color_weights` 在关卡加载时转换为 Dictionary 后透传给 ShapeLibrary，归一化由 ShapeLibrary 执行。关卡加载器不自行归一化。转换方式见 R2.3。

## Edge Cases

**E1 配置文件不存在**

- `ResourceLoader.load()` 返回 `null`。关卡加载器必须检查返回值，`null` → `push_error("LevelConfig: file not found at [path]")` + 关卡加载失败。
- MVP 阶段配置文件内嵌在项目 `assets/data/levels/`，不出现运行时找不到的情况。Vertical Slice 若支持远程下载关卡，此情况可能发生。

**E2 `.tres` 文件损坏或反序列化失败**

- Godot 反序列化失败时返回 `null` 或返回部分初始化的 Resource（字段为默认值）。关卡加载器须在加载后执行 F1 验证规则（配额非空、颜色激活、ID唯一），任何验证失败 → 中止加载 + `push_error`。
- `.tres` 文件格式错误（如手动编辑导致语法错误）→ Godot 解析失败，返回 `null`。

**E3 配额全零**

- `quota_fuel=0 AND quota_gear=0 AND quota_ore=0` → 无胜负条件，关卡无意义。F1 验证规则拦截，`push_error` + 中止加载。此配置可能是设计师忘记设置配额值。

**E4 配额引用未激活颜色**

- MVP 阶段 `quota_ore > 0`（GOLD 未激活）。F1 验证规则拦截，`push_error` + 中止加载。此配置属于设计失误，不是运行时错误。

**E5 颜色权重全零**

- `color_weights = [0.0, 0.0, 0.0, 0.0]`（全部元素为 0）→ 合法，使用 `stage` 的默认权重（#2 ShapeLibrary 默认值）。不报错。这是有意设计：大多数关卡不需要自定义颜色权重。

**E6 颜色权重包含负数**

- `color_weights` 中某个索引值 < 0 → 跳过该索引 + `push_warning("LevelConfig [level_id]: color weight < 0 at index [i], skipping")`。其余索引正常生效。若所有有效索引（1,2,3）均为非正数 → 退化为全零数组（即使用默认权重）。索引 0（NONE）始终忽略。

**E7 棋盘尺寸为负数**

- `board_width < 0` 或 `board_height < 0` → `push_error("LevelConfig [level_id]: negative board dimension")` + 中止加载。负数无物理意义。

**E8 棋盘尺寸为零**

- `board_width = 0` 或 `board_height = 0` → 合法，继承全局默认值（8×8）。这是正常用法，不报错。

**E9 棋盘尺寸过大**

- `board_width > 20` 或 `board_height > 20` → `push_warning("LevelConfig [level_id]: unusually large board [W]x[H]")` + 继续加载。不中止，可能是设计师有意为之。但 MVP 阶段不会出现此情况。

**E10 AreaConfig.levels 为空**

- `levels` 数组为空 → 区域无关卡，无意义。`push_error("AreaConfig [area_id]: no levels defined")` + 中止加载。

**E11 level_id 重复**

- 同一 AreaConfig 内两个 LevelConfig 有相同 `level_id` → F1 验证规则拦截，`push_error` + 中止加载。跨 AreaConfig 的 `level_id` 允许重复（不同区域可以有各自的第 1 关）。

**E12 level_name 为空**

- `level_name = ""` → 合法。关卡名可以暂时为空，加载器使用 `"关 [level_id]"` 作为 fallback 显示名。`push_warning`。

**E13 stage 字段越界**

- `.tres` 文件由旧版编辑器保存，`stage` 字段为超出 Stage 枚举范围的值 → Godot 反序列化为 `0`（Stage 枚举的默认值）。`0` 对应 `Stage.Tutorial`。此行为由 Godot 枚举序列化保证，不需要额外处理。

**E14 node_type 为未知值**

- `node_type` 为 `&"quota"`、`&"treasure"`、`&"boss"`、`&"tutorial"` 以外的值 → 默认当作 `&"quota"` 处理（配额关）。`push_warning("LevelConfig [level_id]: unknown node_type '[value]', defaulting to quota")`。

**E15 旧版 `.tres` 文件缺少新字段**

- 向 LevelConfig 添加新 `@export` 字段后，旧 `.tres` 文件不包含该字段 → Godot 反序列化时使用字段默认值（R2 中定义）。不会崩溃，旧关卡自动获得新字段的默认行为。这是 Godot Resource 序列化的内置前向兼容性。

**E16 并发加载**

- GDScript 单线程执行，无并发场景。同一帧加载多个 `.tres` 文件时，每个文件独立反序列化，互不影响。

**E17 配额总量超过棋盘容量**

- `quota_fuel + quota_gear + quota_ore > board_area × MAX_QUOTA_FILL_RATIO` → `push_warning` + 继续加载。不中止，可能是设计师有意为之（如极难关卡或压力测试）。加载器在日志中输出实际比值供设计师参考。MVP 阶段默认 `board_area=64, MAX_QUOTA_FILL_RATIO=0.8` → 上限 51.2。

## Dependencies

**此系统依赖（上游）**

| 系统 | 依赖内容 | 接口 |
|------|---------|------|
| **#1 棋盘状态管理** | `GRID_WIDTH`/`GRID_HEIGHT` 默认值（`board_width=0`/`board_height=0` 时的 fallback）| 常量引用（编译期）|
| **#2 方块形状库** | `color_weights` PackedFloat32Array 格式约束（ADR-0006）| 数据格式约定（ADR-0006）；关卡加载器转换后调用 `set_color_weights()` |
| **#3 颜色/资源类型定义** | `Stage` 枚举定义（Tutorial/MVP/VerticalSlice）；`is_color_active()` 验证配额颜色激活 | 类型引用 + 验证函数调用 |

**依赖此系统（下游）**

| 系统 | 期望的契约 | 调用时机 |
|------|-----------|---------|
| **#11 资源配额目标** | `LevelConfig.quota_fuel/gear/ore` 值 | 关卡加载时设置配额 |
| **#12 胜利条件判定** | 通过 #11 中转的配额完成状态 | 每回合结束后检查 |
| **#14 线性地图导航** | `AreaConfig` 实例 + `levels` 列表 + `node_type` 字段 | 地图构建时读取 |
| **#15 游戏主 HUD** | 通过 #11 中转的配额值 | 关卡开始时显示 |
| **#2 方块形状库** | `LevelConfig.color_weights` 经转换后传入 `set_color_weights()` | 关卡加载时设置颜色权重 |

双向一致性说明：#2 已在其 GDD 的 Interactions 节声明"关卡加载器（待设计）"调用 `set_color_weights(weights)`。本系统确认了该注入时机在关卡验证通过后立即执行，数据格式为 PackedFloat32Array（LevelConfig 侧）→ Dictionary（ShapeLibrary 侧），转换由关卡加载器完成（ADR-0006）。

## Tuning Knobs

| 旋钮名 | 当前值 | 安全范围 | 影响 |
|--------|--------|---------|------|
| **棋盘尺寸** `board_width`/`board_height` | 0（继承 8×8） | [5, 20] | 棋盘面积；越大填充越慢、消除越难，需要更高配额来平衡 |
| **配额绝对值** `quota_fuel/gear/ore` | 按关卡设计（MVP 参考 F2 设计参考值） | [1, 80] | 关卡目标难度；越高需要更多消除次数，关卡时长越长；超出 `board_area × MAX_QUOTA_FILL_RATIO` 时触发警告 |
| **配额填充比上限** `MAX_QUOTA_FILL_RATIO` | 0.8 | [0.5, 1.0] | 配额总量相对于棋盘面积的安全系数；越低越难创建高配额关卡 |
| **颜色权重** `color_weights` | `[0.0, 0.0, 0.0, 0.0]`（使用阶段默认） | 索引 1-3 为任意正值，索引 0 忽略 | 哪种颜色的方块更频繁出现；影响玩家达成配额的节奏 |
| **节点类型** `node_type` | `&"quota"` | 枚举值：quota/treasure/boss/tutorial | 地图节点的玩法类型（宝藏关=无配额目标、Boss 关=高配额等）|
| **区域关卡数** `AreaConfig.levels` 长度 | 5（MVP 目标） | [1, 30] | 一个区域的总关卡数；越多内容越丰富，但也增加开发量 |
| **阶段分布** `stage` 字段在各关的分布 | Tutorial 前 3 关，MVP 第 4 关起 | 按游戏节奏设计 | 何时引入新颜色；影响玩家学习曲线 |

**不属于本系统的调节旋钮**（常见误解）：
- 形状大小权重系数（`w_large`/`w_medium`/`w_small`）→ 属于 #2 方块形状库
- 颜色→资源映射关系 → 属于 #3 颜色/资源类型定义
- 棋盘填满预警阈值 → 属于 #8 棋盘满/软失败

## Visual/Audio Requirements

本系统是纯数据层，不持有任何视觉或音频资源。但配置数据驱动的视觉/音频效果由下游系统呈现：

- **地图节点视觉**（#14 线性地图导航 + #18 地图 UI）：根据 `node_type` 决定节点图标/颜色（配额关=默认、宝藏关=金色标记、Boss 关=红色标记、tutorial 关=蓝色标记）。具体视觉风格由 Art Bible 管辖。
- **关卡开始画面**：`level_name` 用于关卡开场过渡动画的标题显示（#19 场景转换系统）。
- **配额目标显示**（#15 游戏主 HUD）：配额值用于 HUD 上的资源目标数字显示。具体 UI 布局由 UX 规范管辖。

无音频需求。本系统不触发任何音效。

## UI Requirements

本系统不拥有独立 UI 元素。但配置数据为以下 UI 元素提供数据来源：

- **HUD 配额显示**（#15）：`quota_fuel`/`quota_gear`/`quota_ore` 决定 HUD 上每种资源的"当前/目标"数字。仅对 `stage` 激活的颜色显示对应槽位（如 MVP 阶段不显示矿石槽）。
- **地图节点列表**（#14/#18）：`AreaConfig.levels` 遍历生成地图上的可点击节点序列。每个节点的标签使用 `level_name`，视觉类型使用 `node_type`。
- **关卡选择画面**（MVP 阶段可能没有，Vertical Slice 引入）：展示各关卡的 `level_name` 和完成状态。
- **新手引导约束**（#24）：Tutorial 阶段的关卡 `node_type = &"tutorial"`，触发引导系统的特殊处理流程。

## Acceptance Criteria

本系统的 AC 分为两类：
- **Logic 类型**：可直接对 `LevelConfig` / `AreaConfig` 数据结构进行断言，无需场景设置
- **Integration 类型**：涉及关卡加载器或跨系统接口，需在 Godot 场景中运行

> **push_error 测试说明**：与 #3 颜色/资源类型定义 GDD 一致，自动化断言仅验证返回值/行为正确性；`push_error` 消息内容通过代码审查保证，不在自动化测试中断言字串。

---

### Logic 类型 AC（数据结构断言）

**AC-01 — LevelConfig 字段默认值**
GIVEN 新创建的 `LevelConfig` 实例，THEN `level_id == 0`，`level_name == ""`，`board_width == 0`，`board_height == 0`，`stage == Stage.MVP`，`quota_fuel == 0`，`quota_gear == 0`，`quota_ore == 0`，`color_weights` 为全零 PackedFloat32Array（长度 4，全部元素 == 0.0），`node_type == &"quota"`，`tutorial_override == false`。

**AC-02 — LevelConfig 字段赋值**
GIVEN 设置 `LevelConfig` 的 `level_id = 1`，`quota_fuel = 40`，`stage = Stage.MVP`，THEN 读取对应字段值与设置值精确匹配。

**AC-03 — 棋盘尺寸字段（数据层）**
GIVEN 新创建的 `LevelConfig`（未修改 `board_width`/`board_height`），THEN 字段值为 0（继承默认）。
GIVEN 设置 `LevelConfig` 的 `board_width = 10`，`board_height = 6`，THEN 字段值为 10 和 6。
> **加载器端 AC**：最终尺寸解析（`final_width = board_width if board_width > 0 else GRID_WIDTH`）由关卡加载器 GDD 的 AC 覆盖。

**AC-04 — 空颜色权重（数据层）**
GIVEN `LevelConfig` 的 `color_weights = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])`，WHEN 读取 `color_weights`，THEN 全部元素为 0.0，长度为 4。
> **加载器端 AC**：全零判定为"使用阶段默认"由关卡加载器 GDD 覆盖。

**AC-05a — 自定义颜色权重（数据层）**
GIVEN 设置 `LevelConfig` 的 `color_weights = PackedFloat32Array([0.0, 0.7, 0.3, 0.0])`（NONE=0, BLUE=0.7, RED=0.3, GOLD=0），THEN `color_weights[1] == 0.7` 且 `color_weights[2] == 0.3`，长度为 4。

**AC-05b — 自定义颜色权重注入（Integration 类型）**
GIVEN `LevelConfig` 的 `color_weights = PackedFloat32Array([0.0, 0.7, 0.3, 0.0])`，WHEN 关卡加载器将其转换为 Dictionary 并调用 `set_color_weights({1: 0.7, 2: 0.3})` 到 #2 ShapeLibrary，THEN 随后 #2 的 `get_shapes(1000)` 返回 BLUE 占比在 63%–77% 之间。
> **注意**：此 AC 与 #2 ShapeLibrary 的 AC-03 测试同一行为，在集成测试套件中只需实现一次。

**AC-06 — 配额全零被拒绝**
GIVEN `LevelConfig` 的 `quota_fuel=0, quota_gear=0, quota_ore=0`，WHEN 执行 F1 验证规则，THEN `has_quota == false`，验证失败。

**AC-07 — 配额引用未激活颜色被拒绝**
GIVEN `LevelConfig` 的 `stage=MVP, quota_ore=10`（其他为 0），WHEN 执行 F1 验证规则，THEN `quota_colors_active == false`（GOLD 在 MVP 未激活），验证失败。

**AC-08 — 合法单配额通过验证**
GIVEN `LevelConfig` 的 `stage=MVP, quota_fuel=40, quota_gear=0, quota_ore=0`，WHEN 执行 F1 验证规则，THEN `has_quota == true` 且 `quota_colors_active == true`（BLUE 在 MVP 已激活），验证通过。

**AC-09 — AreaConfig 数组顺序**
GIVEN 创建 `AreaConfig`，依次 append 5 个 LevelConfig（level_id 1-5），WHEN 读取 `levels[0].level_id` 至 `levels[4].level_id`，THEN 值分别为 1, 2, 3, 4, 5。

**AC-10 — level_id 重复被拒绝**
GIVEN `AreaConfig` 的 `levels` 数组包含两个 LevelConfig，`level_id` 均为 1，WHEN 执行 F1 验证规则，THEN `level_ids_unique == false`，验证失败。

**AC-11 — node_type 默认值**
GIVEN 新创建的 `LevelConfig`（未修改 `node_type`），WHEN 读取 `node_type`，THEN 值为 `&"quota"`。

**AC-12 — node_type 自定义值**
GIVEN `LevelConfig` 的 `node_type = &"treasure"`，WHEN 读取 `node_type`，THEN 值为 `&"treasure"`。

**AC-13 — 负数棋盘尺寸被拒绝**
GIVEN `LevelConfig` 的 `board_width = -1`，WHEN 执行 F1 验证规则，THEN 验证失败。

**AC-14 — 颜色权重全非正数退化为全零**
GIVEN `LevelConfig` 的 `color_weights = PackedFloat32Array([0.0, -0.5, 0.0, 0.0])`（所有有效索引均为非正数），WHEN 执行 F1 验证规则，THEN 验证通过，`push_warning` 被调用，过滤后的颜色权重视为全零（即使用阶段默认权重）。

**AC-15 — 配额总量超限警告**
GIVEN `LevelConfig` 的 `stage=MVP, quota_fuel=40, quota_gear=40, quota_ore=0`（Q_total=80，board_area=64，MAX_QUOTA_FILL_RATIO=0.8 → 上限 51.2），WHEN 执行 F1 验证规则，THEN 验证通过但 `push_warning` 被调用（超限不中止加载，设计师可能有意为之）。

**AC-16 — 颜色权重负数被跳过**
GIVEN `LevelConfig` 的 `color_weights = PackedFloat32Array([0.0, 0.5, -0.3, 0.0])`（RED 索引为负数），WHEN 执行 F1 验证规则，THEN 验证通过，`push_warning` 被调用，仅 BLUE 索引（1）生效，RED 索引（2）被跳过。

**AC-17 — AreaConfig 空 levels 被拒绝**
GIVEN `AreaConfig` 的 `levels` 数组为空，WHEN 执行 F1 验证规则，THEN 验证失败。

---

### Integration 类型 AC（加载器端）

以下 AC 测试关卡加载器组件的行为，应在加载器 GDD 中作为主要 AC，在此交叉引用。

**AC-L01 — 棋盘尺寸继承默认值**（加载器端）
GIVEN `LevelConfig` 的 `board_width=0, board_height=0`，WHEN 加载器计算最终尺寸（`final = board > 0 ? board : GRID_WIDTH`），THEN `final_width == 8, final_height == 8`。

**AC-L02 — 棋盘尺寸自定义值**（加载器端）
GIVEN `LevelConfig` 的 `board_width=10, board_height=6`，WHEN 加载器计算最终尺寸，THEN `final_width == 10, final_height == 6`。

**AC-L03 — 空颜色权重使用默认**（加载器端）
GIVEN `LevelConfig` 的 `color_weights = PackedFloat32Array([0.0, 0.0, 0.0, 0.0])`，WHEN 加载器检查颜色权重，THEN 判断为"不需要覆盖"，使用 `stage` 的默认权重。

**AC-L04 — level_name 为空时 fallback**（加载器端）
GIVEN `LevelConfig` 的 `level_name = ""`，`level_id = 3`，WHEN 加载器生成显示名，THEN 使用 fallback `"关 3"`。

---

测试文件建议路径：
- 数据结构 AC：`tests/unit/level-config/level_config_test.gd`
- 集成 AC：`tests/integration/level-config/level_loader_test.gd`（待关卡加载器 GDD 创建后添加）

## Open Questions

1. **关卡配置文件存储路径**：当前建议 `assets/data/levels/`。是否按区域分子目录（如 `assets/data/levels/area-01/`）？MVP 阶段只有一个区域，不需要。Vertical Slice 引入多区域时再决定。
2. **MVP 关卡配置数量**：systems-index 写 MVP 目标为 5 关可玩。5 关的配额值和颜色权重具体如何分配？需要关卡设计师在 #11 资源配额目标 GDD 完成后填写。
3. **`node_type` 扩展**：宝藏关（treasure）和 Boss 关（boss）的具体玩法差异不在 MVP 范围内。宝藏关是否需要特殊逻辑（无配额目标，直接收集资源）？Boss 关的"高配额"是数值差异还是有独立规则？属于 #11 和 #14 的设计范畴。
