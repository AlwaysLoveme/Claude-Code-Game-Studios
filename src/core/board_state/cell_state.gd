## CellState 表示棋盘单元格的状态数据。
##
## 纯数据类，无场景树依赖，可在 GUT headless 环境中直接构造。
## 颜色标识符使用内部枚举 CellColor，不使用 Godot 内置 Color 类型。
## 外部引用路径：CellState.CellColor.BLUE。
class_name CellState extends RefCounted

## 单元格颜色枚举。整数值固定，防止枚举顺序变更破坏序列化。
enum CellColor {
	NONE = 0,
	BLUE = 1,
	RED  = 2,
	GOLD = 3,
}

## 单元格是否被方块占用。
var occupied: bool

## 单元格的颜色标识，使用 CellColor 枚举。
var color: CellColor

## 构造函数。无参调用时返回空白未占用单元格（occupied=false, color=NONE）。
func _init(p_occupied: bool = false, p_color: CellColor = CellColor.NONE) -> void:
	occupied = p_occupied
	color = p_color
