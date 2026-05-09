## BoardState.clear_cells API 单元测试。
##
## 覆盖 Story 007 AC-10（合法格清除 + 越界跳过）、AC-14（多格批量清除）、
## AC-15（空数组 no-op）及加测（邻格不变 + 占用计数递减）。
##
## 越界路径验证策略说明：
##   clear_cells 越界坐标执行 push_error + continue（无 assert，区别于 set_cell）。
##   push_error 输出到 stderr，GdUnit4 headless 环境默认不捕获，
##   因此越界测试仅断言合法格被正确清除，并以"测试函数能继续执行后续断言"隐式证明不崩溃。
##
## 测试环境：GdUnit4 headless，无场景树依赖。
class_name BoardClearTest extends GdUnitTestSuite


## AC-10 / AC-clear-1：混合数组中合法格被清除，越界坐标被跳过，函数不崩溃。
##
## When clear_cells 收到 [合法, 越界, 越界] 时：
##   - 合法格 (3,2) 被重置为 occupied=false, color=NONE
##   - 2 次 push_error 输出 stderr，GdUnit4 不捕获
##   - 函数执行完毕，后续断言可正常运行（隐式不崩溃）
func test_board_state_clear_cells_processes_legal_and_skips_out_of_bounds() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)
	board.set_cell(3, 2, CellState.new(true, CellState.CellColor.BLUE))

	# Act
	board.clear_cells([Vector2i(3, 2), Vector2i(0, -1), Vector2i(9, 9)])

	# Assert — 合法格已被清除
	assert_bool(board.get_cell(3, 2).occupied).is_false()
	assert_int(board.get_cell(3, 2).color).is_equal(CellState.CellColor.NONE)


## EC3 关键测试：越界坐标不中断后续合法格处理（continue 而非 break）。
##
## 输入顺序 [合法 1, 越界, 合法 2]：
##   - 合法 1 (1,1) 应被清除（OOB 之前的格）
##   - 越界 (0,-1) 触发 push_error + continue
##   - 合法 2 (7,7) 应被清除（OOB 之后的格 → 验证 continue 而非 break）
##
## 与测试 1（输入 [合法, OOB, OOB]）的区别：测试 1 的合法格在 OOB 之前，
## 即使实现改为 break 也能通过；本测试通过"OOB 后的合法格"严格验证 EC3 承诺。
func test_board_state_clear_cells_continues_after_out_of_bounds() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)
	board.set_cell(1, 1, CellState.new(true, CellState.CellColor.BLUE))
	board.set_cell(7, 7, CellState.new(true, CellState.CellColor.RED))

	# Act — 中间夹一个越界坐标
	board.clear_cells([Vector2i(1, 1), Vector2i(0, -1), Vector2i(7, 7)])

	# Assert — OOB 之前的合法格被清除（任何实现都能通过）
	assert_bool(board.get_cell(1, 1).occupied).is_false()
	assert_int(board.get_cell(1, 1).color).is_equal(CellState.CellColor.NONE)
	# Assert — OOB 之后的合法格被清除（关键：仅 continue 实现能通过；break 实现会失败）
	assert_bool(board.get_cell(7, 7).occupied).is_false()
	assert_int(board.get_cell(7, 7).color).is_equal(CellState.CellColor.NONE)


## AC-14 / AC-clear-2：批量清除三格，全部重置为空白，occupied_count 归零。
func test_board_state_clear_cells_resets_three_cells_with_no_errors() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)
	board.set_cell(1, 1, CellState.new(true, CellState.CellColor.BLUE))
	board.set_cell(3, 4, CellState.new(true, CellState.CellColor.RED))
	board.set_cell(7, 7, CellState.new(true, CellState.CellColor.GOLD))

	# Act
	board.clear_cells([Vector2i(1, 1), Vector2i(3, 4), Vector2i(7, 7)])

	# Assert — 三格各自重置
	assert_bool(board.get_cell(1, 1).occupied).is_false()
	assert_int(board.get_cell(1, 1).color).is_equal(CellState.CellColor.NONE)
	assert_bool(board.get_cell(3, 4).occupied).is_false()
	assert_int(board.get_cell(3, 4).color).is_equal(CellState.CellColor.NONE)
	assert_bool(board.get_cell(7, 7).occupied).is_false()
	assert_int(board.get_cell(7, 7).color).is_equal(CellState.CellColor.NONE)
	# Assert — 占用格数归零
	assert_int(board.get_occupied_count()).is_equal(0)


## AC-14 加强：仅清除指定格，未指定格状态不受影响。
func test_board_state_clear_cells_does_not_affect_unspecified_cells() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)
	board.set_cell(1, 1, CellState.new(true, CellState.CellColor.BLUE))
	board.set_cell(5, 5, CellState.new(true, CellState.CellColor.RED))

	# Act — 只清除 (1,1)
	board.clear_cells([Vector2i(1, 1)])

	# Assert — (1,1) 已清除
	assert_bool(board.get_cell(1, 1).occupied).is_false()
	# Assert — (5,5) 未受影响
	assert_bool(board.get_cell(5, 5).occupied).is_true()
	assert_int(board.get_cell(5, 5).color).is_equal(CellState.CellColor.RED)


## AC-15 / AC-clear-3：传入空数组时为 no-op，既有格状态不变，occupied_count 不变。
func test_board_state_clear_cells_empty_array_is_no_op() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)
	board.set_cell(0, 0, CellState.new(true, CellState.CellColor.BLUE))

	# Act — 空数组调用
	board.clear_cells([])

	# Assert — (0,0) 未被清除
	assert_bool(board.get_cell(0, 0).occupied).is_true()
	assert_int(board.get_cell(0, 0).color).is_equal(CellState.CellColor.BLUE)
	# Assert — 占用格数不变
	assert_int(board.get_occupied_count()).is_equal(1)


## 加测：clear_cells 使 occupied_count 正确递减（解锁 Story 006 AC-query-3 真实路径）。
func test_board_state_clear_cells_decrements_occupied_count() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)
	board.set_cell(0, 0, CellState.new(true, CellState.CellColor.BLUE))
	board.set_cell(0, 1, CellState.new(true, CellState.CellColor.RED))
	board.set_cell(2, 2, CellState.new(true, CellState.CellColor.GOLD))
	board.set_cell(4, 4, CellState.new(true, CellState.CellColor.BLUE))
	board.set_cell(7, 7, CellState.new(true, CellState.CellColor.RED))

	# Act — 清除 1 格
	board.clear_cells([Vector2i(0, 0)])

	# Assert — 5 格写入后清除 1 格，剩余 4 格
	assert_int(board.get_occupied_count()).is_equal(4)
