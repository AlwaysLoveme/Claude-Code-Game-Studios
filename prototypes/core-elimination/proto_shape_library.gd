# PROTOTYPE - NOT FOR PRODUCTION
# Question: Block Blast 式方块放置+消除在 8×8 棋盘上是否有足够手感？颜色资源是否增加决策感？
# Date: 2026-04-23 (v2 — 偏向大形状加快填满节奏)

extends RefCounted
class_name ProtoShapeLibrary

const SHAPE_POOL: Array = [
	# weight, shape — 权重越高越常出现
	# 1-cell (低权重)
	{"w": 1, "s": [Vector2i(0, 0)]},
	# 2-cell (低权重)
	{"w": 2, "s": [Vector2i(0, 0), Vector2i(0, 1)]},
	{"w": 2, "s": [Vector2i(0, 0), Vector2i(1, 0)]},
	# 3-cell (中权重)
	{"w": 5, "s": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2)]},
	{"w": 5, "s": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0)]},
	{"w": 4, "s": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)]},
	{"w": 4, "s": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0)]},
	{"w": 4, "s": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1)]},
	{"w": 4, "s": [Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1)]},
	# T-shape (高权重)
	{"w": 5, "s": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 1)]},
	# 2x2 square (高权重)
	{"w": 6, "s": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1)]},
	# S/Z (中权重)
	{"w": 4, "s": [Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 0), Vector2i(1, 1)]},
	{"w": 4, "s": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 2)]},
	# 4-cell line (高权重 — 容易触发消除)
	{"w": 6, "s": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(0, 3)]},
	{"w": 6, "s": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0)]},
	# 5-cell L (高权重 — 大块加速填满)
	{"w": 4, "s": [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2)]},
	{"w": 4, "s": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 0), Vector2i(2, 0)]},
	# 3x3 corner (高权重)
	{"w": 3, "s": [Vector2i(0, 0), Vector2i(0, 1), Vector2i(0, 2), Vector2i(1, 0), Vector2i(2, 0)]},
]

var _rng := RandomNumberGenerator.new()
var _total_weight: int = 0

func _init() -> void:
	_rng.randomize()
	_total_weight = 0
	for entry in SHAPE_POOL:
		_total_weight += entry.w

func random_shape() -> Array:
	var roll: int = _rng.randi_range(1, _total_weight)
	var cumulative: int = 0
	for entry in SHAPE_POOL:
		cumulative += entry.w
		if roll <= cumulative:
			return entry.s.duplicate()
	return SHAPE_POOL[-1].s.duplicate()

func random_color() -> ProtoBoard.CellColor:
	if _rng.randf() < 0.5:
		return ProtoBoard.CellColor.BLUE
	return ProtoBoard.CellColor.RED

func generate_candidate() -> Dictionary:
	return {
		"shape": random_shape(),
		"color": random_color()
	}
