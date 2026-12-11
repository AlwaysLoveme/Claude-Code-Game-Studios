# GdUnit4 test runner — DEPRECATED (2026-06-21)
#
# 此自定义 runner 基于 GdUnit4 v5 的内部路径（res://addons/gdunit4/GdUnitRunner.gd），
# 在 v6.1.3 中已不存在。请改用 GdUnit4 v6 官方 CLI 工具：
#
#   godot --headless --path . -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd \
#         --ignoreHeadlessMode -a res://tests/unit -a res://tests/integration
#
# 说明：v6.x 默认拒绝 headless（防 UI 输入测试误跑）；本项目测试均为纯 Logic/Integration，
# 故加 --ignoreHeadlessMode。CI 走 MikeSchulze/gdUnit4-action@v1（见 .github/workflows/tests.yml）。
extends SceneTree

func _init() -> void:
	push_error(
		"tests/gdunit4_runner.gd 已废弃（GdUnit4 v6）。请改用官方 CLI：" +
		"godot --headless --path . -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd " +
		"--ignoreHeadlessMode -a res://tests/unit -a res://tests/integration"
	)
	quit(1)
