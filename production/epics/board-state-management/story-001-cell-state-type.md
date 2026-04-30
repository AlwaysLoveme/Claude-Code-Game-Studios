# Story 001: CellState 类型定义

> **Epic**: 棋盘状态管理
> **Status**: **Implemented**（2026-04-30 — 实施 + 测试代码就绪；GdUnit4 addon 安装后可运行验证）
> **Layer**: Foundation
> **Type**: Logic
> **Manifest Version**: 2026-04-29（dev-story 时由 lean 模式自动升级）
> **Implementation**: src/core/board_state/cell_state.gd + tests/unit/board_state/cell_state_test.gd

## Context

**GDD**: `design/gdd/board-state-management.md`
**Requirements**: `TR-board-002`, `TR-board-003`

**ADR Governing Implementation**: ADR-0001: BoardState as Resource (Dependency Injection Pattern)
**ADR Decision Summary**: CellState 使用 `class_name CellState extends RefCounted`，CellColor 枚举定义在 CellState 类内部，访问路径为 `CellState.CellColor.BLUE`，不使用 Godot 内置 Color 类型。

**Engine**: Godot 4.6 | **Risk**: LOW
**Engine Notes**: `class_name` 与 `extends RefCounted` 在 Godot 4.4–4.6 无破坏性变更。GDScript 枚举值需验证为整数常量（NONE=0, BLUE=1, RED=2, GOLD=3）。

**Architecture Principles (Foundation Layer)**:
- Required: `class_name` 全局可访问；构造函数支持无参和带参两种调用形式
- Forbidden: 不使用 Godot 内置 `Color` 类型；不使用 Autoload
- Guardrail: 纯数据类，无 `_process()`，无信号，无场景树依赖

---

## Acceptance Criteria

*对应 GDD AC-02、AC-03、AC-04 的前置类型约束：*

- [ ] `CellState` 可通过 `CellState.new()` 无参构造，默认 `occupied=false, color=CellState.CellColor.NONE`
- [ ] `CellState.new(true, CellState.CellColor.BLUE)` 带参构造，字段值与参数一致
- [ ] `CellState.CellColor.NONE==0, BLUE==1, RED==2, GOLD==3`（整数值固定，不得随枚举顺序改变）
- [ ] `CellColor` 枚举定义在 `CellState` 类内部，外部通过 `CellState.CellColor.BLUE` 路径引用（不另建枚举文件）
- [ ] `CellState` 为 `extends RefCounted`，不依赖场景树，可在 GUT headless 测试中直接创建

---

## Implementation Notes

*来自 ADR-0001 及 GDD R1：*

```gdscript
class_name CellState extends RefCounted

enum CellColor { NONE = 0, BLUE = 1, RED = 2, GOLD = 3 }

var occupied: bool
var color: CellColor

func _init(p_occupied: bool = false, p_color: CellColor = CellColor.NONE) -> void:
    occupied = p_occupied
    color = p_color
```

文件路径：`src/core/board_state/cell_state.gd`

**关键约束**：
- 不使用 `Color` 类型（CellColor 是资源类型标识符，非渲染颜色）
- 枚举整数值 0/1/2/3 必须显式指定，防止顺序变更导致序列化破坏

---

## Out of Scope

- Story 002: BoardState 的初始化与尺寸接口
- Story 003: get_cell / set_cell 的合法状态写入

---

## QA Test Cases

- **AC-type-1**: CellState 无参构造默认值
  - Given: 无前置状态
  - When: `var c = CellState.new()`
  - Then: `c.occupied == false AND c.color == CellState.CellColor.NONE`
  - Edge cases: 不应产生任何 push_error

- **AC-type-2**: CellState 带参构造
  - Given: 无前置状态
  - When: `var c = CellState.new(true, CellState.CellColor.BLUE)`
  - Then: `c.occupied == true AND c.color == CellState.CellColor.BLUE`

- **AC-type-3**: CellColor 枚举整数值
  - Given: 无前置状态
  - When: 读取 `CellState.CellColor.NONE`, `.BLUE`, `.RED`, `.GOLD`
  - Then: 分别等于整数 0, 1, 2, 3
  - Edge cases: 枚举顺序变化不应影响已存储值（整数值固定）

- **AC-type-4**: headless 可构造
  - Given: GUT headless 测试环境（无场景树）
  - When: `CellState.new()`
  - Then: 不崩溃，返回合法对象

---

## Test Evidence

**Story Type**: Logic
**Required evidence**: `tests/unit/board_state/cell_state_test.gd` — 必须存在且通过

**Status**: [x] Created（2026-04-30）— `tests/unit/board_state/cell_state_test.gd`（46 行，4 测试函数 AC-type-1~4 全覆盖）— **运行验证待 GdUnit4 addon 安装**

---

## Dependencies

- Depends on: None（本 Story 是 Epic 起点）
- Unlocks: Story 002（BoardState 初始化需要 CellState 类型）
