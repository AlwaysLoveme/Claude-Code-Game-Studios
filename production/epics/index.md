# Epics Index

> **Last Updated**: 2026-04-23
> **Engine**: Godot 4.6
> **Review Mode**: lean

---

## Foundation Layer

| Epic | Layer | System # | GDD | Governing ADRs | Stories | Status | Engine Risk |
|------|-------|----------|-----|---------------|---------|--------|-------------|
| [棋盘状态管理](board-state-management/EPIC.md) | Foundation | #1 | board-state-management.md ✅ | ADR-0001 | Not yet created | **Ready** | LOW |
| [方块形状库](shape-library/EPIC.md) | Foundation | #2 | 未设计 ❌ | ADR-0006 | Not yet created | **Blocked** | LOW |
| [颜色/资源类型定义](color-resource-types/EPIC.md) | Foundation | #3 | 未设计 ❌ | ADR-0001（部分）| Not yet created | **Blocked** | LOW |
| [关卡配置数据](level-config/EPIC.md) | Foundation | #4 | 未设计 ❌ | 无专属 ADR | Not yet created | **Blocked** | LOW |
| [输入处理系统](input-handler/EPIC.md) | Foundation | #5 | 未设计 ❌ | ADR-0004 | Not yet created | **Blocked** | ⚠️ HIGH |

---

## Summary

| 指标 | 数量 |
|------|------|
| Foundation Epics 总数 | 5 |
| 立即可开 Story | 1（棋盘状态管理）|
| Blocked（等待 GDD）| 4 |
| 需补充 ADR | 1（关卡配置数据）|
| Engine Risk HIGH | 1（输入处理系统）|

---

## 解锁路径

```
立即可开始：
  /create-stories board-state-management

解锁 shape-library：
  /design-system 方块形状库 → Approved → /create-stories shape-library

解锁 color-resource-types：
  /design-system 颜色/资源类型定义 → Approved → /create-stories color-resource-types

解锁 level-config：
  /design-system 关卡配置数据 → Approved
  /architecture-decision（LevelConfig 接口 ADR）
  → /create-stories level-config

解锁 input-handler：
  /design-system 输入处理系统 → Approved → /create-stories input-handler
```

---

## Core / Feature / Presentation Epics

_待对应层 GDD 设计完成后运行 `/create-epics layer: core` 等创建。_
