# ADR-0003: Rendering Backend — Compatibility (OpenGL 3.3 / GLES3)

## Status
Accepted

## Date
2026-04-22

## Engine Compatibility

| Field | Value |
|-------|-------|
| **Engine** | Godot 4.6 |
| **Domain** | Rendering |
| **Knowledge Risk** | HIGH — Glow 处理顺序 (4.6) 和 Shader 纹理类型 (4.4) 有破坏性变更 |
| **References Consulted** | `docs/engine-reference/godot/modules/rendering.md`；`docs/engine-reference/godot/breaking-changes.md` |
| **Post-Cutoff APIs Used** | SMAA 1x (4.5) — 可选 AA 方案；Shader Baker (4.5) — 可选启动优化 |
| **Verification Required** | 确认 Compatibility 渲染器在目标中端 Android 设备上 60fps 稳定；确认 glow 效果在 Compatibility 渲染器下的可用性（部分后处理效果在 Compatibility 模式受限）；shader 中 uniform 纹理类型须用 `sampler2D` 而非 `texture`（Compatibility 与 Forward+ 着色器语法有差异）|

## ADR Dependencies

| Field | Value |
|-------|-------|
| **Depends On** | None |
| **Enables** | #16 EliminationFeedback 实现（需知道渲染后端以选择粒子方案）|
| **Blocks** | 任何 shader 编写任务（必须按 Compatibility 渲染器语法编写）|
| **Ordering Note** | 必须在第一个 shader 或 VFX 系统编码前 Accepted；须在 Godot 项目设置中立即配置 |

## Context

### Problem Statement

游戏目标平台为移动端（iOS / Android），主要性能约束为 256 MB 内存、60 fps、中端 Android 设备。Godot 4.6 提供三种渲染后端：Forward+（桌面级全功能）、Mobile（移动优化）、Compatibility（OpenGL 3.3 / GLES3，最广泛兼容）。必须在开发开始前选定，因为渲染后端影响所有 shader、材质和视觉特效的编写方式。

### Constraints

- 目标设备：iPhone SE（最低）至 Pro Max；中端 Android（256 MB 内存）
- 帧预算：16.6ms（60 fps）
- 美术风格：2D 插画风，柔边手绘感（宫崎骏美学）— 不需要 3D 光照、PBR、SSR 等高端特效
- 游戏类型：2D 纯触控益智游戏，无 3D 元素

### Requirements

- 覆盖 iPhone SE 至旗舰机型（375px–430px 宽度）
- 覆盖中端 Android（Vulkan 支持不保证）
- 支持基础粒子效果（消除粒子、过关仪式）
- 支持 2D glow/发光效果（棋盘边框发光、过关仪式）
- 无需 PBR、SSR、体积光等 3D 渲染特性

## Decision

**选择 Compatibility 渲染后端（OpenGL 3.3 / GLES3）。**

立即在 Godot 项目设置中配置：
```
Project Settings → Rendering → Renderer → Rendering Method: gl_compatibility
```

### 渲染能力约定

| 功能 | Compatibility 支持 | 本项目使用 |
|------|-----------------|-----------|
| 2D 精灵、Sprite2D | ✅ 完整支持 | ✅ 棋盘格、方块渲染 |
| Particles2D（GPU）| ✅ 支持 | ⚠️ 详见 OQ-1，待原型测试 |
| CPUParticles2D | ✅ 支持 | ✅ 备用方案 |
| CanvasItem shader | ✅ 支持 | ✅ 拖拽幽灵、棋盘边框发光 |
| WorldEnvironment glow | ⚠️ 受限（Compatibility 模式下 glow 效果有限）| ⚠️ 改用 CanvasItem shader 实现发光 |
| MSAA 2D | ✅ 支持 | ✅ 可选开启 |
| SMAA 1x (4.5+) | ✅ 在 Compatibility 下可用 | ✅ 推荐用于 2D 抗锯齿 |
| Shader Baker (4.5+) | ✅ 支持 | ✅ 发布前启用 |

> ⚠️ **Glow 替代方案**：Godot 4.6 的 WorldEnvironment glow 在 Compatibility 渲染器下效果受限。棋盘边框发光（TR-place-020）和消除粒子辉光（#16）须改用 **CanvasItem 自定义 shader** 实现 additive blending 效果，而非依赖 WorldEnvironment。

### Shader 编写约定（Compatibility 语法）

```glsl
// Compatibility 渲染器的 CanvasItem shader 模板
shader_type canvas_item;

// ⚠️ 4.4+ 起纹理 uniform 类型用 sampler2D（非 texture）
uniform sampler2D board_texture : filter_linear;
uniform float glow_intensity : hint_range(0.0, 1.0) = 0.4;
uniform vec4 glow_color : source_color = vec4(1.0);

void fragment() {
    vec4 base = texture(board_texture, UV);
    COLOR = base + glow_color * glow_intensity;
}
```

## Alternatives Considered

### Alternative 1: Mobile 渲染后端

- **Description**: Godot 4.6 Mobile 渲染后端，Vulkan 驱动，针对移动端优化
- **Pros**: 比 Compatibility 功能更丰富（支持更多后处理）；比 Forward+ 省资源
- **Cons**: 需要 Vulkan 支持（中端 Android 旧设备可能不支持）；材质系统更复杂
- **Rejection Reason**: 目标覆盖最广泛设备；2D 益智游戏不需要 Mobile 后端的额外特性

### Alternative 2: Forward+ 渲染后端

- **Description**: Godot 4.6 默认 Forward+ 渲染后端，全功能，Vulkan/D3D12 驱动
- **Pros**: 最完整的渲染特性（PBR、SSR、体积雾）
- **Cons**: 移动端性能开销最高；中端 Android 256 MB 内存目标风险高；2D 游戏完全不需要这些特性
- **Rejection Reason**: 性能过剩，移动端适配成本高

## Consequences

### Positive

- **最广泛设备支持**：覆盖无 Vulkan 的旧 Android 设备（OpenGL ES 3.0）
- **内存优化**：Compatibility 驱动开销最小，符合 256 MB 目标
- **性能稳定**：2D 渲染无需高端管线；60 fps 压力小

### Negative

- **glow 效果受限**：WorldEnvironment glow 在 Compatibility 下弱于 Forward+；须用自定义 shader 替代
- **Shader 语法差异**：所有 shader 须按 Compatibility 语法编写（`sampler2D`，无 `rendering_mode_blend_mix2d` 等高级混合）

### Risks

- **风险**：部分 Godot 插件/素材默认使用 Forward+ shader，在 Compatibility 下报错
  **缓解**：采购或编写任何视觉素材前验证 Compatibility 兼容性
- **风险**：CPUParticles2D vs Particles2D 性能选择
  **缓解**：Open Question OQ-1 — 原型测试后决定；先用 CPUParticles2D 保守实现

## GDD Requirements Addressed

| GDD 系统 | 需求 ID | 需求 | 本 ADR 如何满足 |
|---------|--------|------|--------------|
| block-placement-elimination.md | TR-place-019 | 拖拽幽灵：合法 α=0.9，非法红叠加 α=0.35 | CanvasItem shader 在 Compatibility 下实现透明度叠加 |
| block-placement-elimination.md | TR-place-020 | 棋盘边框拖拽时发光（α=0.4）| CanvasItem shader additive blending 替代 WorldEnvironment glow |

## Performance Implications

- **CPU**: 轻微降低（Compatibility 使用 CPU 驱动路径的部分操作，但 2D 游戏影响极小）
- **Memory**: 低于 Forward+/Mobile；驱动开销约减少 20-40 MB
- **Load Time**: Shader Baker (4.5+) 启用后首次编译完成，后续启动快
- **Network**: 不适用

## Migration Plan

1. 在 Godot 项目设置中立即切换到 Compatibility（Project Settings → Rendering → Renderer）
2. 若后续发现 Compatibility 限制无法满足视觉需求，升级路径为 Mobile（不是 Forward+）
3. 升级时须审查所有自定义 shader 的语法兼容性

## Validation Criteria

1. **设备测试**：Compatibility 模式在 iPhone SE 模拟器和中端 Android 目标设备上运行 60fps 稳定
2. **Shader 测试**：CanvasItem 发光 shader 在 Compatibility 下视觉效果符合美术圣经色彩规范
3. **内存测试**：游戏运行时内存占用 ≤ 256 MB（中端 Android 目标）

## Related Decisions

- [ADR-0001](adr-0001-boardstate-as-resource.md) — 架构基础
- [docs/architecture/architecture.md](architecture.md) — Engine Knowledge Gap Summary 节
- design/art/art-bible.md — 色彩系统（发光效果须与美术圣经 BLUE=#4A9EE8 / RED=#E85050 / GOLD=#F0B830 对齐）
