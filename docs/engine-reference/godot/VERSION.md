# Godot Engine — Version Reference

| Field | Value |
|-------|-------|
| **Engine Version** | Godot 4.7 |
| **Release Date** | June 2026 |
| **Project Pinned** | 2026-06-21（由 4.6 重新 pin；本机实装 4.7.stable.official）|
| **Last Docs Verified** | 2026-06-21（API 快照仍为 4.6 基线，待刷新 — 见下方警告）|
| **LLM Knowledge Cutoff** | May 2025 |

## Knowledge Gap Warning

模型训练数据约覆盖到 Godot ~4.3。**4.4 / 4.5 / 4.6 / 4.7 均在 cutoff 之后**，引入了模型不了解的重大变更。建议任何 Godot API 前先交叉核对本目录与官方文档。

> ⚠️ **引擎参考文档刷新待办**：本目录下的 API 快照仍按 **4.6 基线** 编写。项目已于 2026-06-21 重新 pin 到 4.7，engine-reference 各文档需逐步刷新到 4.7。在刷新完成前，涉及 4.7 新增/变更 API 时务必查官方文档。

> 🔬 **已实证的 4.7 GDScript 解析器收紧**（2026-06-21 测试解锁时发现）：`Array[T]([...])` 这种"调用类型化数组当构造器"的写法在 4.2+ 起非法，4.7 解析器报 `Cannot call on an expression`。构造类型化数组用 `var x: Array[T] = [...]`。

## Post-Cutoff Version Timeline

| Version | Release | Risk Level | Key Theme |
|---------|---------|------------|-----------|
| 4.4 | ~Mid 2025 | MEDIUM | Jolt physics option, FileAccess return types, shader texture type changes |
| 4.5 | ~Late 2025 | HIGH | Accessibility (AccessKit), variadic args, @abstract, shader baker, SMAA |
| 4.6 | Jan 2026 | HIGH | Jolt default, glow rework, D3D12 default on Windows, IK restored |
| 4.7 | Jun 2026 | HIGH | HDR 输出（全桌面平台）, AreaLight3D, VirtualJoystick, Vulkan 光追底层, Control 变换偏移属性, Android 原生文件选择器 + GDScript↔Java 互操作, GDScript 常量表达式（数组/字典）求值；1265 项修复 |

## Tooling

| 工具 | 版本 | 说明 |
|------|------|------|
| **GdUnit4** | v6.1.3 | 测试框架；v6.x 基于 Godot 4.5+，兼容 4.6/4.7（v5.x 仅支持 4.3/4.4，与 4.5+ 不兼容）。装在 `addons/gdUnit4`（主项目真实目录）。headless 运行需 `--ignoreHeadlessMode`。|

## Verified Sources

- Official docs: https://docs.godotengine.org/en/stable/
- 4.7 beta 1 dev snapshot: https://godotengine.org/article/dev-snapshot-godot-4-7-beta-1/
- 4.5→4.6 migration: https://docs.godotengine.org/en/stable/tutorials/migrating/upgrading_to_godot_4.6.html
- Changelog: https://github.com/godotengine/godot/blob/master/CHANGELOG.md
- GdUnit4 releases: https://github.com/MikeSchulze/gdUnit4/releases
