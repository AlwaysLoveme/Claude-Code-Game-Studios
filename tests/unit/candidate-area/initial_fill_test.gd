## InitialFillTest：CandidateArea.initialize() 初始填充单元测试。
##
## 覆盖 Story 002 验收标准：
##   AC-01  正常填充：initialize() 后 3 个槽位均持有 ShapeData，内容与 mock 返回一致
##   AC-10  完成信号：initialize() 完成后 initialized 信号已 emit，_state == READY
##   AC-20  R7 空池 fail-safe：形状池为空时，_state 仍进入 READY，3 槽全 null，
##          initialized 已 emit，后续 consume() 不抛异常
##
## 边界用例：
##   - mock 返回长度 1 数组 → Slot[0] 有形状，Slot[1/2] 为 null，_state == READY
##
## 测试策略：
##   - mock(ShapeLibrary) + do_return([...]).on(lib_mock).get_shapes(3, 0.0) 控制返回值
##   - monitor_signals(ca) + await assert_signal(ca).is_emitted("initialized") 验证信号
##   - 不加 add_child，直接手动调用 initialize()——隔离 _ready 触发，测试更可控
##   - monitor_signals 在 initialize() 调用前注册，确保 emit 被捕获
##
## 注意（项目级 tech debt）：
##   - push_warning 文本（R7 空池 warning）在 headless 模式下写入引擎日志，
##     无法被 GdUnit4 拦截；AC-20 仅断言行为，不断言警告文本。
##   - AC-20 step 6（R3 补位填补）属 Story 003，本测试不覆盖。
##     已在 test_pool_empty_state_recovers_deferred_r3_refill 注释中标注 deferred。
##
## 测试环境：GdUnit4 v6.1.3 headless，Godot 4.7。
class_name InitialFillTest extends GdUnitTestSuite


# ---------------------------------------------------------------------------
# 辅助：构造 CandidateArea（不加入场景树，直接手动 initialize，隔离 _ready）
# ---------------------------------------------------------------------------

## 构造 CandidateArea 实例并注入 mock ShapeLibrary。
##
## 不调用 add_child：避免 _ready() 自动触发 initialize()，
## 由各测试函数在 monitor_signals 注册后再手动调用。
func _make_area_with_mock(lib_mock: ShapeLibrary) -> CandidateArea:
	var ca := CandidateArea.new()
	ca.shape_library = lib_mock
	# auto_free 确保测试结束时自动释放，防止孤儿节点
	auto_free(ca)
	return ca


## 辅助：构造一个合法的 ShapeData 测试实例。
func _make_shape(color: CellState.CellColor) -> ShapeData:
	var cells: Array[Vector2i] = [Vector2i(0, 0)]
	return ShapeData.new(cells, color)


## 辅助：构造一个含多格的 ShapeData 测试实例（验证 cells 字段内容）。
func _make_shape_with_cells(p_cells: Array[Vector2i], color: CellState.CellColor) -> ShapeData:
	return ShapeData.new(p_cells, color)


## 辅助：用类型化 Array[ShapeData] 桩定 get_shapes(3, 0.0)。
## get_shapes 返回 Array[ShapeData]（typed），mock 的 do_return 若传无类型 Array 字面量，
## initialize() 的 `var shapes: Array[ShapeData] = ...` 赋值会运行时报类型不匹配。
## 此 helper 的 shapes 参数为 Array[ShapeData]，数组字面量在调用点被 GDScript 强制转换为 typed。
func _stub_get_shapes(lib_mock: ShapeLibrary, shapes: Array[ShapeData]) -> void:
	do_return(shapes).on(lib_mock).get_shapes(3, 0.0)


# ===========================================================================
# AC-01：正常填充——initialize() 后 3 个槽位内容与 mock 返回一致
# ===========================================================================

## AC-01：mock 返回 [a, b, c]，initialize() 后 3 个槽位分别持有 a/b/c 实例。
## 同时验证 cells 和 color 字段内容正确（SlotData 字段完整性）。
func test_initialize_normal_fill_slots_match_mock_return() -> void:
	# Arrange
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	var shape_a: ShapeData = _make_shape_with_cells(
		[Vector2i(0, 0), Vector2i(1, 0)],
		CellState.CellColor.BLUE
	)
	var shape_b: ShapeData = _make_shape_with_cells(
		[Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2)],
		CellState.CellColor.RED
	)
	var shape_c: ShapeData = _make_shape(CellState.CellColor.BLUE)
	_stub_get_shapes(lib_mock, [shape_a, shape_b, shape_c])

	var ca := _make_area_with_mock(lib_mock)
	monitor_signals(ca, false)  # auto_free=false：ca 已由 _make_area_with_mock 注册

	# Act
	ca.initialize()

	# Assert — 3 个槽位引用正确实例
	assert_object(ca.get_shape_at(0)).is_equal(shape_a)
	assert_object(ca.get_shape_at(1)).is_equal(shape_b)
	assert_object(ca.get_shape_at(2)).is_equal(shape_c)


## AC-01：3 个槽位均非空（is_slot_empty 全 false）。
func test_initialize_normal_fill_all_slots_not_empty() -> void:
	# Arrange
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	var shape_a: ShapeData = _make_shape(CellState.CellColor.BLUE)
	var shape_b: ShapeData = _make_shape(CellState.CellColor.RED)
	var shape_c: ShapeData = _make_shape(CellState.CellColor.BLUE)
	_stub_get_shapes(lib_mock, [shape_a, shape_b, shape_c])

	var ca := _make_area_with_mock(lib_mock)

	# Act
	ca.initialize()

	# Assert — is_slot_empty 全部为 false
	assert_bool(ca.is_slot_empty(0)).is_false()
	assert_bool(ca.is_slot_empty(1)).is_false()
	assert_bool(ca.is_slot_empty(2)).is_false()


## AC-01 cells 字段验证：Slot[0] 的 cells 与 mock 返回的 shape_a.cells 完全一致。
func test_initialize_normal_fill_slot0_cells_match_shape_a() -> void:
	# Arrange
	var expected_cells: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)]
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	var shape_a: ShapeData = _make_shape_with_cells(expected_cells, CellState.CellColor.RED)
	var shape_b: ShapeData = _make_shape(CellState.CellColor.BLUE)
	var shape_c: ShapeData = _make_shape(CellState.CellColor.BLUE)
	_stub_get_shapes(lib_mock, [shape_a, shape_b, shape_c])

	var ca := _make_area_with_mock(lib_mock)

	# Act
	ca.initialize()

	# Assert — cells 内容
	var result: ShapeData = ca.get_shape_at(0)
	assert_int(result.cells.size()).is_equal(expected_cells.size())
	for i: int in expected_cells.size():
		assert_bool(result.cells[i] == expected_cells[i]).is_true()

	# Assert — color 字段
	assert_int(int(result.color)).is_equal(int(CellState.CellColor.RED))


# ===========================================================================
# AC-10：完成信号——initialize() 后 initialized emit，_state == READY
# ===========================================================================

## AC-10：正常填充时，initialize() 完成后 initialized 信号已 emit。
func test_initialize_normal_emits_initialized_signal() -> void:
	# Arrange
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	var shape_a: ShapeData = _make_shape(CellState.CellColor.BLUE)
	var shape_b: ShapeData = _make_shape(CellState.CellColor.RED)
	var shape_c: ShapeData = _make_shape(CellState.CellColor.BLUE)
	_stub_get_shapes(lib_mock, [shape_a, shape_b, shape_c])

	var ca := _make_area_with_mock(lib_mock)
	# monitor_signals 必须在 initialize() 之前注册，才能捕获 emit
	monitor_signals(ca, false)

	# Act
	ca.initialize()

	# Assert — initialized 信号已 emit
	await assert_signal(ca).is_emitted("initialized")


## AC-10：initialize() 完成后 _state == READY（状态机正确退出 INITIALIZING）。
func test_initialize_normal_state_is_ready_after_init() -> void:
	# Arrange
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	var shape_a: ShapeData = _make_shape(CellState.CellColor.BLUE)
	var shape_b: ShapeData = _make_shape(CellState.CellColor.RED)
	var shape_c: ShapeData = _make_shape(CellState.CellColor.BLUE)
	_stub_get_shapes(lib_mock, [shape_a, shape_b, shape_c])

	var ca := _make_area_with_mock(lib_mock)

	# Act
	ca.initialize()

	# Assert — 状态已切换至 READY
	assert_int(int(ca._get_state_for_test())).is_equal(int(CandidateArea.State.READY))


# ===========================================================================
# AC-20：R7 空池 fail-safe——形状池为空时不死锁
# ===========================================================================

## AC-20 step 1+2：空池时 _state == READY（不卡 INITIALIZING），3 槽全 null。
func test_pool_empty_state_ready_and_all_slots_null() -> void:
	# Arrange — mock 返回空数组（模拟形状池耗尽）
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	_stub_get_shapes(lib_mock, [])

	var ca := _make_area_with_mock(lib_mock)

	# Act
	ca.initialize()

	# Assert — step 1：_state == READY，不卡 INITIALIZING
	assert_int(int(ca._get_state_for_test())).is_equal(int(CandidateArea.State.READY))

	# Assert — step 2：3 槽全 null
	assert_object(ca.get_shape_at(0)).is_null()
	assert_object(ca.get_shape_at(1)).is_null()
	assert_object(ca.get_shape_at(2)).is_null()


## AC-20 step 2（is_slot_empty 视角）：空池时 is_slot_empty 全部 true。
func test_pool_empty_all_slots_are_empty() -> void:
	# Arrange
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	_stub_get_shapes(lib_mock, [])

	var ca := _make_area_with_mock(lib_mock)

	# Act
	ca.initialize()

	# Assert
	assert_bool(ca.is_slot_empty(0)).is_true()
	assert_bool(ca.is_slot_empty(1)).is_true()
	assert_bool(ca.is_slot_empty(2)).is_true()


## AC-20 step 4：空池时 initialized 信号仍然 emit。
func test_pool_empty_emits_initialized_signal() -> void:
	# Arrange
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	_stub_get_shapes(lib_mock, [])

	var ca := _make_area_with_mock(lib_mock)
	# monitor_signals 必须在 initialize() 调用前注册
	monitor_signals(ca, false)

	# Act
	ca.initialize()

	# Assert — initialized 信号已 emit（R7 不死锁：即使空池也发出完成信号）
	await assert_signal(ca).is_emitted("initialized")


## AC-20 step 5：空池后调用 consume(0) 不抛异常（consume 保持 pass 占位）。
##
## 注意：push_warning 文本（"shape pool exhausted at slot N"）为项目级 tech debt，
## headless 下无法被 GdUnit4 拦截，仅断言行为（无崩溃）。
func test_pool_empty_consume_does_not_throw() -> void:
	# Arrange
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	_stub_get_shapes(lib_mock, [])

	var ca := _make_area_with_mock(lib_mock)
	ca.initialize()

	# Act & Assert — consume(0) 不抛异常，测试正常结束即为通过
	ca.consume(0)
	assert_bool(true).is_true()  # 显式 pass：证明无异常抛出


## AC-20 step 6（R3 补位填补）— deferred，属 Story 003。
## 本测试不覆盖空池后 R3 补位逻辑。Story 003 实现后补充。


# ===========================================================================
# 边界：mock 返回长度 1 数组（部分填充 + 部分 R7 fail-safe）
# ===========================================================================

## 边界：mock 返回 [shape_a]（长度 1）→ Slot[0]=shape_a，Slot[1/2]=null，_state == READY。
func test_partial_fill_one_shape_slot0_filled_rest_null() -> void:
	# Arrange — mock 只返回 1 个形状（模拟池快耗尽）
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	var shape_a: ShapeData = _make_shape(CellState.CellColor.RED)
	_stub_get_shapes(lib_mock, [shape_a])

	var ca := _make_area_with_mock(lib_mock)

	# Act
	ca.initialize()

	# Assert — Slot[0] 有形状
	assert_object(ca.get_shape_at(0)).is_equal(shape_a)
	assert_bool(ca.is_slot_empty(0)).is_false()

	# Assert — Slot[1/2] 为 null（R7 fail-safe 触发）
	assert_object(ca.get_shape_at(1)).is_null()
	assert_object(ca.get_shape_at(2)).is_null()
	assert_bool(ca.is_slot_empty(1)).is_true()
	assert_bool(ca.is_slot_empty(2)).is_true()

	# Assert — 状态仍为 READY（不因部分空槽卡 INITIALIZING）
	assert_int(int(ca._get_state_for_test())).is_equal(int(CandidateArea.State.READY))


## 边界：部分填充时 initialized 信号仍然 emit。
func test_partial_fill_one_shape_emits_initialized_signal() -> void:
	# Arrange
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	var shape_a: ShapeData = _make_shape(CellState.CellColor.BLUE)
	_stub_get_shapes(lib_mock, [shape_a])

	var ca := _make_area_with_mock(lib_mock)
	monitor_signals(ca, false)

	# Act
	ca.initialize()

	# Assert
	await assert_signal(ca).is_emitted("initialized")
