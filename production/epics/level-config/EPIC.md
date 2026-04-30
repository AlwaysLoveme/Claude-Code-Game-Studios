# Epic: 关卡配置数据

> **Layer**: Foundation
> **GDD**: design/gdd/level-config-data.md（**Designed**，2026-04-27）
> **Architecture Module**: LevelConfig (Resource) + AreaConfig (Resource) + LevelLoader（Provisional）
> **Status**: ⚠️ Partial Ready — GDD Designed，但 12 条 TR-level 全部 untraced（无专属 ADR）
> **Stories**: Not yet created — **不建议运行 /create-stories** 直到 ADR-0009 创建后；可先创建 EPIC 占位
> **Manifest Version**: 2026-04-29
> **Engine Risk**: LOW

## Overview

实现关卡配置层：双层 `.tres` Resource 结构（`LevelConfig` 含资源配额 / 棋盘尺寸 / 颜色权重 / Stage / node_type；`AreaConfig` 含 levels 数组 + 区域元数据）。`LevelLoader` 在关卡加载时反序列化 `.tres` → 执行 F1 验证规则（配额非空 + 颜色激活 + ID 唯一）→ 转换 `PackedFloat32Array` 颜色权重为 Dictionary 后调用 `shape_library.set_color_weights()` + 通过 `color_resource_definition.set_stage()` 注入 Stage + 可选 `set_level_active_colors()` 关卡级覆盖。关卡卸载时**必须**调用 `clear_level_override()`（ADR-0008 跨系统契约）。

**当前阻塞原因**：12 条 TR-level 全部为 ❌ No ADR — 接口契约（LevelLoader 行为 / F1 验证规则实现 / Stage 注入时序 / Resource 加载与释放生命周期）需要专属 ADR-0009 锁定后再拆分 stories，否则 stories 无法定型。

## Governing ADRs

| ADR | Decision Summary | Engine Risk |
|-----|-----------------|-------------|
| _无专属 ADR — 待 **ADR-0009 Level Config Loading & Lifecycle**_ | LevelLoader 行为 / F1 验证规则 / Stage 注入时序 / Resource 加载-释放生命周期 | — |
| ADR-0006: Shape Library & Color Weight（部分支持）| LevelConfig.color_weights 使用 PackedFloat32Array(4 元素，索引 [NONE,BLUE,RED,GOLD]) 序列化方案；GameScene 转换为 Dictionary 后 set_color_weights | LOW |
| ADR-0008: RefCounted Service Pattern（部分支持）| LevelLoader 必须在关卡卸载时调用 ColorResourceDefinition.clear_level_override() | LOW |

## GDD Requirements

| TR-ID | Requirement | ADR Coverage |
|-------|-------------|--------------|
| TR-level-001 | LevelConfig .tres 存储（不用 JSON）+ F1 验证 | ❌ 待 ADR-0009 |
| TR-level-002 | 配额 ≥0 至少一个非零；全零拒绝加载 | ❌ 待 ADR-0009 |
| TR-level-003 | PackedFloat32Array(4 元素) 颜色权重 + 转 Dictionary | ADR-0006（部分）⚠️ |
| TR-level-004 | 配额颜色必须激活（MVP 不允许 quota_ore > 0）| ❌ 待 ADR-0009 |
| TR-level-005 | 棋盘尺寸 0=继承默认 8×8；负数报错；超大警告 | ❌ 待 ADR-0009 |
| TR-level-006 | stage 字段决定默认激活颜色集；调用 ColorResourceDefinition.set_stage() | ADR-0008（部分）⚠️ |
| TR-level-007 | 配额总量上限警告（quota_total > board_area × 0.8）| ❌ 待 ADR-0009 |
| TR-level-008 | AreaConfig 内关卡 ID 唯一 | ❌ 待 ADR-0009 |
| TR-level-009 | AreaConfig.levels 不能为空 | ❌ 待 ADR-0009 |
| TR-level-010 | node_type StringName 枚举（quota/tutorial/treasure/boss）| ❌ 待 ADR-0009 |
| TR-level-011 | 颜色权重负数跳过 + 警告；全零退化默认权重 | ❌ 待 ADR-0009 |
| TR-level-012 | T_clear 难度估算（设计期辅助公式，非运行时）| ❌ 待 ADR-0009 |

> ⚠️ **12/12 TR-level 全部 untraced**。Stories 在 ADR-0009 Accepted 前将被 `/story-readiness` 标记 **Blocked**，无法启动实现。

## Definition of Done

This epic is complete when:
- **前置**：ADR-0009 Level Config Loading & Lifecycle Accepted
- All stories are implemented, reviewed, and closed via `/story-done`
- All acceptance criteria from `design/gdd/level-config-data.md` (AC-01~AC-22) are verified
- All Logic stories have passing test files in `tests/unit/level-config/`
- LevelConfig 可从 `.tres` 文件加载，5 关测试配置均可正确解析配额 / 颜色权重 / Stage / node_type
- F1 验证：配额全零 / 配额颜色未激活 / 重复 ID / 空 levels 均触发拒绝加载
- LevelLoader 关卡卸载时调用 `clear_level_override()`（验证 ColorResourceDefinition 状态恢复）
- 颜色权重 PackedFloat32Array → Dictionary 转换后 ShapeLibrary.get_shapes() 反映新分布

## Next Step

1. **优先**：Run `/architecture-decision Level Config Loading & Lifecycle` — 锁定 ADR-0009
2. After ADR-0009 Accepted: Run `/create-stories level-config`
3. 在此之前可先 review 本 EPIC.md，但不要尝试拆分 stories
