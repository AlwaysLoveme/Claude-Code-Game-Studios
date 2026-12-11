## R3SupplementTest：CandidateArea.consume() + call_deferred 补位机制单元测试。
##
## 覆盖 Story 003 验收标准：
##   AC-02  槽位消耗同步语义：consume(0) 后未 await 帧末即 _slots[0]==null，其余槽不变
##   AC-03  帧末补位：consume(0) → await process_frame 后 slot[0] 被真实形状填充
##   AC-04  补位确定性 + 多样性：真实 ShapeLibrary + 固定 seed，两次独立跑序列完全一致，
##          且序列含 ≥3 种不同 shape（cells.size() 或 cells 内容）
##   AC-06  反向断言：consume+补位 不触发 candidate_area_refreshed；slot_consumed 发出正确次数
##   AC-11  slot_consumed 信号参数验证：consume(0/1/2) 各自参数正确
##   AC-13  call_log 顺序确定性：三槽同帧 consume → _resolve 只跑一次，fill_rate 统一；
##          同 seed 两遍 call_log 完全一致
##
## 测试策略：
##   - AC-02/11：不 add_child，直接手动 initialize()，无需帧推进
##   - AC-03/04/06/13：add_child(ca) + auto_free(ca) 确保 call_deferred 生效
##   - AC-04 用真实 ShapeLibrary 实例（set_rng_seed 固定）保证 RNG 多样性
##   - AC-13 用内嵌 spy class 替代 mock 捕获有序 call_log（参数 + count）
##
## 装配方式说明：
##   需要帧推进的测试（AC-03/04/06/13）：
##     add_child 前不注入 shape_library → _ready() 不自动 initialize()
##     add_child 后手动注入 + 手动 initialize()（避免 _ready 触发 + call_log 干净）
##     实际用法：先 ca = CandidateArea.new() → add_child(ca) → 注入 → initialize()
##   不需要帧推进的测试（AC-02/11）：
##     不 add_child，直接手动 initialize()（同 Story 002 初始填充测试策略）
##
## 已知 tech debt：
##   - push_warning 文本在 headless 下写入引擎日志，无法被 GdUnit4 拦截，仅断言行为
##   - candidate_area_refreshed 反向断言用计数方式（is_not_emitted API 在 v6 未确认）
##   - _on_board_cleared 清空 _pending_supplements 属 Story 004，本测试不覆盖
##
## 测试环境：GdUnit4 v6.1.3 headless，Godot 4.7
class_name R3SupplementTest extends GdUnitTestSuite


# ---------------------------------------------------------------------------
# 内嵌 Spy：记录 get_shapes call_log，供 AC-13 有序参数断言
# ---------------------------------------------------------------------------

## SpyShapeLibrary：包装真实 ShapeLibrary，记录每次 get_shapes 调用参数。
##
## 用途：AC-13 需要捕获 get_shapes 的调用次数、count、fill_rate 参数顺序。
## 设计：继承 ShapeLibrary 并 override get_shapes，调用 super() 保留真实 RNG 行为，
##       额外把 {count, fill_rate} 追加到 _call_log。
## 注意：_call_log 为 Array[Dictionary]，测试通过 _call_log 属性直接读取（无封装）。
class _SpyShapeLibrary extends ShapeLibrary:
	## 调用记录，每项 = {count: int, fill_rate: float}。
	var _call_log: Array[Dictionary] = []

	## override get_shapes，记录参数后 super() 完成真实抽形逻辑。
	func get_shapes(count: int, fill_rate: float = 0.0) -> Array[ShapeData]:
		_call_log.append({"count": count, "fill_rate": fill_rate})
		return super.get_shapes(count, fill_rate)


# ---------------------------------------------------------------------------
# 辅助：构造一个真实 ShapeLibrary（含 _ready 初始化）
# ---------------------------------------------------------------------------

## 构造真实 ShapeLibrary 并加入场景树（触发 _ready 初始化形状池）。
func _make_real_library(seed_val: int) -> ShapeLibrary:
	var lib := ShapeLibrary.new()
	add_child(lib)
	auto_free(lib)
	lib.set_rng_seed(seed_val)
	return lib


## 构造 _SpyShapeLibrary（含 _ready）。
func _make_spy_library(seed_val: int) -> _SpyShapeLibrary:
	var spy := _SpyShapeLibrary.new()
	add_child(spy)
	auto_free(spy)
	spy.set_rng_seed(seed_val)
	return spy


## 构造 mock BoardState，固定 width/height/occupied_count → fill_rate。
## 用 GdUnit4 mock + do_return 注入返回值。
func _make_mock_board(width: int, height: int, occupied: int) -> BoardState:
	var board: BoardState = mock(BoardState)
	do_return(width).on(board).get_width()
	do_return(height).on(board).get_height()
	do_return(occupied).on(board).get_occupied_count()
	return board


## 辅助：用类型化 helper 桩定 get_shapes(1, fr)，避免无类型 Array 导致赋值报错。
func _stub_get_shapes_1(lib_mock: ShapeLibrary, fr: float, shapes: Array[ShapeData]) -> void:
	do_return(shapes).on(lib_mock).get_shapes(1, fr)


## 辅助：构造 1 格 ShapeData（用于 mock 返回）。
func _make_shape(color: CellState.CellColor) -> ShapeData:
	var cells: Array[Vector2i] = [Vector2i(0, 0)]
	return ShapeData.new(cells, color)


## 辅助：构造 CandidateArea，不 add_child（AC-02/11 策略，无帧推进需求）。
## board_state 允许为 null（Story 003 中 _get_fill_rate 有 null 防御）。
func _make_area_no_child(lib: ShapeLibrary, board: BoardState) -> CandidateArea:
	var ca := CandidateArea.new()
	ca.shape_library = lib
	ca.board_state = board
	auto_free(ca)
	return ca


## 辅助：构造 CandidateArea，add_child（AC-03/04/06/13 策略，需要帧推进）。
## 先 new → add_child（不注入 lib，_ready 不触发 initialize）→ 注入 → initialize()。
func _make_area_with_child(lib: ShapeLibrary, board: BoardState) -> CandidateArea:
	var ca := CandidateArea.new()
	add_child(ca)         # _ready 此时 shape_library==null，不触发 initialize
	auto_free(ca)
	ca.shape_library = lib
	ca.board_state = board
	ca.initialize()       # 手动初始化，call_log 从此点开始（initialize 会记录 count=3）
	return ca


# ===========================================================================
# AC-02：槽位消耗同步语义
# ===========================================================================

## AC-02：consume(0) 后**无需 await**，slot[0] 立即为空（_slots[0]==null）。
## 验证 step1+2 同步执行；帧末补位 (call_deferred) 尚未到来。
func test_consume_slot0_immediately_empty_before_frame() -> void:
	# Arrange
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	var shape_a: ShapeData = _make_shape(CellState.CellColor.BLUE)
	var shape_b: ShapeData = _make_shape(CellState.CellColor.RED)
	var shape_c: ShapeData = _make_shape(CellState.CellColor.BLUE)
	var shapes_init: Array[ShapeData] = [shape_a, shape_b, shape_c]
	do_return(shapes_init).on(lib_mock).get_shapes(3, 0.0)
	var ca := _make_area_no_child(lib_mock, null)
	ca.initialize()

	# Act — 桩定 get_shapes(1, 0.0) 供补位使用（不影响本断言）
	var fill_shape: ShapeData = _make_shape(CellState.CellColor.RED)
	_stub_get_shapes_1(lib_mock, 0.0, [fill_shape])
	ca.consume(0)

	# Assert — 未 await，slot[0] 已同步置空
	assert_bool(ca.is_slot_empty(0)).is_true()
	assert_object(ca.get_shape_at(0)).is_null()


## AC-02：consume(0) 不影响 slot[1] 和 slot[2]（邻槽不变）。
func test_consume_slot0_does_not_affect_other_slots() -> void:
	# Arrange
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	var shape_a: ShapeData = _make_shape(CellState.CellColor.BLUE)
	var shape_b: ShapeData = _make_shape(CellState.CellColor.RED)
	var shape_c: ShapeData = _make_shape(CellState.CellColor.BLUE)
	var shapes_init: Array[ShapeData] = [shape_a, shape_b, shape_c]
	do_return(shapes_init).on(lib_mock).get_shapes(3, 0.0)
	var ca := _make_area_no_child(lib_mock, null)
	ca.initialize()

	var fill_shape: ShapeData = _make_shape(CellState.CellColor.RED)
	_stub_get_shapes_1(lib_mock, 0.0, [fill_shape])
	ca.consume(0)

	# Assert — slot[1/2] 未受影响
	assert_bool(ca.is_slot_empty(1)).is_false()
	assert_object(ca.get_shape_at(1)).is_equal(shape_b)
	assert_bool(ca.is_slot_empty(2)).is_false()
	assert_object(ca.get_shape_at(2)).is_equal(shape_c)


# ===========================================================================
# AC-03：帧末补位
# ===========================================================================

## AC-03：consume(0) → await process_frame → slot[0] 被 mock 返回的形状填充。
func test_consume_slot0_filled_after_frame() -> void:
	# Arrange
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	# initialize 用 (3, 0.0)
	var shape_a: ShapeData = _make_shape(CellState.CellColor.BLUE)
	var shape_b: ShapeData = _make_shape(CellState.CellColor.RED)
	var shape_c: ShapeData = _make_shape(CellState.CellColor.BLUE)
	var shapes_init: Array[ShapeData] = [shape_a, shape_b, shape_c]
	do_return(shapes_init).on(lib_mock).get_shapes(3, 0.0)
	# 补位用 (1, 0.0)（board_state == null → fill_rate = 0.0）
	var fill_shape: ShapeData = _make_shape(CellState.CellColor.RED)
	_stub_get_shapes_1(lib_mock, 0.0, [fill_shape])

	var ca := _make_area_with_child(lib_mock, null)

	# Act
	ca.consume(0)
	await get_tree().process_frame

	# Assert
	assert_bool(ca.is_slot_empty(0)).is_false()
	assert_object(ca.get_shape_at(0)).is_equal(fill_shape)


## AC-03：帧末补位后 _pending_supplements 已清空。
func test_consume_pending_supplements_cleared_after_frame() -> void:
	# Arrange
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	var shape_a: ShapeData = _make_shape(CellState.CellColor.BLUE)
	var shape_b: ShapeData = _make_shape(CellState.CellColor.RED)
	var shape_c: ShapeData = _make_shape(CellState.CellColor.BLUE)
	var shapes_init: Array[ShapeData] = [shape_a, shape_b, shape_c]
	do_return(shapes_init).on(lib_mock).get_shapes(3, 0.0)
	var fill_shape: ShapeData = _make_shape(CellState.CellColor.RED)
	_stub_get_shapes_1(lib_mock, 0.0, [fill_shape])

	var ca := _make_area_with_child(lib_mock, null)

	ca.consume(0)
	# consume 后帧末前 _pending_supplements 应有 key=0
	assert_bool(ca._get_pending_supplements_for_test().has(0)).is_true()

	await get_tree().process_frame

	# 帧末后应清空
	assert_bool(ca._get_pending_supplements_for_test().is_empty()).is_true()


# ===========================================================================
# AC-04：补位确定性 + 多样性（真实 ShapeLibrary + 固定 seed）
# ===========================================================================

## AC-04：固定 seed，两次独立跑序列完全一致（确定性验证）。
## 真实 ShapeLibrary 实例 + set_rng_seed(12345) + mock BoardState(fill_rate=0.5)。
## 连续 10 次 consume(0)+await → 记录 shape.cells.size()；
## 销毁重建 + 同 seed 再跑 10 次 → 序列完全相同。
func test_consume_determinism_same_seed_same_sequence() -> void:
	# 第一轮
	var board_mock1: BoardState = _make_mock_board(6, 6, 18)  # fill_rate = 18/(6*6) = 0.5

	var lib1 := ShapeLibrary.new()
	add_child(lib1)
	auto_free(lib1)
	lib1.set_rng_seed(12345)

	var ca1 := CandidateArea.new()
	add_child(ca1)
	auto_free(ca1)
	ca1.shape_library = lib1
	ca1.board_state = board_mock1
	ca1.initialize()
	# 跳过 initialize 消耗的 RNG 状态影响（initialize 抽了 3 个形状）
	# 用同一方式两次，确保对称

	var seq1: Array[int] = []
	for _i: int in 10:
		ca1.consume(0)
		await get_tree().process_frame
		var s: ShapeData = ca1.get_shape_at(0)
		assert_object(s).is_not_null()
		seq1.append(s.cells.size())

	# 第二轮（完全重建）
	var board_mock2: BoardState = _make_mock_board(6, 6, 18)

	var lib2 := ShapeLibrary.new()
	add_child(lib2)
	auto_free(lib2)
	lib2.set_rng_seed(12345)

	var ca2 := CandidateArea.new()
	add_child(ca2)
	auto_free(ca2)
	ca2.shape_library = lib2
	ca2.board_state = board_mock2
	ca2.initialize()

	var seq2: Array[int] = []
	for _i: int in 10:
		ca2.consume(0)
		await get_tree().process_frame
		var s: ShapeData = ca2.get_shape_at(0)
		assert_object(s).is_not_null()
		seq2.append(s.cells.size())

	# Assert：两序列完全一致
	assert_int(seq1.size()).is_equal(10)
	assert_int(seq2.size()).is_equal(10)
	for i: int in 10:
		assert_int(seq1[i]).is_equal(seq2[i])


## AC-04：序列中至少 3 种不同 cells.size()（多样性验证，证明 RNG 真实工作）。
## 注：连续 10 次固定 seed=12345，形状多样性足以满足 ≥3 种不同 size。
func test_consume_diversity_at_least_3_distinct_shapes() -> void:
	# Arrange
	var board_mock: BoardState = _make_mock_board(6, 6, 18)
	var lib := ShapeLibrary.new()
	add_child(lib)
	auto_free(lib)
	lib.set_rng_seed(12345)

	var ca := CandidateArea.new()
	add_child(ca)
	auto_free(ca)
	ca.shape_library = lib
	ca.board_state = board_mock
	ca.initialize()

	var seen_sizes: Dictionary = {}
	for _i: int in 10:
		ca.consume(0)
		await get_tree().process_frame
		var s: ShapeData = ca.get_shape_at(0)
		assert_object(s).is_not_null()
		seen_sizes[s.cells.size()] = true

	# 至少 3 种不同 size（1/2/3/4 格均可出现）
	assert_bool(seen_sizes.size() >= 3).is_true()


## AC-04 控制实验：不同 seed 得到不同序列（证明 seed 真实影响结果）。
func test_consume_different_seed_different_sequence() -> void:
	# seed A
	var board_a: BoardState = _make_mock_board(6, 6, 18)
	var lib_a := ShapeLibrary.new()
	add_child(lib_a)
	auto_free(lib_a)
	lib_a.set_rng_seed(11111)

	var ca_a := CandidateArea.new()
	add_child(ca_a)
	auto_free(ca_a)
	ca_a.shape_library = lib_a
	ca_a.board_state = board_a
	ca_a.initialize()

	var seq_a: Array[int] = []
	for _i: int in 10:
		ca_a.consume(0)
		await get_tree().process_frame
		var s: ShapeData = ca_a.get_shape_at(0)
		seq_a.append(s.cells.size())

	# seed B
	var board_b: BoardState = _make_mock_board(6, 6, 18)
	var lib_b := ShapeLibrary.new()
	add_child(lib_b)
	auto_free(lib_b)
	lib_b.set_rng_seed(99999)

	var ca_b := CandidateArea.new()
	add_child(ca_b)
	auto_free(ca_b)
	ca_b.shape_library = lib_b
	ca_b.board_state = board_b
	ca_b.initialize()

	var seq_b: Array[int] = []
	for _i: int in 10:
		ca_b.consume(0)
		await get_tree().process_frame
		var s: ShapeData = ca_b.get_shape_at(0)
		seq_b.append(s.cells.size())

	# 两序列应有差异（不全相同）
	var all_same: bool = true
	for i: int in 10:
		if seq_a[i] != seq_b[i]:
			all_same = false
			break
	assert_bool(all_same).is_false()


# ===========================================================================
# AC-06：反向断言——consume 不触发 candidate_area_refreshed
# ===========================================================================

## AC-06：consume(0)+await 后 candidate_area_refreshed 未 emit，slot_consumed emit 1 次。
func test_consume_no_candidate_area_refreshed_single_consume() -> void:
	# Arrange
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	var shapes_init: Array[ShapeData] = [
		_make_shape(CellState.CellColor.BLUE),
		_make_shape(CellState.CellColor.RED),
		_make_shape(CellState.CellColor.BLUE),
	]
	do_return(shapes_init).on(lib_mock).get_shapes(3, 0.0)
	var fill_shape: ShapeData = _make_shape(CellState.CellColor.RED)
	_stub_get_shapes_1(lib_mock, 0.0, [fill_shape])

	var board_mock: BoardState = _make_mock_board(6, 6, 0)
	var ca := _make_area_with_child(lib_mock, board_mock)
	monitor_signals(ca, false)

	# Act
	ca.consume(0)
	await get_tree().process_frame

	# Assert — slot_consumed emit 1 次（含参数 0）
	await assert_signal(ca).is_emitted("slot_consumed", [0])
	# candidate_area_refreshed 未 emit（反向断言：用 emit_count 方式）
	assert_signal(ca).is_not_emitted("candidate_area_refreshed")


## AC-06 边界：连续 3 次 consume → slot_consumed emit 3 次 / refreshed 0 次。
func test_consume_three_times_slot_consumed_3_refreshed_0() -> void:
	# Arrange
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	var shapes_init: Array[ShapeData] = [
		_make_shape(CellState.CellColor.BLUE),
		_make_shape(CellState.CellColor.RED),
		_make_shape(CellState.CellColor.BLUE),
	]
	do_return(shapes_init).on(lib_mock).get_shapes(3, 0.0)

	# 三个槽各自补位（fill_rate = 0.0，board_state == null → _get_fill_rate()=0.0）
	var fill_a: ShapeData = _make_shape(CellState.CellColor.RED)
	var fill_b: ShapeData = _make_shape(CellState.CellColor.BLUE)
	var fill_c: ShapeData = _make_shape(CellState.CellColor.RED)
	# 注意：_resolve_pending_supplements 遍历顺序为 keys() 顺序（0/1/2）
	# 每次补位单独 get_shapes(1, 0.0)，需要桩定多次返回
	# GdUnit4 mock 对同方法同参数默认返回最后一次 do_return 的值（连续覆盖）
	# 若需顺序不同，可分别 consume 并 await，此处接受返回同 fill 实例
	var fill_shapes: Array[ShapeData] = [fill_a]
	_stub_get_shapes_1(lib_mock, 0.0, fill_shapes)

	var ca := _make_area_with_child(lib_mock, null)
	monitor_signals(ca, false)

	# Act：三次 consume，无帧间隔（同帧批量）
	ca.consume(0)
	ca.consume(1)
	ca.consume(2)
	await get_tree().process_frame

	# Assert — slot_consumed emit 3 次
	await assert_signal(ca).is_emitted("slot_consumed", [0])
	await assert_signal(ca).is_emitted("slot_consumed", [1])
	await assert_signal(ca).is_emitted("slot_consumed", [2])
	# candidate_area_refreshed 未 emit
	assert_signal(ca).is_not_emitted("candidate_area_refreshed")
	# 三槽补位后均非空
	assert_bool(ca.is_slot_empty(0)).is_false()
	assert_bool(ca.is_slot_empty(1)).is_false()
	assert_bool(ca.is_slot_empty(2)).is_false()


# ===========================================================================
# AC-11：slot_consumed 信号参数验证
# ===========================================================================

## AC-11：consume(0) emit slot_consumed(0)。
func test_consume_slot0_emits_slot_consumed_with_index_0() -> void:
	# Arrange
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	var shapes_init: Array[ShapeData] = [
		_make_shape(CellState.CellColor.BLUE),
		_make_shape(CellState.CellColor.RED),
		_make_shape(CellState.CellColor.BLUE),
	]
	do_return(shapes_init).on(lib_mock).get_shapes(3, 0.0)
	var ca := _make_area_no_child(lib_mock, null)
	ca.initialize()
	monitor_signals(ca, false)

	# 桩定补位（无 child，call_deferred 不会实际执行，但桩定避免 mock 报 unexpected call）
	var fill_shape: ShapeData = _make_shape(CellState.CellColor.RED)
	_stub_get_shapes_1(lib_mock, 0.0, [fill_shape])

	# Act
	ca.consume(0)

	# Assert
	await assert_signal(ca).is_emitted("slot_consumed", [0])


## AC-11：consume(1) emit slot_consumed(1)。
func test_consume_slot1_emits_slot_consumed_with_index_1() -> void:
	# Arrange
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	var shapes_init: Array[ShapeData] = [
		_make_shape(CellState.CellColor.BLUE),
		_make_shape(CellState.CellColor.RED),
		_make_shape(CellState.CellColor.BLUE),
	]
	do_return(shapes_init).on(lib_mock).get_shapes(3, 0.0)
	var ca := _make_area_no_child(lib_mock, null)
	ca.initialize()
	monitor_signals(ca, false)

	var fill_shape: ShapeData = _make_shape(CellState.CellColor.RED)
	_stub_get_shapes_1(lib_mock, 0.0, [fill_shape])

	# Act
	ca.consume(1)

	# Assert
	await assert_signal(ca).is_emitted("slot_consumed", [1])


## AC-11：consume(2) emit slot_consumed(2)。
func test_consume_slot2_emits_slot_consumed_with_index_2() -> void:
	# Arrange
	var lib_mock: ShapeLibrary = mock(ShapeLibrary)
	var shapes_init: Array[ShapeData] = [
		_make_shape(CellState.CellColor.BLUE),
		_make_shape(CellState.CellColor.RED),
		_make_shape(CellState.CellColor.BLUE),
	]
	do_return(shapes_init).on(lib_mock).get_shapes(3, 0.0)
	var ca := _make_area_no_child(lib_mock, null)
	ca.initialize()
	monitor_signals(ca, false)

	var fill_shape: ShapeData = _make_shape(CellState.CellColor.RED)
	_stub_get_shapes_1(lib_mock, 0.0, [fill_shape])

	# Act
	ca.consume(2)

	# Assert
	await assert_signal(ca).is_emitted("slot_consumed", [2])


# ===========================================================================
# AC-13：call_log 顺序确定性（三槽同帧 consume）
# ===========================================================================

## AC-13 主测试：依次 consume(0/1/2)（同帧）→ await process_frame。
## 断言：
##   (1) call_log.size()==4（initialize 记录 1 条 count=3 + 帧末补位 3 次独立 count=1）
##   (2) call_log[0] = {count:3, fill_rate:0.0}（initialize 的 get_shapes(3, 0.0)）
##   (3) call_log[1..3] 的 count 均==1（逐槽独立补位，非批量）
##   (4) call_log[1..3] 的 fill_rate 相同且等于帧末 board 快照值（0.5，固定 mock）
##   (5) 三槽 is_slot_empty 全 false
##   (6) 同 seed 两遍 call_log 完全一致
func test_consume_three_slots_same_frame_call_log_order() -> void:
	# 第一轮
	var board1: BoardState = _make_mock_board(6, 6, 18)   # fill_rate = 0.5
	var spy1 := _make_spy_library(42)
	var ca1 := CandidateArea.new()
	add_child(ca1)
	auto_free(ca1)
	ca1.shape_library = spy1
	ca1.board_state = board1
	ca1.initialize()  # call_log[0] = {count:3, fill_rate:0.0}

	ca1.consume(0)
	ca1.consume(1)
	ca1.consume(2)
	await get_tree().process_frame
	# _resolve 只跑一次，内部 3 次 get_shapes(1, fill_rate)

	var log1: Array[Dictionary] = spy1._call_log.duplicate()

	# Assert 第一轮 call_log 结构
	assert_int(log1.size()).is_equal(4)
	# index 0：initialize
	assert_int(int(log1[0]["count"])).is_equal(3)
	assert_float(float(log1[0]["fill_rate"])).is_equal_approx(0.0, 0.001)
	# index 1..3：逐槽补位
	for i: int in range(1, 4):
		assert_int(int(log1[i]["count"])).is_equal(1)
		assert_float(float(log1[i]["fill_rate"])).is_equal_approx(0.5, 0.001)
	# 三槽均已补位
	assert_bool(ca1.is_slot_empty(0)).is_false()
	assert_bool(ca1.is_slot_empty(1)).is_false()
	assert_bool(ca1.is_slot_empty(2)).is_false()

	# 第二轮（同 seed，验证确定性）
	var board2: BoardState = _make_mock_board(6, 6, 18)
	var spy2 := _make_spy_library(42)
	var ca2 := CandidateArea.new()
	add_child(ca2)
	auto_free(ca2)
	ca2.shape_library = spy2
	ca2.board_state = board2
	ca2.initialize()

	ca2.consume(0)
	ca2.consume(1)
	ca2.consume(2)
	await get_tree().process_frame

	var log2: Array[Dictionary] = spy2._call_log.duplicate()

	# call_log 完全一致（count + fill_rate 均相同）
	assert_int(log2.size()).is_equal(log1.size())
	for i: int in log1.size():
		assert_int(int(log2[i]["count"])).is_equal(int(log1[i]["count"]))
		assert_float(float(log2[i]["fill_rate"])).is_equal_approx(
			float(log1[i]["fill_rate"]), 0.001
		)


## AC-13 幂等性边界：同帧 consume(0) 两次 → Dictionary 幂等，帧末只补位 1 次（call_log 多 1 条而非 2）。
func test_consume_same_slot_twice_same_frame_idempotent() -> void:
	# Arrange
	var board: BoardState = _make_mock_board(6, 6, 0)
	var spy := _make_spy_library(7)
	var ca := CandidateArea.new()
	add_child(ca)
	auto_free(ca)
	ca.shape_library = spy
	ca.board_state = board
	ca.initialize()  # call_log[0]

	# Act：同帧连续 consume(0) 两次
	ca.consume(0)
	ca.consume(0)  # slot[0] 已为 null，_pending_supplements[0]=true 仍幂等
	await get_tree().process_frame

	var log: Array[Dictionary] = spy._call_log.duplicate()

	# call_log[0] = initialize(count=3)，call_log[1] = 补位 slot[0] 一次（非两次）
	# 注意：第二个 consume(0) 时 _slots[0] 已为 null，consume 仍会执行（READY 状态）
	# 但 _pending_supplements[0]=true 幂等不重复入队 → 帧末只补位 1 次
	assert_int(log.size()).is_equal(2)  # initialize(1) + resolve_slot0(1)
	assert_int(int(log[0]["count"])).is_equal(3)   # initialize
	assert_int(int(log[1]["count"])).is_equal(1)   # 补位 slot[0] 一次
