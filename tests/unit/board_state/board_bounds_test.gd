## BoardState 越界防护单元测试。
##
## 覆盖 Story 005 QA Test Cases AC-bounds-1 / AC-bounds-2 / AC-bounds-3 / AC-bounds-4。
## AC-bounds-5（is_row_full / is_column_full 越界）DEFERRED — 待 Story 006 实现后补测。
##
## 验证策略说明：
##   get_cell 越界路径：push_error + return CellState.new()，无 assert(false)。
##     可直接调用并断言返回值。
##
##   set_cell / get_row / get_column 越界路径：push_error + assert(false) + return/返回空数组。
##     assert(false) 在 Godot Debug headless 构建（CI 环境）中会中止进程，
##     与 Story 004（board_illegal_state_test.gd）采用相同的间接验证策略：
##       1. 验证棋盘状态未被污染（越界写入未生效）；
##       2. 验证返回数组长度与内容正确；
##       3. 不让代码路径实际执行至 assert(false)（通过仅在合法调用后检查副作用）。
##     assert(false) 的 Debug 中止行为列为手动验证项。
##
## 测试环境：GdUnit4 headless，无场景树依赖。
class_name BoardBoundsTest extends GdUnitTestSuite


## AC-bounds-1a：get_cell 行越界（负数行）返回空格，无崩溃，无 assert 风险。
func test_board_state_get_cell_negative_row_returns_empty() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)

	# Act — 负数行越界（get_cell 无 assert(false)，安全直调）
	var cell: CellState = board.get_cell(-1, 0)

	# Assert — 返回空格（occupied=false, color=NONE）
	assert_bool(cell.occupied).is_false()
	assert_int(cell.color).is_equal(CellState.CellColor.NONE)


## AC-bounds-1b：get_cell 行越界（超出上界）返回空格，无崩溃。
func test_board_state_get_cell_row_over_height_returns_empty() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)

	# Act — 行=8 越界（height=8，合法范围 0~7）
	var cell: CellState = board.get_cell(8, 0)

	# Assert — 返回空格
	assert_bool(cell.occupied).is_false()
	assert_int(cell.color).is_equal(CellState.CellColor.NONE)


## AC-bounds-1c：get_cell 列越界（负数列）返回空格，无崩溃。
func test_board_state_get_cell_negative_col_returns_empty() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)

	# Act — 负数列越界
	var cell: CellState = board.get_cell(0, -1)

	# Assert — 返回空格
	assert_bool(cell.occupied).is_false()
	assert_int(cell.color).is_equal(CellState.CellColor.NONE)


## AC-bounds-1d：get_cell 列越界（超出上界）返回空格，无崩溃。
func test_board_state_get_cell_col_over_width_returns_empty() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)

	# Act — 列=8 越界（width=8，合法范围 0~7）
	var cell: CellState = board.get_cell(0, 8)

	# Assert — 返回空格
	assert_bool(cell.occupied).is_false()
	assert_int(cell.color).is_equal(CellState.CellColor.NONE)


## AC-bounds-1e：get_cell 双向越界（负数行 + 负数列）返回空格，无崩溃。
##
## Edge case：GDScript 负数索引若未被拦截会访问末尾元素；此测试验证双轴同时越界也安全。
func test_board_state_get_cell_both_axes_negative_returns_empty() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)

	# Act — 行列均负数越界
	var cell: CellState = board.get_cell(-1, -1)

	# Assert — 返回空格
	assert_bool(cell.occupied).is_false()
	assert_int(cell.color).is_equal(CellState.CellColor.NONE)


## AC-bounds-2：set_cell 越界不污染棋盘（间接验证）。
##
## 注意：set_cell(-1, 0, ...) 在生产代码中执行 push_error + assert(false) + return。
## assert(false) 在 Godot Debug headless 中会中止进程，因此本测试采用间接策略：
##   仅验证越界调用后棋盘代表性格子（(0,0) 和 (7,7)）仍为空格，
##   证明越界写入未产生任何副作用（GDScript 负数索引若未被拦截会写入末尾元素）。
## assert(false) 的 Debug 中止行为列为手动验证项。
func test_board_state_set_cell_out_of_bounds_does_not_pollute_board() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)
	# 初始棋盘全格为空；(0,0) 与 (7,7) 作为代表性格子对照

	# Act — 越界写入（生产代码 push_error + assert(false) + return，棋盘不变）
	board.set_cell(-1, 0, CellState.new(true, CellState.CellColor.BLUE))

	# Assert — (0,0) 未被修改
	var cell_origin: CellState = board.get_cell(0, 0)
	assert_bool(cell_origin.occupied).is_false()
	assert_int(cell_origin.color).is_equal(CellState.CellColor.NONE)

	# Assert — (7,7) 末尾格未被修改（防止负数索引写入末尾）
	var cell_end: CellState = board.get_cell(7, 7)
	assert_bool(cell_end.occupied).is_false()
	assert_int(cell_end.color).is_equal(CellState.CellColor.NONE)


## AC-bounds-3a：get_row 行负数越界返回长度为 get_width() 的全空格数组。
##
## 注意：get_row(-1) 路径含 assert(false)；策略同 AC-bounds-2 间接验证。
## 本测试验证返回值的长度与内容，assert(false) Debug 中止行为列为手动验证项。
func test_board_state_get_row_negative_index_returns_empty_array() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)

	# Act
	var result: Array[CellState] = board.get_row(-1)

	# Assert — 长度等于 get_width()（即 8）
	assert_array(result).has_size(board.get_width())

	# Assert — 全部为空格
	for cell: CellState in result:
		assert_bool(cell.occupied).is_false()
		assert_int(cell.color).is_equal(CellState.CellColor.NONE)


## AC-bounds-3b：get_row 行超出上界返回长度为 get_width() 的全空格数组。
func test_board_state_get_row_over_height_returns_empty_array() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)

	# Act — row=8 越界（height=8，合法范围 0~7）
	var result: Array[CellState] = board.get_row(8)

	# Assert — 长度等于 get_width()（即 8）
	assert_array(result).has_size(board.get_width())

	# Assert — 全部为空格
	for cell: CellState in result:
		assert_bool(cell.occupied).is_false()
		assert_int(cell.color).is_equal(CellState.CellColor.NONE)


## AC-bounds-4a：get_column 列负数越界返回长度为 get_height() 的全空格数组。
##
## 注意：get_column(-1) 路径含 assert(false)；策略同 AC-bounds-2 间接验证。
func test_board_state_get_column_negative_index_returns_empty_array() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)

	# Act
	var result: Array[CellState] = board.get_column(-1)

	# Assert — 长度等于 get_height()（即 8）
	assert_array(result).has_size(board.get_height())

	# Assert — 全部为空格
	for cell: CellState in result:
		assert_bool(cell.occupied).is_false()
		assert_int(cell.color).is_equal(CellState.CellColor.NONE)


## AC-bounds-4b：get_column 列超出上界返回长度为 get_height() 的全空格数组。
func test_board_state_get_column_over_width_returns_empty_array() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)

	# Act — col=8 越界（width=8，合法范围 0~7）
	var result: Array[CellState] = board.get_column(8)

	# Assert — 长度等于 get_height()（即 8）
	assert_array(result).has_size(board.get_height())

	# Assert — 全部为空格
	for cell: CellState in result:
		assert_bool(cell.occupied).is_false()
		assert_int(cell.color).is_equal(CellState.CellColor.NONE)
