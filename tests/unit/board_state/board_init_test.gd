## BoardState 初始化与尺寸接口单元测试。
##
## 覆盖 Story 002 QA Test Cases AC-init-1 / AC-init-2 / AC-init-3 / headless 构造。
## 测试环境：GdUnit4 headless，无场景树依赖。
class_name BoardInitTest extends GdUnitTestSuite


## AC-init-1：initialize(8, 8) 后尺寸正确、全部 64 格为空、occupied_count 为 0。
func test_board_state_initialize_8x8_returns_empty_grid() -> void:
	# Arrange
	var board := BoardState.new()

	# Act
	board.initialize(8, 8)

	# Assert — 尺寸
	assert_int(board.get_width()).is_equal(8)
	assert_int(board.get_height()).is_equal(8)
	# Assert — 全量 64 格验证
	for r: int in 8:
		for c: int in 8:
			var cell := board.get_cell(r, c)
			assert_bool(cell.occupied).is_false()
			assert_int(cell.color).is_equal(CellState.CellColor.NONE)
	# Assert — occupied_count
	assert_int(board.get_occupied_count()).is_equal(0)


## AC-init-2：非正尺寸初始化被拒绝，旧状态保留不变。
##
## 因 Story 002 无 set_cell，"已写入数据不被覆盖"退化为：
## 有效初始化后再传入非法尺寸，width/height/occupied_count 保持有效值不变。
func test_board_state_initialize_invalid_size_preserves_state() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)

	# Act — 两次非法调用（push_error + assert 在 CI headless 中不终止进程）
	board.initialize(0, 8)
	board.initialize(-1, -1)

	# Assert — 旧有效尺寸保留
	assert_int(board.get_width()).is_equal(8)
	assert_int(board.get_height()).is_equal(8)
	# Assert — 数据结构完整（原 64 格仍可正常读取）
	assert_int(board.get_occupied_count()).is_equal(0)


## AC-init-3：重新初始化不同尺寸，棋盘正确切换；原范围外的 get_cell 触发越界保护。
func test_board_state_reinitialize_different_size_returns_new_empty_grid() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)

	# Act
	board.initialize(6, 10)

	# Assert — 新尺寸
	assert_int(board.get_width()).is_equal(6)
	assert_int(board.get_height()).is_equal(10)
	# Assert — 全量 60 格验证
	for r: int in 10:
		for c: int in 6:
			var cell := board.get_cell(r, c)
			assert_bool(cell.occupied).is_false()
			assert_int(cell.color).is_equal(CellState.CellColor.NONE)
	# Assert — occupied_count
	assert_int(board.get_occupied_count()).is_equal(0)
	# Assert — get_cell(0, 7) 越界（col=7 >= width=6）返回占位空白格，不 crash
	var oob_cell := board.get_cell(0, 7)
	assert_bool(oob_cell.occupied).is_false()
	assert_int(oob_cell.color).is_equal(CellState.CellColor.NONE)


## headless 构造验证：BoardState.new() 在无场景树环境中可正常创建。
func test_board_state_can_instantiate_in_headless() -> void:
	# Arrange — 无前置状态

	# Act
	var board := BoardState.new()

	# Assert
	assert_object(board).is_not_null()
