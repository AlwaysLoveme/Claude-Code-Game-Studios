## ShapeData：单个 Polyomino 形状 + 颜色的完整描述。
##
## 纯数据类，无场景树依赖，可在 GdUnit4 headless 环境中直接构造。
## cells 存储相对于 anchor cell (0,0) 的格坐标偏移列表。
## 外部引用路径：ShapeData.new(cells, CellState.CellColor.BLUE)。
class_name ShapeData


## 格坐标偏移列表，相对于 anchor cell (0,0)。
var cells: Array[Vector2i]

## 已分配颜色（NONE 不在候选区生成，但类型上合法）。
var color: CellState.CellColor


## 构造函数。
##
## 参数：
##   p_cells  — 形状格偏移列表，类型 Array[Vector2i]
##   p_color  — 分配颜色，类型 CellState.CellColor
func _init(p_cells: Array[Vector2i], p_color: CellState.CellColor) -> void:
	cells = p_cells
	color = p_color
