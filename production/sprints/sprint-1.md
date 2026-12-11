# Sprint 1 -- 2026-06-23 to 2026-07-04

## Sprint Goal
收官 shape-library Epic（形状库核心 + 颜色/大小加权），并启动候选区数据层，打通"形状生成 → 候选区填充"的 Foundation 数据链路。

## Capacity
- Total days: 10
- Buffer (20%): 2 天（预留评审返工 / GdUnit4 兼容版本升级）
- Available: 8 天

## Tasks

### Must Have（关键路径）
| ID | Task | Agent/Owner | Est. Days | Dependencies | Acceptance Criteria |
|----|------|-------------|-----------|-------------|-------------------|
| SL-003 | shape-library 003 收官（code-review + story-done）| godot-gdscript-specialist | 0.5 | 代码已写 | AC-07/08/09/02/13 验证，Status→Implemented |
| SL-004 | set_color_weights + 权重边界 + NONE 忽略 + GOLD 透传 | godot-gdscript-specialist | 1.0 | SL-003 | AC-10~12，空表保留旧权重+push_error |
| SL-005 | fill_rate 形状大小 smoothstep 加权 + 边界 | godot-gdscript-specialist | 1.0 | SL-003 | AC-04~06，fill_rate=0.9 时大形状权重 < 中/小 |
| CA-001 | 候选区数据层 + 状态机骨架 | godot-gdscript-specialist | 0.75 | 无（ShapeData 已存在）| 5 AC Logic 单测，4 状态机 |
| CA-002 | initial fill + 空池 fail-safe | godot-gdscript-specialist | 0.75 | SL-003, CA-001 | 3 AC，mock ShapeLibrary |

**Must Have 小计：~4 天**（shape-library Epic 在 SL-005 后收官 5/5）

### Should Have
| ID | Task | Agent/Owner | Est. Days | Dependencies | Acceptance Criteria |
|----|------|-------------|-----------|-------------|-------------------|
| CA-003 | R3 逐槽延迟补位（call_deferred + 幂等）| godot-gdscript-specialist | 1.0 | CA-002 | 6 AC（含 AC-13 顺序敏感）|
| CA-006 | _exit_tree disconnect + reset() + 测试钩子 | godot-gdscript-specialist | 0.5 | CA-001 | AC-14/18，3 测试钩子 |

**Should Have 小计：~1.5 天**

### Nice to Have
| ID | Task | Agent/Owner | Est. Days | Dependencies | Acceptance Criteria |
|----|------|-------------|-----------|-------------|-------------------|
| CA-004 | R4 全量刷新 + Tween.kill() | godot-gdscript-specialist | 0.75 | CA-003 | 4 AC，mock #6 |
| CA-005 | R3.5 同帧时序契约（Integration）| godot-gdscript-specialist | 0.75 | CA-003 | AC-21/23，emit 顺序断言 |

**Nice to Have 小计：~1.5 天**

## Carryover from Previous Sprint
| Task | Reason | New Estimate |
|------|--------|-------------|
| 无 | 本项目首个 sprint；board-state Epic（8 stories）在 sprint 跟踪建立前已完成，作为已完成基线 | — |

## Risks
| Risk | Probability | Impact | Mitigation |
|------|------------|--------|------------|
| GdUnit4 v5.0.3 与 Godot 4.6.1 不兼容，所有单测无法 headless 跑通 | High | High | 升级 GdUnit4 至 4.5+ 兼容版本（v5.1+/v6.x）；测试代码已就绪，升级后即可验证。本 sprint 应优先解决（已是项目级 tech debt）|
| CA-007（R8 拖拽视觉 Visual/Feel，L）未入本 sprint | Medium | Low | 刻意延后至核心数据层稳定后，需视觉 evidence，归入 Sprint 2 |
| 候选区 stories 依赖 shape-library `get_shapes`，SL-003 未收官则 CA-002 阻塞 | Medium | Medium | SL-003 列为 Must Have 首位，优先收官 |

## Dependencies on External Factors
- **GdUnit4 兼容版本**：需从 GitHub 获取兼容 Godot 4.6 的版本以解锁全部单测的 headless 执行

## Definition of Done for this Sprint
- [ ] 所有 Must Have 任务完成（shape-library Epic 收官 5/5）
- [ ] 所有任务通过 acceptance criteria
- [ ] QA plan 存在（`production/qa/qa-plan-sprint-1.md`）
- [ ] 所有 Logic/Integration stories 有通过的单测
- [ ] Smoke check 通过（`/smoke-check sprint`）
- [ ] QA sign-off 报告：APPROVED 或 APPROVED WITH CONDITIONS（`/team-qa sprint`）
- [ ] 交付功能无 S1 或 S2 bug
- [ ] 偏差已更新设计文档
- [ ] 代码已评审并合并

---

> **Scope check:** 本 sprint 全部 stories 均在原 Epic 范围内（shape-library + candidate-area），无范围外新增。如中途加入新 story，运行 `/scope-check [epic]` 检测范围蔓延。
