# Story 004 — 非法状态防护 Debug 行为手动验证

> **Story**: production/epics/board-state-management/story-004-illegal-state-guard.md
> **AC 覆盖**: AC-05b（Debug 触发 assert(false) 中断进程）+ AC-06 Debug 部分
> **状态**: PENDING — 待 Debug headless 导出包就绪后手动执行
> **创建日期**: 2026-05-06
> **验证人**: 待填写
> **验证日期**: 待填写

---

## 背景

Story 004 的生产代码 `BoardState.set_cell` 在两种 MVP 非法 CellState 上执行
`push_error → assert(false) → return`：

- `occupied=true, color=NONE`（[board_state.gd:106-112](../../../src/core/board_state/board_state.gd#L106)）
- `occupied=false, color≠NONE`（[board_state.gd:113-119](../../../src/core/board_state/board_state.gd#L113)）

`assert(false)` 在 Godot Release 构建中是空操作（push_error 仍然执行 + return 拒绝
写入），由 Release 自动化测试 [board_illegal_state_test.gd](../../../tests/unit/board_state/board_illegal_state_test.gd)
覆盖。

`assert(false)` 在 **Godot Debug** 构建中会**中止进程**，CI 必须跳过。本文档记录
此 Debug 行为的手动验证流程。

---

## 验证环境要求

| 项 | 值 |
|---|---|
| Godot 版本 | 4.6 |
| 构建类型 | **Debug** export template（非 Release）|
| 运行模式 | headless 或 GUI 均可 |
| 平台 | macOS / Linux / Windows 任一 |
| 前置 | GdUnit4 addon 已安装（依赖项目级 tech debt 解决）|

---

## 验证项 1 — AC-05b：occupied=true + color=NONE Debug 中断

### 前置条件
- 项目以 Debug 构建启动
- BoardState 已初始化（如 `board.initialize(8, 8)`）
- 目标格 `(0, 0)` 当前为空白默认状态

### 步骤
1. 在 Godot Debug 构建（编辑器或导出包）下，构造一段触发非法写入的脚本：
   ```gdscript
   var board := BoardState.new()
   board.initialize(8, 8)
   board.set_cell(0, 0, CellState.new(true, CellState.CellColor.NONE))
   print("应当不会到这里")  # 此行在 Debug 下不应被执行
   ```
2. 运行该脚本（`godot --headless --script <path>` 或在编辑器中执行）。
3. 观察输出与退出码。

### 预期结果
- stderr 包含 `BoardState.set_cell 非法: occupied=true, color=NONE 在 MVP 阶段非法 (0, 0)`（push_error 输出）
- stderr 包含 `BoardState.set_cell: occupied=true + color=NONE 非法组合`（assert message）
- 进程**异常退出**（exit code ≠ 0）
- `print("应当不会到这里")` **未**输出

### 实际结果
- 输出片段：`待填写`
- 退出码：`待填写`
- 通过判定：☐ 通过 ☐ 失败

---

## 验证项 2 — AC-06 Debug：occupied=false + color≠NONE Debug 中断

### 前置条件
- 项目以 Debug 构建启动
- 目标格 `(2, 2)` 已写入合法状态 `(true, BLUE)`

### 步骤
1. 在 Godot Debug 构建下，构造：
   ```gdscript
   var board := BoardState.new()
   board.initialize(8, 8)
   board.set_cell(2, 2, CellState.new(true, CellState.CellColor.BLUE))
   board.set_cell(2, 2, CellState.new(false, CellState.CellColor.BLUE))  # 非法
   print("应当不会到这里")
   ```
2. 运行并观察输出与退出码。

### 预期结果
- stderr 包含 `BoardState.set_cell 非法: occupied=false 但 color≠NONE (2, 2)`
- stderr 包含 `BoardState.set_cell: occupied=false + color≠NONE 非法组合`
- 进程异常退出（exit code ≠ 0）
- `print("应当不会到这里")` 未输出

### 实际结果
- 输出片段：`待填写`
- 退出码：`待填写`
- 通过判定：☐ 通过 ☐ 失败

---

## 验证项 3（回归）— Release 行为不中断

### 前置条件
- 项目以 **Release** export template 启动（非 Debug）

### 步骤
1. 用相同脚本（验证项 1）在 Release 构建下运行。
2. 观察输出。

### 预期结果
- stderr 包含 push_error 消息（push_error 在 Release 下仍执行）
- stderr **不**包含 assert message（assert 在 Release 下被剥离）
- 进程**正常继续**：`print("应当不会到这里")` **被**输出
- 后续 `board.get_cell(0, 0).occupied` 返回 `false`（旧值保留）

### 实际结果
- 输出片段：`待填写`
- 通过判定：☐ 通过 ☐ 失败

---

## 综合签字

| 项 | 验证人 | 日期 | 结果 |
|---|---|---|---|
| AC-05b Debug 中断 | 待填写 | 待填写 | ☐ PASS ☐ FAIL |
| AC-06 Debug 中断 | 待填写 | 待填写 | ☐ PASS ☐ FAIL |
| Release 回归不中断 | 待填写 | 待填写 | ☐ PASS ☐ FAIL |

---

## 注意

- 此验证 **依赖 Godot Debug export template** 与 GdUnit4 addon 的安装；当前
  项目层面 GdUnit4 尚未安装（见 active.md 项目级 tech debt）。
- 完成后请将本文件 Status 改为 `VERIFIED` 并填写综合签字表，更新 Story 004 的
  Completion Notes 引用此文件。
