## BoardState 表示棋盘状态数据（8×8 或其他尺寸的二维网格）。
##
## 纯数据 Resource，无场景树依赖，可在 GUT headless 环境中直接构造。
## 唯一初始化入口：initialize(width, height)，由 GameScene._ready() 调用。
## 所有读取方法返回副本（非内部对象引用），防止外部意外修改内部状态。
##
## 用法示例：
##   var board := BoardState.new()
##   board.initialize(8, 8)
##   var cell := board.get_cell(0, 0)   # 返回副本
##   var w := board.get_width()          # 返回 8
class_name BoardState extends Resource

## 棋盘格变更信号（ADR-0001 类型化签名）。在 set_cell / clear_cells 等写入操作后 emit。
## changed_cells: 本次写入的格坐标列表（Vector2i(row, col)）；空数组语义 = 全量重置（如 initialize）
signal board_changed(changed_cells: Array[Vector2i])

## 内部单元格一维数组，按 row * _width + col 索引。外部禁止直接访问。
var _cells: Array[CellState] = []

## 棋盘列数（宽度）。外部通过 get_width() 读取。
var _width: int = 0

## 棋盘行数（高度）。外部通过 get_height() 读取。
var _height: int = 0


## 初始化棋盘尺寸并清空所有格为默认空白状态。
##
## 唯一合法的初始化入口；支持重复调用（关卡重置）。
## 传入非正整数尺寸时记录 push_error、Debug 构建触发 assert(false)，并保留旧数据不变。
##
## 参数：
##   width  — 棋盘列数，必须 > 0
##   height — 棋盘行数，必须 > 0
func initialize(width: int, height: int) -> void:
	if width <= 0 or height <= 0:
		push_error("BoardState.initialize: 尺寸必须 > 0，收到 (%d, %d)" % [width, height])
		assert(false, "BoardState.initialize: 非法尺寸")
		return
	_width = width
	_height = height
	_cells.clear()
	_cells.resize(width * height)
	for i: int in _cells.size():
		_cells[i] = CellState.new()


## 返回棋盘列数（宽度）。
##
## 返回值：初始化前返回 0；initialize() 后返回传入的 width。
func get_width() -> int:
	return _width


## 返回棋盘行数（高度）。
##
## 返回值：初始化前返回 0；initialize() 后返回传入的 height。
func get_height() -> int:
	return _height


## 返回指定位置单元格状态的深拷贝。
##
## 越界时记录 push_error 并返回默认空白 CellState（occupied=false, color=NONE）占位，
## 不会 crash。Story 005 将完整化越界防护策略。
##
## 参数：
##   row — 行索引，合法范围 [0, height-1]
##   col — 列索引，合法范围 [0, width-1]
##
## 返回值：目标格的副本；越界时返回空白占位副本。
func get_cell(row: int, col: int) -> CellState:
	if row < 0 or row >= _height or col < 0 or col >= _width:
		push_error(
			"BoardState.get_cell: 越界 (%d, %d)，尺寸 %dx%d（height x width）" \
			% [row, col, _height, _width]
		)
		return CellState.new()
	return _copy_cell(_cells[row * _width + col])


## 写入指定位置的单元格状态（原子操作）。
##
## 写入副本防止外部持有内部引用；越界时记录 push_error、Debug 构建触发 assert(false)，
## 保留旧值不变。成功写入后 emit board_changed，通知监听者格坐标。
##
## MVP 阶段非法状态（EC6，AC-05/AC-06）：
##   - occupied=true  + color=NONE  → 拒绝写入，push_error，assert(false)，return
##   - occupied=false + color≠NONE  → 拒绝写入，push_error，assert(false)，return
## 命中非法状态时不 emit board_changed；旧值保持不变。
## 注意：Vertical Slice 引入障碍格时，occupied=true + color=NONE 防护须修改。
##
## 参数：
##   row   — 行索引，合法范围 [0, height-1]
##   col   — 列索引，合法范围 [0, width-1]
##   state — 要写入的单元格状态（深拷贝写入，外部引用不影响内部）
func set_cell(row: int, col: int, state: CellState) -> void:
	if row < 0 or row >= _height or col < 0 or col >= _width:
		push_error(
			"BoardState.set_cell: 越界 (%d, %d)，尺寸 %dx%d（height x width）" \
			% [row, col, _height, _width]
		)
		assert(false, "BoardState.set_cell: 越界写入")
		return
	if state.occupied and state.color == CellState.CellColor.NONE:
		push_error(
			"BoardState.set_cell 非法: occupied=true, color=NONE 在 MVP 阶段非法 (%d, %d)" \
			% [row, col]
		)
		assert(false, "BoardState.set_cell: occupied=true + color=NONE 非法组合")
		return
	if not state.occupied and state.color != CellState.CellColor.NONE:
		push_error(
			"BoardState.set_cell 非法: occupied=false 但 color≠NONE (%d, %d)" \
			% [row, col]
		)
		assert(false, "BoardState.set_cell: occupied=false + color≠NONE 非法组合")
		return
	_cells[row * _width + col] = _copy_cell(state)
	board_changed.emit(Array[Vector2i]([Vector2i(row, col)]))


## 返回指定行所有格的深拷贝数组。
##
## 越界时记录 push_error、Debug 构建触发 assert(false)，返回长度为 _width 的空格数组。
## 返回值为独立副本，修改不影响棋盘内部状态。
##
## 参数：
##   row — 行索引，合法范围 [0, height-1]
##
## 返回值：Array[CellState]，长度等于 get_width()。
func get_row(row: int) -> Array[CellState]:
	if row < 0 or row >= _height:
		push_error(
			"BoardState.get_row: 越界 row=%d，height=%d" % [row, _height]
		)
		assert(false, "BoardState.get_row: 越界行索引")
		var empty: Array[CellState] = []
		empty.resize(_width)
		for i: int in empty.size():
			empty[i] = CellState.new()
		return empty
	var result: Array[CellState] = []
	result.resize(_width)
	for col: int in _width:
		result[col] = _copy_cell(_cells[row * _width + col])
	return result


## 返回指定列所有格的深拷贝数组。
##
## 越界时记录 push_error、Debug 构建触发 assert(false)，返回长度为 _height 的空格数组。
## 返回值为独立副本，修改不影响棋盘内部状态。
##
## 参数：
##   col — 列索引，合法范围 [0, width-1]
##
## 返回值：Array[CellState]，长度等于 get_height()。
func get_column(col: int) -> Array[CellState]:
	if col < 0 or col >= _width:
		push_error(
			"BoardState.get_column: 越界 col=%d，width=%d" % [col, _width]
		)
		assert(false, "BoardState.get_column: 越界列索引")
		var empty: Array[CellState] = []
		empty.resize(_height)
		for i: int in empty.size():
			empty[i] = CellState.new()
		return empty
	var result: Array[CellState] = []
	result.resize(_height)
	for row: int in _height:
		result[row] = _copy_cell(_cells[row * _width + col])
	return result


## 返回棋盘中已占用格的数量（O(n) 全量扫描，无缓存）。
##
## 返回值：occupied==true 的格数；未初始化时返回 0。
func get_occupied_count() -> int:
	var count: int = 0
	for cell: CellState in _cells:
		if cell.occupied:
			count += 1
	return count


## 内部：深拷贝单格 CellState。
##
## GDScript RefCounted 赋值只复制引用，必须显式逐字段重建新对象。
## 所有返回 CellState 副本的公共方法均通过此方法完成拷贝（DRY）。
##
## 参数：
##   cell — 待拷贝的源单元格
##
## 返回值：与 cell 字段值相同的全新 CellState 对象。
func _copy_cell(cell: CellState) -> CellState:
	var c := CellState.new()
	c.occupied = cell.occupied
	c.color = cell.color
	return c
