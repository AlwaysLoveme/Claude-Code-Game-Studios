# Epics Index

> **Last Updated**: 2026-04-29
> **Engine**: Godot 4.6
> **Review Mode**: lean
> **Manifest Version**: 2026-04-29

---

## Foundation Layer

| Epic | Layer | System # | GDD | Governing ADRs | Stories | Status | Engine Risk |
|------|-------|----------|-----|---------------|---------|--------|-------------|
| [棋盘状态管理](board-state-management/EPIC.md) | Foundation | #1 | board-state-management.md ✅ Approved | ADR-0001 | **8 created** | **Ready** | LOW |
| [方块形状库](shape-library/EPIC.md) | Foundation | #2 | shape-library.md ✅ Approved | ADR-0006（含 fill_rate 修订）| Not yet created | **Ready** | LOW |
| [颜色/资源类型定义](color-resource-types/EPIC.md) | Foundation | #3 | color-resource-definition.md ✅ Approved | **ADR-0008** + ADR-0001 | Not yet created | **Ready** | LOW |
| [关卡配置数据](level-config/EPIC.md) | Foundation | #4 | level-config-data.md ✅ Designed | _无专属 ADR_ + ADR-0006/0008（部分）| Not yet created | ⚠️ **Partial Ready** | LOW |
| [输入处理系统](input-handler/EPIC.md) | Foundation | #5 | input-handler.md ✅ Approved | ADR-0004 | Not yet created | **Ready** | ⚠️ HIGH |

---

## Core Layer

| Epic | Layer | System # | GDD | Governing ADRs | Stories | Status | Engine Risk |
|------|-------|----------|-----|---------------|---------|--------|-------------|
| [方块放置与消除](block-placement-elimination/EPIC.md) | Core | #6 | block-placement-elimination.md ✅ Approved | ADR-0001/0002/0003/0004/0005/0006 | Not yet created | ⚠️ **Partial Ready** | MEDIUM |
| [方块候选区](candidate-area/EPIC.md) | Core | #7 | candidate-area.md ✅ Approved | **ADR-0007** + ADR-0002/0006/0001 | **7 created** | **Ready** | LOW |

---

## Summary

| 指标 | 数量 |
|------|------|
| Foundation Epics 总数 | 5 |
| Core Epics 总数 | 2 |
| 立即可拆分 Story（Ready）| 5（board / shape / color / input / candidate）|
| Partial Ready（待新 ADR）| 2（level → ADR-0009；block-placement → ADR-0010）|
| 已有 Stories | 1（board-state-management 8 stories）|
| Engine Risk HIGH | 1（input-handler — Dual-focus + DisplayServer 真机验证）|
| Engine Risk MEDIUM | 1（block-placement-elimination — Glow 4.6 + Texture 4.4 变更）|
| ADR Coverage（93 TR） | 74 ✅ + 4 ⚠️ + 13 ❌（详见 architecture-traceability-index.md）|

---

## 立即可执行（Ready 状态）

### Foundation 层（4 个 Epic 立即可启动 Stories）

```
/create-stories shape-library         # 11 TR 全 ✅
/create-stories color-resource-types  # 11 TR 全 ✅
/create-stories input-handler         # 17 TR 全 ✅（HIGH risk — 第一个 Story 真机验证）
# board-state-management 已有 8 stories，可直接进入 /dev-story
```

### Core 层（1 个 Epic 立即可启动 Stories）

```
/create-stories candidate-area        # 15 TR 全 ✅
```

---

## Partial Ready（建议先创建 ADR 再拆分 Stories）

### level-config（Foundation）— 12 条 TR untraced

```
1. /architecture-decision Level Config Loading & Lifecycle  # 创建 ADR-0009
2. /create-stories level-config                              # ADR-0009 Accepted 后
```

### block-placement-elimination（Core）— TR-place-007 untraced + TR-place-005/006 ⚠️ partial

```
建议路径 A（推荐）：
1. /design-system 颜色资源生成（#9 GDD，覆盖 F1 资源产出公式）
2. /architecture-decision Resource Generation Formula        # 创建 ADR-0010
3. /create-stories block-placement-elimination               # ADR-0010 Accepted 后

建议路径 B（接受 TR-place-007 暂为 Blocked）：
1. /create-stories block-placement-elimination               # 直接拆分；TR-place-007 stories 标记 Blocked
2. 后续补 ADR-0010 + 解锁 Blocked stories
```

---

## 解锁路径汇总

```
立即可启动 stories（5 epic）：
  /create-stories shape-library
  /create-stories color-resource-types
  /create-stories input-handler
  /create-stories candidate-area
  # board-state-management 已就绪

待 ADR-0009 创建后解锁：
  /architecture-decision Level Config Loading & Lifecycle
  → /create-stories level-config

待 ADR-0010 创建后解锁（或路径 B 接受 partial blocked）：
  /architecture-decision Resource Generation Formula
  → /create-stories block-placement-elimination
```

---

## Feature / Presentation Epics

_待对应层 GDD 设计完成后运行 `/create-epics layer: feature` 等创建。当前 MVP 路线图：_
- _#8 棋盘满/软失败 (Gameplay)_ — 待 `/design-system`
- _#9 颜色资源生成 (Gameplay) — 触发 ADR-0010_
- _#10~#14 资源/关卡/存档/地图链 (Feature) — 顺序拆分_
- _#15~#19 HUD / 反馈 / 仪式 / 转场 (Presentation) — 顺序拆分_
