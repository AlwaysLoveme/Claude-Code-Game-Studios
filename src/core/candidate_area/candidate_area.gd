## CandidateArea：候选区数据层 + 4 态状态机骨架。
##
## 持有 3 个槽位（合法含 null），提供查询接口。
## 状态转换由 initialize（Story 002）、consume（Story 003）、
## refresh（Story 004）等后续 Story 实现。
##
## 依赖：
##   ShapeLibrary（src/core/shape_library/shape_library.gd）— 形状池，由外部注入
##   BoardState（src/core/board_state/board_state.gd）— Story 003+ 使用，允许 null
##   ShapeData（src/core/shape_library/shape_data.gd）
##
## 依赖注入方式：GameScene._initialize_systems() 阶段通过 @export 属性注入。
##
## 公开 API：
##   initialize() -> void              — 初始填充 3 个槽位并进入 READY（R2 / R7 fail-safe）
##   get_shape_at(slot_index) -> ShapeData  — 查询单槽形状，越界返回 null
##   is_slot_empty(slot_index) -> bool      — 判断单槽是否为空
##   get_all_shapes() -> Array[ShapeData]   — 返回所有非 null 形状的副本
##   consume(slot_index) -> void            — 消耗槽位（Story 003 实现）
##   reset() -> void                        — 重置候选区（Story 006 实现）
##
## Story 003 新增：
##   consume(slot_index)：置空槽位 + emit slot_consumed + call_deferred 补位
##   _resolve_pending_supplements()：帧末批量补位（仅 call_deferred 路径调用）
##   _get_fill_rate()：计算棋盘填充率，用于驱动 shape_library.get_shapes 权重
class_name CandidateArea extends Node

## 槽位总数（TR-candidate-001）。registry 锁定值，不可在运行时修改。
const CANDIDATE_SLOT_COUNT: int = 3

## 候选区生命周期状态枚举（ADR-0007）。
enum State { INITIALIZING, READY, REFRESHING, DESTROYED }

## 刷新触发原因枚举（ADR-0007）。
enum RefreshReason { BOARD_CLEARED }

## 形状库依赖注入（ADR-0007）。
## GameScene._initialize_systems() 阶段注入；注入后 _ready() 自动调用 initialize()。
## 测试中可在 add_child 前赋值，或跳过 add_child 直接手动调用 initialize()。
@export var shape_library: ShapeLibrary

## 棋盘状态依赖注入（ADR-0007，Story 003+ 使用）。
## 本 Story（002）不使用此字段，允许为 null。
@export var board_state: BoardState

## 槽位数组。
## 类型为 Array[Variant] 而非 Array[ShapeData]，
## 因为 null 在语义上是合法槽位状态（TR-candidate-009）。
var _slots: Array[Variant] = [null, null, null]

## 当前生命周期状态。
var _state: State = State.INITIALIZING

## 待补位槽位队列（TR-candidate-004）。
## key = slot_index（int），value = true（占位 bool，幂等性保证）。
## consume() 写入，_resolve_pending_supplements() 读取并清空。
## Story 004（board_cleared）可在帧末前调用 clear() 取消所有待补位。
var _pending_supplements: Dictionary = {}

## 槽位被消耗时发出（Story 003 实现后触发）。
signal slot_consumed(slot_index: int)

## 候选区全量刷新完成时发出（Story 004 实现后触发）。
signal candidate_area_refreshed(reason: RefreshReason)

## 候选区初始化完成时发出（Story 002，_state 切换为 READY 之后 emit）。
signal initialized


## 场景树就绪回调。
##
## 若 shape_library 已注入，则自动调用 initialize()。
## 防御设计：未注入时不自动初始化，由测试或 GameScene 手动调用 initialize()。
## Story 004 将在此追加 board_cleared 信号连接。
func _ready() -> void:
	if shape_library != null:
		initialize()


## 初始填充候选区（TR-candidate-002）。
##
## 从 shape_library 抽取 CANDIDATE_SLOT_COUNT 个形状填入槽位，
## 然后将状态切换为 READY 并发出 initialized 信号。
##
## R7 fail-safe（TR-candidate-012）：
##   若形状池耗尽导致返回数组不足，多余槽位置 null 并 push_warning；
##   即使存在空槽，状态仍进入 READY（不死锁约束）。
##   initialized 信号在 _state = READY 之后 emit。
##
## 调用时机：GameScene._initialize_systems() 注入 shape_library 后，
##   或测试中手动注入后直接调用。
func initialize() -> void:
	_state = State.INITIALIZING
	var shapes: Array[ShapeData] = shape_library.get_shapes(CANDIDATE_SLOT_COUNT, 0.0)
	for i: int in CANDIDATE_SLOT_COUNT:
		if i < shapes.size():
			_slots[i] = shapes[i]
		else:
			push_warning("CandidateArea: shape pool exhausted at slot %d" % i)  # R7 fail-safe
			_slots[i] = null
	_state = State.READY   # 即使有空槽也进入 READY（R7 不死锁约束）
	initialized.emit()     # 必须在 _state = READY 之后 emit（TR-candidate-002）


## 查询指定槽位的形状。
##
## 参数：
##   slot_index — 槽位索引，合法范围 [0, CANDIDATE_SLOT_COUNT)
##
## 返回：
##   对应槽位的 ShapeData 实例，若槽位为空或索引越界则返回 null。
##
## 注意：越界时会触发 push_warning，但不抛出异常（TR-candidate-010）。
func get_shape_at(slot_index: int) -> ShapeData:
	if slot_index < 0 or slot_index >= CANDIDATE_SLOT_COUNT:
		push_warning("CandidateArea.get_shape_at: out of range slot_index=%d" % slot_index)
		return null
	return _slots[slot_index]  # 可能返回 null（合法，TR-candidate-009）


## 判断指定槽位是否为空。
##
## 参数：
##   slot_index — 槽位索引
##
## 返回：
##   true 表示槽位为空（null）或索引越界；false 表示槽位持有 ShapeData 实例。
##
## 注意：越界不触发警告（查询不变更状态，TR-candidate-009）。
func is_slot_empty(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= CANDIDATE_SLOT_COUNT:
		return true  # 越界视为空
	return _slots[slot_index] == null


## 返回所有非空槽位形状的副本数组（保留原始顺序，过滤 null）。
##
## 返回：
##   Array[ShapeData]，元素顺序对应 _slots 从低到高索引，不含 null。
##   全空时返回空数组 []。
##
## 注意：每次调用都新建数组（AC-15 副本保护，禁止返回 _slots 引用）。
func get_all_shapes() -> Array[ShapeData]:
	var result: Array[ShapeData] = []  # 必须新建数组（AC-15 副本保护）
	for s: Variant in _slots:
		if s != null:
			result.append(s)
	return result


## 消耗指定槽位（Story 003，TR-candidate-003）。
##
## 步骤：
##   1. 将 _slots[slot_index] 置为 null（同步）
##   2. emit slot_consumed（同步）
##   3. 将 slot_index 入队 _pending_supplements（幂等）
##   4. call_deferred("_resolve_pending_supplements")——推迟补位到帧末
##
## 忽略场景：
##   - _state != READY：push_warning 并 return（不补位）
##   - slot_index 越界：push_warning 并 return
##
## 注意：同帧内多次 consume 同一 slot 因 Dictionary 幂等只补位一次。
## Story 004 的 _on_board_cleared 可在帧末前 clear _pending_supplements 取消所有补位。
##
## 参数：
##   slot_index — 要消耗的槽位索引，合法范围 [0, CANDIDATE_SLOT_COUNT)
func consume(slot_index: int) -> void:
	if _state != State.READY:
		push_warning("CandidateArea.consume: ignored in state %s" % State.keys()[_state])
		return
	if slot_index < 0 or slot_index >= CANDIDATE_SLOT_COUNT:
		push_warning("CandidateArea.consume: out of range slot_index=%d" % slot_index)
		return
	# step 1+2：置空 + emit slot_consumed（同步）
	_slots[slot_index] = null
	slot_consumed.emit(slot_index)
	# step 3：入队 _pending_supplements（幂等：同帧重复 consume 同槽不重复入队）
	_pending_supplements[slot_index] = true
	# step 4：推迟到帧末补位，不立即调用 get_shapes
	call_deferred("_resolve_pending_supplements")


## 帧末批量补位（TR-candidate-003 step 5，TR-candidate-004）。
##
## 由 call_deferred 驱动，禁止外部直接调用。
## 若 _pending_supplements 已被 _on_board_cleared（Story 004）清空，则静默返回。
## 遍历所有待补位槽，从 shape_library 各取 1 个形状填充；
## 空池时 push_warning 并跳过（槽位保持 null，不抛异常）。
## 帧末结束后无论是否成功均清空 _pending_supplements。
func _resolve_pending_supplements() -> void:
	# R3.5 C4 契约：若已被 Story 004 _on_board_cleared 提前清空，直接退出
	if _pending_supplements.is_empty():
		return
	var fill_rate: float = _get_fill_rate()
	for slot_index: int in _pending_supplements.keys():
		assert(_slots[slot_index] == null, "R3 step 5: slot must be null after step 1")
		var shapes: Array[ShapeData] = shape_library.get_shapes(1, fill_rate)
		if shapes.is_empty():
			push_warning("CandidateArea: shape pool exhausted at slot %d" % slot_index)
			continue
		_slots[slot_index] = shapes[0]
		# 视觉淡入由 Story 007 R8 视觉层实现，本 Story 仅完成数据补位
	_pending_supplements.clear()  # 帧末后必须清空（TR-candidate-004，即使部分槽位空池）


## 计算棋盘当前填充率（TR-candidate-005）。
##
## fill_rate = get_occupied_count / (width * height)
## board_state 为 null 或 total <= 0 时返回 0.0（防御性兜底）。
##
## 返回：
##   float ∈ [0.0, 1.0]，0.0 表示空棋盘或无法计算
func _get_fill_rate() -> float:
	if board_state == null:
		return 0.0
	var total: int = board_state.get_width() * board_state.get_height()
	if total <= 0:
		return 0.0  # 防御：理论不发生（GRID_W/H ≥ 6）
	return float(board_state.get_occupied_count()) / float(total)


## 重置候选区至初始状态（Story 006 实现）。
func reset() -> void:
	pass  # Story 006


## 测试专用：直接设置槽位内容（绕过尚未实现的 initialize/consume）。
##
## 参数：
##   slots — Array，长度不超过 CANDIDATE_SLOT_COUNT；
##            超出部分补 null，不足部分以 null 填充。
##
## 警告：仅供单元测试调用，生产代码禁止调用此方法。
func _set_slots_for_test(slots: Array) -> void:
	for i: int in CANDIDATE_SLOT_COUNT:
		_slots[i] = slots[i] if i < slots.size() else null


## 测试专用：返回当前内部状态，供 AC-10 / AC-20 state 断言使用。
##
## 警告：仅供单元测试调用，生产代码禁止调用此方法。
func _get_state_for_test() -> State:
	return _state


## 测试专用：返回 _pending_supplements 的副本（防外部污染）。
##
## 供 AC-04 幂等性断言、AC-13 帧末清空验证使用。
## 返回副本而非引用，外部修改不影响内部状态。
##
## 警告：仅供单元测试调用，生产代码禁止调用此方法。
func _get_pending_supplements_for_test() -> Dictionary:
	return _pending_supplements.duplicate()
