# Systems Index: 云海航路 (Cloud Sea Route)

> **Status**: Draft
> **Created**: 2026-04-20
> **Last Updated**: 2026-04-21
> **Source Concept**: design/gdd/game-concept.md

---

## Overview

《云海航路》是一款 Block Blast 式方块消除游戏，通过"消除颜色决定资源类型，资源类型影响航行路线"的差异化钩子，在标准消除循环上增加轻量策略决策层。游戏需要三类系统协同工作：（1）棋盘/消除基础层——提供心流至上的 30 秒循环；（2）资源/配额层——将消除动作转化为有目的的决策；（3）地图/进度层——将单局决策积累成会话级叙事。核心技术挑战为触控拖放精确判定和过关仪式动画系统。单人开发，MVP 目标 2-3 周。

---

## Systems Enumeration

| # | 系统名称 | 类别 | 优先级 | 状态 | 设计文档 | 依赖 |
|---|---------|------|--------|------|---------|------|
| 1 | 棋盘状态管理 | Core | MVP | **Approved** | design/gdd/board-state-management.md | 无 |
| 2 | 方块形状库 | Core | MVP | **Approved** | design/gdd/shape-library.md | 无 |
| 3 | 颜色/资源类型定义 | Core | MVP | **Approved** | design/gdd/color-resource-definition.md | 无 |
| 4 | 关卡配置数据 | Core | MVP | **Approved** | design/gdd/level-config-data.md | 无 |
| 5 | 输入处理系统 | Core | MVP | **Approved** | design/gdd/input-handler.md | 无 |
| 6 | 方块放置与消除 | Gameplay | MVP | **Approved** | design/gdd/block-placement-elimination.md | 棋盘状态管理, 方块形状库, 输入处理系统 |
| 7 | 方块候选区 | Gameplay | MVP | **Approved**（5 次评审累计 32 Blocking 全部修复；2026-04-29 第 5 次修订验证 APPROVED）| design/gdd/candidate-area.md | 方块形状库, 输入处理系统, 棋盘状态管理 |
| 8 | 棋盘满/软失败 | Gameplay | MVP | Not Started | — | 棋盘状态管理 |
| 9 | 颜色资源生成 | Gameplay | MVP | Not Started | — | 颜色/资源类型定义, 方块放置与消除 |
| 10 | 资源计数追踪 ★ | Gameplay | MVP | Not Started | — | 颜色资源生成 |
| 11 | 资源配额目标 | Gameplay | MVP | Not Started | — | 资源计数追踪, 关卡配置数据 |
| 12 | 胜利条件判定 ★ | Gameplay | MVP | Not Started | — | 资源配额目标 |
| 13 | 玩家进度存档 ★ | Persistence | MVP | Not Started | — | 胜利条件判定 |
| 14 | 线性地图导航 | Gameplay | MVP | Not Started | — | 玩家进度存档, 关卡配置数据 |
| 15 | 游戏主 HUD | UI | MVP | Not Started | — | 资源计数追踪, 资源配额目标, 方块候选区 |
| 16 | 方块消除反馈 | UI | MVP | Not Started | — | 方块放置与消除, 颜色资源生成 |
| 17 | 过关仪式演出 | UI | MVP | Not Started | — | 胜利条件判定, 游戏主 HUD |
| 18 | 地图 UI | UI | MVP | Not Started | — | 线性地图导航 |
| 19 | 场景转换系统 | Core | MVP | Not Started | — | 过关仪式演出, 地图 UI |
| 20 | 设置/暂停 | Meta | MVP | Not Started | — | 无（独立） |
| 21 | 节点类型路由（inferred）| Gameplay | Vertical Slice | Not Started | — | 资源计数追踪 |
| 22 | 难度递进（inferred）| Gameplay | Vertical Slice | Not Started | — | 关卡配置数据, 胜利条件判定 |
| 23 | 音频系统 | Audio | Vertical Slice | Not Started | — | 方块消除反馈, 过关仪式演出 |
| 24 | 新手引导（inferred）| Meta | Vertical Slice | Not Started | — | 方块放置与消除, 游戏主 HUD |
| 25 | 色盲辅助模式（inferred）| Meta | Vertical Slice | Not Started | — | 游戏主 HUD, 颜色/资源类型定义 |
| 26 | 历史碎片系统 | Narrative | Alpha | Not Started | — | 线性地图导航, 玩家进度存档 |
| 27 | 飞船外观解锁 | Progression | Alpha | Not Started | — | 玩家进度存档 |

---

## Categories

| 类别 | 描述 |
|------|------|
| **Core** | 所有其他系统依赖的基础层（数据结构、输入、场景管理）|
| **Gameplay** | 让游戏好玩的核心机制（消除、资源、配额、地图）|
| **Persistence** | 会话间状态持久化（存档、读档）|
| **UI** | 玩家面向的信息显示与反馈（HUD、动画、过渡）|
| **Audio** | 音效与音乐系统 |
| **Narrative** | 故事与世界观传递（碎片叙事）|
| **Progression** | 玩家长期激励（外观解锁）|
| **Meta** | 核心循环外的辅助系统（教学、无障碍、设置）|

---

## Priority Tiers

| 层级 | 定义 | 里程碑 |
|------|------|-------|
| **MVP** | 核心循环运转所必需的系统（20 个）| 2-3 周，5 关卡可玩 |
| **Vertical Slice** | 完整体验所需的补充系统（+5 个）| 4-6 周，完整过关仪式 |
| **Alpha** | 全部功能的粗糙实现（+2 个）| 8-12 周，叙事与外观 |

---

## Dependency Map

### Foundation 层（无依赖，最先设计）

1. **棋盘状态管理** — N×M 网格的数据基础，所有游戏逻辑的载体
2. **方块形状库** — 所有可放置形状的定义，无此则无法放置任何方块
3. **颜色/资源类型定义** — 蓝/红/金到燃料/齿轮/矿石的映射枚举表
4. **关卡配置数据** — 每关配额目标与参数的外部配置层
5. **输入处理系统** — 触控拖放事件捕获，MVP 的主要手感挑战

### Core 层（依赖 Foundation）

6. **方块放置与消除** — 依赖：棋盘状态管理, 方块形状库, 输入处理系统
7. **方块候选区** — 依赖：方块形状库, 输入处理系统
8. **棋盘满/软失败** — 依赖：棋盘状态管理
9. **颜色资源生成** — 依赖：颜色/资源类型定义, 方块放置与消除
10. **资源计数追踪 ★** — 依赖：颜色资源生成

### Feature 层（依赖 Core）

11. **资源配额目标** — 依赖：资源计数追踪, 关卡配置数据
12. **胜利条件判定 ★** — 依赖：资源配额目标
13. **玩家进度存档 ★** — 依赖：胜利条件判定
14. **线性地图导航** — 依赖：玩家进度存档, 关卡配置数据
15. **节点类型路由** — 依赖：资源计数追踪
16. **难度递进** — 依赖：关卡配置数据, 胜利条件判定

### Meta 层（依赖 Feature）

17. **历史碎片系统** — 依赖：线性地图导航, 玩家进度存档
18. **飞船外观解锁** — 依赖：玩家进度存档

### Presentation 层（依赖 Gameplay）

19. **游戏主 HUD** — 依赖：资源计数追踪, 资源配额目标, 方块候选区
20. **方块消除反馈** — 依赖：方块放置与消除, 颜色资源生成
21. **过关仪式演出** — 依赖：胜利条件判定, 游戏主 HUD
22. **地图 UI** — 依赖：线性地图导航
23. **场景转换系统** — 依赖：过关仪式演出, 地图 UI

### Polish 层（依赖 Presentation）

24. **音频系统** — 依赖：方块消除反馈, 过关仪式演出
25. **新手引导** — 依赖：方块放置与消除, 游戏主 HUD
26. **设置/暂停** — 依赖：音频系统
27. **色盲辅助模式** — 依赖：游戏主 HUD, 颜色/资源类型定义

---

## Recommended Design Order

| 顺序 | 系统 | 优先级 | 层级 | 参考代理 | 工作量 |
|------|------|--------|------|---------|--------|
| 1 | 棋盘状态管理 | MVP | Foundation | game-designer + godot-gdscript-specialist | S |
| 2 | 方块形状库 | MVP | Foundation | game-designer | S |
| 3 | 颜色/资源类型定义 | MVP | Foundation | game-designer | S |
| 4 | 关卡配置数据 | MVP | Foundation | game-designer | S |
| 5 | 输入处理系统 | MVP | Foundation | game-designer + godot-specialist | M |
| 6 | 方块放置与消除 | MVP | Core | game-designer | M |
| 7 | 方块候选区 | MVP | Core | game-designer | S |
| 8 | 棋盘满/软失败 | MVP | Core | game-designer | S |
| 9 | 颜色资源生成 | MVP | Core | game-designer | S |
| 10 | 资源计数追踪 ★ | MVP | Core | game-designer + systems-designer | M |
| 11 | 资源配额目标 | MVP | Feature | game-designer + systems-designer | M |
| 12 | 胜利条件判定 ★ | MVP | Feature | game-designer | S |
| 13 | 玩家进度存档 ★ | MVP | Feature | game-designer + godot-specialist | M |
| 14 | 线性地图导航 | MVP | Meta | game-designer | M |
| 15 | 游戏主 HUD | MVP | Presentation | game-designer + ux-designer | M |
| 16 | 方块消除反馈 | MVP | Presentation | game-designer + art-director | M |
| 17 | 过关仪式演出 | MVP | Presentation | game-designer + art-director | L |
| 18 | 地图 UI | MVP | Presentation | game-designer + ux-designer | M |
| 19 | 场景转换系统 | MVP | Presentation | game-designer | S |
| 20 | 设置/暂停 | MVP | Polish | game-designer | S |
| 21 | 节点类型路由 | Vertical Slice | Feature | game-designer + economy-designer | M |
| 22 | 难度递进 | Vertical Slice | Feature | game-designer + systems-designer | M |
| 23 | 音频系统 | Vertical Slice | Polish | game-designer + audio-director | M |
| 24 | 新手引导 | Vertical Slice | Polish | game-designer + ux-designer | M |
| 25 | 色盲辅助模式 | Vertical Slice | Polish | game-designer + accessibility-specialist | S |
| 26 | 历史碎片系统 | Alpha | Meta | game-designer + narrative-director | L |
| 27 | 飞船外观解锁 | Alpha | Progression | game-designer + economy-designer | M |

*工作量：S = 1 次会话，M = 2-3 次会话，L = 4+ 次会话*

---

## Circular Dependencies

无循环依赖。依赖图为单向有向无环图（DAG）。

---

## High-Risk Systems

| 系统 | 风险类型 | 风险描述 | 缓解策略 |
|------|---------|---------|---------|
| 输入处理系统 | 技术 | 触控拖放的精确落点判定和手感调优是 Godot 初学者的主要难关 | 第一个进入原型验证，参考 Godot 4.6 Input 文档 |
| 资源计数追踪 ★ | 设计+技术 | 4 个下游系统的共同数据源；接口设计错误会引发全局重构 | GDD 中明确定义信号接口和事件总线协议 |
| 过关仪式演出 | 技术+工作量 | 飞船动画+粒子+场景转换是 Godot 初学者学习曲线最陡处；动画量随关卡线性增长 | MVP 只做最简版（飞船前进 + 淡入淡出），完整仪式留垂直切片 |
| 颜色资源生成 | 设计 | 资源策略层是否对休闲玩家过于复杂尚未验证 | MVP 原型测试后决定是否简化（2 种颜色 → 1 种颜色 fallback）|

---

## Progress Tracker

| 指标 | 数量 |
|------|------|
| 已识别系统总数 | 27 |
| 已启动设计文档 | 8 |
| 已审阅设计文档 | 7 |
| 已批准设计文档 | 6 |
| MVP 系统已设计 | 8 / 20（#5 Approved，#7 Revised）|
| Vertical Slice 系统已设计 | 0 / 5 |
| Alpha 系统已设计 | 0 / 2 |

---

## Next Steps

- [ ] 运行 `/design-system 方块放置与消除` 开始第一个 GDD（建议先合并设计 Foundation 层数据系统）
- [ ] 运行 `/prototype 输入处理系统` 尽早验证触控手感
- [ ] 运行 `/design-review design/gdd/[system].md` 在每个 GDD 完成后验证质量
- [ ] MVP 系统全部设计完成后运行 `/gate-check pre-production`
