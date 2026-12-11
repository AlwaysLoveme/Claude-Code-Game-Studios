## ShapeLibrary 形状池初始化与 RNG 接口单元测试。
##
## 覆盖 Story 002 AC-01（形状池大小与格数分布）、
##         AC-2（颜色权重表初始化）、
##         AC-3（RNG 确定性种子）。
## 测试环境：GdUnit4 headless，ShapeLibrary extends Node，_ready() 通过 add_child 触发。
class_name ShapePoolInitTest extends GdUnitTestSuite


# ---------------------------------------------------------------------------
# 辅助：构造并加入场景树，触发 _ready()
# ---------------------------------------------------------------------------

func _make_library() -> ShapeLibrary:
	var lib := ShapeLibrary.new()
	# auto_free 注册自动释放；add_child 将节点加入 GdUnitTestSuite 场景树，触发 _ready()
	add_child(auto_free(lib))
	return lib


# ---------------------------------------------------------------------------
# AC-01：形状池大小为 10，格数分布为 [1,2,2,3,3,4,4,4,4,4]
# ---------------------------------------------------------------------------

## AC-01：_ready() 后形状池恰好包含 10 种 Polyomino。
func test_shape_library_ready_pool_size_is_ten() -> void:
	# Arrange / Act
	var lib := _make_library()

	# Assert
	assert_int(lib._get_shape_pool_size_for_test()).is_equal(10)


## AC-01：格数分布完整验证——每个 ID 的格数与 GDD R2 表格一致。
func test_shape_library_ready_cell_count_distribution_matches_gdd() -> void:
	# Arrange
	var expected_counts: Array[int] = [1, 2, 2, 3, 3, 4, 4, 4, 4, 4]

	# Act
	var lib := _make_library()

	# Assert
	assert_int(lib._get_shape_pool_size_for_test()).is_equal(expected_counts.size())
	for idx: int in expected_counts.size():
		assert_int(lib._get_shape_cell_count_for_test(idx)).is_equal(
			expected_counts[idx]
		)


## AC-01 精确验证：ID 5、6、7（ADR 历史有笔误记录）均为 4 格。
func test_shape_library_ready_ids_5_6_7_are_four_cells() -> void:
	# Arrange / Act
	var lib := _make_library()

	# Assert — 特别验证曾有笔误的三个 ID
	assert_int(lib._get_shape_cell_count_for_test(5)).is_equal(4)
	assert_int(lib._get_shape_cell_count_for_test(6)).is_equal(4)
	assert_int(lib._get_shape_cell_count_for_test(7)).is_equal(4)


# ---------------------------------------------------------------------------
# AC-2：颜色权重表初始化
# ---------------------------------------------------------------------------

## AC-2：颜色权重表 keys 恰为 {1, 2}，不含 key 0（NONE）。
func test_shape_library_ready_color_weights_keys_are_blue_and_red_only() -> void:
	# Arrange / Act
	var lib := _make_library()
	var weights: Dictionary = lib._get_color_weights_for_test()

	# Assert — 恰好 2 个 key
	assert_int(weights.size()).is_equal(2)
	# Assert — 含 BLUE(1) 和 RED(2)
	assert_bool(weights.has(int(CellState.CellColor.BLUE))).is_true()
	assert_bool(weights.has(int(CellState.CellColor.RED))).is_true()
	# Assert — 不含 NONE(0)
	assert_bool(weights.has(int(CellState.CellColor.NONE))).is_false()


## AC-2：BLUE 和 RED 权重值均为 0.5。
func test_shape_library_ready_color_weights_values_are_half() -> void:
	# Arrange / Act
	var lib := _make_library()
	var weights: Dictionary = lib._get_color_weights_for_test()

	# Assert
	assert_float(weights[int(CellState.CellColor.BLUE)]).is_equal(0.5)
	assert_float(weights[int(CellState.CellColor.RED)]).is_equal(0.5)


## AC-2：key 类型为 int（而非 CellColor 枚举或其他类型），可用整数字面量直接访问。
func test_shape_library_ready_color_weights_keys_are_int_type() -> void:
	# Arrange / Act
	var lib := _make_library()
	var weights: Dictionary = lib._get_color_weights_for_test()

	# Assert — 字典中实际存储的每个 key 类型均为 TYPE_INT（断言实现，非恒真表达式）
	for key in weights.keys():
		assert_int(typeof(key)).is_equal(TYPE_INT)
	# Assert — int 字面量可直接索引，间接确认 key 为 int 而非 String/枚举包装
	assert_float(weights[1]).is_equal(0.5)
	assert_float(weights[2]).is_equal(0.5)


# ---------------------------------------------------------------------------
# AC-3：RNG 确定性种子
# ---------------------------------------------------------------------------

## AC-3：两实例各 set_rng_seed(42) 后，连续两次 randi() 结果完全一致（确定性奠基）。
func test_shape_library_set_rng_seed_same_seed_produces_same_sequence() -> void:
	# Arrange
	var lib_a := _make_library()
	var lib_b := _make_library()

	# Act
	lib_a.set_rng_seed(42)
	lib_b.set_rng_seed(42)

	# Assert — 两个独立实例相同种子产生相同序列
	assert_int(lib_a._rng.randi()).is_equal(lib_b._rng.randi())
	assert_int(lib_a._rng.randi()).is_equal(lib_b._rng.randi())


## AC-3：不同种子产生不同 randi() 序列（种子确实生效，非固定值）。
func test_shape_library_set_rng_seed_different_seeds_produce_different_randi() -> void:
	# Arrange
	var lib_a := _make_library()
	var lib_b := _make_library()

	# Act
	lib_a.set_rng_seed(42)
	lib_b.set_rng_seed(99)

	# Assert — 比较两次 randi 配对序列（碰撞概率 2^64 分之一，消除单值理论偶发失败）
	var seq_a: Array[int] = [lib_a._rng.randi(), lib_a._rng.randi()]
	var seq_b: Array[int] = [lib_b._rng.randi(), lib_b._rng.randi()]
	assert_bool(seq_a != seq_b).is_true()
