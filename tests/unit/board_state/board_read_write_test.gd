## BoardState 读写 API 核心路径单元测试。
##
## 覆盖 Story 003 QA Test Cases AC-rw-1 / AC-rw-2 / AC-rw-3 / AC-rw-4。
## 测试环境：GdUnit4 headless,无场景树依赖。
class_name BoardReadWriteTest extends GdUnitTestSuite


## AC-rw-1：set_cell 写入后 get_cell 返回正确值,相邻格不受影响。
func test_board_state_set_cell_writes_correct_value() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)
	var state := CellState.new(true, CellState.CellColor.BLUE)

	# Act
	board.set_cell(3, 5, state)

	# Assert — 目标格字段级验证
	var cell := board.get_cell(3, 5)
	assert_bool(cell.occupied).is_true()
	assert_int(cell.color).is_equal(CellState.CellColor.BLUE)

	# Assert — 左侧相邻格 (3,4) 未被修改
	var left := board.get_cell(3, 4)
	assert_bool(left.occupied).is_false()
	assert_int(left.color).is_equal(CellState.CellColor.NONE)

	# Assert — 右侧相邻格 (3,6) 未被修改
	var right := board.get_cell(3, 6)
	assert_bool(right.occupied).is_false()
	assert_int(right.color).is_equal(CellState.CellColor.NONE)


## AC-rw-2：多格独立写入,各自读回正确颜色,其余格不受影响。
func test_board_state_multiple_set_cells_dont_interfere() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)

	# Act
	board.set_cell(0, 0, CellState.new(true, CellState.CellColor.BLUE))
	board.set_cell(3, 4, CellState.new(true, CellState.CellColor.RED))
	board.set_cell(7, 7, CellState.new(true, CellState.CellColor.GOLD))

	# Assert — 三格各自读回正确值
	var cell_00 := board.get_cell(0, 0)
	assert_bool(cell_00.occupied).is_true()
	assert_int(cell_00.color).is_equal(CellState.CellColor.BLUE)

	var cell_34 := board.get_cell(3, 4)
	assert_bool(cell_34.occupied).is_true()
	assert_int(cell_34.color).is_equal(CellState.CellColor.RED)

	var cell_77 := board.get_cell(7, 7)
	assert_bool(cell_77.occupied).is_true()
	assert_int(cell_77.color).is_equal(CellState.CellColor.GOLD)

	# Assert — 未写入格 (4,4) 仍为空格
	var untouched := board.get_cell(4, 4)
	assert_bool(untouched.occupied).is_false()
	assert_int(untouched.color).is_equal(CellState.CellColor.NONE)


## AC-rw-3：get_row 返回独立副本,修改返回值不影响棋盘内部状态。
func test_board_state_get_row_returns_independent_copy() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)
	board.set_cell(2, 0, CellState.new(true, CellState.CellColor.BLUE))

	# Act
	var row: Array[CellState] = board.get_row(2)
	row[0].occupied = false  # 修改副本

	# Assert — 内部原格未被修改
	assert_bool(board.get_cell(2, 0).occupied).is_true()

	# Assert — 返回数组长度正确
	assert_array(row).has_size(8)


## AC-rw-4：get_column 返回独立副本,修改返回值不影响棋盘内部状态。
func test_board_state_get_column_returns_independent_copy() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)
	board.set_cell(0, 5, CellState.new(true, CellState.CellColor.RED))

	# Act
	var col: Array[CellState] = board.get_column(5)
	col[0].color = CellState.CellColor.NONE  # 修改副本

	# Assert — 内部原格颜色未被修改
	assert_int(board.get_cell(0, 5).color).is_equal(CellState.CellColor.RED)

	# Assert — 返回数组长度正确
	assert_array(col).has_size(8)
