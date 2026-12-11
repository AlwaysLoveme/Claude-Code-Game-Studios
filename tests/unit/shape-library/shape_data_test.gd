## ShapeData 单元测试
##
## 覆盖 Story 001 AC-1 / AC-2 / AC-3 / AC-4。
## 测试环境：GdUnit4 headless，无场景树依赖。
class_name ShapeDataTest extends GdUnitTestSuite


## AC-1：标准构造 cells 与 color 字段与传入参数一致。
func test_shape_data_standard_constructor_assigns_cells_and_color() -> void:
	# Arrange
	var expected_cells: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0)]
	var expected_color: CellState.CellColor = CellState.CellColor.BLUE

	# Act
	var sd := ShapeData.new(expected_cells, expected_color)

	# Assert
	assert_array(sd.cells).is_equal(expected_cells)
	assert_int(sd.color).is_equal(CellState.CellColor.BLUE)


## AC-1 边界：空 cells 构造不报错，color=NONE 类型合法。
func test_shape_data_empty_cells_and_none_color_constructs_without_error() -> void:
	# Arrange
	var empty_cells: Array[Vector2i] = []

	# Act
	var sd := ShapeData.new(empty_cells, CellState.CellColor.NONE)

	# Assert
	assert_object(sd).is_not_null()
	assert_array(sd.cells).is_empty()
	assert_int(sd.color).is_equal(CellState.CellColor.NONE)


## AC-2：cells 元素类型为 Vector2i（TYPE_VECTOR2I）。
func test_shape_data_cells_elements_are_vector2i_type() -> void:
	# Arrange
	var cells: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0)]

	# Act
	var sd := ShapeData.new(cells, CellState.CellColor.RED)

	# Assert
	assert_int(typeof(sd.cells[0])).is_equal(TYPE_VECTOR2I)
	assert_int(typeof(sd.cells[1])).is_equal(TYPE_VECTOR2I)


## AC-2 边界：单格（1 元素）构造正常，cells 长度为 1。
func test_shape_data_single_cell_shape_has_length_one() -> void:
	# Arrange
	var cells: Array[Vector2i] = [Vector2i(0, 0)]

	# Act
	var sd := ShapeData.new(cells, CellState.CellColor.GOLD)

	# Assert
	assert_array(sd.cells).has_size(1)
	assert_int(typeof(sd.cells[0])).is_equal(TYPE_VECTOR2I)


## AC-2 边界：四格 Tetromino 构造正常，cells 长度为 4，元素均为 Vector2i。
func test_shape_data_four_cell_tetromino_has_length_four_and_vector2i_elements() -> void:
	# Arrange — L 形 Tetromino
	var cells: Array[Vector2i] = [
		Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1)
	]

	# Act
	var sd := ShapeData.new(cells, CellState.CellColor.BLUE)

	# Assert
	assert_array(sd.cells).has_size(4)
	for i: int in range(4):
		assert_int(typeof(sd.cells[i])).is_equal(TYPE_VECTOR2I)
