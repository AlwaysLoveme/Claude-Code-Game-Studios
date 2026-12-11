# Technical Preferences

<!-- Populated by /setup-engine. Updated as the user makes decisions throughout development. -->
<!-- All agents reference this file for project-specific standards and conventions. -->

## Engine & Language

- **Engine**: Godot 4.7
- **Language**: GDScript
- **Rendering**: Godot Rendering Server（2D — Vulkan/GLES3，移动端适配）
- **Physics**: Jolt Physics 2D（Godot 4.6+ 默认）

## Input & Platform

<!-- Written by /setup-engine. Read by /ux-design, /ux-review, /test-setup, /team-ui, and /dev-story -->
<!-- to scope interaction specs, test helpers, and implementation to the correct input methods. -->

- **Target Platforms**: 移动端（iOS / Android）
- **Input Methods**: 触控
- **Primary Input**: 触控
- **Gamepad Support**: None
- **Touch Support**: Full
- **Platform Notes**: 所有 UI 必须为触控设计。最小触摸目标 44×44dp。无 hover-only 交互。主方向竖屏。兼容 iPhone SE 至 Pro Max 宽度范围（375px-430px）。

## Naming Conventions

- **Classes**: PascalCase（e.g., `BlockGrid`, `ResourceSlot`）
- **Variables/Functions**: snake_case（e.g., `move_speed`, `clear_row()`）
- **Signals**: snake_case 过去式（e.g., `block_cleared`, `resource_collected`）
- **Files**: snake_case 匹配类名（e.g., `block_grid.gd`）
- **Scenes**: PascalCase 匹配根节点（e.g., `BlockGrid.tscn`）
- **Constants**: UPPER_SNAKE_CASE（e.g., `MAX_RESOURCE`, `GRID_WIDTH`）

## Performance Budgets

- **Target Framerate**: 60 fps
- **Frame Budget**: 16.6 ms
- **Draw Calls**: ≤ 100（2D 移动端目标）
- **Memory Ceiling**: ≤ 256 MB（中端 Android 设备）

## Testing

- **Framework**: GdUnit4 v6.1.3（https://github.com/MikeSchulze/gdUnit4）— v6.x 兼容 Godot 4.5+/4.6/4.7；装在 `addons/gdUnit4`（主项目真实目录）。headless 运行加 `--ignoreHeadlessMode`
- **Minimum Coverage**: 核心系统（资源计算、方块放置逻辑、关卡配额判定）
- **Required Tests**: Balance formulas, gameplay systems, networking (if applicable)

## Forbidden Patterns

<!-- Add patterns that should never appear in this project's codebase -->
- [None configured yet — add as architectural decisions are made]

## Allowed Libraries / Addons

<!-- Add approved third-party dependencies here -->
- GdUnit4 v6.1.3 — 测试框架（兼容 Godot 4.5+；v5.x 与 4.5+ 不兼容）

## Architecture Decisions Log

<!-- Quick reference linking to full ADRs in docs/architecture/ -->
- [No ADRs yet — use /architecture-decision to create one]

## Engine Specialists

<!-- Written by /setup-engine when engine is configured. -->
<!-- Read by /code-review, /architecture-decision, /architecture-review, and team skills -->
<!-- to know which specialist to spawn for engine-specific validation. -->

- **Primary**: godot-specialist
- **Language/Code Specialist**: godot-gdscript-specialist（所有 .gd 文件）
- **Shader Specialist**: godot-shader-specialist（.gdshader 文件，VisualShader 资源）
- **UI Specialist**: godot-specialist（无专属 UI 专家 — 由 primary 覆盖所有 UI）
- **Additional Specialists**: godot-gdextension-specialist（GDExtension / 原生 C++ 绑定，仅在需要时）
- **Routing Notes**: 架构决策、ADR 验证和跨系统代码审查调用 primary。代码质量、信号架构、静态类型检查和 GDScript 惯用法调用 GDScript 专家。材质设计和 shader 代码调用 shader 专家。仅在涉及原生扩展时调用 GDExtension 专家。

### File Extension Routing

<!-- Skills use this table to select the right specialist per file type. -->
<!-- If a row says [TO BE CONFIGURED], fall back to Primary for that file type. -->

| File Extension / Type | Specialist to Spawn |
|-----------------------|---------------------|
| Game code (.gd files) | godot-gdscript-specialist |
| Shader / material files (.gdshader, VisualShader) | godot-shader-specialist |
| UI / screen files (Control nodes, CanvasLayer) | godot-specialist |
| Scene / prefab / level files (.tscn, .tres) | godot-specialist |
| Native extension / plugin files (.gdextension, C++) | godot-gdextension-specialist |
| General architecture review | godot-specialist |
