# Test Infrastructure

**Engine**: Godot 4.6
**Test Framework**: GdUnit4
**CI**: `.github/workflows/tests.yml`
**Setup date**: 2026-04-22

## Directory Layout

```
tests/
  unit/           # 单元测试（公式、状态机、纯逻辑）
  integration/    # 跨系统测试和存读档往返测试
  smoke/          # /smoke-check 门控关键路径清单
  evidence/       # 截图记录和手动测试签署文件
```

## 运行测试

```bash
# 无头运行（CI / 本地）
godot --headless --script tests/gdunit4_runner.gd

# 编辑器内运行
# 底部面板 → GdUnit4 → Run All
```

## 安装 GdUnit4

1. 打开 Godot → AssetLib → 搜索 "GdUnit4" → 下载并安装
2. 启用插件：Project → Project Settings → Plugins → GdUnit4 ✓
3. 重启编辑器
4. 确认 `res://addons/gdunit4/` 目录存在

## 测试命名规范

- **文件**: `[system]_[feature]_test.gd`
- **函数**: `test_[scenario]_[expected]()`
- **示例**: `board_state_placement_test.gd` → `test_place_block_occupied_returns_false()`

## Story 类型 → 测试证据对应

| Story 类型 | 必需证据 | 位置 |
|---|---|---|
| Logic | 自动化单元测试（必须通过）| `tests/unit/[system]/` |
| Integration | 集成测试 OR 游戏测试文档 | `tests/integration/[system]/` |
| Visual/Feel | 截图 + 主管签署 | `tests/evidence/` |
| UI | 手动步骤文档 OR 交互测试 | `tests/evidence/` |
| Config/Data | 烟雾测试通过 | `production/qa/smoke-*.md` |

## CI

每次向 `main` 推送和每个 Pull Request 时自动运行测试。
测试套件失败将阻止合并。
