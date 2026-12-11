## ShapeLibrary：Polyomino 形状池 + 颜色权重表 + RNG 接口。
##
## 管理 10 种 Polyomino 形状的内部形状池，提供颜色权重初始化与确定性随机数种子设置。
## Story 003/004/005（形状抽取、颜色抽取、fill_rate 加权）在此基础上扩展，本类不实现。
## 依赖：CellState（引用 CellState.CellColor 枚举）
##
## 使用示例：
##   var lib := ShapeLibrary.new()
##   add_child(lib)  # 触发 _ready，初始化形状池
##   lib.set_rng_seed(42)
##   lib.set_size_profile(0.0)  # 早期关卡激进模式（默认）
class_name ShapeLibrary extends Node


# ---------------------------------------------------------------------------
# 常量（尺寸权重档，GDD F1 修订版 Tuning Knobs）
# ---------------------------------------------------------------------------

## 激进档（level_safety=0）：大块主力，1/2格稀有。索引 = 格数（1..4）。
const _SIZE_W_AGGRESSIVE := { 4: 0.78, 3: 0.12, 2: 0.06, 1: 0.04 }

## 安全档（level_safety=1）：小块主力（满盘救济）。索引 = 格数（1..4）。
const _SIZE_W_SAFE := { 4: 0.15, 3: 0.20, 2: 0.30, 1: 0.35 }


# ---------------------------------------------------------------------------
# 私有变量
# ---------------------------------------------------------------------------

## 内部形状池，每个元素为一种 Polyomino 的格坐标偏移（PackedVector2Array）。
var _shape_pool: Array[PackedVector2Array] = []

## 颜色权重表。无类型 Dictionary（Control Manifest 强制）。
## key = int(CellState.CellColor)，value = float 权重（0.0–1.0，总和为 1.0）。
## 不含 NONE(0)。
var _color_weights: Dictionary = {}

## 随机数生成器实例，供后续抽取逻辑使用。
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

## 关卡难度档：0.0=早期激进（无安全网）/ 1.0=后期满救济。默认 0.0（早期关卡）。
var _level_safety: float = 0.0


# ---------------------------------------------------------------------------
# 生命周期
# ---------------------------------------------------------------------------

func _ready() -> void:
	_init_shape_pool()
	_init_default_color_weights()


# ---------------------------------------------------------------------------
# 公开 API
# ---------------------------------------------------------------------------

## 设置 RNG 种子以实现确定性随机序列。
##
## 参数：
##   seed — 整数种子值
##
## 示例：
##   lib.set_rng_seed(42)
func set_rng_seed(seed: int) -> void:
	_rng.seed = seed


## 设置关卡难度档 level_safety ∈ [0,1]（0=早期激进，1=后期满救济）。
##
## 参数：
##   level_safety — 难度档，越界钳制到 [0.0, 1.0] 并 push_error；NaN→0.0
##
## 示例：
##   lib.set_size_profile(0.0)   # 早期关卡：大块主导
##   lib.set_size_profile(1.0)   # 后期关卡：满盘救济激活
func set_size_profile(level_safety: float) -> void:
	if is_nan(level_safety):
		_level_safety = 0.0
		push_error("ShapeLibrary.set_size_profile: level_safety is NaN, clamped to 0.0")
		return
	var v: float = clamp(level_safety, 0.0, 1.0)
	if v != level_safety:
		push_error("ShapeLibrary.set_size_profile: level_safety=%f out of range [0.0, 1.0], clamped to %f" % [level_safety, v])
	_level_safety = v


## 设置颜色权重表（关卡加载器调用）。
##
## 参数：
##   weights — 无类型 Dictionary（Control Manifest 强制；key=int(CellColor)，value=float 权重）
##
## 行为：
##   - NONE(0) key 静默忽略（E4 / AC-12）
##   - 仅保留正权重（value > 0.0）
##   - 清洗后为空时保留上次有效权重并 push_error（AC-11）
##   - GOLD key 透传，不内部过滤（TR-shape-008；MVP 阶段 GOLD 不出现由关卡加载器控制）
##   - 归一化由 _pick_weighted_color() 内部按 weights[c]/sum 完成，此处仅存原始权重
##
## 示例：
##   lib.set_color_weights({int(CellState.CellColor.BLUE): 0.7, int(CellState.CellColor.RED): 0.3})
func set_color_weights(weights: Dictionary) -> void:
	var cleaned: Dictionary = {}
	for key in weights:
		var k: int = int(key)
		if k == int(CellState.CellColor.NONE):     # NONE(0) 静默忽略
			continue
		var v: float = float(weights[key])
		if v > 0.0:                                # 仅保留正权重
			cleaned[k] = v
	if cleaned.is_empty():
		if weights.is_empty():
			push_error("ShapeLibrary.set_color_weights: empty weights dictionary")
		else:
			push_error("ShapeLibrary.set_color_weights: all weights are <= 0")
		return                                     # 保留上次有效权重
	_color_weights = cleaned                        # 新权重立即生效


# ---------------------------------------------------------------------------
# 测试钩子（仅供 GdUnit4 单元测试使用，不作为运行时公开 API）
# ---------------------------------------------------------------------------

## 测试专用：返回形状池大小。
func _get_shape_pool_size_for_test() -> int:
	return _shape_pool.size()


## 测试专用：返回指定索引形状的格数。
func _get_shape_cell_count_for_test(idx: int) -> int:
	return _shape_pool[idx].size()


## 测试专用：返回颜色权重表副本（防止外部污染）。
func _get_color_weights_for_test() -> Dictionary:
	return _color_weights.duplicate()


# ---------------------------------------------------------------------------
# 私有方法
# ---------------------------------------------------------------------------

## 初始化 10 种 Polyomino 形状池（GDD R2 表格权威定义）。
func _init_shape_pool() -> void:
	_shape_pool.clear()

	# ID 0: 1×1 单格（1 格）
	_shape_pool.append(PackedVector2Array([
		Vector2(0, 0),
	]))

	# ID 1: 1×2 横条（2 格）
	_shape_pool.append(PackedVector2Array([
		Vector2(0, 0), Vector2(1, 0),
	]))

	# ID 2: 2×1 竖条（2 格）
	_shape_pool.append(PackedVector2Array([
		Vector2(0, 0), Vector2(0, 1),
	]))

	# ID 3: 1×3 横条（3 格）
	_shape_pool.append(PackedVector2Array([
		Vector2(0, 0), Vector2(1, 0), Vector2(2, 0),
	]))

	# ID 4: 3×1 竖条（3 格）
	_shape_pool.append(PackedVector2Array([
		Vector2(0, 0), Vector2(0, 1), Vector2(0, 2),
	]))

	# ID 5: L 形（4 格）
	_shape_pool.append(PackedVector2Array([
		Vector2(0, 0), Vector2(0, 1), Vector2(0, 2), Vector2(1, 2),
	]))

	# ID 6: L 镜像（4 格）
	_shape_pool.append(PackedVector2Array([
		Vector2(1, 0), Vector2(1, 1), Vector2(1, 2), Vector2(0, 2),
	]))

	# ID 7: Z 形（横）（4 格）
	_shape_pool.append(PackedVector2Array([
		Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(2, 1),
	]))

	# ID 8: 2×2 方块（4 格）
	_shape_pool.append(PackedVector2Array([
		Vector2(0, 0), Vector2(1, 0), Vector2(0, 1), Vector2(1, 1),
	]))

	# ID 9: T 形（4 格）
	_shape_pool.append(PackedVector2Array([
		Vector2(0, 0), Vector2(1, 0), Vector2(2, 0), Vector2(1, 1),
	]))


## 初始化默认颜色权重表：BLUE=0.5，RED=0.5（各占 50%，不含 NONE）。
func _init_default_color_weights() -> void:
	_color_weights = {
		int(CellState.CellColor.BLUE): 0.5,
		int(CellState.CellColor.RED):  0.5,
	}


# ---------------------------------------------------------------------------
# 公开 API（Story 003）
# ---------------------------------------------------------------------------

## 从形状池随机抽取 count 个形状，每个形状独立分配颜色，返回 ShapeData 数组。
##
## 参数：
##   count     — 抽取数量（count < 0 视为非法输入，返回 [] 并记录错误）
##   fill_rate — 棋盘填充率提示（0.0–1.0）；驱动 smoothstep 三桶加权选形（Story 005）。
##               越界值自动钳制到 [0.0, 1.0] 并 push_error；NaN 钳制到 0.0。
##
## 返回：Array[ShapeData]（count == 0 合法返回 []；count < 0 返回 [] + push_error）
##
## 示例：
##   var shapes := lib.get_shapes(3)
##   var shapes_with_rate := lib.get_shapes(5, 0.8)
func get_shapes(count: int, fill_rate: float = 0.0) -> Array[ShapeData]:
	if count < 0:
		push_error("ShapeLibrary.get_shapes: count must be >= 0, got %d" % count)
		return []
	if _shape_pool.is_empty():
		push_error("ShapeLibrary.get_shapes: 形状池为空")
		return []
	# fill_rate 钳制：先 clamp 再单独判 is_nan，确保 NaN 与越界分支各自 push_error。
	# GDD E2.4：NaN 钳制到 0.0；GDD E2.1/E2.2：越界钳制到 [0.0, 1.0]。
	var f: float = clamp(fill_rate, 0.0, 1.0)
	if is_nan(fill_rate):
		f = 0.0
		push_error("ShapeLibrary.get_shapes: fill_rate is NaN, clamped to 0.0")
	elif f != fill_rate:
		push_error("ShapeLibrary.get_shapes: fill_rate=%f out of range [0.0, 1.0], clamped to %f" % [fill_rate, f])
	var result: Array[ShapeData] = []
	for i: int in count:
		var raw_cells: PackedVector2Array = _pick_random_shape_weighted(f)
		var cells: Array[Vector2i] = []
		for v: Vector2 in raw_cells:
			cells.append(Vector2i(int(v.x), int(v.y)))   # 新建数组 → 副本保护
		var color: CellState.CellColor = _pick_weighted_color()
		result.append(ShapeData.new(cells, color))
	return result


# ---------------------------------------------------------------------------
# 私有方法（Story 003）
# ---------------------------------------------------------------------------

## 从形状池均匀随机抽取一个形状，返回 PackedVector2Array 副本。
##
## 内部调用 .duplicate() 确保形状池不被外部修改污染（副本保护第一层）。
## 注：get_shapes 内部已切换为 _pick_random_shape_weighted；本函数保留供调试/测试使用。
func _pick_random_shape() -> PackedVector2Array:
	var idx: int = _rng.randi_range(0, _shape_pool.size() - 1)
	return _shape_pool[idx].duplicate()


## 按难度调制的尺寸权重抽形状（GDD F1 修订版）。
##
## 算法：
##   1. s = smoothstep(fill_rate)
##   2. ease = _level_safety × s          → 早期关卡 ease≡0（与 fill_rate 无关）
##   3. 逐尺寸 lerp(AGGRESSIVE, SAFE, ease)，总和恒为 1.0
##   4. 按归一化权重随机抽尺寸类 → 类内均匀抽 ID
##
## 尺寸→ID 映射（权威来源：GDD R2 + _init_shape_pool）：
##   4格：ID 5–9    3格：ID 3–4    2格：ID 1–2    1格：ID 0
##
## 参数 fill_rate 须已钳制到 [0.0, 1.0]（由 get_shapes 保证）。
func _pick_random_shape_weighted(fill_rate: float) -> PackedVector2Array:
	var s: float = fill_rate * fill_rate * (3.0 - 2.0 * fill_rate)
	var ease: float = _level_safety * s
	var w4: float = lerp(float(_SIZE_W_AGGRESSIVE[4]), float(_SIZE_W_SAFE[4]), ease)
	var w3: float = lerp(float(_SIZE_W_AGGRESSIVE[3]), float(_SIZE_W_SAFE[3]), ease)
	var w2: float = lerp(float(_SIZE_W_AGGRESSIVE[2]), float(_SIZE_W_SAFE[2]), ease)
	var w1: float = lerp(float(_SIZE_W_AGGRESSIVE[1]), float(_SIZE_W_SAFE[1]), ease)
	var w_total: float = w4 + w3 + w2 + w1
	var roll: float = _rng.randf() * w_total
	var idx: int
	if roll < w4:                       # 4格：ID 5–9 均匀抽取
		idx = _rng.randi_range(5, 9)
	elif roll < w4 + w3:               # 3格：ID 3–4 均匀抽取
		idx = _rng.randi_range(3, 4)
	elif roll < w4 + w3 + w2:         # 2格：ID 1–2 均匀抽取
		idx = _rng.randi_range(1, 2)
	else:                               # 1格：ID 0（唯一）
		idx = 0
	return _shape_pool[idx].duplicate()


## 按 _color_weights 加权随机抽取一个颜色，支持浮点误差兜底。
##
## 遍历权重表，累计权重超过 roll 时返回对应颜色。
## 最后一个 key 作为浮点误差兜底，不依赖 keys().back()。
func _pick_weighted_color() -> CellState.CellColor:
	var total: float = 0.0
	for w in _color_weights.values():
		total += w
	var roll: float = _rng.randf() * total
	var cumulative: float = 0.0
	var last_color: int = _color_weights.keys()[0]   # 浮点兜底：明确取第一个 key
	for color_key in _color_weights:
		last_color = color_key
		cumulative += _color_weights[color_key]
		if roll <= cumulative:
			return color_key as CellState.CellColor
	return last_color as CellState.CellColor          # 浮点误差兜底


# ---------------------------------------------------------------------------
# 测试钩子（Story 003 补强 ADV-01）
# ---------------------------------------------------------------------------

## 测试专用：返回指定索引的 PackedVector2Array 副本，用于验证形状池存储类型。
func _get_shape_at_for_test(idx: int) -> PackedVector2Array:
	return _shape_pool[idx].duplicate()
