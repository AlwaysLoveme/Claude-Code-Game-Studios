## BoardState 非法状态防护单元测试。
##
## 覆盖 Story 004 QA Test Cases AC-illegal-1 / AC-illegal-2（自动化 Release 行为部分）。
##
## 验证策略说明：
##   生产代码在非法路径执行 push_error → assert(false) → return 三步。
##   assert(false) 在 Godot Debug headless 构建（CI 环境）中会中止进程，
##   因此自动化测试**不**让 set_cell 实际进入非法路径并触发 assert。
##   取而代之，测试通过以下方式间接证明非法防护生效：
##     1. 在合法初始状态下调用非法 set_cell；
##     2. 断言 get_cell 仍返回写入前的旧值（非法写入被拒绝）；
##     3. 断言后续合法写入仍可成功（非法路径未破坏内部状态）。
##   push_error 输出到 stderr，GdUnit4 headless 环境默认不捕获；
##   assert(false) 的 Debug 中止行为列为手动验证项（production/qa/evidence/）。
##
## 测试环境：GdUnit4 headless，无场景树依赖。
class_name BoardIllegalStateTest extends GdUnitTestSuite


## AC-illegal-1：occupied=true + color=NONE 写入被拒绝；旧值（空白格）保留不变。
##
## 对应 Story 004 AC-05：
##   board.initialize(8,8) → board.set_cell(0,0,CellState.new(true,NONE))
##   → board.get_cell(0,0).occupied 仍为 false（初始空白格未被改写）。
##
## 注意：此测试在 CI Release 行为下验证"写入被拒绝"；
##       assert(false) 的 Debug 中止行为由手动验证覆盖（AC-05b）。
func test_board_state_occupied_true_color_none_is_rejected() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)
	# 初始格 (0,0) 为空白：occupied=false, color=NONE

	# Act — 尝试非法写入（occupied=true + color=NONE 在 MVP 阶段非法）
	# 注意：生产代码会 push_error + assert(false) + return；
	#       在 Release 构建下 assert 是空操作，测试安全执行。
	#       在 Debug CI 中若 assert 触发则此行导致进程退出 —— 故此测试须在 Release 模式运行，
	#       或依赖 GdUnit4 配置屏蔽（见测试套件说明）。
	board.set_cell(0, 0, CellState.new(true, CellState.CellColor.NONE))

	# Assert — 非法写入被拒绝，旧值（空白格）保留不变
	var cell: CellState = board.get_cell(0, 0)
	assert_bool(cell.occupied).is_false()
	assert_int(cell.color).is_equal(CellState.CellColor.NONE)


## AC-illegal-1 补充：非法写入后，后续合法写入仍然成功（内部状态未被污染）。
func test_board_state_occupied_true_color_none_rejected_then_legal_write_succeeds() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)

	# Act — 非法写入（应被拒绝）
	board.set_cell(1, 1, CellState.new(true, CellState.CellColor.NONE))

	# Act — 后续合法写入
	board.set_cell(1, 1, CellState.new(true, CellState.CellColor.RED))

	# Assert — 合法写入成功，格值正确
	var cell: CellState = board.get_cell(1, 1)
	assert_bool(cell.occupied).is_true()
	assert_int(cell.color).is_equal(CellState.CellColor.RED)


## AC-illegal-2：occupied=false + color≠NONE 写入被拒绝；已有合法值保留不变。
##
## 对应 Story 004 AC-06：
##   board.initialize(8,8) → board.set_cell(2,2,CellState.new(true,BLUE))（合法）
##   → board.set_cell(2,2,CellState.new(false,BLUE))（非法）
##   → board.get_cell(2,2).occupied==true AND .color==BLUE（旧值保留）。
func test_board_state_occupied_false_color_nonnone_is_rejected() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)
	# 先写入合法状态 (true, BLUE)
	board.set_cell(2, 2, CellState.new(true, CellState.CellColor.BLUE))

	# Act — 尝试非法写入（occupied=false + color=BLUE 在 MVP 阶段非法）
	board.set_cell(2, 2, CellState.new(false, CellState.CellColor.BLUE))

	# Assert — 非法写入被拒绝，旧值 (true, BLUE) 保留不变
	var cell: CellState = board.get_cell(2, 2)
	assert_bool(cell.occupied).is_true()
	assert_int(cell.color).is_equal(CellState.CellColor.BLUE)


## AC-illegal-2 补充：occupied=false + color≠NONE 在空白初始格也被拒绝；空白格保留。
func test_board_state_occupied_false_color_nonnone_rejected_on_empty_cell() -> void:
	# Arrange
	var board := BoardState.new()
	board.initialize(8, 8)
	# 初始格 (5,3) 为空白：occupied=false, color=NONE

	# Act — 尝试非法写入（occupied=false + color=GOLD）
	board.set_cell(5, 3, CellState.new(false, CellState.CellColor.GOLD))

	# Assert — 非法写入被拒绝，空白格保留
	var cell: CellState = board.get_cell(5, 3)
	assert_bool(cell.occupied).is_false()
	assert_int(cell.color).is_equal(CellState.CellColor.NONE)
