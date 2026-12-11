# ADR-0006: Shape Library & Color Weight Architecture

## Status
Accepted（2026-04-22 — minor in-place revision 2026-04-29 a：Traceability 追加 #7 R3/R4 — minor in-place revision 2026-04-29 b：Decision Key Interfaces 接口签名补 fill_rate 参数 + 形状大小权重 smoothstep 公式归属 — **revision 2026-06-21 c：形状大小权重由 fill_rate 单驱动 smoothstep 改为难度调制版 + 新增 set_size_profile 接口**）

## Date
2026-04-22（原始）/ 2026-04-29 a（候选区 GDD #7 第 3 次评审 Step 5 同步修订）/ 2026-04-29 b（/architecture-review BLOCKING-1 修复）/ 2026-06-21 c（playtest 反馈：前期爽感设计修订）

## Revision 2026-06-21 c — 难度调制形状大小权重

playtest 反馈"前期节奏太慢、满盘小块导致死不掉"，将形状大小权重由 **fill_rate 单驱动 smoothstep**（满盘多发小块=反挫败安全网）改为 **level_safety × fill_rate 双驱动 4 类 lerp**：

- 尺寸细化为 4 类（1格ID0 / 2格ID1-2 / 3格ID3-4 / 4格ID5-9），两套权重档 AGGRESSIVE`{4:.78,3:.12,2:.06,1:.04}` / SAFE`{4:.15,3:.20,2:.30,1:.35}`。
- `ease = level_safety × smoothstep(fill_rate)`；`w[size] = lerp(AGGRESSIVE, SAFE, ease)`。早期关卡 level_safety=0 → 恒 AGGRESSIVE（大块主导、小块稀有、死亡张力真实）；后期关卡 level_safety→1 → 满盘渐入救济（逆转空间）。
- **新增接口** `set_size_profile(level_safety: float) -> void`（钳制 [0,1] + push_error；默认 0.0）。`get_shapes(count, fill_rate)` 签名不变。
- 顺带修正旧 Decision 中 line172 分桶注释笔误（以 GDD F1 R4.2 为权威）。
- 权威设计源：#2 GDD F1（已修订）+ `docs/superpowers/specs/2026-06-21-shape-generation-difficulty-design.md`。实现见 `src/core/shape_library/shape_library.gd`（`_pick_random_shape_weighted` + `set_size_profile`），测试 `tests/unit/shape-library/fill_rate_weighting_test.gd`（AC-A1~A7，9 测试 headless 全绿）。

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.6 |
| **Domain** | Core |
| **Knowledge Risk** | LOW — GDScript Dictionary、Array、RandomNumberGenerator 自 Godot 4.0 起稳定；4.4–4.6 无破坏性变更 |
| **References Consulted** | `docs/engine-reference/godot/VERSION.md`；`docs/engine-reference/godot/current-best-practices.md` |
| **Post-Cutoff APIs Used** | `Dictionary[K, V]` typed Dictionary（4.4+）— 本 ADR **不使用** typed Dictionary 作为 color_weights 类型（enum key 在 .tres 反序列化后类型降级为 int，改用无类型 Dictionary + int 键规避此问题）；`PackedFloat32Array`（稳定，用于 LevelConfig 序列化）|
| **Verification Required** | 确认 `PackedFloat32Array` 可在 .tres 中正确序列化/反序列化（Godot Inspector 可编辑）；确认 `PackedVector2Array.duplicate()` 返回独立副本（防止调用方修改原始形状定义）；确认 `class_name ShapeData` 跨文件引用在 Godot 4.6 热重载下无解析延迟 |

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | ADR-0001（BoardState as Resource）— CellState.CellColor 枚举定义；ADR-0002（Signal Orchestration）— GameScene._initialize_systems() 调用 set_color_weights |
| **Enables** | Epic: 方块形状库 (#2) 实现；Epic: 方块候选区 (#7) 实现（消费 get_shapes 接口）|
| **Blocks** | Epic: 方块放置与消除 (#6) 实现（BlockPlacementController 依赖 ShapeLibrary）|
| **Ordering Note** | 本 ADR 必须在 BlockPlacementController 和 CandidateAreaView 开始编码前 Accepted |

## Context

### Problem Statement

#6 GDD R2.5 要求：候选区刷新时从形状库随机获取 3 个 Polyomino（形状 + 颜色），MVP 阶段颜色池限定为 BLUE/RED（各 0.5），Vertical Slice 引入 GOLD 并支持关卡级颜色权重配置（以支持"颜色即选择"的 Pillar 3 能动性）。必须决定：ShapeLibrary 的数据结构、颜色分配算法、权重配置接口、以及形状定义的存储方式。

### Constraints

- `ShapeData = { cells: Array[Vector2i], color: CellState.CellColor }` — architecture.md 已定义
- `CellState.CellColor` 枚举已在 ADR-0001 中确立（NONE=0, BLUE=1, RED=2, GOLD=3）
- MVP 颜色池：BLUE/RED 各 0.5；GOLD 不参与 MVP 生成（#6 GDD R2.5）
- 关卡颜色权重接口必须兼容 LevelConfig（#4 GDD 未设计，但 GameScene._initialize_systems() 已预期调用 `set_color_weights`）
- GUT 测试必须能够控制随机种子，确保测试确定性
- 形状库变更（新增/修改形状）不应触发代码重新编译

### Requirements

- `get_shapes(count: int) → Array[ShapeData]`：一次返回 count 个形状（含颜色），颜色按当前权重随机分配
- `set_color_weights(weights: Dictionary[CellState.CellColor, float]) → void`：关卡初始化时由 GameScene 调用
- MVP 默认权重无需调用 set_color_weights（节点创建即生效）
- 形状定义可在不修改 GDScript 源码的情况下扩展（数据驱动）
- 颜色分配独立于形状选择（每个 Polyomino 先选形状，再独立分配颜色）

## Decision

**ShapeLibrary 实现为 `class_name ShapeLibrary extends Node`，内部持有形状定义池（静态 Array）和颜色权重表（Dictionary）。形状随机和颜色随机使用同一个 `RandomNumberGenerator` 实例，支持外部设置种子（测试用）。**

### ShapeData 结构

```gdscript
## ShapeData：单个形状+颜色的完整描述
## 定义为独立 class_name 文件（cell_state.gd 已确保 CellState 在场景树中加载）
class_name ShapeData

var cells: Array[Vector2i]           # 格坐标偏移，相对于 anchor cell (0,0)
var color: CellState.CellColor       # 已分配颜色（NONE 不在候选区生成）

func _init(p_cells: Array[Vector2i], p_color: CellState.CellColor) -> void:
    cells = p_cells
    color = p_color
```

### ShapeLibrary 核心设计

```gdscript
class_name ShapeLibrary extends Node

## 形状定义池：使用 PackedVector2Array 实现类型安全（GDScript 不支持 Array[Array[Vector2i]] 嵌套泛型）
## _ready() 中初始化，避免 const 无法标注嵌套类型的限制
var _shape_pool: Array[PackedVector2Array] = []

## MVP 默认颜色权重（key 为 int = CellColor 枚举值；不使用 typed Dictionary 规避 .tres 序列化 enum key 类型丢失问题）
## 格式：{ int(CellState.CellColor.BLUE): 0.5, int(CellState.CellColor.RED): 0.5 }
var _color_weights: Dictionary = {}

## 随机数生成器（可设置种子以支持确定性测试）
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

func _ready() -> void:
    _init_shape_pool()
    _init_default_color_weights()

## 形状池初始化（内联定义，VS 阶段可改为外部 .tres 加载）
func _init_shape_pool() -> void:
    _shape_pool = [
        PackedVector2Array([Vector2(0,0)]),                                       # 1×1 单格
        PackedVector2Array([Vector2(0,0), Vector2(0,1)]),                         # 1×2 横
        PackedVector2Array([Vector2(0,0), Vector2(1,0)]),                         # 2×1 纵
        PackedVector2Array([Vector2(0,0), Vector2(0,1), Vector2(0,2)]),           # 1×3 横
        PackedVector2Array([Vector2(0,0), Vector2(1,0), Vector2(2,0)]),           # 3×1 纵
        PackedVector2Array([Vector2(0,0), Vector2(0,1), Vector2(1,0)]),           # L 形
        PackedVector2Array([Vector2(0,0), Vector2(0,1), Vector2(1,1)]),           # L 形（镜像）
        PackedVector2Array([Vector2(0,0), Vector2(1,0), Vector2(1,1)]),           # Z 形
        PackedVector2Array([Vector2(0,0), Vector2(0,1), Vector2(1,0), Vector2(1,1)]),  # 2×2
        PackedVector2Array([Vector2(0,0), Vector2(0,1), Vector2(0,2), Vector2(1,1)]),  # T 形
    ]

## ⚠️ PackedVector2Array 存储 Vector2（float），调用方需转换为 Vector2i:
##   var cells: Array[Vector2i] = []
##   for v in shape_cells: cells.append(Vector2i(int(v.x), int(v.y)))

func _init_default_color_weights() -> void:
    ## MVP 默认：BLUE 50% + RED 50%
    _color_weights = {
        int(CellState.CellColor.BLUE): 0.5,
        int(CellState.CellColor.RED):  0.5,
    }

## 公开接口：设置关卡颜色权重
## weights 格式：Dictionary，key 为 int（CellColor 枚举值），value 为 float 权重
## ⚠️ 不使用 Dictionary[CellState.CellColor, float] typed 参数 — enum key 在 .tres 反序列化后类型降级为 int
## GameScene 调用示例：
##   shape_library.set_color_weights({
##       int(CellState.CellColor.BLUE): level_cfg.color_weights[0],
##       int(CellState.CellColor.RED):  level_cfg.color_weights[1],
##       int(CellState.CellColor.GOLD): level_cfg.color_weights[2],
##   })
func set_color_weights(weights: Dictionary) -> void:
    if weights.is_empty():
        push_error("ShapeLibrary.set_color_weights: 空权重表，保持上次有效权重")
        return
    _color_weights = weights

## 公开接口：获取 count 个随机形状（含颜色）
## fill_rate: 棋盘当前占用率 ∈ [0.0, 1.0]，越界值钳制 + push_error
##   - 用于驱动形状大小权重 smoothstep 曲线（详见 #2 shape-library.md F1）
##   - 默认 0.0（适用于 initialize 阶段空棋盘；候选区 R3/R4 调用时显式传入 _get_fill_rate()）
##   - count < 0 返回 [] + push_error
## 接口签名（2026-04-29 b BLOCKING-1 修订）：先前签名 get_shapes(count: int) 漏参数，与 #7 R3/R4
## 调用约定（candidate_area.get_shapes(1, fill_rate) / get_shapes(3, fill_rate)）+ shape-library
## TR-shape-003 不一致；本次修复对齐
func get_shapes(count: int, fill_rate: float = 0.0) -> Array[ShapeData]:
    if count < 0:
        push_error("ShapeLibrary.get_shapes: count must be >= 0, got %d" % count)
        return []
    if _shape_pool.is_empty():
        push_error("ShapeLibrary.get_shapes: 形状池为空")
        return []
    ## 钳制 fill_rate 到 [0.0, 1.0]
    var f: float = clamp(fill_rate, 0.0, 1.0)
    if f != fill_rate:
        push_error("ShapeLibrary.get_shapes: fill_rate=%f out of [0,1], clamped to %f" % [fill_rate, f])
    var result: Array[ShapeData] = []
    for i in count:
        ## 形状选择按 fill_rate 加权（见 #2 GDD F1 smoothstep 公式）
        var raw_cells: PackedVector2Array = _pick_random_shape_weighted(f)
        var cells: Array[Vector2i] = []
        for v in raw_cells:
            cells.append(Vector2i(int(v.x), int(v.y)))
        var color: CellState.CellColor = _pick_weighted_color()
        result.append(ShapeData.new(cells, color))
    return result

## 测试专用：设置固定随机种子
func set_rng_seed(seed: int) -> void:
    _rng.seed = seed

## 内部：fill_rate 加权随机选取形状（返回 PackedVector2Array 副本）
## 形状大小权重公式（#2 GDD F1 smoothstep）：
##   s(f) = f² × (3 - 2f)
##   w_large  = 1.0 + 3.0 × (1 - s(f))   小 f → 大形状高权
##   w_medium = 1.0 + 2.0 × s(4f(1-f))   中 f → 中形状高权
##   w_small  = 1.0 + 3.0 × s(f)         大 f → 小形状高权
## 形状池按 cells.size() 分桶：large={4,5格}, medium={3格}, small={1,2格}
func _pick_random_shape_weighted(fill_rate: float) -> PackedVector2Array:
    var s: float = fill_rate * fill_rate * (3.0 - 2.0 * fill_rate)
    var s_mid: float = (4.0 * fill_rate * (1.0 - fill_rate))
    s_mid = s_mid * s_mid * (3.0 - 2.0 * s_mid)
    var w_large: float  = 1.0 + 3.0 * (1.0 - s)
    var w_medium: float = 1.0 + 2.0 * s_mid
    var w_small: float  = 1.0 + 3.0 * s
    ## 权重投掷（详细桶选择 + 桶内均匀随机详见 #2 GDD F1 + ADR-0006 #2 implementation 节）
    return _pick_shape_in_weighted_bucket(w_large, w_medium, w_small)

## 内部：兼容性别名（保留无 fill_rate 路径的均匀随机；测试可用）
func _pick_random_shape() -> PackedVector2Array:
    var idx: int = _rng.randi_range(0, _shape_pool.size() - 1)
    return _shape_pool[idx].duplicate()  # PackedArray.duplicate() 返回值副本

## 内部：加权随机选色
func _pick_weighted_color() -> CellState.CellColor:
    var total: float = 0.0
    for w in _color_weights.values():
        total += w

    var roll: float = _rng.randf() * total
    var cumulative: float = 0.0
    var last_color: int = _color_weights.keys()[0]  # 浮点兜底：明确取第一个 key，不依赖 .back()
    for color_key in _color_weights:
        last_color = color_key
        cumulative += _color_weights[color_key]
        if roll <= cumulative:
            return color_key as CellState.CellColor
    ## 浮点误差兜底：返回迭代到的最后一个 key（不依赖插入顺序的 .back()）
    return last_color as CellState.CellColor
```

### LevelConfig 颜色权重序列化方案

```gdscript
## LevelConfig.gd（#4 GDD 待设计，此处为预期接口）
class_name LevelConfig extends Resource

## ⚠️ 不使用 Dictionary[CellState.CellColor, float]：enum key 在 .tres 反序列化后类型降级为 int
##    导致类型检查失败。改用 PackedFloat32Array，按 CellColor 枚举顺序索引。
## 索引约定：[0]=NONE（保留，始终0）, [1]=BLUE, [2]=RED, [3]=GOLD
@export var color_weights: PackedFloat32Array = PackedFloat32Array([0.0, 0.5, 0.5, 0.0])

## GameScene 转换为 ShapeLibrary 格式：
## func _initialize_systems() -> void:
##     var w := level_cfg.color_weights
##     var weights := {}
##     if w[1] > 0.0: weights[int(CellState.CellColor.BLUE)] = w[1]
##     if w[2] > 0.0: weights[int(CellState.CellColor.RED)]  = w[2]
##     if w[3] > 0.0: weights[int(CellState.CellColor.GOLD)] = w[3]
##     if not weights.is_empty():
##         shape_library.set_color_weights(weights)
```

## Alternatives Considered

### Alternative 1: ShapeLibrary extends Resource（静态库 + 外部随机）

- **Description**: ShapeLibrary 仅持有静态形状定义（extends Resource），随机选取和颜色分配逻辑移到 BlockPlacementController
- **Pros**: Resource 更轻量；颜色逻辑在 Controller 中，更接近消费方
- **Cons**: BlockPlacementController 职责进一步膨胀（已有 7 态状态机）；颜色权重配置接口需要绕过 Resource 传递给 Controller；GDD R2.5 明确要求形状库提供颜色权重接口
- **Rejection Reason**: #6 GDD R2.5 明确约束"方块形状库（#2）必须提供 set_color_weights() 接口"；职责归属清晰优先

### Alternative 2: 形状与颜色完全分离（独立 ShapeLibrary + ColorLibrary）

- **Description**: ShapeLibrary 只负责形状，ColorLibrary 只负责颜色分配，两者各自独立注入 BlockPlacementController
- **Pros**: 更细粒度的职责分离；ColorLibrary 可独立配置和测试
- **Cons**: 两个需要注入的依赖而非一个；GDD 的 ShapeData 结构已将形状和颜色绑定（ShapeData = {cells, color}）；关卡配置需要同时配置两个系统，复杂度增加
- **Rejection Reason**: ShapeData 的 cells + color 绑定是 GDD 的核心设计决策；两个库在调用时序上高度耦合（每次 get_shapes 都需要两者协作），独立分离收益有限

### Alternative 3: 从外部 .tres 加载形状定义（MVP 阶段）

- **Description**: 形状定义存储在 `res://resources/shapes/shape_pool.tres` 中，ShapeLibrary 在 _ready() 中加载
- **Pros**: 设计师可在 Godot 编辑器中可视化编辑形状，无需改代码
- **Cons**: 为 10 种 MVP 形状引入资源加载开销；设计师工具链（自定义 Resource 编辑 UI）需要额外开发；内联定义对开发阶段的迭代更友好
- **Rejection Reason**: MVP 阶段过度工程化；内联 10 种形状可读性高，修改路径短；VS 阶段有需要时迁移成本低

## Consequences

### Positive

- **可测试性**：`set_rng_seed(seed)` 使 GUT 测试可完全控制随机输出，验证加权颜色分配的概率分布
- **关卡颜色能动性**：`set_color_weights` 接口满足 #6 GDD R2.5 的关卡级配置需求，为 Pillar 3 战略感提供机制基础
- **零耦合**：ShapeLibrary 不持有 BoardState 或任何下游引用；发射 0 个信号
- **扩展路径清晰**：MVP 内联 → VS 外部 .tres，接口不变，对调用方透明

### Negative

- **形状定义内联**：SHAPE_POOL 在代码中，非设计师友好；VS 阶段需要迁移到外部资源
- **权重表无运行时验证**：NONE 颜色混入权重表在 Release 构建下通过 push_error 报告，不 assert

### Risks

- **风险**：_color_weights 被设置为空 Dictionary，_pick_weighted_color() 陷入死循环
  **缓解**：set_color_weights() 检查空表 → push_error + 保持上次有效权重

- **风险**：浮点精度导致加权随机在边界颜色上偶发偏差
  **缓解**：`roll <= cumulative`（而非 `<`）+ 兜底返回 keys().back()，确保无返回值缺失

- **风险**：`SHAPE_POOL` 中偏移坐标错误导致形状渲染异常（如负数偏移在棋盘外）
  **缓解**：所有偏移相对于锚点 (0,0)，由 BlockPlacementController 验证合法落点（ADR-0005 放置合法性检查）；ShapeLibrary 本身不做棋盘边界验证

## GDD Requirements Addressed

| GDD 系统 | 需求 ID | 需求 | 本 ADR 如何满足 |
|---------|--------|------|--------------|
| block-placement-elimination.md | TR-place-018 | MVP 颜色池 BLUE/RED（各 0.5）；GOLD Vertical Slice 引入；方块形状库必须提供 set_color_weights 接口 | _color_weights 默认 {BLUE:0.5, RED:0.5}；set_color_weights() 接口明确定义；权重协议文档描述 GOLD 引入路径 |
| candidate-area.md（#7）| R3 逐槽补位 + R4 全量刷新（2026-04-29 修订）| 候选区 R3 每次消耗调用 `get_shapes(1, fill_rate)`；R4 棋盘清空时调用 `get_shapes(3, fill_rate)` | get_shapes(count, fill_rate) 接口签名支持 count ∈ {1, 3}；fill_rate 由候选区 `_get_fill_rate()` 在调用时刻计算 |
| shape-library.md（#2）| TR-shape-003 | get_shapes(count, fill_rate=0.0) 接口；fill_rate 越界钳制 + push_error；count<0 返回 [] + push_error | 2026-04-29 b 修订后 Decision 节 line 133-145 接口签名补 fill_rate 参数；clamp 行为与 push_error 实现明确定义 |
| shape-library.md（#2）| TR-shape-004 / TR-shape-005 | 形状大小权重 smoothstep：s(f)=f²(3-2f)；w_large=1.0+3.0(1-s)；w_medium=1.0+2.0·s(4f(1-f))；w_small=1.0+3.0s；fill_rate=0 时 大66.7%/中16.7%/小16.7% | 2026-04-29 b 修订后 _pick_random_shape_weighted(fill_rate) 内联 smoothstep 公式实现 |
| block-placement-elimination.md | （刷新策略已转移至 #7）| #6 不再持有候选区刷新策略，仅通过 `candidate_area.consume()` 驱动 R3 + emit `board_cleared` 触发 R4 | 接口契约不变；先前对 "#6 R2.4 刷新时调用 get_shapes(3)" 的引用已废弃（#6 R2.4 修订为引用 #7 R3/R4）|

## Performance Implications

- **CPU**: `get_shapes(3)` 每次刷新调用，含 3 次 randi_range + 3 次加权随机；时间复杂度 O(colors)（颜色池大小 ≤ 4），可忽略
- **Memory**: SHAPE_POOL 为 const（编译时分配），10 种形状 × 最多 5 个 Vector2i = 50 个 Vector2i；可忽略
- **Load Time**: 无异步加载，ShapeLibrary 在场景树中同步实例化
- **Network**: 不适用

## Migration Plan

无现有代码，无迁移需求。

**VS 阶段形状定义外部化路径**（供 #2 GDD 参考）：
1. 创建 `class_name ShapePoolResource extends Resource`，包含 `shapes: Array[Array]` 属性
2. ShapeLibrary._ready() 加载 `res://resources/shapes/shape_pool.tres`
3. 将 SHAPE_POOL const 替换为加载后的数据
4. 公开接口 get_shapes / set_color_weights 无变化，BlockPlacementController 无需修改

## Validation Criteria

1. **概率测试**：固定 seed，调用 get_shapes(300)，验证 BLUE 与 RED 出现次数在 [0.4, 0.6] 区间（统计验证权重 0.5）
2. **权重变更测试**：set_color_weights({BLUE: 1.0}) 后调用 get_shapes(100)，验证所有形状颜色均为 BLUE
3. **GOLD 引入测试**：set_color_weights({BLUE: 0.33, RED: 0.33, GOLD: 0.34}) 后调用 get_shapes(300)，三色出现率均在合理区间
4. **形状副本测试**：修改 get_shapes 返回的 ShapeData.cells，验证 SHAPE_POOL 内部数组未被修改

## Related Decisions

- [ADR-0001](adr-0001-boardstate-as-resource.md) — CellState.CellColor 枚举定义在 CellState 类内，ShapeData 通过 `CellState.CellColor` 引用
- [ADR-0002](adr-0002-signal-orchestration.md) — GameScene._initialize_systems() 中 shape_library.set_color_weights(level_cfg.color_weights) 的调用时序
- [ADR-0005](adr-0005-non-blocking-animation.md) — BlockPlacementController._post_clearing() 调用 shape_library.get_shapes(CANDIDATE_SLOT_COUNT)
- design/gdd/block-placement-elimination.md — R2.4（刷新触发）、R2.5（颜色分配规则与权重接口约束）
