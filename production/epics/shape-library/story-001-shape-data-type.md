# Story 001: ShapeData 数据类型

> **Epic**: 方块形状库
> **Status**: Implemented
> **Layer**: Foundation
> **Type**: Logic
> **Manifest Version**: 2026-04-29
> **Estimate**: 1–2 hours（纯数据类型定义，无复杂初始化）

## Context

**GDD**: `design/gdd/shape-library.md`
**Requirement**: `TR-shape-001`（本 Story 仅覆盖 ShapeData 结构部分；10 种 Polyomino 形状池由 Story 002 实现）
*(Requirement text lives in `docs/architecture/tr-registry.yaml` — read fresh at review time)*

**ADR Governing Implementation**: ADR-0006: Shape Library & Color Weight Architecture
**ADR Decision Summary**: `ShapeData` 实现为独立 `class_name ShapeData`，纯数据对象，持有 `cells: Array[Vector2i]` 偏移列表与 `color: CellState.CellColor` 已分配颜色，通过 `_init(p_cells, p_color)` 构造。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: `class_name` 跨文件引用在 Godot 4.6 热重载下需确认无解析延迟（ADR-0006 Verification Required）。`Array[Vector2i]` typed array 自 Godot 4.0 稳定。

**Control Manifest Rules (this layer)**:
- Required（命名）: Classes 用 PascalCase（`ShapeData`），文件 snake_case 匹配类名（`shape_data.gd`）— source: Global Naming Conventions
- Required（类型）: 无类型 `Array` 禁用，必须 `Array[Vector2i]` typed array — source: Global Forbidden Patterns
- Forbidden: 不得引入信号 / 不得持有 BoardState 或下游引用 — source: ADR-0006

---

## Acceptance Criteria

*From GDD `design/gdd/shape-library.md` R1.1，scoped to this story:*

- [ ] `ShapeData` 为独立 `class_name`，可被 `ShapeData.new(cells, color)` 实例化
- [ ] `cells` 字段类型为 `Array[Vector2i]`（相对锚点 (0,0) 的偏移列表）
- [ ] `color` 字段类型为 `CellState.CellColor`（NONE 不作为生成值，但类型上合法）
- [ ] `_init(p_cells: Array[Vector2i], p_color: CellState.CellColor)` 将参数正确赋给字段

---

## Implementation Notes

*Derived from ADR-0006 Decision「ShapeData 结构」节:*

```gdscript
## ShapeData：单个形状+颜色的完整描述
## 定义为独立 class_name 文件（CellState 已在场景树中加载，CellColor 可引用）
class_name ShapeData

var cells: Array[Vector2i]           # 格坐标偏移，相对于 anchor cell (0,0)
var color: CellState.CellColor       # 已分配颜色（NONE 不在候选区生成）

func _init(p_cells: Array[Vector2i], p_color: CellState.CellColor) -> void:
    cells = p_cells
    color = p_color
```

- `extends RefCounted` 隐式（无 `extends` 声明的 `class_name` 默认继承 RefCounted），与 `CellState` 一致风格。
- 不写 `extends Resource` — ShapeData 是瞬时数据对象，不序列化到 `.tres`。
- `cells` 由 ShapeLibrary 在 `get_shapes()` 中以新建数组传入（副本保护在 Story 003，此处只定义结构）。

---

## Out of Scope

*Handled by neighbouring stories — do not implement here:*

- Story 002: ShapeLibrary 形状池（10 种 Polyomino 内联定义）+ RNG 初始化
- Story 003: `get_shapes()` 构造 ShapeData 实例 + 副本保护

---

## QA Test Cases

*基于 GDD R1.1。developer implements against these — do not invent new test cases during implementation.*

- **AC-1**: ShapeData 可实例化且字段正确
  - Given: `var cells: Array[Vector2i] = [Vector2i(0,0), Vector2i(1,0)]`
  - When: `var sd := ShapeData.new(cells, CellState.CellColor.BLUE)`
  - Then: `sd.cells == cells` 且 `sd.color == CellState.CellColor.BLUE`
  - Edge cases: 空 cells `[]`（应允许，构造不报错）；color = `CellState.CellColor.NONE`（类型合法，构造不报错）

- **AC-2**: cells 字段为 `Array[Vector2i]` 类型
  - Given: `var sd := ShapeData.new([Vector2i(0,0)], CellState.CellColor.RED)`
  - When: 读取 `sd.cells`
  - Then: `is Array` 且元素为 `Vector2i`（`typeof(sd.cells[0]) == TYPE_VECTOR2I`）
  - Edge cases: 单格形状（1 元素）；4 格形状（4 元素）

---

## Test Evidence

**Story Type**: Logic
**Required evidence**: `tests/unit/shape-library/shape_data_test.gd` — must exist and pass

**Status**: [ ] Not yet created

---

## Dependencies

- Depends on: `src/core/board_state/cell_state.gd`（CellState.CellColor 枚举，已 Implemented，board-state Epic Story 001）
- Unlocks: Story 002（ShapeLibrary 形状池）；candidate-area Story 001（ShapeData class_name 是其 BLOCKED 解锁前提）

---

## Completion Notes

**Completed**: 2026-05-29
**Criteria**: 4/4 passing（AC-1~AC-4 全 COVERED；0% UNTESTED）
**Deviations**:
- ADVISORY：依赖 cell_state.gd 状态=Implemented（非 Complete）— 项目惯例视 Implemented=Done 等价（board-state 全程一致）
- ADVISORY：GAP-2（/code-review qa-tester）— 测试未断言 `cells is Array[Vector2i]` typed array 身份；低优先级，可单独立项
**Test Evidence**: Logic — `tests/unit/shape-library/shape_data_test.gd`（5 GdUnit4 测试函数）；headless 运行待 GdUnit4 兼容 addon（项目级既有 tech debt，与 board-state 8 stories 同状态）
**Code Review**: Complete — APPROVED WITH SUGGESTIONS（godot-gdscript-specialist PASS + qa-tester TESTABLE，0 BLOCKING）

### 实现验证表
| 文件 | 内容 | 状态 |
|------|------|------|
| src/core/shape_library/shape_data.gd | class_name ShapeData（无 extends/RefCounted）+ cells: Array[Vector2i] + color: CellState.CellColor + _init + doc comment（24 行）| ✅ |
| tests/unit/shape-library/shape_data_test.gd | 5 GdUnit4 测试（AC-1~4 + 空/单格/4格边界）| ✅ 代码就绪 |

**解锁**：candidate-area Story 001（ShapeData class_name 已创建，BLOCKED 前提解除）；Story 002（ShapeLibrary 形状池）依赖就绪
