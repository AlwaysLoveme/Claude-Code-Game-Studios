# Story 003: get_shapes 核心 + 加权选色 + count 边界 + 副本保护

> **Epic**: 方块形状库
> **Status**: Implemented
> **Layer**: Foundation
> **Type**: Logic
> **Manifest Version**: 2026-04-29
> **Estimate**: 3–4 hours（get_shapes 核心 + 加权选色 + count 边界 + 副本保护逻辑 + 5 测试）

## Context

**GDD**: `design/gdd/shape-library.md`
**Requirement**: `TR-shape-003`（部分：count<0 返回 [] + push_error）, `TR-shape-006`（颜色独立加权抽取）, `TR-shape-007`（返回值副本保护）, `TR-shape-009`（RNG 确定性）
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: ADR-0006: Shape Library & Color Weight Architecture
**ADR Decision Summary**: `get_shapes(count, fill_rate=0.0) → Array[ShapeData]`：count<0 返 `[]`+push_error，空池返 `[]`+push_error；逐个抽形状（本 Story 用均匀随机）→ 转 `Array[Vector2i]`（副本）→ 独立加权抽色 `_pick_weighted_color()` → 组装 `ShapeData.new(cells, color)`。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: `PackedVector2Array.duplicate()` 返回独立副本（ADR Verification Required）。`%d` / `%f` 格式化用于 push_error。`RandomNumberGenerator.randf()` / `randi_range()` 自 4.0 稳定。

**Control Manifest Rules (this layer)**:
- Required: `get_shapes(count: int, fill_rate: float = 0.0) -> Array[ShapeData]` 公开接口（count<0 返 [] + push_error）— source: ADR-0006
- Required: 形状池内 `PackedVector2Array`，**返回前转为 `Array[Vector2i]`** — source: ADR-0006
- Required: 加权随机选色浮点兜底返回迭代到的最后一个 key（`last_color`），不依赖 `keys().back()` — source: ADR-0006
- Required（测试纪律）: 测试必须确定性，ShapeLibrary 必须 `set_rng_seed` — source: ADR-0006
- Forbidden: Never 让 ShapeLibrary 发射信号 / 持有下游引用 — source: ADR-0006

---

## Acceptance Criteria

*From GDD `design/gdd/shape-library.md`，scoped to this story:*

- [ ] **AC-02**: 未调用 `set_color_weights()` 时，`get_shapes(1000)` 返回 1000 个 ShapeData 中 BLUE 占比在 45%–55%（RNG seed 固定为 0 时确定性验证）
- [ ] **AC-07**: `get_shapes(3)` 恰返回 3 个元素；`get_shapes(1)` 返回 1 个；`get_shapes(0)` 返回 `[]`
- [ ] **AC-08**: 取 `result = get_shapes(1)`，修改 `result[0].cells.append(Vector2i(99,99))`，再次 `get_shapes(1)`，新形状 cells 长度与 R2 定义一致（池未被污染）
- [ ] **AC-09**: `get_shapes(-1)` 返回 `[]`，错误日志含 `"count must be >= 0"`
- [ ] **AC-13**: 固定 `rng.seed=42` 连续两次 `get_shapes(3)` 结果不同（状态推进）；两独立实例均 `set_rng_seed(42)` 后各自首次 `get_shapes(3)` 结果相同

---

## Implementation Notes

*Derived from ADR-0006 Decision「get_shapes」+「_pick_weighted_color」节:*

```gdscript
func get_shapes(count: int, fill_rate: float = 0.0) -> Array[ShapeData]:
    if count < 0:
        push_error("ShapeLibrary.get_shapes: count must be >= 0, got %d" % count)
        return []
    if _shape_pool.is_empty():
        push_error("ShapeLibrary.get_shapes: 形状池为空")
        return []
    # fill_rate 钳制与 smoothstep 加权由 Story 005 引入；本 Story 用均匀随机选形状
    var result: Array[ShapeData] = []
    for i in count:
        var raw_cells: PackedVector2Array = _pick_random_shape()  # 均匀随机（Story 005 替换为加权）
        var cells: Array[Vector2i] = []
        for v in raw_cells:
            cells.append(Vector2i(int(v.x), int(v.y)))            # 新建数组 → 副本保护
        var color: CellState.CellColor = _pick_weighted_color()
        result.append(ShapeData.new(cells, color))
    return result

func _pick_random_shape() -> PackedVector2Array:
    var idx: int = _rng.randi_range(0, _shape_pool.size() - 1)
    return _shape_pool[idx].duplicate()

func _pick_weighted_color() -> CellState.CellColor:
    var total: float = 0.0
    for w in _color_weights.values():
        total += w
    var roll: float = _rng.randf() * total
    var cumulative: float = 0.0
    var last_color: int = _color_weights.keys()[0]   # 浮点兜底：明确取第一个 key
    for color_key in _color_weights:
        last_color = color_key
        cumulative += _color_weights[color_key]
        if roll <= cumulative:
            return color_key as CellState.CellColor
    return last_color as CellState.CellColor          # 浮点误差兜底
```

- **副本保护关键点**：`cells` 是逐次循环新建的 `Array[Vector2i]`，且 `_pick_random_shape()` 内部 `.duplicate()` 了 PackedVector2Array；调用方修改返回的 `cells` 不影响 `_shape_pool`（AC-08）。
- **count = 0**：循环不执行，返回空数组 `[]`（GDD E1.1，合法无操作，不报错）。
- **本 Story 形状选择用均匀随机**（`_pick_random_shape`）；fill_rate 参数接收但暂不影响分布（Story 005 引入 smoothstep 加权 `_pick_random_shape_weighted`）。AC-02/07/08/09/13 不依赖形状大小分布。
- **AC-02 确定性**：测试中 `set_rng_seed(0)`，统计 1000 次 BLUE 占比；50/50 默认权重下应落入 45%–55%。

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 004: `set_color_weights()` 写入 + 权重边界 + NONE 忽略（本 Story 仅消费默认 `_color_weights`）
- Story 005: fill_rate smoothstep 形状大小加权 + fill_rate 越界钳制（本 Story 形状选择为均匀随机）

---

## QA Test Cases

*基于 GDD AC-02/07/08/09/13。developer implements against these.*

- **AC-1（AC-07）**: 返回数量正确
  - Given: `set_rng_seed(0)` 的实例
  - When: `get_shapes(3)` / `get_shapes(1)` / `get_shapes(0)`
  - Then: 分别返回 size==3 / size==1 / size==0（`[]`）
  - Edge cases: `get_shapes(5)` 返回 5（无截断，E1.3）

- **AC-2（AC-09）**: count<0 错误处理
  - Given: 任意实例
  - When: `get_shapes(-1)`
  - Then: 返回 `[]`；错误日志含 `"count must be >= 0"`
  - Edge cases: GdUnit4 中 push_error 捕获方式延续 board-state 项目级处理（项目级 tech debt：headless push_error 捕获）

- **AC-3（AC-08）**: 副本保护
  - Given: `var r := get_shapes(1)`，记录某形状定义的格数
  - When: `r[0].cells.append(Vector2i(99,99))` 后再 `get_shapes(1)`（同 seed 复现同形状）
  - Then: 新返回形状 cells 长度等于 R2 定义（未含 (99,99)）
  - Edge cases: 多次修改返回值不累积污染

- **AC-4（AC-02）**: 默认权重 BLUE 占比 45%–55%
  - Given: `set_rng_seed(0)` 的实例（默认权重 BLUE/RED 各 0.5）
  - When: `get_shapes(1000)`，统计 `color == BLUE` 数量
  - Then: BLUE 占比 ∈ [0.45, 0.55]
  - Edge cases: 同时验证仅出现 BLUE/RED（无 NONE/GOLD）

- **AC-5（AC-13）**: RNG 确定性
  - Given: 实例 A `set_rng_seed(42)`；实例 B `set_rng_seed(42)`
  - When: A 连续两次 `get_shapes(3)`；B 首次 `get_shapes(3)`
  - Then: A 的两次结果**不同**（cells+color 序列不全等）；A 首次结果 == B 首次结果
  - Edge cases: 结果比较需同时比对 cells 与 color

---

## Test Evidence

**Story Type**: Logic
**Required evidence**: `tests/unit/shape-library/get_shapes_test.gd` — must exist and pass

**Status**: [x] Created + passing — `tests/unit/shape-library/get_shapes_test.gd`（9 测试 headless 实证通过）

---

## Completion Notes
**Completed**: 2026-06-21
**Criteria**: 5/5 passing（AC-02/07/08/09/13 全 COVERED，0 UNTESTED）
**Test Evidence**: Logic — `tests/unit/shape-library/get_shapes_test.gd`（9 测试，Godot 4.7 + GdUnit4 v6.1.3 headless 全绿）
**Code Review**: Complete — APPROVED WITH SUGGESTIONS（godot-gdscript-specialist + qa-tester）
**Deviations / Notes**:
- ADVISORY：AC-09 push_error 文本未断言（headless push_error 无法被 GdUnit4 拦截，项目级 tech debt，与 board-state 同处理）
- 顺手修 O-1：`get_shapes` 循环变量补类型注解（`for i: int` / `for v: Vector2`），无回归
- **转交 Story 004**：`_pick_weighted_color()` 空 `_color_weights` 时 `keys()[0]` 越界（I-1）+ 全零权重 total=0 静默返回首 key（I-2）—— set_color_weights 须保证非空并测空表/全零边界
- **转交 Story 005**：fill_rate 当前被忽略；Story 005 引入加权后必须含 fill_rate=0.0 均匀随机回归测试

---

## Dependencies

- Depends on: Story 002（形状池 + 默认权重 + RNG）；Story 001（ShapeData）
- Unlocks: Story 004（set_color_weights）、Story 005（fill_rate 加权）— 两者均扩展本 Story 的 get_shapes，可并行
