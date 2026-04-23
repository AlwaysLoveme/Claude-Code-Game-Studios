# PROTOTYPE - NOT FOR PRODUCTION
# Question: Block Blast 式方块放置+消除在 8×8 棋盘上是否有足够手感？颜色资源是否增加决策感？
# Date: 2026-04-23

extends RefCounted
class_name ProtoBoard

enum CellColor { NONE, BLUE, RED }

var width: int = 8
var height: int = 8
var _cells: Array = []

func _init(w: int = 8, h: int = 8) -> void:
	width = w
	height = h
	_cells.resize(w * h)
	for i in range(_cells.size()):
		_cells[i] = CellColor.NONE

func get_cell(row: int, col: int) -> CellColor:
	if row < 0 or row >= height or col < 0 or col >= width:
		return CellColor.NONE
	return _cells[row * width + col]

func set_cell(row: int, col: int, color: CellColor) -> void:
	if row < 0 or row >= height or col < 0 or col >= width:
		return
	_cells[row * width + col] = color

func is_occupied(row: int, col: int) -> bool:
	return get_cell(row, col) != CellColor.NONE

# shape offset 约定: Vector2i(row_offset, col_offset) 即 x=row, y=col

func can_place(shape: Array, anchor_row: int, anchor_col: int) -> bool:
	for offset in shape:
		var r: int = anchor_row + offset.x  # x = row
		var c: int = anchor_col + offset.y  # y = col
		if r < 0 or r >= height or c < 0 or c >= width:
			return false
		if is_occupied(r, c):
			return false
	return true

func place(shape: Array, anchor_row: int, anchor_col: int, color: CellColor) -> void:
	for offset in shape:
		set_cell(anchor_row + offset.x, anchor_col + offset.y, color)

func check_and_clear() -> Dictionary:
	var result := check_and_clear_preview()
	for cell in result.cleared:
		set_cell(cell.x, cell.y, CellColor.NONE)
	return result

func check_and_clear_preview() -> Dictionary:
	var cleared_cells: Array[Vector2i] = []
	var rows_cleared: int = 0
	var cols_cleared: int = 0

	for row in range(height):
		var full := true
		for col in range(width):
			if not is_occupied(row, col):
				full = false
				break
		if full:
			rows_cleared += 1
			for col in range(width):
				cleared_cells.append(Vector2i(row, col))

	for col in range(width):
		var full := true
		for row in range(height):
			if not is_occupied(row, col):
				full = false
				break
		if full:
			cols_cleared += 1
			for row in range(height):
				var cell := Vector2i(row, col)
				if cell not in cleared_cells:
					cleared_cells.append(cell)

	var blue_count: int = 0
	var red_count: int = 0
	for cell in cleared_cells:
		var color := get_cell(cell.x, cell.y)
		if color == CellColor.BLUE:
			blue_count += 1
		elif color == CellColor.RED:
			red_count += 1

	return {
		"cleared": cleared_cells,
		"combo": rows_cleared + cols_cleared,
		"blue": blue_count,
		"red": red_count
	}

func get_fill_rate() -> float:
	var count: int = 0
	for c in _cells:
		if c != CellColor.NONE:
			count += 1
	return float(count) / float(_cells.size())

func has_valid_placement(shape: Array) -> bool:
	for row in range(height):
		for col in range(width):
			if can_place(shape, row, col):
				return true
	return false
