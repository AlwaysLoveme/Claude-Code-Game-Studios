# PROTOTYPE - NOT FOR PRODUCTION
# Question: Block Blast 式方块放置+消除在 8×8 棋盘上是否有足够手感？颜色资源是否增加决策感？
# Date: 2026-04-23 (v5 — Block Blast 式交互：手指跟随 + 棋盘幽灵同步)

extends Control

const GRID_SIZE: int = 8
const CELL_PADDING: int = 2
const CANDIDATE_SLOTS: int = 3
# 拖拽形状显示在手指上方多少像素
const DRAG_OFFSET_Y: float = -120.0

const BLUE_COLOR := Color(0.35, 0.55, 0.85)
const RED_COLOR := Color(0.85, 0.35, 0.40)
const EMPTY_COLOR := Color(0.15, 0.15, 0.20)
const GRID_BG := Color(0.10, 0.10, 0.15)
const CELL_BG := Color(0.20, 0.20, 0.25)

var board: ProtoBoard
var shape_lib: ProtoShapeLibrary
var candidates: Array = []
var total_blue: int = 0
var total_red: int = 0
var game_over: bool = false

var cell_size: float = 40.0
var board_origin := Vector2.ZERO
var candidate_origin := Vector2.ZERO

var dragging: bool = false
var drag_slot: int = -1
var drag_screen_pos := Vector2.ZERO
var drag_grid_anchor := Vector2i(-1, -1)

var clearing_cells: Array[Vector2i] = []
var clear_timer: float = 0.0
const CLEAR_ANIM_DURATION: float = 0.3

var combo_text: String = ""
var combo_timer: float = 0.0
const COMBO_DURATION: float = 1.2

var blue_bounce: float = 0.0
var red_bounce: float = 0.0
var _pending_clear: Dictionary = {}

func _ready() -> void:
	board = ProtoBoard.new()
	shape_lib = ProtoShapeLibrary.new()
	_refresh_candidates()

func _process(delta: float) -> void:
	if clear_timer > 0.0:
		clear_timer -= delta
		if clear_timer <= 0.0:
			_finish_clear()
	if combo_timer > 0.0:
		combo_timer -= delta
	if blue_bounce > 0.0:
		blue_bounce -= delta * 4.0
	if red_bounce > 0.0:
		red_bounce -= delta * 4.0
	if dragging:
		drag_grid_anchor = _calc_grid_anchor()
	queue_redraw()

func _calculate_layout() -> void:
	var screen_w: float = get_viewport_rect().size.x
	cell_size = floor((screen_w * 0.88) / GRID_SIZE)
	var board_w: float = cell_size * GRID_SIZE
	board_origin.x = (screen_w - board_w) / 2.0
	board_origin.y = 90.0
	candidate_origin.x = board_origin.x
	candidate_origin.y = board_origin.y + board_w + 24.0

func _shape_bounds(shape: Array) -> Array:
	var min_r: int = 999; var max_r: int = -999
	var min_c: int = 999; var max_c: int = -999
	for offset in shape:
		min_r = min(min_r, offset.x); max_r = max(max_r, offset.x)
		min_c = min(min_c, offset.y); max_c = max(max_c, offset.y)
	return [min_r, max_r, min_c, max_c]

func _drag_origin() -> Vector2:
	return drag_screen_pos + Vector2(0, DRAG_OFFSET_Y)

func _calc_anchor_float() -> Vector2:
	# 返回浮点网格锚点（不 round），用于拖拽形状平滑绘制
	if drag_slot < 0 or drag_slot >= candidates.size() or candidates[drag_slot] == null:
		return Vector2(-99, -99)
	var shape: Array = candidates[drag_slot].shape
	var b := _shape_bounds(shape)
	var center_r: float = (b[0] + b[1]) / 2.0
	var center_c: float = (b[2] + b[3]) / 2.0
	var origin := _drag_origin()
	var local := origin - board_origin
	# 形状中心在网格中的浮点位置
	var grid_center_r: float = local.y / cell_size
	var grid_center_c: float = local.x / cell_size
	# 锚点（shape offset=0,0 的位置）= 中心网格坐标 - 形状中心偏移
	return Vector2(grid_center_r - center_r, grid_center_c - center_c)

func _calc_grid_anchor() -> Vector2i:
	var f := _calc_anchor_float()
	if f.x < -90:
		return Vector2i(-1, -1)
	return Vector2i(int(round(f.x)), int(round(f.y)))

func _refresh_candidates() -> void:
	candidates.clear()
	for i in range(CANDIDATE_SLOTS):
		candidates.append(_generate_placeable())

func _generate_placeable() -> Dictionary:
	for attempt in range(30):
		var cand := shape_lib.generate_candidate()
		if board.has_valid_placement(cand.shape):
			return cand
	return shape_lib.generate_candidate()

func _color_for(c: ProtoBoard.CellColor) -> Color:
	match c:
		ProtoBoard.CellColor.BLUE: return BLUE_COLOR
		ProtoBoard.CellColor.RED: return RED_COLOR
		_: return EMPTY_COLOR

# --- Drawing (order matters: board → ghost → drag piece on top) ---

func _draw() -> void:
	_calculate_layout()
	draw_rect(Rect2(Vector2.ZERO, get_viewport_rect().size), Color(0.08, 0.08, 0.12))
	_draw_resource_bar()
	_draw_board()
	_draw_clear_anim()
	_draw_board_ghost()
	_draw_candidates()
	_draw_drag_piece()  # 最后画，在最上层
	_draw_combo()
	if game_over:
		_draw_game_over()

func _draw_resource_bar() -> void:
	var x: float = board_origin.x
	var y: float = 30.0
	var blue_size: int = int(22 * (1.0 + max(blue_bounce, 0.0) * 0.3))
	var red_size: int = int(22 * (1.0 + max(red_bounce, 0.0) * 0.3))
	draw_string(ThemeDB.fallback_font, Vector2(x, y + 20), "燃料: %d" % total_blue, HORIZONTAL_ALIGNMENT_LEFT, -1, blue_size, BLUE_COLOR)
	draw_string(ThemeDB.fallback_font, Vector2(x + 220, y + 20), "齿轮: %d" % total_red, HORIZONTAL_ALIGNMENT_LEFT, -1, red_size, RED_COLOR)

func _draw_board() -> void:
	var board_w: float = cell_size * GRID_SIZE
	draw_rect(Rect2(board_origin - Vector2(4, 4), Vector2(board_w + 8, board_w + 8)), GRID_BG)
	for row in range(GRID_SIZE):
		for col in range(GRID_SIZE):
			var rect := _cell_rect(row, col)
			var color := board.get_cell(row, col)
			if color != ProtoBoard.CellColor.NONE:
				draw_rect(rect, _color_for(color))
				draw_rect(Rect2(rect.position, Vector2(rect.size.x, 3)), _color_for(color).lightened(0.3))
			else:
				draw_rect(rect, CELL_BG)

func _draw_clear_anim() -> void:
	if clear_timer <= 0.0:
		return
	var progress: float = 1.0 - (clear_timer / CLEAR_ANIM_DURATION)
	var flash_alpha: float = (1.0 - progress) * 0.9
	for cell in clearing_cells:
		var rect := _cell_rect(cell.x, cell.y)
		var expanded := Rect2(rect.position - Vector2(2, 2) * progress, rect.size + Vector2(4, 4) * progress)
		draw_rect(expanded, Color(1, 1, 1, flash_alpha))

func _draw_board_ghost() -> void:
	if not dragging or drag_slot < 0 or drag_slot >= candidates.size():
		return
	var cand = candidates[drag_slot]
	if cand == null:
		return
	var anchor := drag_grid_anchor
	# 只有锚点在棋盘范围内才画幽灵
	var any_visible := false
	for offset in cand.shape:
		var r: int = anchor.x + offset.x
		var c: int = anchor.y + offset.y
		if r >= 0 and r < GRID_SIZE and c >= 0 and c < GRID_SIZE:
			any_visible = true
			break
	if not any_visible:
		return
	var valid: bool = board.can_place(cand.shape, anchor.x, anchor.y)
	for offset in cand.shape:
		var r: int = anchor.x + offset.x
		var c: int = anchor.y + offset.y
		if r < 0 or r >= GRID_SIZE or c < 0 or c >= GRID_SIZE:
			continue
		var rect := _cell_rect(r, c)
		if valid:
			var gc := _color_for(cand.color)
			gc.a = 0.5
			draw_rect(rect, gc)
			draw_rect(Rect2(rect.position, Vector2(rect.size.x, 3)), Color(1, 1, 1, 0.2))
		else:
			draw_rect(rect, Color(0.9, 0.2, 0.2, 0.35))

func _draw_candidates() -> void:
	var slot_w: float = (cell_size * GRID_SIZE) / CANDIDATE_SLOTS
	for i in range(CANDIDATE_SLOTS):
		var slot_x: float = candidate_origin.x + i * slot_w
		var slot_rect := Rect2(slot_x + 4, candidate_origin.y, slot_w - 8, cell_size * 2.8)
		if dragging and drag_slot == i:
			draw_rect(slot_rect, Color(0.22, 0.22, 0.28))
			continue
		draw_rect(slot_rect, Color(0.16, 0.16, 0.20))
		draw_rect(Rect2(slot_rect.position, Vector2(slot_rect.size.x, 2)), Color(0.25, 0.25, 0.30))
		if i >= candidates.size() or candidates[i] == null:
			continue
		_draw_shape_in_rect(candidates[i].shape, candidates[i].color, slot_rect)

func _draw_shape_in_rect(shape: Array, color: ProtoBoard.CellColor, rect: Rect2) -> void:
	var preview_cell: float = cell_size * 0.55
	var min_r: int = 999; var max_r: int = -999
	var min_c: int = 999; var max_c: int = -999
	for offset in shape:
		min_r = min(min_r, offset.x); max_r = max(max_r, offset.x)
		min_c = min(min_c, offset.y); max_c = max(max_c, offset.y)
	var shape_w: float = (max_c - min_c + 1) * preview_cell
	var shape_h: float = (max_r - min_r + 1) * preview_cell
	var ox: float = rect.position.x + (rect.size.x - shape_w) / 2.0
	var oy: float = rect.position.y + (rect.size.y - shape_h) / 2.0
	for offset in shape:
		var px: float = ox + (offset.y - min_c) * preview_cell
		var py: float = oy + (offset.x - min_r) * preview_cell
		var cr := Rect2(px + 1, py + 1, preview_cell - 2, preview_cell - 2)
		draw_rect(cr, _color_for(color))
		draw_rect(Rect2(cr.position, Vector2(cr.size.x, 2)), _color_for(color).lightened(0.3))

func _draw_drag_piece() -> void:
	# 跟随手指平滑移动
	# 关键：用和 _draw_board_ghost 完全相同的坐标系（board_origin + grid * cell_size）
	# 只是用浮点 anchor 而非整数 anchor，保证对齐
	if not dragging or drag_slot < 0 or drag_slot >= candidates.size():
		return
	var cand = candidates[drag_slot]
	if cand == null:
		return
	var anchor_f := _calc_anchor_float()
	if anchor_f.x < -90:
		return
	for offset in cand.shape:
		var r: float = anchor_f.x + float(offset.x)
		var c: float = anchor_f.y + float(offset.y)
		# 和 _cell_rect 完全相同的公式，只是 r/c 是浮点
		var rect := Rect2(
			board_origin.x + c * cell_size + CELL_PADDING,
			board_origin.y + r * cell_size + CELL_PADDING,
			cell_size - CELL_PADDING * 2,
			cell_size - CELL_PADDING * 2
		)
		var clr := _color_for(cand.color)
		draw_rect(rect, clr)
		draw_rect(Rect2(rect.position, Vector2(rect.size.x, 3)), clr.lightened(0.3))

func _draw_combo() -> void:
	if combo_timer <= 0.0:
		return
	var alpha: float = min(combo_timer / 0.3, 1.0)
	var rise: float = (COMBO_DURATION - combo_timer) * 30.0
	var screen_w: float = get_viewport_rect().size.x
	var y: float = board_origin.y - 10.0 - rise
	draw_string(ThemeDB.fallback_font, Vector2(screen_w / 2.0 - 40, y), combo_text, HORIZONTAL_ALIGNMENT_CENTER, -1, 36, Color(1, 0.9, 0.3, alpha))

func _draw_game_over() -> void:
	var screen := get_viewport_rect().size
	draw_rect(Rect2(Vector2.ZERO, screen), Color(0, 0, 0, 0.65))
	var cx: float = screen.x / 2.0
	draw_string(ThemeDB.fallback_font, Vector2(cx - 90, screen.y / 2.0 - 30), "GAME OVER", HORIZONTAL_ALIGNMENT_CENTER, -1, 36, Color.WHITE)
	draw_string(ThemeDB.fallback_font, Vector2(cx - 110, screen.y / 2.0 + 15), "燃料 %d   齿轮 %d" % [total_blue, total_red], HORIZONTAL_ALIGNMENT_CENTER, -1, 24, Color(0.8, 0.8, 0.8))
	draw_string(ThemeDB.fallback_font, Vector2(cx - 60, screen.y / 2.0 + 60), "点击重新开始", HORIZONTAL_ALIGNMENT_CENTER, -1, 18, Color(0.6, 0.6, 0.6))

func _cell_rect(row: int, col: int) -> Rect2:
	return Rect2(
		board_origin.x + col * cell_size + CELL_PADDING,
		board_origin.y + row * cell_size + CELL_PADDING,
		cell_size - CELL_PADDING * 2,
		cell_size - CELL_PADDING * 2
	)

# --- Input ---

var _restart_cooldown: bool = false

func _input(event: InputEvent) -> void:
	# 重启冷却：防止重启的鼠标释放触发意外放置
	if _restart_cooldown:
		if (event is InputEventMouseButton and not event.pressed) or (event is InputEventScreenTouch and not event.pressed):
			_restart_cooldown = false
		return

	if game_over:
		if (event is InputEventMouseButton or event is InputEventScreenTouch) and event.pressed:
			_restart()
		return

	if event is InputEventScreenTouch:
		if event.pressed:
			_try_start_drag(event.position)
		else:
			_try_end_drag()
	elif event is InputEventScreenDrag:
		if dragging:
			drag_screen_pos = event.position
	elif event is InputEventMouseButton:
		if event.pressed:
			_try_start_drag(event.position)
		else:
			_try_end_drag()
	elif event is InputEventMouseMotion and dragging:
		drag_screen_pos = event.position

func _try_start_drag(pos: Vector2) -> void:
	if clear_timer > 0.0:
		return
	var slot_w: float = (cell_size * GRID_SIZE) / CANDIDATE_SLOTS
	for i in range(CANDIDATE_SLOTS):
		var slot_x: float = candidate_origin.x + i * slot_w
		var slot_rect := Rect2(slot_x, candidate_origin.y, slot_w, cell_size * 2.8)
		if slot_rect.has_point(pos) and i < candidates.size() and candidates[i] != null:
			dragging = true
			drag_slot = i
			drag_screen_pos = pos
			drag_grid_anchor = _calc_grid_anchor()
			return

func _try_end_drag() -> void:
	if not dragging or drag_slot < 0:
		dragging = false
		drag_slot = -1
		return
	var cand = candidates[drag_slot]
	if cand == null:
		dragging = false
		drag_slot = -1
		return
	var anchor := drag_grid_anchor
	if anchor.x >= 0 and board.can_place(cand.shape, anchor.x, anchor.y):
		board.place(cand.shape, anchor.x, anchor.y, cand.color)
		candidates[drag_slot] = null
		_start_clear_check()
	dragging = false
	drag_slot = -1

func _start_clear_check() -> void:
	var result := board.check_and_clear_preview()
	if result.cleared.size() > 0:
		clearing_cells = result.cleared
		clear_timer = CLEAR_ANIM_DURATION
		_pending_clear = result
	else:
		if _all_slots_empty():
			_refresh_candidates()
		_check_game_over()

func _finish_clear() -> void:
	if _pending_clear.is_empty():
		return
	for cell in _pending_clear.cleared:
		board.set_cell(cell.x, cell.y, ProtoBoard.CellColor.NONE)
	total_blue += _pending_clear.blue
	total_red += _pending_clear.red
	if _pending_clear.blue > 0:
		blue_bounce = 1.0
	if _pending_clear.red > 0:
		red_bounce = 1.0
	if _pending_clear.combo >= 2:
		combo_text = "×%d 消除！" % _pending_clear.combo
		combo_timer = COMBO_DURATION
	_pending_clear = {}
	if _all_slots_empty():
		_refresh_candidates()
	_check_game_over()

func _all_slots_empty() -> bool:
	for c in candidates:
		if c != null:
			return false
	return true

func _check_game_over() -> void:
	for i in range(candidates.size()):
		if candidates[i] == null:
			continue
		if board.has_valid_placement(candidates[i].shape):
			return
	game_over = true

func _restart() -> void:
	board = ProtoBoard.new(GRID_SIZE, GRID_SIZE)
	total_blue = 0
	total_red = 0
	game_over = false
	dragging = false
	drag_slot = -1
	clearing_cells.clear()
	clear_timer = 0.0
	combo_timer = 0.0
	_pending_clear = {}
	_restart_cooldown = true
	_refresh_candidates()
