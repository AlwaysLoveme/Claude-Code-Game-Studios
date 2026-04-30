# ADR-0008: RefCounted Service Pattern (Stateless Lookup Services)

## Status
Accepted

## Date
2026-04-29

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.6 |
| **Domain** | Core / Foundation |
| **Knowledge Risk** | LOW — `RefCounted`、`StringName`、`match` 语句自 Godot 4.0 起稳定，4.4–4.6 无破坏性变更 |
| **References Consulted** | `docs/engine-reference/godot/VERSION.md`；`docs/engine-reference/godot/current-best-practices.md`（GDScript 内置类型层级 + StringName 指针比较）；ADR-0001（Resource as DI 模式作类比） |
| **Post-Cutoff APIs Used** | None（StringName / RefCounted / match 均在 LLM 训练数据中） |
| **Verification Required** | 确认 `class_name X extends RefCounted` 在 Godot 4.6 中可通过 `X.new()` 直接实例化（无场景树）；确认 `&"fuel"` literal 在 GDScript 4.6 中编译为 StringName 指针；确认 `match value:` 在 GDScript 4.6 中对 enum/StringName 提供编译期 exhaustiveness 警告 |

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | ADR-0001（BoardState as Resource — 类比模式：依赖注入 + 不使用 Autoload） |
| **Enables** | Epic: 颜色/资源类型定义 (#3) 实现；未来无状态查询服务（如 ShapeRouter / NodeTypeMapper） |
| **Blocks** | Epic: 颜色资源生成 (#9) 实现（ColorResourceDefinition 必须先定型）；Epic: 关卡配置数据 (#4) 加载流程（LevelLoader 调用 `set_stage()`） |
| **Ordering Note** | 本 ADR 必须在 ColorResourceDefinition 编码前 Accepted |

## Context

### Problem Statement

颜色/资源类型定义（#3 GDD Approved 2026-04-27）需要一种**轻量、可注入、可单元测试**的服务模式：

- 把 `CellState.CellColor` 枚举映射为 StringName 资源 key（`&"fuel"` / `&"gear"` / `&"ore"`）
- 维护"当前阶段激活集"（Tutorial / MVP / VS）+ "关卡级覆盖"（来自 #4 LevelConfig）
- 提供 `resolve_resource(color)` / `is_color_active(color)` / `set_stage(stage)` / `set_level_active_colors(colors)` / `clear_level_override()` 接口
- 不持有游戏状态（无 _process / 无 _ready 副作用），不发射信号
- 单元测试可独立实例化（无场景树）

ADR-0001 已确立 `extends Resource` 模式给 BoardState（数据 + 持久化能力），但 `Resource` 隐含可序列化语义（即使本项目不序列化运行时实例）。**纯逻辑映射服务不需要 Resource 的序列化能力**，应使用更轻量的 `RefCounted`：

- `RefCounted`：纯引用计数对象，无场景树依赖，无 Resource 序列化开销
- 适用范围：纯映射 / 查询 / 验证服务，无持久化需求

此外，资源 key 必须使用 `StringName` 而非 `String` —— GDScript 中 `&"fuel"` literal 编译为 StringName 指针，比较是 O(1) 指针比较而非 O(n) 逐字符比较。资源 key 在全项目高频用作 Dictionary key 和事件载荷，性能关键。

### Constraints

- 不能违反 ADR-0001 禁止 game-logic Autoload 约定（依赖注入优先）
- 不能违反 CLAUDE.md "依赖注入优于单例"（Coding Standards）
- 单元测试必须可独立 `new()` 创建实例（无 GameScene / 无 _ready 副作用）
- 必须支持运行时配置（`set_stage()` / `set_level_active_colors()` 由 LevelLoader 在关卡加载时调用）
- 必须支持测试隔离（GUT teardown 恢复默认 Stage.MVP）

### Requirements

- 服务类必须可在测试中脱离场景树独立实例化
- 多个系统可同时持有同一实例的引用（共享查询）
- 关卡切换时通过 `set_stage()` / `clear_level_override()` 重置状态
- 公开方法不修改输入参数，不产生副作用（除非显式标记如 `set_*`）
- 接口必须在 GDScript 类型系统下严格类型化（StringName / Stage 枚举 / CellColor 枚举）

## Decision

**无状态查询服务（如 ColorResourceDefinition）实现为 `class_name X extends RefCounted`。由 GameScene._initialize_systems() 创建并通过 `initialize()` 或构造函数注入给所有需要它的系统；运行时配置通过 `set_*` 方法（例如 `set_stage()`）改写内部状态。所有映射操作使用 `match` 语句（编译期 exhaustiveness）；资源 key 使用 `StringName`（O(1) 指针比较）。**

### 架构示意

```
GameScene._ready():
    var color_def := ColorResourceDefinition.new()             ← 唯一创建点
    color_def.set_stage(Stage.MVP)                              ← 启动时阶段注入
    resource_gen.initialize(color_def)                          ← 注入消费方
    quota_system.initialize(color_def)                          ← 注入消费方
    game_hud.initialize(color_def)                              ← 注入消费方
    # color_def 随 GameScene 自动释放（Godot 引用计数）

LevelLoader.load_level(cfg):
    if cfg.has_color_override:
        color_def.set_level_active_colors(cfg.active_colors)    ← 关卡级覆盖
    color_def.set_stage(cfg.stage)                              ← 关卡级 stage
    # ... 加载其他配置

LevelLoader.unload_level():
    color_def.clear_level_override()                            ← 关卡卸载必须调用
```

### Key Interfaces

```gdscript
class_name ColorResourceDefinition extends RefCounted

enum Stage { TUTORIAL, MVP, VS }

## 资源 key 常量（编译期 StringName，O(1) 指针比较）
const KEY_FUEL: StringName = &"fuel"
const KEY_GEAR: StringName = &"gear"
const KEY_ORE: StringName  = &"ore"
const KEY_NONE: StringName = &""

## 内部状态
var _stage: Stage = Stage.MVP
var _level_override: Array[CellState.CellColor] = []  # 空数组 = 无覆盖

## 阶段默认激活集
const _STAGE_DEFAULT_COLORS: Dictionary = {
    Stage.TUTORIAL: [CellState.CellColor.BLUE],
    Stage.MVP:      [CellState.CellColor.BLUE, CellState.CellColor.RED],
    Stage.VS:       [CellState.CellColor.BLUE, CellState.CellColor.RED, CellState.CellColor.GOLD],
}

## 公开 API：颜色 → 资源 key 映射（StringName）
func resolve_resource(color: CellState.CellColor) -> StringName:
    match color:
        CellState.CellColor.BLUE: return KEY_FUEL
        CellState.CellColor.RED:  return KEY_GEAR
        CellState.CellColor.GOLD: return KEY_ORE
        CellState.CellColor.NONE:
            assert(false, "resolve_resource(NONE) called — invalid in Debug build")
            return KEY_NONE
        _:
            push_error("resolve_resource: invalid color=%d" % color)
            return KEY_NONE

## 公开 API：颜色 → 中文显示名
func resolve_display_name(color: CellState.CellColor) -> String:
    match color:
        CellState.CellColor.BLUE: return "燃料"
        CellState.CellColor.RED:  return "齿轮"
        CellState.CellColor.GOLD: return "矿石"
        _: return ""

## 公开 API：当前阶段是否激活该颜色
func is_color_active(color: CellState.CellColor) -> bool:
    if not _level_override.is_empty():
        return color in _level_override
    return color in _STAGE_DEFAULT_COLORS[_stage]

## 公开 API：设置当前阶段（启动时由 GameScene 调用，关卡切换时由 LevelLoader 调用）
func set_stage(stage: Stage) -> void:
    _stage = stage

## 公开 API：关卡级颜色覆盖（仅当前关卡生命周期内有效）
func set_level_active_colors(colors: Array[CellState.CellColor]) -> void:
    _level_override = colors.duplicate()

## 公开 API：清除关卡覆盖（关卡卸载时必须调用）
func clear_level_override() -> void:
    _level_override.clear()

## 测试专用：恢复默认 Stage.MVP（GUT teardown 调用）
func set_stage_for_testing(stage: Stage) -> void:
    _stage = stage
    _level_override.clear()
```

### 调用方约束

1. **关卡卸载必须调用 `clear_level_override()`**：否则下一关继承上一关覆盖状态（跨系统契约）
2. **resolve_resource(NONE) 在 Debug 构建触发 assert**：调用方必须先确保 color != NONE（典型路径：`elimination_occurred` 信号的 cleared_cells 中已过滤 NONE）
3. **下游必须先调用 `is_color_active()` 再触发资源事件**（职责分离 — `resolve_resource` 不检查激活状态）
4. **禁止持有 ColorResourceDefinition 的副本**：始终通过 GameScene 注入的同一引用查询；状态变更（set_stage / set_level_active_colors）应被所有消费方立即可见

## Alternatives Considered

### Alternative 1: ColorResourceDefinition extends Resource

- **Description**: 复用 ADR-0001 的 Resource 模式，与 BoardState 一致
- **Pros**: 模式一致；Resource 可序列化（虽然本项目不序列化运行时实例）
- **Cons**: 多余的序列化开销（Resource 有 ResourceLoader 缓存机制）；Inspector 可能误把实例显示为可拖拽资源；纯查询服务无持久化需求
- **Rejection Reason**: RefCounted 更精确匹配"无状态查询服务"语义；Resource 是 RefCounted 的特化（含序列化），不需要的特性应避免引入

### Alternative 2: ColorResourceDefinition 作为 Autoload Singleton

- **Description**: 注册为全局 Autoload，全项目通过 `ColorResourceDefinition.resolve_resource(...)` 直接访问
- **Pros**: 无需注入；任何地方可访问
- **Cons**: 违反 ADR-0001 禁止 game-logic Autoload；测试时无法注入 mock；多关卡 set_stage 状态需要手动重置；CLAUDE.md 明确"依赖注入优于单例"
- **Rejection Reason**: 违反已确立的依赖注入约定

### Alternative 3: 静态类（class_name X，所有方法 static）

- **Description**: ColorResourceDefinition 不实例化，所有方法定义为 static
- **Pros**: 无实例化开销；调用语法 `ColorResourceDefinition.resolve_resource(...)` 简洁
- **Cons**: 无法持有 _stage / _level_override 状态（GDScript static 字段不存在；class 级变量也是实例字段）；无法通过 mock 替换实现进行测试隔离
- **Rejection Reason**: 服务有运行时可变状态（stage / level_override），不能纯 static

### Alternative 4: 用 Dictionary 常量做映射

- **Description**: `const COLOR_TO_RESOURCE = { CellColor.BLUE: &"fuel", ... }` 直接查表
- **Pros**: 无类定义，最简单
- **Cons**: GDScript `const Dictionary` 运行时仍可被修改（Godot 4.6 已知行为）；无法进行 exhaustive 编译期检查；无法自然扩展为 `is_color_active()` 等需要状态的方法
- **Rejection Reason**: `match` 语句提供编译期 exhaustiveness 警告，更安全；服务有可变状态需求

## Consequences

### Positive

- **可测试性**：GUT 测试可直接 `ColorResourceDefinition.new()` 创建 fixture，无需场景树
- **生命周期清晰**：随 GameScene 引用计数自动释放，无需手动清理
- **类型安全**：StringName 资源 key + match 语句 + enum 参数，编译期错误捕获
- **性能**：StringName 比较 O(1)；match 比 if-elif 链快（GDScript 编译为跳转表）
- **模式可复用**：未来无状态查询服务（NodeTypeMapper / ShapeRouter 等）可遵循同一模式

### Negative

- **GameScene 编排责任增加**：每新增一个 RefCounted Service 需在 GameScene 添加 `@onready` 创建 + 注入逻辑（与 ADR-0001 同样问题）
- **手动调用 clear_level_override**：依赖 LevelLoader 的纪律，遗忘则状态污染
- **测试钩子代码进入生产**：`set_stage_for_testing()` 在 Release 构建可剥离但需要构建脚本配合

### Risks

- **风险**：LevelLoader 忘记在关卡卸载时调用 `clear_level_override()` → 下一关继承覆盖状态
  **缓解**：本 ADR + control-manifest 明确 LevelLoader 关卡卸载流程；ADR-0009（待创建）将定义 Level Loading & Lifecycle 锁定该契约

- **风险**：`set_stage_for_testing()` 被生产代码错误调用
  **缓解**：方法名 `_for_testing` 后缀作约束；代码审查阶段拦截

- **风险（LOW）**：未来需要序列化 ColorResourceDefinition 状态（如 cloud save）
  **缓解**：可平滑迁移到 Resource（仅需替换基类 + 加 @export）；本 ADR 不预见该需求（资源映射是 const，无玩家状态）

## GDD Requirements Addressed

| GDD 系统 | 需求 ID | 需求 | 本 ADR 如何满足 |
|---------|--------|------|--------------|
| color-resource-definition.md | TR-color-001 | extends RefCounted + match 语句映射 | Class Skeleton + resolve_resource() match 实现 |
| color-resource-definition.md | TR-color-002 | StringName 资源 key（O(1) 指针比较）| KEY_FUEL/KEY_GEAR/KEY_ORE 常量 + `&"fuel"` literal |
| color-resource-definition.md | TR-color-003 | resolve_resource() 不检查激活状态 | 调用方约束第 3 条 + resolve_resource() 实现仅做映射 |
| color-resource-definition.md | TR-color-004 | 阶段默认激活集 + set_stage() 注入 | _STAGE_DEFAULT_COLORS const + set_stage() 接口 |
| color-resource-definition.md | TR-color-005 | set_level_active_colors() 关卡级覆盖 | set_level_active_colors() / clear_level_override() 接口 |
| color-resource-definition.md | TR-color-006 | LevelLoader 关卡卸载必须 clear_level_override() | 调用方约束第 1 条 + 跨系统契约 |
| color-resource-definition.md | TR-color-007 | set_stage_for_testing() GUT 隔离 | 测试专用方法 + 命名约束 |
| color-resource-definition.md | TR-color-008 | resolve_resource(NONE) Debug assert / Release push_error | resolve_resource() match 中 NONE 分支 + assert(false) |
| color-resource-definition.md | TR-color-009 | 色彩层 / 资源层分离 — 跨层引用必经映射 | resolve_resource() 是唯一映射入口 |
| color-resource-definition.md | TR-color-010 | 中文显示名（燃料/齿轮/矿石）权威定义 | resolve_display_name() match 实现 |

## Performance Implications

- **CPU**: `resolve_resource(color)` 编译为跳转表，O(1)；`is_color_active(color)` O(1)（最多 3 个元素的 Array contains 检查）；`set_stage()` O(1)
- **Memory**: 单例约 200 bytes（Stage enum + Array[CellColor] 最多 3 元素 + Dictionary const 引用）
- **Load Time**: 实例化 O(1)，无异步加载
- **Network**: 不适用

## Migration Plan

无现有代码，无迁移需求。本 ADR 在 ColorResourceDefinition 编码前 Accepted。

**未来扩展该模式的服务（建议清单）**：
- `NodeTypeMapper`（#21 节点类型路由 — VS 阶段引入）— 同样模式，纯映射服务
- `ResourceFormatter`（HUD 显示工具 — 数值格式化）— 无状态，纯函数
- `ShapeRouter`（按 fill_rate 选择 size bucket — 已内联在 ADR-0006，独立化时可参考本 ADR）

## Validation Criteria

1. **独立实例化测试**：GUT headless 中 `ColorResourceDefinition.new()` 创建实例，调用 `resolve_resource(BLUE) == &"fuel"`
2. **StringName 指针比较测试**：`resolve_resource(BLUE) == &"fuel"` 返回 true（验证 literal 编译为同一 StringName）
3. **Stage 切换测试**：`set_stage(Stage.TUTORIAL)` 后 `is_color_active(RED) == false`，`set_stage(Stage.MVP)` 后 `is_color_active(RED) == true`
4. **关卡级覆盖测试**：`set_level_active_colors([BLUE])` 后即使 `_stage == Stage.MVP` `is_color_active(RED) == false`；`clear_level_override()` 后恢复 MVP 行为
5. **NONE Debug assert 测试**：Debug 构建下 `resolve_resource(NONE)` 触发 assert 失败；Release 构建返回 `&""` + push_error
6. **测试隔离**：每个测试 setup 调用 `set_stage_for_testing(Stage.MVP)`，确保不同测试间状态不污染

## Related Decisions

- [ADR-0001](adr-0001-boardstate-as-resource.md) — Resource 模式作类比；本 ADR 选择 RefCounted（更轻量，无序列化语义）
- design/gdd/color-resource-definition.md — #3 GDD Approved（2026-04-27 第 1 次评审 5 Blocking + 7 Recommended 全修复）
- design/gdd/level-config-data.md — #4 GDD（LevelLoader 调用 set_stage / set_level_active_colors / clear_level_override 的纪律由 ADR-0009 锁定）
