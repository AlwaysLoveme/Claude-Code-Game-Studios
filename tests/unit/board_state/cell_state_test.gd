## CellState 单元测试
##
## 覆盖 Story 001 QA Test Cases AC-type-1 / AC-type-2 / AC-type-3 / AC-type-4。
## 测试环境：GdUnit4 headless，无场景树依赖。
class_name CellStateTest extends GdUnitTestSuite


## AC-type-1：无参构造默认值为 occupied=false, color=NONE。
func test_cell_state_default_constructor_returns_unoccupied_none() -> void:
	# Arrange — 无前置状态

	# Act
	var cell := CellState.new()

	# Assert
	assert_bool(cell.occupied).is_false()
	assert_int(cell.color).is_equal(CellState.CellColor.NONE)


## AC-type-2：带参构造赋值与参数一致。
func test_cell_state_parameterized_constructor_assigns_fields() -> void:
	# Arrange — 无前置状态

	# Act
	var cell := CellState.new(true, CellState.CellColor.BLUE)

	# Assert
	assert_bool(cell.occupied).is_true()
	assert_int(cell.color).is_equal(CellState.CellColor.BLUE)


## AC-type-3：CellColor 枚举整数值固定为 0/1/2/3。
func test_cell_state_color_enum_integer_values_are_fixed() -> void:
	# Arrange — 无前置状态

	# Act + Assert（枚举值即常量，直接断言）
	assert_int(CellState.CellColor.NONE).is_equal(0)
	assert_int(CellState.CellColor.BLUE).is_equal(1)
	assert_int(CellState.CellColor.RED).is_equal(2)
	assert_int(CellState.CellColor.GOLD).is_equal(3)


## AC-type-4：headless 环境下 CellState.new() 可正常构造，不崩溃。
func test_cell_state_can_instantiate_in_headless() -> void:
	# Arrange — 无前置状态

	# Act
	var cell := CellState.new()

	# Assert
	assert_object(cell).is_not_null()
