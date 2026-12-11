# shape-library.md 评审日志

## Review — 2026-06-21 — Verdict: APPROVED（修订后复审，lean depth）
Scope signal: M
Specialists: lean depth（无 spawn；orchestrator 结构性分析 + 已有实现/测试佐证）
Blocking items: 0（5 处一致性缺口已 inline 修复）| Recommended: 1（Dependencies 节可补 level-config 作为 set_size_profile 调用方的双向声明）
Summary: playtest 反馈驱动的"前期爽感"修订——形状大小权重由 fill_rate 单驱动 smoothstep 改为 level_safety×fill_rate 双驱动 4 类 lerp（AGGRESSIVE/SAFE 档）+ 新增 set_size_profile 接口。F1 定向修订引入的 5 处全文一致性缺口（R4.2 分桶 / R4.3/R5 接口 / States 表 / E2.3 数值 / level_safety 边界）已全部修复。公式数学验证通过，实现已落地（shape_library.gd），fill_rate_weighting_test.gd 9 测试 + 全 unit 82 测试 headless 全绿。
Prior verdict resolved: 修订前为 Approved（2026-04-23）；本次为设计变更后复审，维持 Approved。

### 关联制品
- 设计文档：docs/superpowers/specs/2026-06-21-shape-generation-difficulty-design.md
- ADR-0006 rev c（2026-06-21）
- tr-registry TR-shape-004/005
- 实现：src/core/shape_library/shape_library.gd（_pick_random_shape_weighted + set_size_profile）
- 测试：tests/unit/shape-library/fill_rate_weighting_test.gd（AC-A1~A7）

### 后续待办
- candidate-area(#7) / level-config(#4) 实现后接入 set_size_profile 调用点（MVP 默认 level_safety=0.0 不阻塞）
- 真实"爽感手感"待可玩 Vertical Slice 建出后 playtest 确认（当前仅算法分布经单测验证）
