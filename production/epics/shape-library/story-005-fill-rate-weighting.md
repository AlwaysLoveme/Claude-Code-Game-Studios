# Story 005: fill_rate 形状大小 smoothstep 加权 + fill_rate 边界

> **Epic**: 方块形状库
> **Status**: Implemented
> **Layer**: Foundation
> **Type**: Logic
> **Manifest Version**: 2026-04-29

## Context

**GDD**: `design/gdd/shape-library.md`
**Requirement**: `TR-shape-003`（部分：fill_rate ∈ [0,1] 越界钳制 + push_error）, `TR-shape-004`（形状大小 smoothstep 权重公式）, `TR-shape-005`（fill_rate=0.0 时大形状 66.7%）
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: ADR-0006: Shape Library & Color Weight Architecture
**ADR Decision Summary**: `_pick_random_shape_weighted(fill_rate)` 用 smoothstep 公式 `s(f)=f²(3-2f)` 驱动 large/medium/small 三桶权重；`get_shapes` 中 fill_rate 钳制到 [0.0, 1.0]，越界 push_error。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: `clamp()` / `is_nan()` 自 4.0 稳定。浮点权重投掷用 `_rng.randf() * W_total`。

**Control Manifest Rules (this layer)**:
- Required: `get_shapes` 中 fill_rate 钳制 [0.0, 1.0] + push_error — source: ADR-0006
- Required: 形状大小权重**必须使用 smoothstep 公式** `s(f)=f²(3-2f)`；`w_large=1.0+3.0(1-s)`；`w_medium=1.0+2.0·s(4f(1-f))`；`w_small=1.0+3.0s` — source: ADR-0006 + #2 GDD F1
- Required（测试纪律）: 测试确定性，必须 `set_rng_seed` — source: ADR-0006

---

## Acceptance Criteria

*From GDD `design/gdd/shape-library.md` F1 / E2，scoped to this story:*

- [ ] **AC-04**: `get_shapes(1000, 0.0)` 中 4 格形状（ID 5–9）占比在 60%–73%（理论 66.7%，容差 ±7%）
- [ ] **AC-05**: `get_shapes(1000, 1.0)` 中 1 格形状（ID 0）占比在 60%–73%（理论 66.7%）
- [ ] **AC-06**: `get_shapes(1000, 0.5)` 中 2–3 格形状（ID 1–4）占比高于 `get_shapes(1000, 0.0)` 和 `get_shapes(1000, 1.0)` 中同类占比
- [ ] **AC-10**: `get_shapes(1, -0.5)` 与 `get_shapes(1, 1.5)` 均正常返回 1 个 ShapeData（不崩溃），错误日志含 `"out of range"`

---

## Implementation Notes

*Derived from ADR-0006 Decision「_pick_random_shape_weighted」+ GDD F1:*

### fill_rate 钳制（接入 Story 003 的 get_shapes）

```gdscript
# get_shapes 内，count/空池校验之后：
var f: float = clamp(fill_rate, 0.0, 1.0)
if is_nan(fill_rate):                     # GDD E2.4：NaN 钳制到 0.0
    f = 0.0
    push_error("ShapeLibrary.get_shapes: fill_rate is NaN, clamped to 0.0")
elif f != fill_rate:                      # GDD E2.1 / E2.2：越界钳制
    push_error("ShapeLibrary.get_shapes: fill_rate=%f out of range [0.0, 1.0], clamped to %f" % [fill_rate, f])
# 形状选择改用加权版本：
var raw_cells: PackedVector2Array = _pick_random_shape_weighted(f)   # 替换 Story 003 的 _pick_random_shape
```

### smoothstep 加权 + 分桶（GDD F1）

```gdscript
func _pick_random_shape_weighted(fill_rate: float) -> PackedVector2Array:
    var s: float = fill_rate * fill_rate * (3.0 - 2.0 * fill_rate)
    var mid_arg: float = 4.0 * fill_rate * (1.0 - fill_rate)
    var s_mid: float = mid_arg * mid_arg * (3.0 - 2.0 * mid_arg)
    var w_large: float  = 1.0 + 3.0 * (1.0 - s)
    var w_medium: float = 1.0 + 2.0 * s_mid
    var w_small: float  = 1.0 + 3.0 * s
    var w_total: float = w_large + w_medium + w_small
    var roll: float = _rng.randf() * w_total
    var idx: int
    if roll < w_large:                       # 大桶：ID 5–9 均匀
        idx = _rng.randi_range(5, 9)
    elif roll < w_large + w_medium:          # 中桶：ID 1–4 均匀
        idx = _rng.randi_range(1, 4)
    else:                                     # 小桶：ID 0（唯一）
        idx = 0
    return _shape_pool[idx].duplicate()
```

### ⚠️ 分桶以 GDD F1 R4.2 为权威（ADR-0006 注释有笔误）

ADR-0006 line 172 注释写 `large={4,5格}, medium={3格}, small={1,2格}`，**与 GDD 矛盾**。**实现必须按 GDD F1 R4.2 分桶**，AC-04/05/06 也基于此：

| 桶 | 形状 ID | 格数 |
|----|---------|------|
| 小（small）| ID 0 | 1 格 |
| 中（medium）| ID 1–4 | 2–3 格 |
| 大（large）| ID 5–9 | 4 格 |

- **验证数值表（GDD F1）**：f=0.0 → P_large 66.7%；f=1.0 → P_small 66.7%；中段（f=0.4/0.6）P_medium 峰值约 37.4%。
- **AC-06 中段验证**：medium 占比在 f=0.5 时高于 f=0.0 和 f=1.0 的 medium 占比（smoothstep 关于 f=0.5 对称，端点 medium 权重最低）。
- **f=0.0 退化（GDD E2.3 / TR-shape-005）**：默认值 0.0 → 大形状 66.7%，有意设计（鼓励开局快速铺满），不报错。

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 003: get_shapes 骨架、count 边界、副本保护、加权选色（本 Story 仅替换形状选择策略 + 加 fill_rate 钳制）
- Story 004: 颜色权重写入（与形状大小加权正交）
- 调用方计算 fill_rate（`board.get_occupied_count()/(w*h)`）由 #6/#7 消费方负责，ShapeLibrary 只接收数值

---

## QA Test Cases

*基于 GDD AC-04/05/06/10 + F1。developer implements against these.*

- **AC-1（AC-04）**: fill_rate=0.0 大形状主导
  - Given: `set_rng_seed(0)` 实例
  - When: `get_shapes(1000, 0.0)`，统计 ID 5–9（4 格）占比
  - Then: 占比 ∈ [0.60, 0.73]
  - Edge cases: 省略 fill_rate 参数（默认 0.0）应得同分布

- **AC-2（AC-05）**: fill_rate=1.0 小形状主导
  - Given: `set_rng_seed(0)` 实例
  - When: `get_shapes(1000, 1.0)`，统计 ID 0（1 格）占比
  - Then: 占比 ∈ [0.60, 0.73]

- **AC-3（AC-06）**: 中段中等形状提升
  - Given: `set_rng_seed(0)` 实例
  - When: 分别 `get_shapes(1000, 0.0)` / `get_shapes(1000, 0.5)` / `get_shapes(1000, 1.0)`，统计各自 ID 1–4（2–3 格）占比
  - Then: f=0.5 的 medium 占比 > f=0.0 的 medium 占比，且 > f=1.0 的 medium 占比
  - Edge cases: 三次调用须各自 reset seed 或在同一推进序列下记录，保证可复现

- **AC-4（AC-10）**: fill_rate 越界钳制
  - Given: 任意实例
  - When: `get_shapes(1, -0.5)` 与 `get_shapes(1, 1.5)`
  - Then: 各返回 1 个 ShapeData（不崩溃）；错误日志含 `"out of range"`
  - Edge cases: `get_shapes(1, NAN)` 钳制到 0.0 + push_error（GDD E2.4，含 `"NaN"`）

---

## Test Evidence

**Story Type**: Logic
**Required evidence**: `tests/unit/shape-library/fill_rate_weighting_test.gd` — must exist and pass

**Status**: [x] Created + passing — `tests/unit/shape-library/fill_rate_weighting_test.gd`（7 测试 headless 实证通过）

---

## Completion Notes
**Completed**: 2026-06-21
**Criteria**: 4/4 passing（AC-04/05/06/10 全 COVERED）
**Test Evidence**: Logic — `tests/unit/shape-library/fill_rate_weighting_test.gd`（7 测试，Godot 4.7 + GdUnit4 v6.1.3 headless 全绿）
**Code Review**: Complete — APPROVED（smoothstep 公式逐字匹配 TR-shape-004；分桶按 GDD F1 权威）
**集成验证**：get_shapes 改用加权选形状改变了 RNG 消费序列，但 SL-003 get_shapes_test 9 测试**未回归**（全 shape-library 38 + 全 unit 80 测试全绿）；AC-02 颜色比例与 AC-13 确定性对序列变化稳健
**数学验证**：f=0.0→大桶 66.7% / f=1.0→小桶 66.7% / f=0.5→中桶 37.5%（端点 16.7%）
**Deviations / Notes**:
- ADVISORY：AC-10 push_error 文本（"out of range" / "NaN"）未断言（headless 限制，项目级 tech debt；测试断言行为=返回正常不崩溃）
- 分桶以 GDD F1 R4.2 为权威（ID0=小/ID1-4=中/ID5-9=大），纠正 ADR-0006 line172 注释笔误（建议后续 minor 修订 ADR）

**⚠️ 2026-06-21 实现期设计修订（playtest 反馈驱动）**：原 SL-005 的 fill_rate 单驱动 3 桶 smoothstep 已被**难度调制版**取代（设计 brainstorm + `docs/superpowers/specs/2026-06-21-shape-generation-difficulty-design.md`）：
- 改为 `ease = level_safety × smoothstep(fill_rate)` 双驱动 4 类 lerp（AGGRESSIVE/SAFE 档），新增 `set_size_profile(level_safety)` 接口。
- 早期关卡（level_safety=0，默认）大块主导 78%、小块稀有（前期爽感 + 死亡张力）；后期关卡满盘渐入小块救济（逆转空间）。
- `_pick_random_shape_weighted` 重写；`fill_rate_weighting_test.gd` 由 AC-04/05/06/10 重写为 AC-A1~A7（9 测试 headless 全绿，全 unit 82 测试无回归）。
- GDD F1 / ADR-0006 (rev c) / tr-registry TR-shape-004/005 已同步修订。
- **后续待办**：建议对修订后的 shape-library GDD 跑 `/design-review` 正式验证；待 candidate-area(#7)/level-config(#4) 实现后接入 set_size_profile 调用点。

---

## Dependencies

- Depends on: Story 003（get_shapes 骨架 + 均匀 `_pick_random_shape`，本 Story 替换为加权版）
- Unlocks: None（与 Story 004 并行；两者共同收官 Epic — 全 13 AC + 11 TR 覆盖完成）
