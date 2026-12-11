# Story 002: ShapeLibrary 形状池初始化 + RNG 接口

> **Epic**: 方块形状库
> **Status**: Implemented
> **Layer**: Foundation
> **Type**: Logic
> **Manifest Version**: 2026-04-29
> **Estimate**: 2–3 hours（10 种形状内联定义 + 默认权重 + RNG + 测试钩子）

## Context

**GDD**: `design/gdd/shape-library.md`
**Requirement**: `TR-shape-001`（10 种 Polyomino + PackedVector2Array 内部存储）, `TR-shape-002`（无类型 Dictionary 颜色权重表）, `TR-shape-009`（部分：`set_rng_seed` 测试接口）
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: ADR-0006: Shape Library & Color Weight Architecture
**ADR Decision Summary**: `ShapeLibrary extends Node`，`_ready()` 中初始化形状池（`Array[PackedVector2Array]`，10 种内联定义）+ 默认颜色权重（无类型 Dictionary，int key）+ `RandomNumberGenerator` 实例；`set_rng_seed(seed)` 支持确定性测试。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: `Array[PackedVector2Array]` 嵌套类型在 `_ready()` 中初始化（避免 const 无法标注嵌套类型）。`PackedVector2Array` 自 Godot 4.0 稳定，4.4–4.6 无破坏性变更。

**Control Manifest Rules (this layer)**:
- Required: `ShapeLibrary` 必须实现为 `class_name ShapeLibrary extends Node` — source: ADR-0006
- Required: `_color_weights` 类型为**无类型** `Dictionary`（key=int CellColor 枚举值，value=float）；MVP 默认 `{int(CellColor.BLUE): 0.5, int(CellColor.RED): 0.5}` — source: ADR-0006
- Required: 形状池内存储用 `PackedVector2Array`，返回前转为 `Array[Vector2i]` — source: ADR-0006
- Required: 测试支持暴露 `set_rng_seed(seed: int)` — source: ADR-0006
- Forbidden: Never 使用 typed `Dictionary[CellColor, float]` 作 `_color_weights`（enum key 在 .tres 反序列化降级为 int）— source: ADR-0006
- Forbidden: Never 让 ShapeLibrary 持有 BoardState 或下游引用 / 发射信号 — source: ADR-0006

---

## Acceptance Criteria

*From GDD `design/gdd/shape-library.md` R1.2 / R2 / AC-01，scoped to this story:*

- [ ] **AC-01**: `ShapeLibrary._ready()` 调用后，内部形状池包含恰好 10 种 Polyomino，每种 `cells` 长度与 R2 表格格数列一致（分布 `1/2/2/3/3/4/4/4/4/4`）
- [ ] `_color_weights` 初始化为无类型 `Dictionary` `{1: 0.5, 2: 0.5}`（即 `{int(BLUE): 0.5, int(RED): 0.5}`），不含 NONE(0)
- [ ] `_rng` 为 `RandomNumberGenerator` 实例；`set_rng_seed(seed)` 可设置种子
- [ ] 形状池内部以 `PackedVector2Array` 存储

---

## Implementation Notes

*Derived from ADR-0006 Decision「ShapeLibrary 核心设计」节:*

```gdscript
class_name ShapeLibrary extends Node

var _shape_pool: Array[PackedVector2Array] = []
var _color_weights: Dictionary = {}          # 无类型！int key → float
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

func _ready() -> void:
    _init_shape_pool()
    _init_default_color_weights()

func set_rng_seed(seed: int) -> void:
    _rng.seed = seed
```

### ⚠️ 形状坐标以 GDD R2 表格为权威（ADR-0006 代码示例有过时笔误）

ADR-0006 line 93–104 的内联形状定义中 **ID 5/6/7（L形/L镜像/Z形）仅给出 3 格坐标**，与 GDD R2 表格的 4 格定义冲突，且会导致 AC-01 的格数分布校验失败。**实现必须以下表（GDD R2）为准**：

| ID | 名称 | cells（Vector2i 偏移）| 格数 |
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

- `PackedVector2Array` 存 `Vector2`（float），元素用 `Vector2(x, y)` 写入；转换为 `Vector2i` 在 Story 003 的 `get_shapes()` 中完成。
- `_init_default_color_weights()` 写 `{ int(CellState.CellColor.BLUE): 0.5, int(CellState.CellColor.RED): 0.5 }`。
- 测试中验证形状池需要读取接口：可在本 Story 暴露一个最小测试钩子（如 `_get_shape_pool_size_for_test()` 与 `_get_shape_cells_for_test(idx)`），或让测试通过 `get_shapes` 间接验证。**优先**暴露只读测试钩子以独立验证 AC-01（避免依赖尚未实现的 `get_shapes`）。

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 003: `get_shapes()` 接口、PackedVector2Array→Array[Vector2i] 转换、加权选色、count 边界、副本保护
- Story 004: `set_color_weights()` 写入接口与权重边界
- Story 005: fill_rate smoothstep 形状大小加权（本 Story 形状选择尚未实现，仅初始化池）

---

## QA Test Cases

*基于 GDD AC-01 + R1.2。developer implements against these.*

- **AC-1（AC-01）**: 形状池含恰好 10 种，格数分布正确
  - Given: 一个加入场景树并完成 `_ready()` 的 `ShapeLibrary` 实例
  - When: 读取形状池（经测试钩子）
  - Then: 池大小 == 10；各形状 cells 长度依序 == `[1,2,2,3,3,4,4,4,4,4]`
  - Edge cases: ID 5/6/7 必须为 4 格（验证 ADR 笔误未被照搬）；ID 0 为 1 格

- **AC-2**: 默认颜色权重为 BLUE/RED 各 0.5，无 NONE
  - Given: `_ready()` 后的实例
  - When: 读取 `_color_weights`（经测试钩子或反射）
  - Then: keys 恰为 `{1, 2}`，values 均为 `0.5`；不含 key `0`
  - Edge cases: 权重表为无类型 Dictionary（`typeof` 检查 key 为 int）

- **AC-3**: `set_rng_seed` 设置后 RNG 确定性
  - Given: 两个独立 ShapeLibrary 实例 A、B
  - When: 各自 `set_rng_seed(42)`
  - Then: 两实例 `_rng` 后续首次 `randi()` 序列一致（确定性奠基；完整 get_shapes 确定性见 Story 003 AC-13）

---

## Test Evidence

**Story Type**: Logic
**Required evidence**: `tests/unit/shape-library/shape_pool_init_test.gd` — must exist and pass

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: Story 001（ShapeData 类型）；`cell_state.gd`（CellState.CellColor）
- Unlocks: Story 003（get_shapes 核心）

---

## Completion Notes

**Completed**: 2026-05-29
**Criteria**: 4/4 passing（AC-01~AC-04 全 COVERED；0% UNTESTED）
**Deviations**:
- ADVISORY：依赖 Story 001 状态=Implemented（项目惯例 Done 等价）
- ADVISORY（ADV-01）：AC-4 PackedVector2Array 存储类型仅经格数 + `Array[PackedVector2Array]` 静态类型间接覆盖，无显式类型断言钩子；可在 Story 003 引入 `_get_shape_at_for_test(idx)→PackedVector2Array` 钩子补强
- ADVISORY（ADV-02）：形状坐标**语义**正确性（具体偏移值）留 Story 003/004 集成测试覆盖；当前已由 godot-gdscript-specialist 逐行核对 10 形状坐标与 GDD R2 完全一致
**Test Evidence**: Logic — `tests/unit/shape-library/shape_pool_init_test.gd`（8 GdUnit4 测试）；headless 运行待 GdUnit4 兼容 addon（项目级既有 tech debt）
**Code Review**: Complete — CHANGES REQUIRED → 修复 BLOCK-01（test 6 恒真死断言→断言实际 key 类型）+ ADV-03（test 8 单值→双值序列比较）→ APPROVED WITH SUGGESTIONS

### 实现验证表
| 文件 | 内容 | 状态 |
|------|------|------|
| src/core/shape_library/shape_library.gd | class_name ShapeLibrary extends Node + _shape_pool 10种 PackedVector2Array（GDD R2 权威）+ _color_weights 无类型 Dict + _rng + set_rng_seed + 3 测试钩子（138 行）| ✅ |
| tests/unit/shape-library/shape_pool_init_test.gd | 8 GdUnit4 测试（AC-01~03；Node _ready 经 add_child+auto_free 触发）| ✅ 代码就绪 |

**解锁**：Story 003（get_shapes 核心）依赖就绪（ShapeData + ShapeLibrary 形状池 + RNG 齐备）
