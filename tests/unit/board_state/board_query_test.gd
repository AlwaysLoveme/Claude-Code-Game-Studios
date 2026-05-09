## BoardState 行列满检测与占用格计数查询 API 单元测试。
##
## 覆盖 Story 006 QA Test Cases AC-16、AC-17、AC-18、AC-19、AC-query-2。
##
## 验证策略说明：
##   is_row_full / is_column_full 越界路径执行 push_error + return false（无 assert）。
##   push_error 输出到 stderr，GdUnit4 headless 环境默认不捕获，
##   因此越界测试仅断言返回值为 false，不断言 push_error 是否触发。
##   "不崩溃"通过测试函数能继续执行第二个调用来隐式证明。
##
## 测试环境：GdUnit4 headless，无场景树依赖。
class_name BoardQueryTest extends GdUnitTestSuite


## AC-16：写满 row=4 全 8 列后 is_row_full(4) 返回 true；is_column_full(4) 返回 false。
##
## 注意：向 row=4 写入 8 格将触发 board_changed 信号 8 次，本测试不断言信号，仅验证查询结果。
func test_board_state_is_row_full_returns_true_when_all_cells_in_row_occupied() -> void:
	# Arrange
	var board := BoardState.new()
	var board_size: int = 8
	board.initialize(board_size, board_size)
	var target_row: int = 4
	for col: int in board_size:
		board.set_cell(target_row, col, CellState.new(true, CellState.CellColor.BLUE))

	# Act / Assert — 目标行已满
	assert_bool(board.is_row_full(target_row)).is_true()

	# Act / Assert — 同列（col=4）未满，其余行未写入
	assert_bool(board.is_column_full(target_row)).is_false()


## AC-query-2：row=4 只写 7 列（跳过 col=3）时 is_row_full(4) 返回 false。
func test_board_state_is_row_full_returns_false_when_one_cell_missing() -> void:
	# Arrange
	var board := BoardState.new()
	var board_size: int = 8
	board.initialize(board_size, board_size)
	var target_row: int = 4
	var skip_col: int = 3
	for col: int in board_size:
		if col == skip_col:
			continue
		board.set_cell(target_row, col, CellState.new(true, CellState.CellColor.BLUE))

	# Act / Assert — 缺少一格，行未满
	assert_bool(board.is_row_full(target_row)).is_false()


## AC-17：写入 10 格后 get_occupied_count 返回 10；手动清除一格后返回 9。
##
## 注意：clear_cells 在 Story 007 实现，此处用 set_cell(0,0, occupied=false, NONE)
## 手动模拟"清除一格"来验证 get_occupied_count 动态反映当前状态。
func test_board_state_get_occupied_count_returns_correct_after_writes_and_clears() -> void:
	# Arrange
	var board := BoardState.new()
	var board_size: int = 8
	board.initialize(board_size, board_size)
	var write_count: int = 10
	# 写入 10 个不同位置（row=0,col=0 至 row=1,col=1 共 10 格，跨两行）
	for i: int in write_count:
		var row: int = i / board_size
		var col: int = i % board_size
		board.set_cell(row, col, CellState.new(true, CellState.CellColor.RED))

	# Act / Assert — 写入 10 格后占用格数为 10
	assert_int(board.get_occupied_count()).is_equal(write_count)

	# Act — 手动清除 (0, 0)（模拟 clear_cells，Story 007 实现后可替换）
	board.set_cell(0, 0, CellState.new(false, CellState.CellColor.NONE))

	# Assert — 清除一格后占用格数为 9
	assert_int(board.get_occupied_count()).is_equal(write_count - 1)


## AC-18：is_row_full(-1) 和 is_row_full(8) 均返回 false；不崩溃。
##
## 越界路径触发 push_error，输出到 stderr，GdUnit4 不捕获；仅断言返回值。
## "不崩溃"由第二个调用能正常执行隐式证明。
func test_board_state_is_row_full_out_of_bounds_returns_false() -> void:
	# Arrange
	var board := BoardState.new()
	var board_size: int = 8
	board.initialize(board_size, board_size)

	# Act / Assert — 负数越界
	assert_bool(board.is_row_full(-1)).is_false()

	# Act / Assert — 上界越界（等于 height）
	assert_bool(board.is_row_full(board_size)).is_false()


## AC-19：is_column_full(-1) 和 is_column_full(8) 均返回 false；不崩溃。
##
## 越界路径触发 push_error，输出到 stderr，GdUnit4 不捕获；仅断言返回值。
## "不崩溃"由第二个调用能正常执行隐式证明。
func test_board_state_is_column_full_out_of_bounds_returns_false() -> void:
	# Arrange
	var board := BoardState.new()
	var board_size: int = 8
	board.initialize(board_size, board_size)

	# Act / Assert — 负数越界
	assert_bool(board.is_column_full(-1)).is_false()

	# Act / Assert — 上界越界（等于 width）
	assert_bool(board.is_column_full(board_size)).is_false()
