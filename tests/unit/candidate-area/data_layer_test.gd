## CandidateArea 数据层单元测试。
##
## 覆盖 Story 001 验收标准：
##   AC-07  空槽查询：get_shape_at 对 null 槽返回 null，不报错
##   AC-08  多槽查询：get_all_shapes 返回正确非 null 子集，顺序保留
##   AC-09  初始化前保护：未 initialize 时所有槽查询返回 null，is_slot_empty 全 true
##   AC-15  get_all_shapes 副本保护：修改返回数组不影响内部状态
##   AC-16  get_shape_at 越界保护：越界索引返回 null，内部状态不变
##
## 项目级 Tech Debt（与 shape-library AC-09 同款）：
##   headless 模式下 push_warning 写入引擎日志，无法被 GdUnit4 断言拦截。
##   AC-16 相关测试仅断言行为（null 返回 + 状态未变），不断言警告文本内容。
##
## 测试环境：GdUnit4 v6.1.3 headless，Godot 4.7。
class_name DataLayerTest extends GdUnitTestSuite


# ---------------------------------------------------------------------------
# 辅助：构造 CandidateArea（Node 子类，加入场景树以备未来 _ready）
# ---------------------------------------------------------------------------

func _make_area() -> CandidateArea:
	var area := CandidateArea.new()
	# add_child + auto_free：加入场景树（兼容未来 _ready 逻辑），测试结束自动释放
	add_child(auto_free(area))
	return area


## 辅助：构造一个合法的 ShapeData 测试实例。
func _make_shape(color: CellState.CellColor) -> ShapeData:
	var cells: Array[Vector2i] = [Vector2i(0, 0)]
	return ShapeData.new(cells, color)


# ===========================================================================
# AC-07：空槽查询
# ===========================================================================

## AC-07：_set_slots_for_test([shape_a, null, shape_c]) 后，
## get_shape_at(1) 返回 null，不报错，不崩溃。
func test_candidate_area_get_shape_at_null_slot_returns_null() -> void:
	# Arrange
	var area := _make_area()
	var shape_a := _make_shape(CellState.CellColor.BLUE)
	var shape_c := _make_shape(CellState.CellColor.RED)
	area._set_slots_for_test([shape_a, null, shape_c])

	# Act
	var result: ShapeData = area.get_shape_at(1)

	# Assert
	assert_object(result).is_null()


## AC-07 边界：槽位 0 为 null，get_shape_at(0) 返回 null。
func test_candidate_area_get_shape_at_first_slot_null_returns_null() -> void:
	# Arrange
	var area := _make_area()
	var shape_b := _make_shape(CellState.CellColor.BLUE)
	var shape_c := _make_shape(CellState.CellColor.RED)
	area._set_slots_for_test([null, shape_b, shape_c])

	# Act
	var result: ShapeData = area.get_shape_at(0)

	# Assert
	assert_object(result).is_null()


## AC-07 边界：槽位 2 为 null，get_shape_at(2) 返回 null。
func test_candidate_area_get_shape_at_last_slot_null_returns_null() -> void:
	# Arrange
	var area := _make_area()
	var shape_a := _make_shape(CellState.CellColor.BLUE)
	var shape_b := _make_shape(CellState.CellColor.RED)
	area._set_slots_for_test([shape_a, shape_b, null])

	# Act
	var result: ShapeData = area.get_shape_at(2)

	# Assert
	assert_object(result).is_null()


# ===========================================================================
# AC-08：多槽查询
# ===========================================================================

## AC-08：[shape_a, null, shape_c] → get_all_shapes() 返回 size==2，
## 含 shape_a 和 shape_c，顺序保留（a 在 c 前），不含 null。
func test_candidate_area_get_all_shapes_sparse_slots_returns_non_null_subset() -> void:
	# Arrange
	var area := _make_area()
	var shape_a := _make_shape(CellState.CellColor.BLUE)
	var shape_c := _make_shape(CellState.CellColor.RED)
	area._set_slots_for_test([shape_a, null, shape_c])

	# Act
	var shapes: Array[ShapeData] = area.get_all_shapes()

	# Assert — 元素个数
	assert_array(shapes).has_size(2)
	# Assert — 内容正确（引用相同实例）
	assert_object(shapes[0]).is_equal(shape_a)
	assert_object(shapes[1]).is_equal(shape_c)


## AC-08 边界：全 null → get_all_shapes() 返回空数组。
func test_candidate_area_get_all_shapes_all_null_returns_empty_array() -> void:
	# Arrange
	var area := _make_area()
	area._set_slots_for_test([null, null, null])

	# Act
	var shapes: Array[ShapeData] = area.get_all_shapes()

	# Assert
	assert_array(shapes).is_empty()


## AC-08 边界：全非 null → get_all_shapes() 返回 size==3。
func test_candidate_area_get_all_shapes_all_filled_returns_size_three() -> void:
	# Arrange
	var area := _make_area()
	var shape_a := _make_shape(CellState.CellColor.BLUE)
	var shape_b := _make_shape(CellState.CellColor.RED)
	var shape_c := _make_shape(CellState.CellColor.GOLD)
	area._set_slots_for_test([shape_a, shape_b, shape_c])

	# Act
	var shapes: Array[ShapeData] = area.get_all_shapes()

	# Assert
	assert_array(shapes).has_size(3)


# ===========================================================================
# AC-09：初始化前保护
# ===========================================================================

## AC-09：CandidateArea.new() 未 initialize 时，
## get_shape_at(0/1/2) 全部返回 null，不崩溃。
func test_candidate_area_get_shape_at_before_initialize_returns_null_all_slots() -> void:
	# Arrange — 未调用 initialize（_slots 默认 [null, null, null]）
	var area := _make_area()

	# Act & Assert — 三个槽全部返回 null
	assert_object(area.get_shape_at(0)).is_null()
	assert_object(area.get_shape_at(1)).is_null()
	assert_object(area.get_shape_at(2)).is_null()


## AC-09：CandidateArea.new() 未 initialize 时，
## is_slot_empty(0/1/2) 全部返回 true。
func test_candidate_area_is_slot_empty_before_initialize_returns_true_all_slots() -> void:
	# Arrange — 未调用 initialize
	var area := _make_area()

	# Act & Assert — 三个槽全部为空
	assert_bool(area.is_slot_empty(0)).is_true()
	assert_bool(area.is_slot_empty(1)).is_true()
	assert_bool(area.is_slot_empty(2)).is_true()


# ===========================================================================
# AC-15：get_all_shapes 副本保护
# ===========================================================================

## AC-15：get_all_shapes() 返回独立副本数组；
## 修改返回数组不影响第二次调用的结果，两次返回值是不同实例。
func test_candidate_area_get_all_shapes_returns_independent_copy() -> void:
	# Arrange — 3 槽全满
	var area := _make_area()
	var shape_a := _make_shape(CellState.CellColor.BLUE)
	var shape_b := _make_shape(CellState.CellColor.RED)
	var shape_c := _make_shape(CellState.CellColor.GOLD)
	area._set_slots_for_test([shape_a, shape_b, shape_c])

	# Act — 获取第一份副本并清空
	var first: Array[ShapeData] = area.get_all_shapes()
	first.clear()

	# Act — 获取第二份副本
	var second: Array[ShapeData] = area.get_all_shapes()

	# Assert — 第二份副本大小不受 first.clear() 影响
	assert_array(second).has_size(3)
	# Assert — 第二份内容完整
	assert_object(second[0]).is_equal(shape_a)
	assert_object(second[1]).is_equal(shape_b)
	assert_object(second[2]).is_equal(shape_c)
	# Assert — 两次返回的数组是不同实例
	assert_bool(first == second).is_false()


# ===========================================================================
# AC-16：get_shape_at 越界保护
# ===========================================================================

## AC-16：越界索引 (-1, 3, 5, 2147483647) 全部返回 null，不抛异常。
##
## 注意：push_warning 文本（"out of range slot_index=..."）的捕获验证为项目级 tech debt。
## headless 模式下 push_warning 写入引擎日志，GdUnit4 无法拦截。
## 本测试仅断言行为（null 返回 + 内部状态未变）。
func test_candidate_area_get_shape_at_out_of_range_returns_null() -> void:
	# Arrange — 3 槽全满，基线状态可通过合法索引验证
	var area := _make_area()
	var shape_a := _make_shape(CellState.CellColor.BLUE)
	var shape_b := _make_shape(CellState.CellColor.RED)
	var shape_c := _make_shape(CellState.CellColor.GOLD)
	area._set_slots_for_test([shape_a, shape_b, shape_c])

	# Act & Assert — 越界索引全部返回 null
	assert_object(area.get_shape_at(-1)).is_null()
	assert_object(area.get_shape_at(3)).is_null()
	assert_object(area.get_shape_at(5)).is_null()
	assert_object(area.get_shape_at(2147483647)).is_null()


## AC-16 内部状态不变：越界调用后，合法索引仍能正确查询到原始数据。
func test_candidate_area_get_shape_at_out_of_range_does_not_mutate_slots() -> void:
	# Arrange
	var area := _make_area()
	var shape_a := _make_shape(CellState.CellColor.BLUE)
	var shape_b := _make_shape(CellState.CellColor.RED)
	var shape_c := _make_shape(CellState.CellColor.GOLD)
	area._set_slots_for_test([shape_a, shape_b, shape_c])

	# Act — 多次越界调用
	area.get_shape_at(-1)
	area.get_shape_at(3)
	area.get_shape_at(2147483647)

	# Assert — 合法索引内容不变（状态未被篡改）
	assert_object(area.get_shape_at(0)).is_equal(shape_a)
	assert_object(area.get_shape_at(1)).is_equal(shape_b)
	assert_object(area.get_shape_at(2)).is_equal(shape_c)
	# Assert — get_all_shapes 仍返回 3 个元素
	assert_array(area.get_all_shapes()).has_size(3)
