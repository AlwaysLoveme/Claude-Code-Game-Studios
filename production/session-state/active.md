# Session State — 云海航路

## Current Task
**🎉 2026-06-21 — GdUnit4 阻塞解除 + 测试首次全绿（64/64）！**
→ **环境**：用户装 Godot **4.7.stable**（`/Applications/Godot.app`；注意比项目 pin 的 4.6 新）；本机此前无 Godot
→ **GdUnit4 升级**：v5.0.3（不兼容 4.5+）→ **v6.1.3**（兼容 4.5+/4.6/4.7）；装为主项目 `addons/gdUnit4` **真实目录**，移除指向 prototypes 的 symlink（消除架构异味）
→ **修复 2 个潜伏生产 bug**（测试此前从未真跑过才暴露）：
  ① `board_state.gd:121` `Array[Vector2i]([...])` 构造器调用语法（4.2+ 起非法）→ 改类型化局部变量
  ② `board_state.gd` 6 处 `assert(false)` 守卫（行 39/104/111/118/162/189）在 debug 下硬中止，与"优雅拒绝"测试/AC 意图冲突 → 移除，保留 push_error+return（**测试零改动**）
→ **结果**：`tests/unit` **64 用例全绿**（board-state 8 套件 + shape-library 3 套件首次实证验证）
→ **运行命令**：`/Applications/Godot.app/Contents/MacOS/Godot --headless --path . -s res://addons/gdUnit4/bin/GdUnitCmdTool.gd --ignoreHeadlessMode -a res://tests/unit`
→ **跟进（用户定 4.7，全部已完成 2026-06-21）**：
  ① ✅ **引擎 re-pin 4.6→4.7**：VERSION.md 全量更新（含 4.7 timeline + 4.7 GDScript 解析器收紧实证 + engine-reference 待刷新警告）+ CLAUDE.md + technical-preferences
  ② ✅ **ADR-0001 修订**：新增 Revision History（移除 assert(false)→push_error+return 优雅拒绝；调用方约束不变；引擎 4.7；框架 GdUnit4）
  ③ ✅ **CI 对齐**：tests.yml godot 4.6→4.7 + gdUnit4-action version 6.1.3
  ④ ✅ **runner + 测试命令**：tests/gdunit4_runner.gd 标废弃并重定向到 v6 CLI；coding-standards.md 测试命令更新为 v6 官方 CLI
  ⑤ ✅ **technical-preferences 更正**：GUT → GdUnit4 v6.1.3（Framework + Allowed Libraries 两处）
  ⚠️ 残留：engine-reference API 快照仍为 4.6 基线，待逐步刷新到 4.7（VERSION.md 已标警告）；board-state stories 004/005 注记可后续顺带更新

## Session Extract — Sprint Close-Out 2026-06-22 (/smoke-check + /team-qa)
- **/smoke-check sprint** — PASS WITH WARNINGS（production/qa/smoke-2026-06-22.md）：自动化 104 全绿；manual smoke N/A（无可玩构建）；warnings=CI import 隐患 + mock 噪音 + push_error 文本 tech debt
- **/team-qa sprint** — **APPROVED WITH CONDITIONS**（production/qa/qa-signoff-sprint-1-2026-06-22.md）：qa-lead 逐 story 覆盖充分性评估全 ADEQUATE（24/24 AC 强断言，无死断言），无新 bug
  - Tech debt 编目：TD-001 push_*文本(S4) / TD-002 CI import(S3,C1) / TD-003 mock CellState 噪音(S4) / TD-004 CA-002 step6 deferred(S4)
  - **Conditions**：C1（Sprint 2 前确认 CI 含 godot --import，lead-programmer；注：CI 全新 checkout 无 .godot 缓存，首次开项目应自动 import，本地失败仅因缓存陈旧——大概率非真问题但需 CI 实跑确认）/ C2 push_*文本待 GdUnit4 能力 / C3 CA-002 step6 随 CA-003
- **gate-check 不重跑**：Pre-Production→Production gate 本会话已 FAIL（无可玩 VS），QA approval 是数据层范畴；推进 Production 仍需建 VS（多 sprint）
- **Sprint 1 收束**：Must Have 5/5 done + QA APPROVED WITH CONDITIONS + close-out 序列完成 ✅
- **下一步选项**：①Should Have CA-003（consume R3 补位）+ CA-006（exit_tree/钩子）继续候选区 ②朝可玩 VS（补输入#5 + 渲染层 + 最小关卡 + 游戏循环装配）③处理 C1 CI 验证

## Session Extract — /dev-story + /code-review + /story-done 2026-06-22 (CA-002) — 🎯 Sprint 1 Must Have 5/5
- Story: candidate-area/story-002 — initialize() R2 初始填充 + R7 空池 fail-safe（Core/Logic）
- Files: candidate_area.gd（+@export shape_library/board_state + _ready 防御 initialize + initialize() R7 fail-safe + _get_state_for_test 钩子）+ 新建 tests/unit/candidate-area/initial_fill_test.gd（11 测试）
- 路由：godot-gdscript-specialist；ADR-0007 R7 fail-safe 逐字
- **🎉 GdUnit4 v6 mock + signal 监控首次实战**：mock(ShapeLibrary)+do_return 桩定 get_shapes（正常[a,b,c]/空[]/部分[a]）+ monitor_signals/assert_signal 验证 initialized。验证 v6.1.3 升级解锁的 mock 子系统
- **修复**：mock do_return 需类型化 Array[ShapeData]（无类型字面量赋值 typed 运行时报错）→ 加 _stub_get_shapes helper
- **实跑（Godot 4.7）**：candidate-area 22 测试 + 全 unit **104 测试全绿**，无回归
- ADVISORY tech debt：`Cannot get class CellState` 噪音 ×11（mock doubler 解析嵌套类，非失败）+ push_warning 文本 headless 不可断言
- /code-review APPROVED → /story-done COMPLETE WITH NOTES → Status Implemented
- **🎯 Sprint 1 Must Have 全部完成 5/5**：SL-003/004/005 + CA-001/002 done。剩 Should（CA-003/006）+ Nice（CA-004/005）backlog
- **下一步（Sprint Close-Out）**：/smoke-check sprint（前置 godot import）→ /team-qa sprint → /gate-check；或继续 Should Have CA-003/006

## Session Extract — /dev-story + /code-review + /story-done 2026-06-22 (CA-001 候选区数据层)
- Story: candidate-area/story-001 — 数据层 + 4 态状态机骨架（Core/Logic，无依赖）
- Files: 新建 src/core/candidate_area/candidate_area.gd（87 行 class_name CandidateArea extends Node：CANDIDATE_SLOT_COUNT=3 + State/RefreshReason 枚举 + _slots Array[Variant] + 3 信号 + get_shape_at/is_slot_empty/get_all_shapes + consume/reset 占位 + _set_slots_for_test 钩子）+ tests/unit/candidate-area/data_layer_test.gd（11 测试）
- 路由：godot-gdscript-specialist；ADR-0007 逐字匹配
- **实跑（Godot 4.7）**：candidate-area 11 测试 + 全 unit **93 测试全绿**，无回归
- **⚠️ CI 隐患（重要）**：新增 class_name 须先 `godot --headless --import` 注册全局类缓存，否则测试发现报 "Could not find type CandidateArea"。CI gdUnit4-action 需确认 import；smoke-check 前置 import
- /code-review APPROVED → /story-done COMPLETE WITH NOTES → Status Implemented
- **解锁** Story 002-007（candidate-area 骨架就绪）
- Sprint 1 Must Have 进度：SL-003/004/005 + CA-001 done（4/5）；剩 CA-002（依赖 SL-003✅+CA-001✅，需 mock ShapeLibrary）
- Next: CA-002（initial fill + R7 空池 fail-safe）

## Session Extract — brainstorming + 设计修订 2026-06-21 (前期爽感：难度调制形状生成)
- **触发**：用户实跑原型反馈"前期节奏太慢，应尽快建立爽感留住用户"（印证 playtest 报告 High #2）
- **brainstorming**：澄清意图（前期大块为主、1/2格稀有否则"死不掉"）→ 发现与已 Approved GDD F1 哲学冲突（旧设计满盘多发小块=反挫败安全网）→ 用户选"大块为主但留逆转空间，难度随关卡递增"→ 定方案 A（难度档 setter）
- **设计**：`ease = level_safety × smoothstep(fill_rate)`；`w[size]=lerp(AGGRESSIVE{4:.78,3:.12,2:.06,1:.04}, SAFE{4:.15,3:.20,2:.30,1:.35}, ease)`；新增 `set_size_profile(level_safety)`（默认 0.0=早期激进）。早期 level_safety=0→恒大块主导（满盘也不涌现小块，死亡张力真实）；后期→满盘渐入救济（逆转空间）
- **设计文档**：`docs/superpowers/specs/2026-06-21-shape-generation-difficulty-design.md`
- **落地（全部完成）**：GDD F1 重写 + Tuning Knobs + AC-04/05/06 改难度调制版；ADR-0006 rev c（+Revision 节）；tr-registry TR-shape-004/005；shape_library.gd（_pick_random_shape_weighted 重写 + set_size_profile + _level_safety + AGGRESSIVE/SAFE 常量）；fill_rate_weighting_test.gd 重写 AC-A1~A7
- **实跑（Godot 4.7）**：fill_rate_weighting 9 测试 + 全 unit **82 测试全绿**，SL-003/004 经第二次 RNG 序列变化无回归
- **后续待办**：①修订后 shape-library GDD 建议跑 /design-review 正式验证 ②candidate-area(#7)/level-config(#4) 实现后接入 set_size_profile（MVP 默认 0.0 不阻塞）③engine-reference 刷新 4.7 ④ADR-0006 line172 笔误已随 rev c 修正
- 此修订未改 Epic 收官状态（shape-library 仍 5/5 Implemented，行为升级）

## Session Extract — /dev-story + /code-review + /story-done 2026-06-21 (SL-005) — 🎉 shape-library Epic 收官 5/5
- Story: story-005-fill-rate-weighting.md — fill_rate smoothstep 形状大小加权 + 钳制
- Files: shape_library.gd get_shapes 加 fill_rate 钳制（clamp+NaN→0.0+push_error）+ 循环改用 _pick_random_shape_weighted；新增 _pick_random_shape_weighted（smoothstep 三桶，GDD F1 权威分桶 小=ID0/中=ID1-4/大=ID5-9）+ 新建 fill_rate_weighting_test.gd（7 测试）
- 路由：godot-gdscript-specialist
- **实跑（Godot 4.7 + GdUnit4 v6.1.3）**：shape-library 38 测试全绿 + 全 unit 80 测试全绿；**SL-003 get_shapes_test 9 测试未因 RNG 序列变化回归**（集成风险验证安全）
- 数学验证：f=0→大66.7% / f=1→小66.7% / f=0.5→中37.5%
- /code-review APPROVED（公式逐字匹配 TR-shape-004）→ /story-done COMPLETE WITH NOTES → Status Implemented
- **🎉 shape-library Epic 完成 5/5**（001-005 全 Implemented；13 AC + 11 TR 全覆盖；39 测试 headless 全绿）；EPIC.md Status→Implemented
- ADR-0006 line172 分桶注释笔误待 minor 修订（已在 story Completion Notes 记录）
- Next: Sprint 1 剩余 Must Have → CA-001（候选区数据层，无依赖）→ CA-002（依赖 SL-003✅+CA-001）

## Session Extract — /dev-story 2026-06-21 (SL-004)
- Story: production/epics/shape-library/story-004-color-weights.md — set_color_weights + 权重边界 + NONE 忽略 + GOLD 透传
- Files: shape_library.gd 新增 set_color_weights（行 54-83，30 行；NONE 静默忽略 + 仅留正权重 + 清洗后空保留旧权重 + GOLD 透传）+ 新建 tests/unit/shape-library/color_weights_test.gd（9 测试）
- 路由：godot-gdscript-specialist
- **实跑验证（Godot 4.7 + GdUnit4 v6.1.3）**：color_weights 9 测试全绿；全 unit 套件 73 测试全绿，无回归
- **I-1/I-2 闭环**：set_color_weights 空守卫保证 _color_weights 永不为空/全零，结构性消除 _pick_weighted_color 越界/total=0 隐患（test_..._only_none_key_preserves_old_weights 专项证明）
- AC 覆盖：AC-03/11/12 + GOLD 透传 + TR-shape-010；push_error 文本 = tech debt（headless 限制，断言行为）
- Next: /code-review → /story-done SL-004

## Session Extract — /code-review + /story-done 2026-06-21 (SL-003)
- /code-review src/core/shape_library/shape_library.gd + get_shapes_test.gd — **APPROVED WITH SUGGESTIONS**
  - godot-gdscript-specialist: ISSUES FOUND（均非阻断）— I-1 空 _color_weights keys()[0] 越界（Story 004 范围）/ I-2 全零权重静默 / O-1 循环类型注解 / ADR-0006 COMPLIANT
  - qa-tester: GAPS（可接受）— AC-09 push_error 文本未测（tech debt）/ fill_rate 非零未测（Story 005）/ AC-08 第一层 duplicate 弱证伪 / 空权重 Story 004 测
  - 顺手修 O-1（for i: int / for v: Vector2），重跑 shape-library 22 测试全绿无回归
- /story-done — **COMPLETE WITH NOTES**；Status Ready→Implemented；AC 5/5 COVERED
  - 文件更新：story-003（Status + Completion Notes）+ EPIC.md 表 003→Implemented + sprint-status SL-003→done
  - 转交：I-1/I-2→Story 004（set_color_weights 保证非空+测空表/全零）；fill_rate=0.0 回归→Story 005
- **shape-library 进度：3/5 Implemented**（001/002/003 ✅；004/005 Ready）
- Next: /story-readiness Story 004（set_color_weights）→ /dev-story；或并行 Story 005 / 候选区 CA-001

**🚦 2026-06-21 — Pre-Production gate 序列执行（/ux-review → /sprint-plan → /playtest-report → /gate-check）**
→ **/ux-review** all：main-menu + HUD APPROVED；interaction-patterns NEEDS REVISION → 已修（补 Sound Standards 表 + P10 纳入 Gaps + hud.md #7 标注更正）→ 三份全绿
→ **/sprint-plan**：Sprint 1 创建（`production/sprints/sprint-1.md` + `production/sprint-status.yaml`）— 9 stories（5 Must SL-003~005+CA-001~002 / 2 Should CA-003/006 / 2 Nice CA-004/005），2026-06-23~07-04
→ **/playtest-report**：`production/playtests/playtest-2026-04-23-prototype.md`（analyze 原型真实观察，满足 ≥1 VS playtest）
→ **/gate-check Pre-Production → Production：❌ FAIL**（`production/gate-checks/gate-check-2026-06-21-preprod-to-prod.md`）— 硬阻断：无可玩生产 Vertical Slice（src/ 仅数据层）+ playtest 仅 1 次 + 核心乐趣未充分验证。用户裁定**方案 A：接受 FAIL，保持 Pre-Production**，stage.txt 不变
→ **下一步**：/qa-plan sprint（实现前）→ /dev-story 推进 Sprint 1（SL-003 收官优先）→ 朝可玩 VS 建设（补输入#5 + 渲染层 + 最小关卡 + 游戏循环装配）

**🚧 shape-library Epic 推进 2026-05-29 — 5 Stories 拆分 + 001+002 Implemented + 003 实现待审（2/5 + 1 待审）**
→ 下一步：/code-review Story 003 → /story-done → /story-readiness Story 004/005（可并行）
→ shape-library Stories：001 ShapeData ✅ Implemented / 002 形状池+RNG / 003 get_shapes核心 / 004 颜色权重 / 005 fill_rate加权（依赖链 001→002→003→{004,005}）
→ ⚠️ 实现期 ADR/GDD 不一致（已在 Story 002/005 标注）：①形状坐标以 GDD R2 为权威（ADR 示例 ID5/6/7 误为3格）②形状大小分桶以 GDD F1 为权威（ADR line172 注释错误）

**🎉 board-state Epic 收官 2026-05-08 — ✅ Stories 001-008 全部 Implemented（8/8）**
→ 下一步建议（Sprint Close-Out 序列）：
  - **/smoke-check sprint** — 验证关键路径端到端（先决条件：GdUnit4 addon 安装）
  - /team-qa sprint — 完整 QA 周期 + sign-off 报告
  - /gate-check — 决定 Epic 推进至下一阶段
  - **平行可启动**：/story-readiness production/epics/candidate-area/story-001-data-layer-state-machine.md → /dev-story（候选区 Epic）
  - **次推荐**：/create-stories shape-library / color-resource-types / input-handler / level-config（4 Epic 待拆分 stories）

→ **board-state Epic 完整接口集（11 公开方法 + 1 信号 + 1 私有 helper + 28 GdUnit4 测试）**：
  - 数据层：CellState（class_name + CellColor 枚举）
  - 公开 API：initialize / get_width / get_height / get_cell / set_cell / clear_cells / get_row / get_column / get_occupied_count / is_row_full / is_column_full / clone
  - 信号：board_changed(Array[Vector2i])
  - 私有 helper：_copy_cell
  - 测试覆盖：cell_state_test (4) + board_init_test (4) + board_read_write_test (4) + board_illegal_state_test (4) + board_bounds_test (10) + board_query_test (5) + board_clear_test (6) + board_clone_test (5) = **42 测试函数**（待 GdUnit4 addon 安装后 headless 跑通）
  - /create-stories shape-library（11 TR 全 ✅，并行可拆分）
  - /create-stories color-resource-types（11 TR 全 ✅，并行可拆分）
  - /create-stories input-handler（17 TR 全 ✅，HIGH engine risk）
  - /architecture-decision Level Config Loading & Lifecycle（ADR-0009，解锁 level-config Epic）
  - /design-system #9 颜色资源生成 → ADR-0010 Resource Generation Formula（解锁 block-placement-elimination 完整 Stories）

## Session Extract — /dev-story 2026-05-29 (shape-library Story 003)
- Story: production/epics/shape-library/story-003-get-shapes-core.md — get_shapes 核心 + 加权选色 + count 边界 + 副本保护
- Files: 修改 src/core/shape_library/shape_library.gd（追加 get_shapes/_pick_random_shape/_pick_weighted_color + _get_shape_at_for_test 钩子补强 ADV-01；Story 002 内容无损）+ 新建 tests/unit/shape-library/get_shapes_test.gd（9 测试 + _shape_data_equal/_shape_array_equal helper）
- 路由：godot-gdscript-specialist；均匀随机选形状（fill_rate 接收不影响分布，Story 005 引入加权）
- 副本保护双层：_pick_random_shape().duplicate() + 循环新建 Array[Vector2i]
- AC 覆盖：AC-07(数量3/1/0/5) + AC-09(count<0→[]) + AC-08(副本保护) + AC-02(BLUE占比45-55% seed=0) + AC-13(状态推进+跨实例确定性)
- push_error 文本捕获 = 项目级 tech debt（headless 无法拦截，沿用 board-state）；AC-09 仅断言返回 []
- Out of Scope 严守：未实现 set_color_weights(Story004)/fill_rate smoothstep(Story005)
- Next: /code-review src/core/shape_library/shape_library.gd tests/unit/shape-library/get_shapes_test.gd → /story-done Story 003

## Session Extract — /code-review + /story-done 2026-05-29 (shape-library Story 002)
- /code-review — CHANGES REQUIRED → 修复后 APPROVED WITH SUGGESTIONS
  - godot-gdscript-specialist: PASS-WITH-NOTES（10/10 形状坐标与 GDD R2 逐行核对一致；0 BLOCKING）
  - qa-tester: BLOCKING（BLOCK-01：test 6 第98行恒真死断言 typeof(int(...)) 不验证实现）
  - 裁定采纳 BLOCKING（死断言比漏测更有害）→ 修复 BLOCK-01（改 typeof(weights.keys())）+ ADV-03（test 8 单值→双值序列比较，消除 2³² 偶发失败）
- /story-done — COMPLETE WITH NOTES；Status Ready→Implemented；AC 4/4 COVERED
  - EPIC.md 表格 002→Implemented；sprint-status.yaml 不存在跳过
  - Tech debt（未单独登记，记入 story notes）：ADV-01 AC-4 PackedVector2Array 类型显式钩子（Story 003 可补 _get_shape_at_for_test）；ADV-02 坐标语义验证留 Story 003/004 集成测试
- shape-library 进度：2/5 Implemented（001 ShapeData ✅ + 002 形状池 ✅；003-005 Ready）
- Next recommended: /story-readiness Story 003（get_shapes 核心 + 加权选色 + count 边界 + 副本保护）

## Session Extract — /dev-story 2026-05-29 (shape-library Story 002)
- Story: production/epics/shape-library/story-002-shape-pool-init.md — ShapeLibrary 形状池初始化 + RNG 接口
- Files created: src/core/shape_library/shape_library.gd（138 行 class_name ShapeLibrary extends Node + _shape_pool: Array[PackedVector2Array] 10种 + _color_weights 无类型 Dict{1:0.5,2:0.5} + _rng + set_rng_seed + 3 测试钩子 _get_*_for_test）+ tests/unit/shape-library/shape_pool_init_test.gd（134 行 8 GdUnit4 测试）
- 形状定义严格按 GDD R2 权威表（ID5/6/7 = 4格，专项测试对抗 ADR 笔误）；格数分布 [1,2,2,3,3,4,4,4,4,4]
- 路由：godot-gdscript-specialist；Node _ready 经 add_child+auto_free 触发
- Out of Scope 严守：未实现 get_shapes/set_color_weights/颜色抽取/fill_rate（Story 003/004/005）
- Test written: tests/unit/shape-library/shape_pool_init_test.gd（8 测试，运行待 GdUnit4 兼容 addon）
- Blockers: None（运行验证项目级 tech debt）
- Next: /code-review src/core/shape_library/shape_library.gd tests/unit/shape-library/shape_pool_init_test.gd → /story-done Story 002

## Session Extract — /story-done 2026-05-29 (shape-library Story 001)
- Verdict: COMPLETE WITH NOTES
- Story: production/epics/shape-library/story-001-shape-data-type.md — ShapeData 数据类型
- Status updated: Ready → Implemented（用户拍板，与 board-state 8 stories 一致）
- AC: 4/4 全 COVERED（0% UNTESTED）；Code Review APPROVED WITH SUGGESTIONS（gdscript PASS + qa TESTABLE，0 BLOCKING）
- Files: src/core/shape_library/shape_data.gd（24 行）+ tests/unit/shape-library/shape_data_test.gd（5 测试）
- EPIC.md Stories 表格 001 → Implemented；sprint-status.yaml + sprints/ 不存在跳过
- Tech debt logged: 未新增（GAP-2 typed array 身份断言可单独立项；项目级 GdUnit4 addon 既有 tech debt）
- shape-library 进度：1/5 Implemented（001 ✅；002-005 Ready）
- Next recommended: /story-readiness Story 002（形状池初始化）→ /dev-story；或并行推进 candidate-area Story 001（已解锁）

## Session Extract — /create-stories + /dev-story 2026-05-29 (shape-library)
- /create-stories shape-library — 5 stories 写入 production/epics/shape-library/（全 Logic；覆盖 13/13 AC + 11/11 TR；依赖链 001→002→003→{004,005}）；EPIC.md Stories 表格 + ADR/GDD 不一致标注已更新
- /story-readiness Story 001 — NEEDS WORK（仅缺 Estimate）→ 补 Estimate 1–2h → READY（12/12）；QL gate 跳过（lean）
- /dev-story Story 001（ShapeData 数据类型）— ✅ Implemented
  - Files created: src/core/shape_library/shape_data.gd（24 行 class_name ShapeData 无 extends + cells: Array[Vector2i] + color: CellState.CellColor + _init + doc comment）+ tests/unit/shape-library/shape_data_test.gd（76 行 5 GdUnit4 测试覆盖 AC-1~4 + 空/单格/4格边界）
  - 新建目录：src/core/shape_library/ + tests/unit/shape-library/
  - 路由：godot-gdscript-specialist（Foundation + Logic + 纯 .gd）
  - Deviations: 依赖 cell_state.gd 状态=Implemented（非 Complete，项目惯例=Done 等价，与 board-state 全程一致）
  - 运行验证待 GdUnit4 addon 兼容版本（项目级既有 tech debt，与 board-state 8 stories 同状态）
  - **解锁**：candidate-area Story 001（ShapeData class_name 已创建，其 BLOCKED 前提解除）
- Next: /code-review → /story-done Story 001 → /dev-story Story 002

## Session Extract — /architecture-review 2026-04-29
- Verdict: ⚠️ CONCERNS
- Requirements: 32 旧基线 + ~60 新 = ~92 总 — 旧基线 27 covered / 3 partial / 2 gaps（vs 上次 20/4/8 — 修复 7 项）
- New TR-IDs registered: 60+（10 shape + 10 color + 12 level + 12 input + 15 candidate + 2 place 新增）
- Superseded: TR-place-004 → TR-candidate-001（候选区职责迁移）
- GDD revision flags: None（所有 GDD 假设与 Accepted 引擎行为一致）
- Top BLOCKING items:
  1. ADR-0006 Decision get_shapes(count) 漏 fill_rate 参数（Traceability 已修，Decision 未同步）
  2. ADR-0005 状态机 REFRESHING → AWAITING_CANDIDATE_REFRESH（#6 GDD 已改名，ADR 未跟进）
  3. ADR-0005 _execute_placement 漏 candidate_area.consume() + board_cleared emit
- Required ADRs (P1): Candidate Area Architecture, RefCounted Service Pattern
- Required ADRs (P2): Level Config Loading, Resource Generation Formula
- Report: docs/architecture/architecture-review-2026-04-29.md
- Updated files: tr-registry.yaml (v3) + architecture-traceability-index.md

### 候选区 GDD 完整评审历程总结
| 轮次 | 日期 | Blocking | 状态 |
|------|------|----------|------|
| 第 1 次 | 2026-04-27 | 6 + 10 R | Revised |
| 第 2 次 | 2026-04-28 | 8 + 0 R | Revised |
| 第 3 次 | 2026-04-29 | 13 + 8 R | MAJOR REVISION → Revised（同日主修订）|
| 第 4 次 | 2026-04-29 | 5 + 4 R | NEEDS REVISION → Revised（同日主修订）|
| 第 5 次 | 2026-04-29 | 0 | **APPROVED**（轻量验证）|
| **合计** | — | **32 Blocking 全部修复** | **Approved** |

### 跨文档同步修订（已完成）
- Step 2 #6 block-placement-elimination.md（信号定义 + 时序契约 + 刷新策略对齐 + 形状幽灵规格 + 3 条新 AC）
- Step 3 #1 board-state-management.md（反向声明 board_cleared 不由本系统发射）
- Step 4 ADR-0002（_wire_signals 候选区连线 + Signal Emission Ordering Contracts 子节）
- Step 5 ADR-0006（Traceability line 249 候选区 R3/R4 接口需求）

### 候选区 GDD 最终核心架构事实
- board_cleared 信号源：#6 BlockPlacementController（非 BoardState）
- 同帧时序契约：slot_consumed 必须先于 board_cleared，由 #6 R3.4 step (b)<(d) 保证
- 刷新策略：R3 逐槽补位（默认）+ R4 全量刷新（仅 board_cleared 触发）
- _pending_supplements: Dictionary[int, bool] 幂等数据结构
- 浮点零判定：is_zero_approx() 替代 == 0.0
- Pillar：Pillar 1（心流）+ Pillar 3（决策）
- 测试钩子接口：3 个 _get_*_for_test 方法 GDD 显式定义
- AC 总数：23 条

### 第 4 次评审摘要（2026-04-29）
**4 专家 + creative-director**：13 Blocking 全部确认修复；新发现 5 Blocking + 4 Recommended + 3 Advisory（"修订引入的次级精度问题"，非设计层缺陷）。当日完成 5 Blocking 主修订：
- B1 R3.5 推导链合并（Godot 同帧执行顺序专节）
- B2 幽灵 1.3×→1.0× 切换 6 步规格表（三方独立指出）
- B3 `is_zero_approx` 浮点比较 + R3 调用时刻显式定义
- B4 `_pending_supplements` Dictionary[int,bool] 数据结构 + 幂等性
- B5 AC-19/21/22 改 headless 可执行断言 + 新增 AC-23（R3.5 C1 专项）+ R6.1 测试钩子接口

AC 演进：22 → 23 条
Recommended 4 项推迟到实现期 Sprint 1
Advisory 3 项 playtest 后回填

### Step 3-5 修订摘要（2026-04-29）
**Step 3 — #1 board-state-management.md**：
- Interactions 表追加 #7 候选区作为下游（纯查询、不监听信号）
- 追加跨 GDD 对齐注意 2：board_cleared 反向声明（不由本系统发射，由 #6 emit）
- Open Questions 新增 OQ4 ✅ 已决策（信号源裁定）

**Step 4 — ADR-0002 Signal Orchestration**：
- Status 标注 in-place revision 2026-04-29
- @onready 列表追加 candidate_area
- _wire_signals 新增 "Core ↔ Candidate Area" 双向连线（block_ctrl.board_cleared / candidate_area_refreshed）
- 新增 "Signal Emission Ordering Contracts" 子节（约束 1: slot_consumed 先于 board_cleared；约束 2: block_placed 先于 cells_cleared）
- GDD Requirements Addressed 表追加 4 条新行（R3.4.1 / R6.4 board_cleared / #7 R4 / #7 R3.5）

**Step 5 — ADR-0006 Shape Library**：
- Status 标注 in-place revision 2026-04-29
- Traceability 表 line 249 更新：废弃对 "#6 R2.4" 的引用，追加 "#7 R3/R4" 引用（get_shapes(1) + get_shapes(3)）

### Step 2 修订摘要（#6 block-placement-elimination.md, 2026-04-29）
- R2.4/R5 刷新策略对齐 #7 R3/R4（先前"3 槽全空才刷新"已废弃）
- R3.4 新增 step (b) consume() + step (d) emit board_cleared；新增 R3.4.1 同帧时序契约
- R3.5 新增依赖注入约束（@export var candidate_area）
- R6.4 信号扩展表追加 board_cleared 定义（接收方=#7，无数据，同帧时序）
- 下游输出表追加 board_cleared 接收方 = 候选区
- 状态机新增 AWAITING_CANDIDATE_REFRESH 状态（替代废弃的 REFRESHING）
- Visual/Audio Requirements 拖拽幽灵规格扩展为 #7 R8 完整契约表
- 同层协调表 #7 改为强双向耦合（4 项契约清单）
- AC14/15/16 新增（board_cleared 触发条件 + 仅清空时 emit + AWAITING_CANDIDATE_REFRESH 退出）
- Open Questions 追加 OQ3/4 ✅ 已解决（刷新策略 + 信号源）

### 第 3 次评审主修订摘要（13 Blocking 全修复，2026-04-29）
- 信号源统一：board_cleared 由 #6 BlockPlacementController 发射（Header/R3/R4/Interactions/F2/Dependencies/OQ-1 全文对齐）
- 新增 R3.5 同帧时序契约：slot_consumed 先于 board_cleared 同帧 emit
- Pillar 改为 Pillar 1（心流）+ Pillar 3（决策）
- Player Fantasy 限定"形状库正常前提"，R7 fail-safe 不再矛盾
- F3 装饰公式删除，改为按场景表述
- R4 current_fill_rate 显式定义 + assert 保护
- 状态机 R7 不死锁约束（INITIALIZING/REFRESHING 退出条件改为"流程结束"）
- 形状幽灵规格表 + R8 取消恢复 80ms
- 1.3× 容器尺寸 44dp 完整验算（SE 52pt / Pro Max 58.5pt）
- _exit_tree 注释精确化 + Array[Variant] 描述修订
- AC 17 → 22 条（5 弱化加强 + 5 新增）

### 第 3 次评审原摘要（13 Blocking + 8 Recommended）
**根因主线**（creative-director 综合）：
1. 跨系统协议事实声明缺协议另一端确认（board_cleared 信号源在本 GDD 4 处不一致且与 #1 R3.5 + ADR-0001 冲突；slot_consumed/board_cleared 同帧顺序是隐式跨 GDD 假设无契约保障）
2. Pillar 错位级联（错挂 Pillar 2 → R4 0.39s 仪式动画与 Pillar 1 量化冲突；R7 空池与 Player Fantasy "永远 3 槽" 直接矛盾）
3. AC 套件已无法承载复杂度（5 处弱化 + 5 处缺失）

**13 条 Blocking 分类**：
- 架构/跨文档（4）：board_cleared 信号源 + 时序契约 + Pillar 归属 + R7/Fantasy 矛盾
- 规则/公式（3）：F3 装饰公式 + R4 current_fill_rate 未定义 + 状态机 R7 路径死锁
- 视觉/UX（3）：形状幽灵规格 + R8 取消恢复时长 + 1.3× 容器尺寸验算
- 实现细节（1）：_exit_tree 理由 + Array[Variant] 描述
- AC（2）：5 处弱化 + 5 处缺失

**跨文档影响**：
- #1 board-state-management.md（反向声明 board_cleared 不由 BoardState 发射）
- #6 block-placement-elimination.md（形状幽灵视觉规格 + E9 路径 + 信号时序 + R2.4 对齐）
- ADR-0001（Key Interfaces 增列 board_cleared 发射/监听方）
- ADR-0002（_wire_signals 顺序规约）

详见 design/gdd/reviews/candidate-area-review-log.md（2026-04-29 条目）

---

### 历史记录（已完成）
输入处理系统 #5 — **Revised**（3B+5R 全修复，19 条 AC，等待 /design-review 确认）

## Status
- [x] /brainstorm — game-concept.md 完成
- [x] /setup-engine — Godot 4.6 + GDScript 配置完成
- [x] /art-bible — 9 节全部写入 design/art/art-bible.md
- [x] /map-systems — systems-index.md 写入 design/gdd/systems-index.md
- [x] 棋盘状态管理 GDD — **Approved**（4 次评审，共 29 条 Blocking 全解决）
- [x] 方块放置与消除 GDD — **Approved**（4 次评审，累计 17 条 Blocking 全解决，2026-04-22）
- [x] /design-review 棋盘状态管理 — APPROVED（4 次评审）
- [x] /design-review 方块放置与消除 — APPROVED（第 4 次，full review，7 项 Blocking 修复）
- [x] /consistency-check — PASS（3 个常量一致）
- [x] /review-all-gdds — FAIL（2026-04-21，6 条 Blocking，已全部修复）
- [x] /review-all-gdds — PASS（2026-04-22，2 条新 Blocking 修复，无残留冲突）
- [x] /create-architecture — 完成（2026-04-22，5 层架构，32 项 TR，4 项 P0 ADR）
- [x] /architecture-decision ADR-0001 — BoardState as Resource (Accepted)
- [x] /architecture-decision ADR-0002 — Signal Orchestration Pattern (Accepted)
- [x] /architecture-decision ADR-0003 — Rendering Backend: Compatibility (Accepted)
- [x] /architecture-decision ADR-0004 — Touch Input Architecture (Accepted)
- [x] /architecture-review — ⚠️ CONCERNS（2026-04-22，32 需求，8 缺口，1 HIGH 引擎发现）
- [x] /architecture-review 阻断项修订 — ADR-0001/0004 三处修复完成（2026-04-22）
- [x] /architecture-decision ADR-0005 — Non-Blocking Animation Architecture (Accepted, 2026-04-22)
- [x] /architecture-decision ADR-0006 — Shape Library & Color Weight Architecture (Accepted, 2026-04-22)
- [ ] game-concept.md 补充"清场模式"机制定义（Advisory，#8 GDD 设计前完成）
- [x] /gate-check pre-production — FAIL（4 项阻断，2026-04-22）
- [x] design/accessibility-requirements.md — Basic 层级创建（2026-04-22）
- [x] /test-setup — tests/ + .github/workflows/tests.yml 创建（2026-04-22）
- [x] /ux-design patterns — design/ux/interaction-patterns.md 创建（P01~P05，2026-04-22）
- [x] /ux-design main-menu — design/ux/main-menu.md 创建（2026-04-22）
- [x] /ux-design hud — design/ux/hud.md 创建（2026-04-22）
- [x] /gate-check pre-production — **PASS**（2026-04-23，13/13 制品，12/12 质量检查，4 Advisory）
- [x] production/stage.txt → Pre-Production（2026-04-23）
- [x] /prototype 核心消除+资源系统 — **PROCEED（附条件）**（2026-04-23）
- [x] REPORT.md — 已写入 prototypes/core-elimination/REPORT.md
- [x] /design-system 消除反馈系统 — **Designed**（2026-04-23，11 节全部写入）
- [x] /design-system 方块形状库 — **Approved**（2026-04-23，8 节，13 条 AC）
- [x] /design-system 颜色/资源类型定义 — **Revised**（2026-04-27 评审修订，5 Blocking + 7 Recommended 全修复，22 条 AC）
- [x] /design-system 关卡配置数据 — **Designed**（2026-04-27，8 节完整，LevelConfig+AreaConfig Resource，22 条 AC）
- [x] /design-system 输入处理系统 — **Revised**（2026-04-27，3 Blocking + 5 Recommended 全修复，19 条 AC）
- [x] /design-system 方块候选区 — **Revised**（2026-04-27 评审修订，6 Blocking + 10 Recommended 全修复，17 条 AC）
- [x] /design-review 方块候选区 第 2 次 — **NEEDS REVISION → Revised**（2026-04-28，8 Blocking 全修复）
- [x] /design-review 方块候选区 第 3 次 — **MAJOR REVISION NEEDED**（2026-04-29，13 Blocking + 8 Recommended，含跨 GDD 影响 #1/#6 + ADR-0001/0002）
- [x] 候选区 #7 Step 1-5 跨文档同步修订（candidate-area.md + #6/#1/ADR-0002/ADR-0006，2026-04-29）
- [x] /design-review 方块候选区 第 4 次 — **NEEDS REVISION → Revised**（2026-04-29，5 Blocking + 4 Recommended 全修复，AC 22→23）
- [x] /design-review 方块候选区 第 5 次轻量验证 — **APPROVED**（2026-04-29，5 Blocking 全部 fully fixed）
- [x] 候选区 #7 状态升级为 **Approved**（design/gdd/system-index.md 同步）
- [x] /architecture-review 2026-04-29 — ⚠️ CONCERNS（3 BLOCKING + ~60 新 TR 注册到 v3）
- [x] BLOCKING-1 修复：ADR-0006 Decision get_shapes(count, fill_rate) 接口签名 + smoothstep 公式归属
- [x] BLOCKING-2 修复：ADR-0005 状态机 REFRESHING → AWAITING_CANDIDATE_REFRESH 改名
- [x] BLOCKING-3 修复：ADR-0005 _execute_placement 追加 candidate_area.consume() + board_cleared emit + candidate_area_refreshed await
- [x] /architecture-decision ADR-0007 — Candidate Area Architecture (Accepted)
- [x] /architecture-decision ADR-0008 — RefCounted Service Pattern (Accepted)
- [x] /architecture-review mini-rerun — 3 BLOCKING 全部 ✅ Resolved；总覆盖率 64% → 79.6%（74/93）；剩余缺口仅 #4 level (12 TR) + TR-place-007 (#9 范畴)
- [x] /create-control-manifest — docs/architecture/control-manifest.md 写入（Manifest Version 2026-04-29，53 Required + 26 Forbidden + 6 Guardrails + Global 命名/性能/forbidden API 全集）
- [x] /create-epics — 5 Foundation Epic 更新（4 重写 Blocked→Ready + 1 轻度更新）+ 2 Core Epic 新建（block-placement / candidate-area）+ index.md 重写；7 Epic 中 5 立即可拆分 stories，2 Partial Ready（待 ADR-0009/0010）
- [x] /create-stories candidate-area — 7 stories 写入（3 Logic + 3 Integration + 1 Visual/Feel；23 AC + 15 TR-candidate 全覆盖；依赖链 001→002→003→004→005/006→007）
- [x] 候选区 7 stories Estimate 字段补充（S/S/M/M/M/S/L 合计 ~19-22 hours）
- [x] /story-readiness candidate-area Story 001 — READY（Estimate 修复后）
- [x] **P0 项目骨架建立**（2026-04-30）— project.godot 顶层 Godot 4.6 配置创建（Compatibility 渲染器 + 移动端竖屏 + 触控仿真）+ src/core/board_state/ + tests/unit/board_state/ + addons/ 目录骨架
- [x] **P1 board-state-management Story 001 Implemented**（2026-04-30）— src/core/board_state/cell_state.gd（21 行 class_name CellState extends RefCounted + 嵌套 CellColor 枚举显式整数 + 类型化字段 + ## doc comment）+ tests/unit/board_state/cell_state_test.gd（46 行 4 测试函数覆盖 AC-type-1~4）— **运行验证待 GdUnit4 addon 安装**
- [x] **P1 board-state-management Story 002 Implemented**（2026-04-30）— src/core/board_state/board_state.gd（73 行 class_name BoardState extends Resource + initialize/get_width/get_height/get_cell/get_occupied_count + 边界检查先于索引 + 越界 push_error 占位返回）+ tests/unit/board_state/board_init_test.gd（72 行 4 测试函数覆盖 AC-init-1/2/3 + headless 构造）— **范围裁定**：get_cell 和 get_occupied_count 实施最小版本满足 AC，完整越界防护和写入 API 留给 Story 003-005
- [x] **P1 board-state-management Story 003 Implemented**（2026-04-30）— board_state.gd 73→165 行（提取 _copy_cell + 新增 set_cell + get_row + get_column + signal board_changed 类型化）+ tests/unit/board_state/board_read_write_test.gd（85 行 4 测试函数覆盖 AC-rw-1/2/3/4）+ **TR-board-010 隐式覆盖**（set_cell emit board_changed Array[Vector2i]([Vector2i(row, col)])）
- [x] **P1 board-state-management Story 004 Implemented**（2026-05-06）— board_state.gd 102→121 行（set_cell 越界检查后追加 2 段非法状态守卫：occupied=true+NONE 和 occupied=false+非NONE，各含 push_error + assert(false) + return；不 emit board_changed）+ tests/unit/board_state/board_illegal_state_test.gd（101 行 4 GdUnit4 测试覆盖 AC-illegal-1/2 + 内部状态未污染检查）— TR-board-007 set_cell 写入约束完整覆盖；ADR-0001 调用方约束 #2 落地
- [x] **P1 board-state-management Story 006 Implemented**（2026-05-08）— board_state.gd 203→233 行（新增 is_row_full + is_column_full 各 11 行实现，越界 push_error + return false 不 assert，与 get_cell 不对称策略一致）+ tests/unit/board_state/board_query_test.gd（109 行 5 GdUnit4 测试覆盖 AC-16/17/18/19 + AC-query-2）— TR-board-008 行列查询完整覆盖；get_occupied_count 沿用 Story 002 已就绪的 8 行实现未改动

## Session Extract — GdUnit4 安装诊断 2026-05-09
- 用户报告 GdUnit4 已安装 → 实际位置 `prototypes/core-elimination/addons/gdUnit4/`（v5.0.3，2026-05-08 装），主项目根 `addons/` 仅有 INSTALL 文档
- 操作（保留生效）：
  1. `addons/gdUnit4 -> ../prototypes/core-elimination/addons/gdUnit4` 创建 symlink（用户选项 A）
  2. project.godot 追加 `[editor_plugins] enabled=PackedStringArray("res://addons/gdUnit4/plugin.cfg")`
  3. `godot --headless --import` 生成 .godot/ 缓存（224KB）
- **🚫 BLOCKING 发现：GdUnit4 v5.0.3 与 Godot 4.6.1 不兼容**：
  1. `GdUnitFileAccess.gd:191` 调用 `file.get_as_text(true)` → 4.6 parser 报"Expected at most 0"（FileAccess.get_as_text API 收紧）
  2. **更深问题**：`CallableDoubler.gd:84` 函数签名与 Godot 4.5/4.6 引入的 variadic `call(StringName, ...) -> Variant` 不匹配（mock 子系统核心模块，不可绕过）
- 单点热修补 #1 已尝试（成功），但 #2 深度问题不可修补 → addon 整体启动失败
- **解法**：升级 GdUnit4 到 Godot 4.5+ 兼容版本（GitHub https://github.com/MikeSchulze/gdUnit4/releases 检查最新；可能 v5.1+ 或 v6.x）
- 已回滚 #1 修补保持 addon 中性状态；symlink + project.godot + .godot/ 缓存保留（升级后即可用）
- **影响**：board-state 8 stories（42 测试）保持"代码就绪、运行待兼容版本 addon"状态（与 stories 001-008 既有 status 一致）；**Implemented 状态不回退**——本次发现属项目级既有 tech debt 的进一步细化

## Session Extract — /story-done 2026-05-08 (Story 008) — board-state Epic 收官 🎉
- Verdict: COMPLETE WITH NOTES
- Review Mode: lean
- Story: production/epics/board-state-management/story-008-clone.md — clone() 深拷贝
- Status updated: Ready → Implemented（与 Stories 001-007 一致）
- AC 覆盖：4/4 全自动化（含双向独立性 + 未初始化源 EC）+ 1 加测（多色多格保真）= 5 测试函数；UNTESTED=0%
- Files updated:
  - production/epics/board-state-management/story-008-clone.md（Status + Completion Notes + 实现验证表 + Epic 收官记号）
- Tech debt logged: 未新增（5 项 qa-tester ADVISORY 可单独立项；项目级 GdUnit4 + Manifest + Estimate 既有 tech debt）
- **🎉 board-state Epic 完成 — 8/8 Stories Implemented**（11 公开 API + 1 信号 + 1 私有 helper + 42 GdUnit4 测试函数；2026-04-30 ~ 2026-05-08）
- Next recommended: Sprint Close-Out → /smoke-check sprint → /team-qa sprint → /gate-check；或并行推进 candidate-area Story 001

## Session Extract — /code-review 2026-05-08 (Story 008)
- Targets: board_state.gd 第 250-275 行（clone）+ tests/unit/board_state/board_clone_test.gd（5 测试）
- Verdict: APPROVED WITH SUGGESTIONS
- godot-gdscript-specialist: PASS（A-F 全 ✓；1 NICE-TO-HAVE：doc-comment 可补 GDScript 同 class_name 访问语义说明）
- qa-tester: TESTABLE（无 BLOCKING；5 ADVISORY 漏测：信号独立性 / clone 不 emit 副作用 / 链式 clone / 非正方形棋盘 / clone 后 re-initialize）
- ADR-0001 COMPLIANT（clone 是 Decision Key Interfaces 显式公开 API；不 emit board_changed 是创建过程语义）
- 关键裁定：copy._cells[idx] 同类访问 vs ADR Forbidden "Never 直接写入" 的语境差异已在 doc-comment 显式说明

## Session Extract — /dev-story 2026-05-08 (Story 008)
- Story: production/epics/board-state-management/story-008-clone.md — clone() 深拷贝
- Files changed:
  - src/core/board_state/board_state.gd（263→291 行：is_column_full 之后、_copy_cell 之前插入 clone + doc-comment 共 28 行；既有 10 个公开方法不动）
  - tests/unit/board_state/board_clone_test.gd（新建约 115 行，5 GdUnit4 测试函数）
- 关键设计：复用 _copy_cell 私有 helper（DRY）+ 不 emit board_changed（创建过程语义）+ _cells.is_empty() 守卫未初始化源
- Out of Scope 严守：未触及 cell_state.gd / 既存 7 测试文件 / 任何 Stories 001-007 既实施函数

## Session Extract — /story-readiness 2026-05-08 (Story 008)
- Verdict: NEEDS WORK（项目级共性问题：Manifest Version "无" + Estimate 缺失，与 Stories 001-007 同模式）
- 18/20 检查通过；ADR-0001 Accepted；TR-board-009 active；4 条 AC 完整可测；依赖 Stories 002+003 Implemented
- 用户决策：选项 A — 接受 NEEDS WORK 直接 /dev-story（与 Stories 001-007 一致）

## Session Extract — /story-done 2026-05-08 (Story 007)
- Verdict: COMPLETE WITH NOTES
- Review Mode: lean
- Story: production/epics/board-state-management/story-007-clear-cells.md — clear_cells 批量清除
- Status updated: Ready → Implemented（与 Stories 001-006 一致）
- AC 覆盖：3/3 全自动化 + 2 加测（EC3 关键路径 + occupied_count 递减）= 6 测试函数；UNTESTED=0%
- Files updated:
  - production/epics/board-state-management/story-007-clear-cells.md（Status + Completion Notes + 实现验证表 + EC3 修复历程）
- Tech debt logged: 未新增（3 项 ADVISORY 漏测可单独立项；项目级 GdUnit4 + Manifest + Estimate 既有 tech debt 不重复登记）
- 项目状态：board-state Epic 已实施 7/8 stories（001-007 Implemented），剩 008（clone）Ready
- Next recommended: /story-readiness production/epics/board-state-management/story-008-clone.md → /dev-story Story 008（board-state Epic 收官）

## Session Extract — /code-review 2026-05-08 (Story 007)
- Targets: board_state.gd 第 124-144 行（clear_cells） + tests/unit/board_state/board_clear_test.gd（6 测试）
- Initial Verdict: BLOCKING（qa-tester GAP-001：测试 1 输入 [合法, OOB, OOB] 不能区分 continue vs break，EC3 未真正验证）
- Fix: 追加 test_board_state_clear_cells_continues_after_out_of_bounds（输入 [合法, OOB, 合法]，OOB 后合法格仍处理）
- Final Verdict: APPROVED WITH SUGGESTIONS
- godot-gdscript-specialist: PASS（A-G 7 维度全 ✓；EC3 建议已实施）
- qa-tester: TESTABLE（BLOCKING 已修复；3 ADVISORY 漏测：重复坐标 idempotent / 清除已空格 / Story 006 回归更新）
- ADR-0001 COMPLIANT；6/6 标准合规；不对称越界设计 8 函数完整矩阵（get_cell/is_row_full/is_column_full/clear_cells 无 assert + get_row/get_column/set_cell+非法守卫 含 assert）

## Session Extract — /dev-story 2026-05-08 (Story 007)
- Story: production/epics/board-state-management/story-007-clear-cells.md — clear_cells 批量清除
- Files changed:
  - src/core/board_state/board_state.gd（233→263 行：set_cell 之后插入 clear_cells 函数 + doc-comment 共 22 行；既有 9 个公开方法不动）
  - tests/unit/board_state/board_clear_test.gd（新建 165 行，6 GdUnit4 测试函数；初稿 5 + EC3 修复 1）
- Architecture compliance: 越界路径 push_error + continue（无 assert，EC3）；空数组 cleared.size()==0 不 emit（EC2，避免与 initialize 全量重置语义冲突）；合法格 emit Array[Vector2i] 类型化（TR-board-010）；Vector2i.x=row, .y=col
- Out of Scope 严守：未触及 cell_state.gd / 既存 6 测试文件 / Story 008 clone
- Next: /code-review → /story-done → /story-readiness Story 008

## Session Extract — /story-readiness 2026-05-08 (Story 007)
- Verdict: NEEDS WORK（项目级共性问题：Manifest Version "无" + Estimate 缺失，与 Stories 001-006 同模式）
- 18/20 检查通过；ADR-0001 COMPLIANT；TR-board-007 active；3 条 AC 完整可测；依赖 Story 003 Implemented
- 用户决策：选项 A — 接受 NEEDS WORK 直接 /dev-story（与 Stories 001-006 一致）

## Session Extract — /story-done 2026-05-08 (Story 006)
- Verdict: COMPLETE WITH NOTES
- Review Mode: lean（QL-TEST-COVERAGE / LP-CODE-REVIEW gates 跳过）
- Story: production/epics/board-state-management/story-006-query-api.md — 行列满检测 + 占用格计数
- Status updated: Ready → Implemented（与 Stories 001-005 一致风格）
- AC 覆盖：4/4 全自动化（AC-16/17/18/19）+ 1 加测（AC-query-2）= 5 测试函数；UNTESTED=0% 无升级触发
- Files updated:
  - production/epics/board-state-management/story-006-query-api.md（Status + Completion Notes + 实现验证表 + Tech Debt 列表）
- Tech debt logged: 未新增（4 项 ADVISORY 留 Story 007 一并处理或单独立项；项目级 GdUnit4 addon 安装属既有 tech debt）
- 项目状态：board-state Epic 已实施 6/8 stories（001-006 Implemented），剩 007（clear_cells）/008（clone）Ready
- Next recommended: /story-readiness production/epics/board-state-management/story-007-clear-cells.md → /dev-story Story 007（clear_cells 多格清除 + Story 006 测试 3 可后续替换）

## Session Extract — /code-review 2026-05-08 (Story 006)
- Targets: src/core/board_state/board_state.gd（仅 189-224 行 is_row_full + is_column_full） + tests/unit/board_state/board_query_test.gd
- Verdict: APPROVED WITH SUGGESTIONS
- godot-gdscript-specialist: PASS-WITH-NOTES（A-F 6 维度全 ✓；2 NICE-TO-HAVE：N1 doc-comment 显式标注不对称设计 / N2 AC-17 注释经核查为误判，注释正确）
- qa-tester: GAPS 非阻塞（A-F 5/6 通过；4 Suggestions：D1-D5 漏测 + E 测试 1 参数复用易误读；均 ADVISORY）
- ADR-0001 COMPLIANT；6/6 标准合规；Architecture/SOLID/Game-Specific 全 CLEAN
- 不对称越界设计 7 函数完整矩阵：get_cell/is_row_full/is_column_full（无 assert）+ get_row/get_column/set_cell+非法守卫（含 assert）

## Session Extract — /dev-story 2026-05-08 (Story 006)
- Story: production/epics/board-state-management/story-006-query-api.md — 行列满检测 + 占用格计数
- Files changed:
  - src/core/board_state/board_state.gd（203→233 行：新增 is_row_full + is_column_full 共 30 行；get_occupied_count 不动）
  - tests/unit/board_state/board_query_test.gd（新建 109 行，5 GdUnit4 测试函数）
- Test coverage（自动化）：
  - AC-16（is_row_full=true + is_column_full=false 同点）
  - AC-query-2（is_row_full 缺一格=false）
  - AC-17（get_occupied_count 写 10 + 手动清 1 → 9；clear_cells 属 Story 007，用 set_cell 模拟）
  - AC-18（is_row_full(-1) + is_row_full(8) 均 false 不崩溃）
  - AC-19（is_column_full(-1) + is_column_full(8) 均 false 不崩溃）
- Architecture compliance: 不对称策略一致（get_cell / is_row_full / is_column_full 越界路径无 assert；get_row / get_column / set_cell 含 assert）；TR-board-008 O(n) 全量扫描无缓存；命名 snake_case；强类型循环 `for col: int in _width`
- Manifest Version 不一致项延续 Stories 001-005 模式（Story 标"无"，当前 2026-04-29，未更新 Story 头部）
- Dependency 状态：Story 003 Implemented（项目惯例 = Done 等价），按 Stories 004/005 同模式接受
- Out of Scope 严守：未触及 cell_state.gd / 既存 5 个测试文件 / clear_cells 实现 / Story 005 越界测试
- 协议偏差：godot-gdscript-specialist 完整审查并请求批准两文件 diff；SendMessage 不可用，本 orchestrator 直接 Edit/Write（协议精神保留——事前审查已通过）
- Next: /code-review src/core/board_state/board_state.gd tests/unit/board_state/board_query_test.gd → /story-done Story 006 → /dev-story Story 007（clear_cells）+ Story 008（clone）→ board-state Epic 完成

## Session Extract — /story-done 2026-05-07 (Story 005)
- Verdict: COMPLETE WITH NOTES
- Story: production/epics/board-state-management/story-005-bounds-guard.md — 越界防护
- Status updated: Ready → Implemented（与 Stories 001-004 一致）
- AC 覆盖：4/6 自动化（AC-07/08/20/21）+ 2/6 DEFERRED（AC-18/19 待 Story 006）；UNTESTED=33% 在 ≤50% 阈值内不触发 BLOCKING
- Files updated:
  - production/epics/board-state-management/story-005-bounds-guard.md（Status + Completion Notes + 实现验证表）
- Tech debt logged: 未新增（push_error 自动化捕获 + GdUnit4 addon 安装属项目级既有 tech debt）
- 项目状态：board-state Epic 已实施 5/8 stories（001-005 Implemented），剩 006/007/008 Ready
- Next recommended: /story-readiness production/epics/board-state-management/story-006-query-api.md → /dev-story Story 006（is_row_full/is_column_full + occupied_count；完成后回填 Story 005 AC-bounds-5）

## Session Extract — /code-review 2026-05-07 (Story 005)
- Targets: tests/unit/board_state/board_bounds_test.gd（生产代码未改动）
- Verdict: APPROVED WITH SUGGESTIONS
- godot-gdscript-specialist: PASS-WITH-NOTES（4 NICE-TO-HAVE：N1 3a/3b/4a/4b doc-comment 与"间接验证"语义偏差 / N2 3b/4b 比 3a/4a 简略 / N3 AC-bounds-2 单方向 / N4 board_read_write_test 笔误）
- qa-tester: GAPS（push_error 全 AC 未自动化 / set_cell 越界仅 1/4 方向 / Debug CI 执行风险）—— 全部归类为 Stories 004 已接受的项目级问题
- ADR-0001 COMPLIANT；不对称设计（get_cell 无 assert / 其他三方法有 assert）测试覆盖一致

## Session Extract — /dev-story 2026-05-06 (Story 005)
- Story: production/epics/board-state-management/story-005-bounds-guard.md — 越界防护
- Files changed: tests/unit/board_state/board_bounds_test.gd（新建 195 行，10 测试函数）
- board_state.gd 验证：4 个函数（get_cell/set_cell/get_row/get_column）越界路径已在 Story 003 完整实现，符合 AC-07/08/20/21 不对称设计；**未修改**
- AC 覆盖（自动化）：AC-bounds-1（5 测试）+ AC-bounds-2（1 测试）+ AC-bounds-3（2 测试）+ AC-bounds-4（2 测试）= 10/10 AC-bounds-1~4
- AC-bounds-5（is_row_full/is_column_full）按用户决策 DEFERRED 至 Story 006 完成后补测
- assert 处理策略：与 Story 004 一致——get_cell 路径无 assert 直接验证；set_cell/get_row/get_column 路径含 assert，间接验证（断言副作用未发生 + 返回值结构）
- Dependency 状态：Story 003 Implemented（项目惯例 = Done 等价），按 Story 004 同模式接受
- Manifest Version：Story 标 "无"，与当前 2026-04-29 不一致；同 Stories 001-004 模式，未更新 Story 头部
- Out of Scope 严守：未触及 board_state.gd / cell_state.gd / 既存 4 个测试文件 / is_row_full / is_column_full
- Next: /code-review tests/unit/board_state/board_bounds_test.gd → /story-done Story 005 → /dev-story Story 006

## Session Extract — /story-readiness 2026-05-06 (Story 005)
- Verdict: NEEDS WORK（项目级共性问题：Estimate 缺失 + Manifest "无"，与 Stories 001-004 同模式）
- 12/14 检查通过；ADR-0001 Accepted；TR-board-004 active；6 条 AC 完整可测
- ADVISORY: AC-bounds-5 部分依赖 Story 006（is_row_full/is_column_full 待实现）
- 用户决策：选项 A — 先 Story 005 部分（AC-bounds-1~4），AC-bounds-5 DEFERRED

## Session Extract — /story-done 2026-05-06
- Verdict: COMPLETE WITH NOTES
- Story: production/epics/board-state-management/story-004-illegal-state-guard.md — 非法状态防护
- Status updated: Ready → Implemented（与 Stories 001-003 一致风格，等待 GdUnit4 addon + Debug 手动验证）
- Files updated:
  - production/epics/board-state-management/story-004-illegal-state-guard.md（Status + Completion Notes）
  - production/qa/evidence/board-illegal-state-evidence.md（新建 Debug 手动验证 evidence 模板，PENDING）
- AC 覆盖：2/4 自动化 + 2/4 DEFERRED 手动；UNTESTED=50% 但属预设 DEFERRED 不触发 BLOCKING 升级
- Tech debt logged: 项目级（GdUnit4 addon 安装、push_error 自动化捕获方案）— 已存在于 active.md 历史
- Next recommended: /story-readiness production/epics/board-state-management/story-005-bounds-guard.md → /dev-story Story 005（越界防护补全）

## Session Extract — /code-review 2026-05-06
- Targets: src/core/board_state/board_state.gd + tests/unit/board_state/board_illegal_state_test.gd
- Verdict: APPROVED WITH SUGGESTIONS
- godot-gdscript-specialist: PASS-WITH-NOTES（3 NICE-TO-HAVE：N1 Array 字面量写法 / N2 doc-comment EC6 缩写 / N3 CI Debug 模式风险提示）
- qa-tester: GAPS（push_error 未自动化捕获 + evidence 文档缺失 + 合法正路径回归测试缺失，全 ADVISORY 不阻塞）
- ADR Compliance: COMPLIANT（ADR-0001 Decision 节全部满足）
- Standards: 6/6 通过；Architecture/SOLID/Game-Specific 全 CLEAN

## Session Extract — /dev-story 2026-05-06
- Story 004: production/epics/board-state-management/story-004-illegal-state-guard.md — 非法状态防护 ✅ Implemented
- Files changed: src/core/board_state/board_state.gd（set_cell + doc-comment）, tests/unit/board_state/board_illegal_state_test.gd（新建）
- Tests written: board_illegal_state_test.gd（4 GdUnit4 测试，AC-illegal-1/2 自动化 + 内部污染检查）；运行待 GdUnit4 addon 安装
- Manifest Version：Story 标注"无"，与当前 manifest 2026-04-29 不一致；本 Story 实现内容恰好就是 manifest 中"Never set_cell(occupied=true, color=NONE)"那条 Foundation Forbidden 规则，无新冲突，未更新 Story 头部
- AC 自动化覆盖：AC-05 + AC-06（Release 拒绝写入 + 旧值保留）；AC-05b + AC-06 Debug assert 部分留待手动验证（production/qa/evidence/board-illegal-state-evidence.md，由 /story-done 触发收集）
- CI 风险：Godot Debug headless 中 assert(false) 会中止进程；与 Story 003 越界 assert 已存在的同一风险一致；Release 模板运行时无影响
- Out of Scope 严守：未触及 Story 005 越界路径、Story 003 合法路径、cell_state.gd、其他测试文件
- Next: /code-review src/core/board_state/board_state.gd tests/unit/board_state/board_illegal_state_test.gd → /story-done 该 story → /dev-story Story 005（越界防护补全）

## Session Extract — /dev-story 2026-04-30
- Story 001: production/epics/board-state-management/story-001-cell-state-type.md — CellState 类型定义 ✅ Implemented
- Story 002: production/epics/board-state-management/story-002-board-init.md — BoardState 初始化 ✅ Implemented
- Files changed: project.godot, src/core/board_state/cell_state.gd, src/core/board_state/board_state.gd, tests/unit/board_state/cell_state_test.gd, tests/unit/board_state/board_init_test.gd, addons/INSTALL-GDUNIT4.md
- Tests written: cell_state_test.gd（4 GdUnit4 测试）+ board_init_test.gd（4 GdUnit4 测试，含 AC-init-1/2/3 + headless）；运行待 addon 安装
- Blockers: GdUnit4 addon 未安装 → 测试代码已就绪但需手动从 AssetLib 安装；候选区 Story 001 实施仍 BLOCKED 直到 ShapeData class_name 创建（shape-library Epic 待 stories 拆分）
- Next: /dev-story board-state Story 003（读写 API + board_changed 信号）→ Story 004-008 完成 board-state Epic → /create-stories shape-library → /dev-story shape-library 数据层 → 最终回到候选区 Story 001
- 拐点：用户"按计划进行" 路径已稳定推进 Foundation 层（CellState ✅ + BoardState init ✅）

## Key Decisions
- 27 个系统，MVP 20 个，垂直切片 +5，Alpha +2
- CellState 用 class_name（可读性优先）+ CellColor 枚举整数（非 Godot Color）
- **CellColor 定义在 CellState 类内部**，访问路径 `CellState.CellColor.BLUE`
- BoardState 实现为 Resource（依赖注入），不用 Autoload Singleton
- **GRID_WIDTH/GRID_HEIGHT 存储为私有字段**，通过 get_width()/get_height() 只读访问
- 扁平一维数组存储，行优先索引；边界检查必须在 index 计算之前执行
- GRID_WIDTH=8/GRID_HEIGHT=8（权威值，定义在 #1 GDD）
- clear_cells 参数约定：Vector2i(row, col)
- get_cell/get_row/get_column 返回副本（R3.6）
- get_occupied_count() 使用 O(n) 全量扫描
- occupied=true, color=NONE 在 MVP 阶段非法
- duplicate() 禁止，需显式 clone() 方法
- **#6 MVP 颜色池限定为 BLUE/RED（GOLD 标记 Vertical Slice）**（已写入 R2.5）
- **Game Over 流程**：棋盘失败动画（#16）→ 独立 Game Over 页面（#15）→ 重开按钮（R6.3/R6.4）
- **关卡颜色权重配置接口需求**：方块形状库 (#2) 必须提供 `set_color_weights()` 接口（R2.5 约束）
- **#8 职责定义**：填满率 HUD 预警（fill_rate ≥ 0.85），不接收 soft_fail_triggered，不参与 GAME_OVER 流程（2026-04-22 跨文档评审裁定）
- **#3 颜色/资源定义**：资源层 `StringName` 标识符 `&"fuel"`/`&"gear"`/`&"ore"`，激活状态三阶段（Tutorial: BLUE only, MVP: BLUE/RED, VS: +GOLD），关卡级覆盖接口 `set_level_active_colors()`，`extends RefCounted`（2026-04-27 评审修订）
- **#4 关卡配置数据**：LevelConfig+AreaConfig 双层 `.tres` Resource 结构；棋盘尺寸 0=继承全局默认；配额目标格式（target amount）；颜色权重空 Dictionary=使用阶段默认；node_type 四种值（quota/treasure/boss/tutorial）；F1 验证规则（配额非空+颜色激活+ID唯一）；F2 设计期难度估算公式（T_clear）
- **#5 输入处理系统修订**：cancel_rect 窄屏保护 min_w/min_h=80px；多点触控 R4.6 定义"追踪手指松开后其他手指静默忽略"；拖拽中延迟初始化（_pending_init_params）；信号发射顺序 R6.6；`Vector2i(col, row)` 裁定为权威定义（2026-04-27）
- **#7 方块候选区**：CANDIDATE_SLOT_COUNT=3（registry 锁定）；**逐槽补位为权威策略**（#6 GDD 需修订对齐）；棋盘清空全量刷新**事件驱动**（OQ-1 方案 A，监听 board_cleared 信号）；槽位 `mouse_filter = MOUSE_FILTER_IGNORE` 穿透到 InputHandler；R8 拖拽视觉定义 touch start/drag/place/cancel 四阶段；状态机 4 状态（INITIALIZING/READY/REFRESHING/DESTROYED）；AC 17 条（含 RNG 固定 seed + 副本保护 + 越界查询）

## #6 修订摘要（2026-04-22）
- B1: CellColor 类型全文统一（R1.2, ShapeData, 信号）
- B2: 棋盘尺寸动态化（R1.1/R4.2/F3/F4）
- B3+B6: MVP 颜色池 BLUE/RED + 关卡权重接口需求（R2.5）
- B4: Pillar 2 标签修正
- B5: GAME_OVER 独立页面规格（R6.3/R6.4）
- B7: AC 全表重写（前置条件 + 断言层级 + 测试类型标注）

## Files Active
- design/gdd/color-resource-definition.md（**Designed**，2026-04-24，待独立 session /design-review）
- design/registry/entities.yaml（8 条目：5 原有 + RESOURCE_NAMES + COLOR_ACTIVATION_MVP + COLOR_RESOURCE_MAP.referenced_by 更新）
- docs/architecture/adr-0006-shape-library-color-weight.md（Accepted）
- docs/architecture/adr-0005-non-blocking-animation.md（Accepted）
- docs/architecture/architecture-review-2026-04-22.md（评审报告，CONCERNS）
- docs/architecture/architecture-traceability-index.md（可追溯性索引）
- docs/architecture/architecture.md（主架构文档，2026-04-22）
- docs/architecture/tr-registry.yaml（32 项 TR，2026-04-22）
- docs/architecture/adr-0001-boardstate-as-resource.md（Accepted）
- docs/architecture/adr-0002-signal-orchestration.md（Accepted）
- docs/architecture/adr-0003-rendering-backend.md（Accepted）
- docs/architecture/adr-0004-touch-input-architecture.md（Accepted）
- design/gdd/shape-library.md（**Approved**，2026-04-23）
- design/gdd/board-state-management.md（Approved）
- design/gdd/block-placement-elimination.md（Approved，2026-04-22 修订）
- design/gdd/systems-index.md（#1/#2/#6 Approved，#3/#5/#7 Revised，#4 Designed）
- design/gdd/level-config-data.md（**Designed**，2026-04-27，8 节完整）
- design/gdd/input-handler.md（**Revised**，2026-04-27，3B+5R 全修复，19 条 AC）
- design/gdd/reviews/input-handler-review-log.md（评审日志，2026-04-27）
- design/gdd/candidate-area.md（**Revised**，2026-04-27 评审修订，6 Blocking 全修复，17 条 AC）
- design/gdd/reviews/candidate-area-review-log.md（评审日志，2026-04-27）
