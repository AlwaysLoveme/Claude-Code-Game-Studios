# GdUnit4 安装说明

> **状态**：未安装 — 测试代码已就绪但运行需要先装 addon
> **影响**：所有 `tests/unit/**/*_test.gd` 和 `tests/integration/**/*_test.gd` 在 GdUnit4 装好之前**无法运行**
> **CI**：`.github/workflows/tests.yml` 默认调用 `tests/gdunit4_runner.gd`，addon 缺失会致 CI 失败 — 安装前 CI 跳过测试任务

## 快速安装（推荐）

### 通过 Godot 编辑器 AssetLib（最简）

1. 打开 Godot 4.6 → 加载本项目（`File → Open Project → Browse → Claude-Code-Game-Studios/project.godot`）
2. 顶部菜单 → **AssetLib**
3. 搜索 `GdUnit4`
4. 选择 **GdUnit4 - GDScript Testing Framework**（作者：MikeSchulze）
5. 点 **Download** → 等待完成 → 点 **Install**
6. **启用插件**：`Project → Project Settings → Plugins → GdUnit4 ✓`
7. **重启 Godot 编辑器**
8. 验证：项目根目录出现 `addons/gdunit4/` 目录

### 通过 Git Submodule（CI 友好，可选）

```bash
git submodule add https://github.com/MikeSchulze/gdUnit4.git addons/gdunit4
git commit -m "deps: GdUnit4 测试框架 (submodule)"
```

## 验证安装

### 1. 编辑器内运行（最直观）

- 项目加载完成后，底部面板出现 **GdUnit4** 标签
- 选择 `tests/unit/board_state/cell_state_test.gd` → 点 **Run**
- 4 个测试应全部 PASS：
  - `test_cell_state_default_constructor_returns_unoccupied_none`
  - `test_cell_state_parameterized_constructor_assigns_fields`
  - `test_cell_state_color_enum_integer_values_are_fixed`
  - `test_cell_state_can_instantiate_in_headless`

### 2. Headless 命令行运行（CI 模式）

```bash
godot --headless --script tests/gdunit4_runner.gd
```

成功输出片段：
```
[GdUnit4] Running tests...
[PASSED] CellStateTest::test_cell_state_default_constructor_returns_unoccupied_none
[PASSED] CellStateTest::test_cell_state_parameterized_constructor_assigns_fields
[PASSED] CellStateTest::test_cell_state_color_enum_integer_values_are_fixed
[PASSED] CellStateTest::test_cell_state_can_instantiate_in_headless

Total: 4, Passed: 4, Failed: 0
```

## 常见问题

| 问题 | 解决 |
|------|------|
| `GdUnit4 not found. Install via AssetLib or addons/.` | addon 未安装；按上述步骤安装 |
| 编辑器找不到 `class_name CellStateTest` | 重启编辑器让 GDScript 解析器扫描新文件 |
| `addons/gdunit4/GdUnitRunner.gd` 路径不存在 | 安装失败；删除 `addons/gdunit4/` 后重装 |
| AssetLib 下载慢 / 失败 | 改用 git submodule 路径 |

## 不要做的事

- **不要**手动复制 GdUnit4 源码到 `addons/`（会破坏插件元数据）
- **不要**忽略 GdUnit4 启用步骤（仅下载未启用 = 测试 runner 找不到 framework）
- **不要**把 `addons/gdunit4/` 提交到仓库主分支（已在 `.gitignore` 排除；用 submodule 或 AssetLib 各开发者本地装）

## 相关文档

- 项目测试约定：`tests/README.md`
- 测试命名规范：`.claude/rules/test-standards.md`
- CI 配置：`.github/workflows/tests.yml`
- GdUnit4 官方：https://github.com/MikeSchulze/gdUnit4
