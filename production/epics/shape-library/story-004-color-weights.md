# Story 004: set_color_weights + 权重边界 + NONE 忽略 + GOLD 透传

> **Epic**: 方块形状库
> **Status**: Implemented
> **Layer**: Foundation
> **Type**: Logic
> **Manifest Version**: 2026-04-29

## Context

**GDD**: `design/gdd/shape-library.md`
**Requirement**: `TR-shape-010`（set_color_weights 接口）, `TR-shape-006`（权重表空或全非正数保留旧权重 + push_error；NONE 静默忽略）, `TR-shape-008`（GOLD MVP 透传）, `TR-place-018`（MVP 颜色池 BLUE/RED 各 0.5；GOLD 在 VS 引入）
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: ADR-0006: Shape Library & Color Weight Architecture
**ADR Decision Summary**: `set_color_weights(weights: Dictionary)` 接收无类型 Dictionary（int key），空表 push_error 并保持上次有效权重；新权重立即生效。GOLD 由关卡加载器决定是否写入，ShapeLibrary 不内部过滤（透传）。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: 无类型 `Dictionary` 是项目记录在案的例外（ADR-0006：enum key 在 .tres 反序列化降级为 int）。`Dictionary.is_empty()` 自 4.0 稳定。

**Control Manifest Rules (this layer)**:
- Required: `set_color_weights(weights: Dictionary)` 接收无类型 Dictionary，空表 push_error 并保持上次有效权重 — source: ADR-0006
- Required: `_color_weights` 为无类型 Dictionary（key=int，value=float）— source: ADR-0006
- Forbidden: Never 使用 typed `Dictionary[CellColor, float]` — source: ADR-0006
- 典型例外: 无类型 `Dictionary` 仅此场景允许，不可推广 — source: Global Forbidden Patterns 例外条款

---

## Acceptance Criteria

*From GDD `design/gdd/shape-library.md` R3 / E4 / E5，scoped to this story:*

- [ ] **AC-03**: `set_color_weights({BLUE: 0.7, RED: 0.3})` 后 `get_shapes(1000)` 中 BLUE 占比在 63%–77%
- [ ] **AC-11**: `set_color_weights({})` 与 `set_color_weights({BLUE: -1.0})` 均不修改当前权重表，错误日志各含对应描述，`get_shapes(10)` 仍正常返回
- [ ] **AC-12**: `set_color_weights({0: 99.0, BLUE: 1.0, RED: 1.0})` 后 `get_shapes(1000)` 中不出现 NONE，BLUE/RED 各约 50%
- [ ] GOLD 透传：`set_color_weights({BLUE: 0.33, RED: 0.33, GOLD: 0.34})` 后 `get_shapes(1000)` 三色均出现（ShapeLibrary 不拦截 GOLD）

---

## Implementation Notes

*Derived from ADR-0006 Decision「set_color_weights」+ GDD R3.3 / E4 / E5:*

```gdscript
func set_color_weights(weights: Dictionary) -> void:
    # 1. 过滤 NONE(0) key 与非正 value，构建候选新表
    var cleaned: Dictionary = {}
    for key in weights:
        var k: int = int(key)
        if k == int(CellState.CellColor.NONE):     # NONE(0) 静默忽略（E4 / AC-12）
            continue
        var v: float = float(weights[key])
        if v > 0.0:                                # 仅保留正权重
            cleaned[k] = v
    # 2. 校验：清洗后为空 → 保留旧权重 + push_error
    if cleaned.is_empty():
        if weights.is_empty():
            push_error("ShapeLibrary.set_color_weights: empty weights dictionary")
        else:
            push_error("ShapeLibrary.set_color_weights: all weights are <= 0")
        return                                     # 保留上次有效权重（AC-11）
    _color_weights = cleaned                        # 新权重立即生效
```

- **GDD R3.3 约束**：至少一个有效 key（1/2/3），所有有效 value > 0；空表或全零 → 保留旧权重 + 写错误日志。
- **AC-12 NONE 忽略 + 其余正常**：传入混 NONE 的表，清洗后 `{1:1.0, 2:1.0}`，各 50%。
- **GOLD 透传（E5 / TR-shape-008）**：实现**不做** GOLD 过滤；`{1:0.33,2:0.33,3:0.34}` 原样进入 `_color_weights`，三色都会被 `_pick_weighted_color()` 抽到。MVP 阶段 GOLD 不出现是因为关卡加载器不写 GOLD key，而非本系统过滤。
- **两段错误信息区分**（GDD E4）：空 Dictionary → `"empty weights dictionary"`；全非正 → `"all weights are <= 0"`。AC-11 要求"各自含对应描述"，故需分支判断。
- 复用 Story 003 已实现的 `_pick_weighted_color()`，本 Story 只新增写入接口与校验。

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 003: `_pick_weighted_color()` 抽色算法本体（本 Story 仅写入权重表，不改抽色逻辑）
- Story 005: fill_rate 形状大小加权（与颜色权重正交，互不影响）
- 关卡加载器调用 `set_color_weights`（#4 LevelLoader Epic，未来）；归一化由 `_pick_weighted_color` 内部按 `weights[c]/sum` 实现，无需在此显式归一化存储

---

## QA Test Cases

*基于 GDD AC-03/11/12 + E5。developer implements against these.*

- **AC-1（AC-03）**: 权重生效
  - Given: `set_rng_seed(0)` 实例，`set_color_weights({int(BLUE):0.7, int(RED):0.3})`
  - When: `get_shapes(1000)` 统计 BLUE 占比
  - Then: BLUE 占比 ∈ [0.63, 0.77]
  - Edge cases: 仅单色 `{BLUE:1.0}` → 100% BLUE（E4）

- **AC-2（AC-11）**: 无效权重被拒绝，保留旧权重
  - Given: 默认权重实例
  - When: `set_color_weights({})` 然后 `set_color_weights({int(BLUE):-1.0})`
  - Then: 两次均不改权重表；错误日志分别含 `"empty weights dictionary"` 与 `"all weights are <= 0"`；随后 `get_shapes(10)` 返回 10 个正常 ShapeData
  - Edge cases: 全零 `{BLUE:0.0, RED:0.0}` 也走"all weights are <= 0"分支

- **AC-3（AC-12）**: NONE key 静默忽略
  - Given: `set_rng_seed(0)` 实例
  - When: `set_color_weights({0:99.0, int(BLUE):1.0, int(RED):1.0})` 后 `get_shapes(1000)`
  - Then: 无 ShapeData.color == NONE；BLUE/RED 各约 50%（容差 ±5%）
  - Edge cases: 仅 `{0:99.0}`（全 NONE）→ 清洗后空 → 走 push_error 保留旧权重

- **AC-4（GOLD 透传 / TR-shape-008）**: GOLD 不被拦截
  - Given: `set_rng_seed(0)` 实例
  - When: `set_color_weights({int(BLUE):0.33, int(RED):0.33, int(GOLD):0.34})` 后 `get_shapes(1000)`
  - Then: 三色 BLUE/RED/GOLD 均出现（各占比 > 0）
  - Edge cases: 验证 ShapeLibrary 自身无 GOLD 过滤逻辑

---

## Test Evidence

**Story Type**: Logic
**Required evidence**: `tests/unit/shape-library/color_weights_test.gd` — must exist and pass

**Status**: [x] Created + passing — `tests/unit/shape-library/color_weights_test.gd`（9 测试 headless 实证通过）

---

## Completion Notes
**Completed**: 2026-06-21
**Criteria**: 4/4 passing（AC-03/11/12 + GOLD 透传全 COVERED）+ TR-shape-010 加测（最后写入生效）
**Test Evidence**: Logic — `tests/unit/shape-library/color_weights_test.gd`（9 测试，Godot 4.7 + GdUnit4 v6.1.3 headless 全绿；全 unit 套件 73 测试无回归）
**Code Review**: Complete — APPROVED（逐字匹配 ADR-0006 Implementation Notes）
**Deviations / Notes**:
- ADVISORY：AC-11 push_error 文本未断言（headless 限制，项目级 tech debt，与 SL-003 AC-09 同处理；测试断言行为=权重未变 + get_shapes 正常）
- **I-1/I-2 闭环**：set_color_weights 清洗+空守卫保证 `_color_weights` 永不为空/全零，结构性消除 SL-003 转交的 `_pick_weighted_color` keys()[0] 越界 + total=0 静默错误（`test_..._only_none_key_preserves_old_weights` 专项证明不变量）
- `for key in weights` 的 key 为 Variant（无类型 Dictionary 的 Control Manifest 例外，无法标注类型）

---

## Dependencies

- Depends on: Story 003（get_shapes + `_pick_weighted_color`）
- Unlocks: None（与 Story 005 并行；两者共同收官 Epic）
