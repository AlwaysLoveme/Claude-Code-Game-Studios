## FillRateWeightingTest：ShapeLibrary 难度调制尺寸加权单元测试。
##
## 覆盖 Story SL-005（修订版）验收标准（设计 spec 第 5 节）：
##   AC-A1 早期激进空盘  — set_size_profile(0.0), fill_rate=0.0：4格≥72%，1格≤8%
##   AC-A2 早期激进满盘  — set_size_profile(0.0), fill_rate=1.0：4格≥72%，1格≤8%（核心：满盘不涌现小块）
##   AC-A3 后期满盘救济  — set_size_profile(1.0), fill_rate=1.0：1格+2格≥55%
##   AC-A4 后期空盘激进  — set_size_profile(1.0), fill_rate=0.0：4格≥72%
##   AC-A5 连续过渡单调  — set_size_profile(1.0)：4格 f0>f05>f1，1格 f0<f05<f1
##   AC-A6 边界钳制     — set_size_profile(-0.5)/set_size_profile(1.5) 不崩溃
##   AC-A7 确定性       — 两实例相同 seed+profile 首次 get_shapes(3) 结果相同
##
## 理论期望（数学自检）：
##   ease = level_safety × smoothstep(fill_rate)
##   (0.0, 0.0): ease=0.0 → 4格=78%，1格=4%
##   (0.0, 1.0): ease=0.0 → 4格=78%，1格=4%  ← AC-A2 与 AC-A1 相同分布
##   (1.0, 0.0): ease=0.0 → 4格=78%，1格=4%
##   (1.0, 0.5): ease=0.5 → 4格=46.5%，1格=19.5%
##   (1.0, 1.0): ease=1.0 → 4格=15%，1格=35%，(1+2格)=65%
##
## Tech Debt 说明：
##   push_error 文本在 GdUnit4 headless 模式下无法被 assert_error 拦截（引擎日志输出，
##   非 GdUnitSignal）。AC-A6 测试仅断言行为结果（不崩溃+返回形状），与 SL-003/004 同等
##   tech debt 处理方式。
class_name FillRateWeightingTest extends GdUnitTestSuite

const SAMPLE_COUNT: int = 1000


# ---------------------------------------------------------------------------
# 辅助：构造并加入场景树，触发 _ready()
# ---------------------------------------------------------------------------

func _make_library() -> ShapeLibrary:
	var lib := ShapeLibrary.new()
	# auto_free 注册自动释放；add_child 将节点加入 GdUnitTestSuite 场景树，触发 _ready()
	add_child(auto_free(lib))
	return lib


## 辅助：统计 Array[ShapeData] 中各格数的数量。
## 返回 [count_4, count_3, count_2, count_1]（按 cells.size() 分类）。
func _count_sizes(shapes: Array[ShapeData]) -> Array[int]:
	var c4: int = 0
	var c3: int = 0
	var c2: int = 0
	var c1: int = 0
	for shape in shapes:
		var cell_count: int = shape.cells.size()
		match cell_count:
			4:
				c4 += 1
			3:
				c3 += 1
			2:
				c2 += 1
			1:
				c1 += 1
	return [c4, c3, c2, c1]


# ---------------------------------------------------------------------------
# AC-A1：早期激进 + 空盘 → 4格主导，1格稀有
# ---------------------------------------------------------------------------

## AC-A1：set_size_profile(0.0), fill_rate=0.0，1000样本。
## 理论：ease=0 → w4=78%，w1=4%。
## 容差 ±7%：4格≥0.72，1格≤0.08。
func test_early_aggressive_empty_board_large_dominates() -> void:
	# Arrange
	var lib := _make_library()
	lib.set_rng_seed(0)
	lib.set_size_profile(0.0)

	# Act
	var shapes: Array[ShapeData] = lib.get_shapes(SAMPLE_COUNT, 0.0)
	var sizes: Array[int] = _count_sizes(shapes)
	var ratio_4: float = float(sizes[0]) / float(SAMPLE_COUNT)
	var ratio_1: float = float(sizes[3]) / float(SAMPLE_COUNT)

	# Assert
	assert_int(shapes.size()).is_equal(SAMPLE_COUNT)
	assert_float(ratio_4).is_greater_equal(0.72)
	assert_float(ratio_1).is_less_equal(0.08)


# ---------------------------------------------------------------------------
# AC-A2：早期激进 + 满盘 → 4格仍主导（核心新行为：满盘不涌现小块）
# ---------------------------------------------------------------------------

## AC-A2：set_size_profile(0.0), fill_rate=1.0，1000样本。
## 理论：ease=level_safety×1.0=0×1=0 → 分布与 AC-A1 完全相同。
## 容差 ±7%：4格≥0.72，1格≤0.08。
func test_early_aggressive_full_board_still_large_dominates() -> void:
	# Arrange
	var lib := _make_library()
	lib.set_rng_seed(0)
	lib.set_size_profile(0.0)

	# Act
	var shapes: Array[ShapeData] = lib.get_shapes(SAMPLE_COUNT, 1.0)
	var sizes: Array[int] = _count_sizes(shapes)
	var ratio_4: float = float(sizes[0]) / float(SAMPLE_COUNT)
	var ratio_1: float = float(sizes[3]) / float(SAMPLE_COUNT)

	# Assert
	assert_int(shapes.size()).is_equal(SAMPLE_COUNT)
	assert_float(ratio_4).is_greater_equal(0.72)
	assert_float(ratio_1).is_less_equal(0.08)


# ---------------------------------------------------------------------------
# AC-A3：后期 + 满盘 → 小块救济激活（1格+2格合计≥55%）
# ---------------------------------------------------------------------------

## AC-A3：set_size_profile(1.0), fill_rate=1.0，1000样本。
## 理论：ease=1.0 → 1格=35%，2格=30%，合计=65%。容差 ±7%：合计≥0.55（余量10%）。
func test_late_full_board_small_rescue_activates() -> void:
	# Arrange
	var lib := _make_library()
	lib.set_rng_seed(0)
	lib.set_size_profile(1.0)

	# Act
	var shapes: Array[ShapeData] = lib.get_shapes(SAMPLE_COUNT, 1.0)
	var sizes: Array[int] = _count_sizes(shapes)
	var ratio_1_and_2: float = float(sizes[2] + sizes[3]) / float(SAMPLE_COUNT)

	# Assert
	assert_int(shapes.size()).is_equal(SAMPLE_COUNT)
	assert_float(ratio_1_and_2).is_greater_equal(0.55)


# ---------------------------------------------------------------------------
# AC-A4：后期 + 空盘 → 仍激进（ease=level_safety×0=0）
# ---------------------------------------------------------------------------

## AC-A4：set_size_profile(1.0), fill_rate=0.0，1000样本。
## 理论：s(0.0)=0 → ease=1.0×0=0 → 分布等同激进档：4格=78%，1格=4%。
## 容差 ±7%：4格≥0.72，1格≤0.08。
func test_late_empty_board_still_aggressive() -> void:
	# Arrange
	var lib := _make_library()
	lib.set_rng_seed(0)
	lib.set_size_profile(1.0)

	# Act
	var shapes: Array[ShapeData] = lib.get_shapes(SAMPLE_COUNT, 0.0)
	var sizes: Array[int] = _count_sizes(shapes)
	var ratio_4: float = float(sizes[0]) / float(SAMPLE_COUNT)
	var ratio_1: float = float(sizes[3]) / float(SAMPLE_COUNT)

	# Assert
	assert_int(shapes.size()).is_equal(SAMPLE_COUNT)
	assert_float(ratio_4).is_greater_equal(0.72)
	assert_float(ratio_1).is_less_equal(0.08)


# ---------------------------------------------------------------------------
# AC-A5：连续过渡单调性（set_size_profile(1.0)，f=0/0.5/1.0）
# ---------------------------------------------------------------------------

## AC-A5：后期模式下，随 fill_rate 升高：4格单调递减，1格单调递增。
## 理论：f=0.0→4格=78%，f=0.5→4格=46.5%，f=1.0→4格=15%（严格递降）。
##        f=0.0→1格=4%，f=0.5→1格=19.5%，f=1.0→1格=35%（严格递增）。
## 每次复位 seed=0 保证比较公平。
func test_late_profile_monotonic_transition_across_fill_rates() -> void:
	# Arrange
	var lib := _make_library()
	lib.set_size_profile(1.0)

	# Act — f=0.0
	lib.set_rng_seed(0)
	var shapes_f0: Array[ShapeData] = lib.get_shapes(SAMPLE_COUNT, 0.0)
	var sizes_f0: Array[int] = _count_sizes(shapes_f0)
	var ratio4_f0: float = float(sizes_f0[0]) / float(SAMPLE_COUNT)
	var ratio1_f0: float = float(sizes_f0[3]) / float(SAMPLE_COUNT)

	# Act — f=0.5
	lib.set_rng_seed(0)
	var shapes_f05: Array[ShapeData] = lib.get_shapes(SAMPLE_COUNT, 0.5)
	var sizes_f05: Array[int] = _count_sizes(shapes_f05)
	var ratio4_f05: float = float(sizes_f05[0]) / float(SAMPLE_COUNT)
	var ratio1_f05: float = float(sizes_f05[3]) / float(SAMPLE_COUNT)

	# Act — f=1.0
	lib.set_rng_seed(0)
	var shapes_f1: Array[ShapeData] = lib.get_shapes(SAMPLE_COUNT, 1.0)
	var sizes_f1: Array[int] = _count_sizes(shapes_f1)
	var ratio4_f1: float = float(sizes_f1[0]) / float(SAMPLE_COUNT)
	var ratio1_f1: float = float(sizes_f1[3]) / float(SAMPLE_COUNT)

	# Assert：4格占比严格单调递减
	assert_float(ratio4_f0).is_greater(ratio4_f05)
	assert_float(ratio4_f05).is_greater(ratio4_f1)

	# Assert：1格占比严格单调递增
	assert_float(ratio1_f0).is_less(ratio1_f05)
	assert_float(ratio1_f05).is_less(ratio1_f1)


# ---------------------------------------------------------------------------
# AC-A6：边界钳制——set_size_profile 越界不崩溃，get_shapes 正常返回
# ---------------------------------------------------------------------------

## AC-A6a：set_size_profile(-0.5) 越界钳制到 0.0，get_shapes(1) 返回 1 个 ShapeData。
## push_error 文本无法被 headless GdUnit4 拦截（tech debt，同 SL-003/004 处理方式）。
func test_set_size_profile_negative_clamps_and_returns_shape() -> void:
	# Arrange
	var lib := _make_library()
	lib.set_rng_seed(0)

	# Act
	lib.set_size_profile(-0.5)
	var result: Array[ShapeData] = lib.get_shapes(1)

	# Assert
	assert_int(result.size()).is_equal(1)


## AC-A6b：set_size_profile(1.5) 越界钳制到 1.0，get_shapes(1) 返回 1 个 ShapeData。
## push_error 文本无法被 headless GdUnit4 拦截（tech debt，同 SL-003/004 处理方式）。
func test_set_size_profile_above_one_clamps_and_returns_shape() -> void:
	# Arrange
	var lib := _make_library()
	lib.set_rng_seed(0)

	# Act
	lib.set_size_profile(1.5)
	var result: Array[ShapeData] = lib.get_shapes(1)

	# Assert
	assert_int(result.size()).is_equal(1)


# ---------------------------------------------------------------------------
# AC-A7：确定性——两实例相同 seed+profile 首次 get_shapes(3) 结果相同
# ---------------------------------------------------------------------------

## AC-A7：两个独立 ShapeLibrary 实例，相同 seed=0 + set_size_profile(0.0)，
## 首次 get_shapes(3) 返回完全相同的形状序列（cells.size() + color 序列均匹配）。
func test_deterministic_same_seed_and_profile_same_shapes() -> void:
	# Arrange
	var lib_a := _make_library()
	lib_a.set_rng_seed(0)
	lib_a.set_size_profile(0.0)

	var lib_b := _make_library()
	lib_b.set_rng_seed(0)
	lib_b.set_size_profile(0.0)

	# Act
	var shapes_a: Array[ShapeData] = lib_a.get_shapes(3)
	var shapes_b: Array[ShapeData] = lib_b.get_shapes(3)

	# Assert：数量相同
	assert_int(shapes_a.size()).is_equal(3)
	assert_int(shapes_b.size()).is_equal(3)

	# Assert：逐元素比较 cells.size() + color
	for i: int in shapes_a.size():
		assert_int(shapes_a[i].cells.size()).is_equal(shapes_b[i].cells.size())
		assert_int(int(shapes_a[i].color)).is_equal(int(shapes_b[i].color))


# ---------------------------------------------------------------------------
# 默认行为验证：未调用 set_size_profile 时默认 _level_safety=0.0 → 等价 AC-A2
# ---------------------------------------------------------------------------

## 默认行为：未调用 set_size_profile，get_shapes(1000, 1.0) 仍大块主导。
## 验证 _level_safety 默认值 0.0 的防御性保证。
func test_default_level_safety_zero_full_board_large_dominates() -> void:
	# Arrange
	var lib := _make_library()
	lib.set_rng_seed(0)
	# 故意不调用 set_size_profile，验证默认行为

	# Act
	var shapes: Array[ShapeData] = lib.get_shapes(SAMPLE_COUNT, 1.0)
	var sizes: Array[int] = _count_sizes(shapes)
	var ratio_4: float = float(sizes[0]) / float(SAMPLE_COUNT)

	# Assert
	assert_int(shapes.size()).is_equal(SAMPLE_COUNT)
	assert_float(ratio_4).is_greater_equal(0.72)
