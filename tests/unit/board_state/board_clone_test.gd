## BoardState.clone() 深拷贝单元测试。
##
## 覆盖 Story 008 AC-clone-1（数据 + 尺寸正确性）、AC-clone-2（副本独立性）、
## AC-clone-3（反向独立性）、AC-clone-4（未初始化源 EC）及加测（多格多色保真）。
##
## 双向独立性策略说明：
##   AC-clone-2 验证"修改副本不影响原"；AC-clone-3 验证"修改原不影响副本"。
##   两个方向同等重要——任一方向失败都意味着 _copy_cell 未真正独立创建 CellState 实例。
##   实现层 _copy_cell 已在 Stories 003 引入并由 get_cell/get_row/get_column 验证，
##   本 Story 通过 clone 路径再次断言深拷贝纪律。
##
## 测试环境：GdUnit4 headless，无场景树依赖。
class_name BoardCloneTest extends GdUnitTestSuite


## AC-clone-1：clone 正确复制尺寸 + 格数据。
##
## a.initialize(8,8) + a.set_cell(2,3,(true,BLUE)) → b = a.clone()
##   - b 的尺寸与 a 一致（8×8）
##   - (2,3) 字段值与 a 一致（occupied=true, color=BLUE）
func test_board_state_clone_copies_cell_data_and_dimensions() -> void:
	# Arrange
	var a := BoardState.new()
	a.initialize(8, 8)
	a.set_cell(2, 3, CellState.new(true, CellState.CellColor.BLUE))

	# Act
	var b: BoardState = a.clone()

	# Assert — 尺寸正确
	assert_int(b.get_width()).is_equal(8)
	assert_int(b.get_height()).is_equal(8)
	# Assert — 格数据正确
	assert_bool(b.get_cell(2, 3).occupied).is_true()
	assert_int(b.get_cell(2, 3).color).is_equal(CellState.CellColor.BLUE)


## AC-clone-2：副本独立性 — 修改副本不影响原对象。
##
## 关键纪律：_copy_cell 必须每次 new CellState（而非共享引用），
## 否则 b.set_cell 通过共享 CellState 引用会反向写入 a 的内部数组。
func test_board_state_clone_copy_modifications_do_not_affect_original() -> void:
	# Arrange
	var a := BoardState.new()
	a.initialize(8, 8)
	a.set_cell(2, 3, CellState.new(true, CellState.CellColor.BLUE))
	var b: BoardState = a.clone()

	# Act — 修改副本
	b.set_cell(2, 3, CellState.new(false, CellState.CellColor.NONE))

	# Assert — 原对象未被影响
	assert_bool(a.get_cell(2, 3).occupied).is_true()
	assert_int(a.get_cell(2, 3).color).is_equal(CellState.CellColor.BLUE)


## AC-clone-3：反向独立性 — 修改原对象不影响副本。
func test_board_state_clone_original_modifications_do_not_affect_copy() -> void:
	# Arrange
	var a := BoardState.new()
	a.initialize(8, 8)
	a.set_cell(2, 3, CellState.new(true, CellState.CellColor.BLUE))
	var b: BoardState = a.clone()

	# Act — 修改原对象的另一格
	a.set_cell(5, 5, CellState.new(true, CellState.CellColor.RED))

	# Assert — 副本 (5,5) 未被影响（原对象后续修改不传播到副本）
	assert_bool(b.get_cell(5, 5).occupied).is_false()
	assert_int(b.get_cell(5, 5).color).is_equal(CellState.CellColor.NONE)
	# Assert — 副本既有写入 (2,3) 仍然完整
	assert_bool(b.get_cell(2, 3).occupied).is_true()
	assert_int(b.get_cell(2, 3).color).is_equal(CellState.CellColor.BLUE)


## AC-clone-4：未初始化源的 clone 返回空白 BoardState，不崩溃（EC）。
##
## a = BoardState.new()（不调用 initialize）→ b = a.clone()
##   - b.get_width() == 0
##   - b.get_height() == 0
##   - 函数返回成功（隐式不崩溃）
func test_board_state_clone_uninitialized_source_returns_empty_board() -> void:
	# Arrange
	var a := BoardState.new()
	# 注意：未调用 initialize

	# Act
	var b: BoardState = a.clone()

	# Assert — 返回的 BoardState 处于未初始化状态
	assert_int(b.get_width()).is_equal(0)
	assert_int(b.get_height()).is_equal(0)


## 加测：多格多色保真 — clone 后 5 格 BLUE/RED/GOLD 字段值与原一致；occupied_count 等于 5。
func test_board_state_clone_preserves_multiple_cells() -> void:
	# Arrange
	var a := BoardState.new()
	a.initialize(8, 8)
	a.set_cell(0, 0, CellState.new(true, CellState.CellColor.BLUE))
	a.set_cell(1, 2, CellState.new(true, CellState.CellColor.RED))
	a.set_cell(3, 4, CellState.new(true, CellState.CellColor.GOLD))
	a.set_cell(5, 6, CellState.new(true, CellState.CellColor.BLUE))
	a.set_cell(7, 7, CellState.new(true, CellState.CellColor.RED))

	# Act
	var b: BoardState = a.clone()

	# Assert — 5 格颜色与 occupied 字段值与原一致
	assert_int(b.get_cell(0, 0).color).is_equal(CellState.CellColor.BLUE)
	assert_int(b.get_cell(1, 2).color).is_equal(CellState.CellColor.RED)
	assert_int(b.get_cell(3, 4).color).is_equal(CellState.CellColor.GOLD)
	assert_int(b.get_cell(5, 6).color).is_equal(CellState.CellColor.BLUE)
	assert_int(b.get_cell(7, 7).color).is_equal(CellState.CellColor.RED)
	# Assert — occupied_count 一致
	assert_int(b.get_occupied_count()).is_equal(5)
