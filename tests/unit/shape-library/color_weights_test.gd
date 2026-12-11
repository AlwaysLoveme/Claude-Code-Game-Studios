## ColorWeightsTest：ShapeLibrary.set_color_weights() 完整验收测试。
##
## 覆盖 Story 004 验收标准：
##   AC-03  权重生效（BLUE 0.7 / RED 0.3 → 统计占比 63%-77%）
##   AC-11  无效权重被拒绝，保留上次有效权重（空表 + 全非正）
##   AC-11  边界：全零权重也走 all-weights<=0 分支
##   AC-12  NONE(0) key 静默忽略，其余正常分布
##   AC-12  边界：仅 NONE key → 清洗后空 → 保留旧权重（I-1/I-2 闭环）
##   GOLD   透传：ShapeLibrary 不拦截 GOLD，三色均出现
##
## 项目级 Tech Debt（与 Story 003 AC-09 同款）：
##   headless 模式下 push_error 写入引擎日志，无法被 GdUnit4 的 assert_error 拦截。
##   因此 AC-11 相关测试仅断言**行为**（权重表不变 + get_shapes 正常返回），
##   不断言错误文本内容。文本正确性由 Code Review 和 Story 003 注释共同记录。
class_name ColorWeightsTest extends GdUnitTestSuite


# ---------------------------------------------------------------------------
# 辅助：构造并加入场景树，触发 _ready()（与 GetShapesTest 保持相同风格）
# ---------------------------------------------------------------------------

func _make_library() -> ShapeLibrary:
	var lib := ShapeLibrary.new()
	# auto_free 注册自动释放；add_child 将节点加入场景树，触发 _ready() 初始化形状池和默认权重
	add_child(auto_free(lib))
	return lib


## 辅助：统计 Array[ShapeData] 中各颜色的出现次数，返回 Dictionary（key=CellColor，value=int）。
func _count_colors(shapes: Array[ShapeData]) -> Dictionary:
	var counts: Dictionary = {}
	for shape: ShapeData in shapes:
		var c: int = int(shape.color)
		if counts.has(c):
			counts[c] += 1
		else:
			counts[c] = 1
	return counts


# ---------------------------------------------------------------------------
# AC-03：权重生效 —— BLUE 0.7 / RED 0.3 统计分布
# ---------------------------------------------------------------------------

## AC-03：seed=0，set_color_weights({BLUE:0.7, RED:0.3}) 后 get_shapes(1000)
## 中 BLUE 占比在 [0.63, 0.77]。
func test_set_color_weights_blue_heavy_blue_ratio_within_range() -> void:
	# Arrange
	var lib := _make_library()
	lib.set_rng_seed(0)
	lib.set_color_weights({
		int(CellState.CellColor.BLUE): 0.7,
		int(CellState.CellColor.RED):  0.3,
	})

	# Act
	var shapes: Array[ShapeData] = lib.get_shapes(1000)
	var counts: Dictionary = _count_colors(shapes)

	var blue_count: int = counts.get(int(CellState.CellColor.BLUE), 0)
	var red_count: int  = counts.get(int(CellState.CellColor.RED),  0)
	var none_count: int = counts.get(int(CellState.CellColor.NONE), 0)
	var gold_count: int = counts.get(int(CellState.CellColor.GOLD), 0)
	var blue_ratio: float = float(blue_count) / 1000.0

	# Assert — 无 NONE / GOLD
	assert_int(none_count).is_equal(0)
	assert_int(gold_count).is_equal(0)

	# Assert — 总和 == 1000
	assert_int(blue_count + red_count).is_equal(1000)

	# Assert — BLUE 占比 [63%, 77%]
	assert_float(blue_ratio).is_greater_equal(0.63)
	assert_float(blue_ratio).is_less_equal(0.77)


# ---------------------------------------------------------------------------
# AC-11：无效权重被拒绝，保留上次有效权重
# ---------------------------------------------------------------------------

## AC-11：set_color_weights({}) 不改变权重表。
## 注意：push_error 文本（"empty weights dictionary"）的捕获验证为项目级 tech debt。
## headless 模式下 push_error 写入引擎日志，GdUnit4 无法拦截。
## 本测试仅断言行为：权重表保持默认 {1:0.5, 2:0.5}。
func test_set_color_weights_empty_dict_does_not_change_weights() -> void:
	# Arrange
	var lib := _make_library()
	var default_weights: Dictionary = lib._get_color_weights_for_test()

	# Act
	lib.set_color_weights({})

	# Assert — 权重表未改变
	var weights_after: Dictionary = lib._get_color_weights_for_test()
	assert_int(weights_after.size()).is_equal(default_weights.size())
	for key: Variant in default_weights:
		assert_bool(weights_after.has(key)).is_true()
		assert_float(float(weights_after[key])).is_equal_approx(float(default_weights[key]), 0.001)


## AC-11：set_color_weights({BLUE:-1.0}) 不改变权重表（全非正）。
## 注意：push_error 文本（"all weights are <= 0"）的捕获验证为项目级 tech debt（同上）。
## 本测试仅断言行为：权重表保持默认 {1:0.5, 2:0.5}。
func test_set_color_weights_all_negative_does_not_change_weights() -> void:
	# Arrange
	var lib := _make_library()
	var default_weights: Dictionary = lib._get_color_weights_for_test()

	# Act
	lib.set_color_weights({int(CellState.CellColor.BLUE): -1.0})

	# Assert — 权重表未改变
	var weights_after: Dictionary = lib._get_color_weights_for_test()
	assert_int(weights_after.size()).is_equal(default_weights.size())
	for key: Variant in default_weights:
		assert_bool(weights_after.has(key)).is_true()
		assert_float(float(weights_after[key])).is_equal_approx(float(default_weights[key]), 0.001)


## AC-11：无效权重被拒绝后，get_shapes(10) 仍正常返回 10 个 ShapeData。
func test_set_color_weights_invalid_then_get_shapes_still_works() -> void:
	# Arrange
	var lib := _make_library()
	lib.set_color_weights({})                                    # 无效：空表
	lib.set_color_weights({int(CellState.CellColor.BLUE): -1.0}) # 无效：全非正

	# Act
	var shapes: Array[ShapeData] = lib.get_shapes(10)

	# Assert — 正常返回 10 个
	assert_int(shapes.size()).is_equal(10)


## AC-11 边界：全零权重表 {BLUE:0.0, RED:0.0} 也不改变权重（走 all-weights<=0 分支）。
func test_set_color_weights_all_zero_does_not_change_weights() -> void:
	# Arrange
	var lib := _make_library()
	var default_weights: Dictionary = lib._get_color_weights_for_test()

	# Act
	lib.set_color_weights({
		int(CellState.CellColor.BLUE): 0.0,
		int(CellState.CellColor.RED):  0.0,
	})

	# Assert — 权重表未改变
	var weights_after: Dictionary = lib._get_color_weights_for_test()
	assert_int(weights_after.size()).is_equal(default_weights.size())
	for key: Variant in default_weights:
		assert_bool(weights_after.has(key)).is_true()
		assert_float(float(weights_after[key])).is_equal_approx(float(default_weights[key]), 0.001)


# ---------------------------------------------------------------------------
# AC-12：NONE(0) key 静默忽略，其余正常分布
# ---------------------------------------------------------------------------

## AC-12：seed=0，set_color_weights({0:99.0, BLUE:1.0, RED:1.0}) 后 get_shapes(1000)
## 中不出现 NONE，BLUE/RED 各约 50%（容差 ±5%）。
func test_set_color_weights_none_key_ignored_no_none_in_output() -> void:
	# Arrange
	var lib := _make_library()
	lib.set_rng_seed(0)
	lib.set_color_weights({
		0:                              99.0,   # NONE key，必须被静默忽略
		int(CellState.CellColor.BLUE):   1.0,
		int(CellState.CellColor.RED):    1.0,
	})

	# Act
	var shapes: Array[ShapeData] = lib.get_shapes(1000)
	var counts: Dictionary = _count_colors(shapes)

	var blue_count: int = counts.get(int(CellState.CellColor.BLUE), 0)
	var red_count: int  = counts.get(int(CellState.CellColor.RED),  0)
	var none_count: int = counts.get(int(CellState.CellColor.NONE), 0)

	# Assert — 无 NONE
	assert_int(none_count).is_equal(0)

	# Assert — BLUE + RED == 1000
	assert_int(blue_count + red_count).is_equal(1000)

	# Assert — BLUE/RED 各约 50%（容差 ±5%）
	var blue_ratio: float = float(blue_count) / 1000.0
	assert_float(blue_ratio).is_greater_equal(0.45)
	assert_float(blue_ratio).is_less_equal(0.55)


## AC-12 边界（I-1/I-2 闭环）：仅 {0:99.0}（全 NONE）→ 清洗后空 → 保留旧权重。
## 证明 _color_weights 永不为空/全零，从源头防止 _pick_weighted_color 的
## keys()[0] 越界与 total=0 静默错误（ADR-0006 不变量保障）。
func test_set_color_weights_only_none_key_preserves_old_weights() -> void:
	# Arrange
	var lib := _make_library()
	var default_weights: Dictionary = lib._get_color_weights_for_test()

	# Act — 传入只含 NONE(0) 的表，清洗后应为空
	lib.set_color_weights({0: 99.0})

	# Assert — 权重表保持默认（不变量保障）
	var weights_after: Dictionary = lib._get_color_weights_for_test()
	assert_int(weights_after.size()).is_equal(default_weights.size())
	for key: Variant in default_weights:
		assert_bool(weights_after.has(key)).is_true()
		assert_float(float(weights_after[key])).is_equal_approx(float(default_weights[key]), 0.001)


# ---------------------------------------------------------------------------
# GOLD 透传：ShapeLibrary 不拦截 GOLD，三色均出现
# ---------------------------------------------------------------------------

## GOLD 透传（TR-shape-008）：seed=0，set_color_weights({BLUE:0.33, RED:0.33, GOLD:0.34})
## 后 get_shapes(1000) 中 BLUE / RED / GOLD 三色各占比 > 0。
## ShapeLibrary 自身无 GOLD 过滤逻辑；MVP 阶段 GOLD 不出现由关卡加载器控制。
func test_set_color_weights_gold_passthrough_all_three_colors_appear() -> void:
	# Arrange
	var lib := _make_library()
	lib.set_rng_seed(0)
	lib.set_color_weights({
		int(CellState.CellColor.BLUE): 0.33,
		int(CellState.CellColor.RED):  0.33,
		int(CellState.CellColor.GOLD): 0.34,
	})

	# Act
	var shapes: Array[ShapeData] = lib.get_shapes(1000)
	var counts: Dictionary = _count_colors(shapes)

	var blue_count: int = counts.get(int(CellState.CellColor.BLUE), 0)
	var red_count: int  = counts.get(int(CellState.CellColor.RED),  0)
	var gold_count: int = counts.get(int(CellState.CellColor.GOLD), 0)
	var none_count: int = counts.get(int(CellState.CellColor.NONE), 0)

	# Assert — 三色均出现（各占比 > 0）
	assert_int(blue_count).is_greater(0)
	assert_int(red_count).is_greater(0)
	assert_int(gold_count).is_greater(0)

	# Assert — 无 NONE
	assert_int(none_count).is_equal(0)

	# Assert — 总和 == 1000
	assert_int(blue_count + red_count + gold_count).is_equal(1000)


# ---------------------------------------------------------------------------
# 新权重立即生效（TR-shape-010：只存最后一次设置）
# ---------------------------------------------------------------------------

## TR-shape-010：set_color_weights 两次调用，只有最后一次生效。
## 先设 BLUE-only，再设 RED-only，最终 get_shapes(1000) 全为 RED。
func test_set_color_weights_last_call_wins() -> void:
	# Arrange
	var lib := _make_library()
	lib.set_rng_seed(0)
	lib.set_color_weights({int(CellState.CellColor.BLUE): 1.0})  # 第一次：仅 BLUE
	lib.set_color_weights({int(CellState.CellColor.RED):  1.0})  # 第二次：仅 RED（覆盖）

	# Act
	var shapes: Array[ShapeData] = lib.get_shapes(1000)
	var counts: Dictionary = _count_colors(shapes)

	var red_count: int  = counts.get(int(CellState.CellColor.RED),  0)
	var blue_count: int = counts.get(int(CellState.CellColor.BLUE), 0)

	# Assert — 全为 RED，无 BLUE
	assert_int(red_count).is_equal(1000)
	assert_int(blue_count).is_equal(0)
