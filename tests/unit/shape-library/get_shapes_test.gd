## GetShapesTest：ShapeLibrary.get_shapes() 核心功能单元测试。
##
## 覆盖 Story 003 验收标准：
##   AC-02 默认颜色权重统计分布（BLUE 占比 45-55%，seed=0 确定性）
##   AC-07 count 边界（3/1/0/5）
##   AC-08 副本保护（修改返回 cells 不污染形状池）
##   AC-09 count<0 返回 []（push_error 文本验证为 tech debt）
##   AC-13 同实例两次调用状态推进不同；两独立实例同 seed 首次结果相同
class_name GetShapesTest extends GdUnitTestSuite


# ---------------------------------------------------------------------------
# 辅助：构造并加入场景树，触发 _ready()
# ---------------------------------------------------------------------------

func _make_library() -> ShapeLibrary:
	var lib := ShapeLibrary.new()
	# auto_free 注册自动释放；add_child 将节点加入 GdUnitTestSuite 场景树，触发 _ready()
	add_child(auto_free(lib))
	return lib


## 辅助：比较两个 ShapeData 的 cells（Array[Vector2i]）和 color 是否完全相同。
## ShapeData 是 Object，不能直接用 == 比较，需逐元素对比。
func _shape_data_equal(a: ShapeData, b: ShapeData) -> bool:
	if a.color != b.color:
		return false
	if a.cells.size() != b.cells.size():
		return false
	for i: int in a.cells.size():
		if a.cells[i] != b.cells[i]:
			return false
	return true


## 辅助：比较两个 Array[ShapeData] 是否完全相同（逐元素调用 _shape_data_equal）。
func _shape_array_equal(arr_a: Array[ShapeData], arr_b: Array[ShapeData]) -> bool:
	if arr_a.size() != arr_b.size():
		return false
	for i: int in arr_a.size():
		if not _shape_data_equal(arr_a[i], arr_b[i]):
			return false
	return true


# ---------------------------------------------------------------------------
# AC-07：count 边界——返回数量正确
# ---------------------------------------------------------------------------

## AC-07：get_shapes(3) 返回恰好 3 个 ShapeData。
func test_get_shapes_count_three_returns_three_elements() -> void:
	# Arrange
	var lib := _make_library()
	lib.set_rng_seed(1)

	# Act
	var result: Array[ShapeData] = lib.get_shapes(3)

	# Assert
	assert_int(result.size()).is_equal(3)


## AC-07：get_shapes(1) 返回恰好 1 个 ShapeData。
func test_get_shapes_count_one_returns_one_element() -> void:
	# Arrange
	var lib := _make_library()
	lib.set_rng_seed(1)

	# Act
	var result: Array[ShapeData] = lib.get_shapes(1)

	# Assert
	assert_int(result.size()).is_equal(1)


## AC-07：get_shapes(0) 合法返回空数组 []，不报错。
func test_get_shapes_count_zero_returns_empty_array() -> void:
	# Arrange
	var lib := _make_library()

	# Act
	var result: Array[ShapeData] = lib.get_shapes(0)

	# Assert
	assert_int(result.size()).is_equal(0)


## AC-07：get_shapes(5) 返回恰好 5 个 ShapeData（无截断）。
func test_get_shapes_count_five_returns_five_elements() -> void:
	# Arrange
	var lib := _make_library()
	lib.set_rng_seed(1)

	# Act
	var result: Array[ShapeData] = lib.get_shapes(5)

	# Assert
	assert_int(result.size()).is_equal(5)


# ---------------------------------------------------------------------------
# AC-09：count < 0 返回 []
# ---------------------------------------------------------------------------

## AC-09：get_shapes(-1) 返回空数组。
## 注意：push_error 文本（"count must be >= 0"）的捕获验证为项目级 tech debt。
## GdUnit4 headless 模式下 push_error 输出到引擎日志，无法被 assert_error 拦截。
## 本测试仅断言行为结果（返回 []）；文本验证与 board-state 系列保持同等处理方式。
func test_get_shapes_negative_count_returns_empty_array() -> void:
	# Arrange
	var lib := _make_library()

	# Act
	var result: Array[ShapeData] = lib.get_shapes(-1)

	# Assert
	assert_int(result.size()).is_equal(0)


# ---------------------------------------------------------------------------
# AC-08：副本保护——修改返回值不污染形状池
# ---------------------------------------------------------------------------

## AC-08：修改 get_shapes(1) 返回的 cells，形状池不被污染。
## 验证 _pick_random_shape().duplicate() + 新建 Array[Vector2i] 双重副本保护有效。
##
## 双重断言确保测试具备证伪能力：
##   ① 直接读取池内容（_get_shape_at_for_test）——若 _pick_random_shape 漏 duplicate
##      导致池被写穿，池格数分布会变（咬合第一层保护）。
##   ② 同 seed 复现抽取——若返回值与池脱钩失败，第二次抽取会携带污染（咬合第二层保护）。
func test_get_shapes_mutation_of_result_cells_does_not_pollute_pool() -> void:
	# Arrange
	var lib := _make_library()
	# R2 权威格数分布（10 种 Polyomino），污染后必须保持不变
	var expected_distribution: Array[int] = [1, 2, 2, 3, 3, 4, 4, 4, 4, 4]
	lib.set_rng_seed(7)

	# Act — 第一次抽取，记录原始 cells 长度
	var first_result: Array[ShapeData] = lib.get_shapes(1)
	var original_cell_count: int = first_result[0].cells.size()

	# 故意污染返回结果的 cells
	first_result[0].cells.append(Vector2i(99, 99))
	assert_int(first_result[0].cells.size()).is_equal(original_cell_count + 1)  # 确认污染生效

	# Assert ① — 直接读取池内容，确认整个形状池格数分布未被写穿（咬合第一层 duplicate 保护）
	for idx: int in expected_distribution.size():
		assert_int(lib._get_shape_at_for_test(idx).size()).is_equal(expected_distribution[idx])

	# Act — 重置 seed，复现同一形状
	lib.set_rng_seed(7)
	var second_result: Array[ShapeData] = lib.get_shapes(1)

	# Assert ② — 第二次抽取干净，cells 长度 == 原定义（咬合第二层数组隔离保护）
	assert_int(second_result[0].cells.size()).is_equal(original_cell_count)


# ---------------------------------------------------------------------------
# AC-02：默认颜色权重统计分布
# ---------------------------------------------------------------------------

## AC-02：seed=0 时 get_shapes(1000) 中 BLUE 占比在 [45%, 55%] 之间。
## 同时验证颜色仅含 BLUE/RED，不含 NONE/GOLD。
func test_get_shapes_default_color_weights_blue_ratio_within_range() -> void:
	# Arrange
	var lib := _make_library()
	lib.set_rng_seed(0)

	# Act
	var shapes: Array[ShapeData] = lib.get_shapes(1000)

	# Assert — 数量正确
	assert_int(shapes.size()).is_equal(1000)

	# 统计颜色分布
	var blue_count: int = 0
	var red_count: int = 0
	var none_count: int = 0
	var gold_count: int = 0
	for shape in shapes:
		match shape.color:
			CellState.CellColor.BLUE:
				blue_count += 1
			CellState.CellColor.RED:
				red_count += 1
			CellState.CellColor.NONE:
				none_count += 1
			CellState.CellColor.GOLD:
				gold_count += 1

	var blue_ratio: float = float(blue_count) / 1000.0

	# Assert — BLUE 占比 [45%, 55%]
	assert_float(blue_ratio).is_greater_equal(0.45)
	assert_float(blue_ratio).is_less_equal(0.55)

	# Assert — 无 NONE 和 GOLD
	assert_int(none_count).is_equal(0)
	assert_int(gold_count).is_equal(0)

	# Assert — BLUE + RED == 1000（无漏计）
	assert_int(blue_count + red_count).is_equal(1000)


# ---------------------------------------------------------------------------
# AC-13：RNG 状态推进与跨实例确定性
# ---------------------------------------------------------------------------

## AC-13：同一实例 set_rng_seed(42) 后，连续两次 get_shapes(3) 结果不同（状态推进）。
func test_get_shapes_same_instance_consecutive_calls_produce_different_results() -> void:
	# Arrange
	var lib := _make_library()
	lib.set_rng_seed(42)

	# Act
	var first: Array[ShapeData] = lib.get_shapes(3)
	var second: Array[ShapeData] = lib.get_shapes(3)

	# Assert — 两次结果不完全相同（RNG 状态已推进）
	assert_bool(_shape_array_equal(first, second)).is_false()


## AC-13：两个独立实例各自 set_rng_seed(42) 后，首次 get_shapes(3) 结果相同（确定性）。
func test_get_shapes_two_instances_same_seed_produce_same_first_result() -> void:
	# Arrange
	var lib_a := _make_library()
	var lib_b := _make_library()
	lib_a.set_rng_seed(42)
	lib_b.set_rng_seed(42)

	# Act
	var result_a: Array[ShapeData] = lib_a.get_shapes(3)
	var result_b: Array[ShapeData] = lib_b.get_shapes(3)

	# Assert — 相同种子首次结果完全相同
	assert_bool(_shape_array_equal(result_a, result_b)).is_true()
