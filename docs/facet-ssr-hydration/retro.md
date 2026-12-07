# 运行记录：facet-ssr-hydration

> 本任务属于队列 `/Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）向用户报告之后，使用 `prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat，prompt 为 `Please execute /Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`，启动参数 `-w /Users/camus/Work/fluxionlab/facet`，只要启动就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

- 生成印记：`generated-by: orchestrated-task | template-sha256: 3fd969da1032 | generated-at: 2026-12-07`
- 任务文件：`docs/facet-ssr-hydration/facet-ssr-hydration-task.md`
- 设计文档：`docs/facet-ssr-hydration/facet-ssr-hydration.md`
- 执行环境说明：Antigravity 原生会话，主 agent 与子角色（独立评审 / 工作者 / 验收者）均使用 `Gemini 4 Neon / High`（子角色通过 `invoke_subagent(TypeName="self", Model="inherit")` 与 `send_message` 隔离执行）；执行环境不报告 token/费用，用量字段统一记「无」。

## d0 · 主 agent（首次立项）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已完成任务文件生成、仓库基线与上游 `@delta`/`src/dom`/`src/core` 核验、5 次真实切片单位成本采样及 7 部分设计文档初稿（`D-01`..`D-08`、`R-01`..`R-05` 中 2 项立项期风险 `R-01`/`R-02` 已实测退休、3 份 A 类验收契约、3 个竖切里程碑 `M-01`..`M-03`、`C = 8`）；初始化状态头 `status: 立项中`、`design-round: 0/3`、`next-step: 待评审`，准备派发首次立项独立评审。
- **对上一轮预期的核对**：无（首轮立项）。
- **本轮预期与预计投入**：预期独立评审核验 4 项评审条件后给出 `通过`（或指出具体阻塞项进入 `d1` 修订）；预计独立评审投入 `3–5 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-ssr-hydration/facet-ssr-hydration.md`、`docs/facet-ssr-hydration/evidence/d0/baseline-tri-backend.log`、`docs/facet-ssr-hydration/evidence/d0/slice-unit-costs.log`、`docs/facet-ssr-hydration/evidence/d0/static-checks.log`、`docs/facet-ssr-hydration/evidence/d0/blueprint-callsites.log`。
- **本轮用量**：无。
- **活动墙钟**：~5 min。
- **下一步**：派发独立评审（进入方式：首次立项的评审）。

## d0-dispatch-reviewer · 主 agent（派发首次立项独立评审）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已通过 `prompt/skill/cycle.mjs` 落盘状态头（`status: 立项中`、`design-round: 0/3`、`next-step: 待评审`），派发独立评审（模型 Gemini 4 Neon / High，进入方式：首次立项的评审）。
- **本轮用量**：无。
- **下一步**：等待独立评审完成审查并写入账本与状态头。

## d0 · 独立评审（首次立项的评审）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`需要修订`（记录 1 项阻塞问题 `B-01`，3 项注意事项 `N-01`..`N-03`；`design-round` 更新为 `1/3`，`status` 保持 `立项中`）。
- **对上一轮预期的核对**：
  - 上一轮预期「核验 4 项评审条件后给出 `通过`（或指出具体阻塞项进入 `d1` 修订）」：**命中**（条件 2/3/4 满足，条件 1 因 `B-01` 不满足，进入 `d1` 修订；证据：`docs/facet-ssr-hydration/facet-ssr-hydration-review.md`）。
- **本轮预期与预计投入**：预期主 agent 在 `d1` 闭合 `B-01`（统一 `D-07` `render_to_string*` 与 `D-02` `with_ssr_style_sink`、`D-04` `with_ssr_mode` 的受检错误 / `raise?` 通道设计以兑现异常时 `defer` 零残留主张），下一轮 `d1` 评审即可满足全部 4 项评审条件并转入 `实现中`；预计 `d1` 修订 + 复审总投入 `~4–6 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-ssr-hydration/facet-ssr-hydration-review.md`、`src/core/context.mbt`、`delta/src/core/pkg.generated.mbti`、`delta/src/core/effect_test.mbt`、`docs/facet-ssr-hydration/facet-ssr-hydration.md`（状态头）。
- **本轮用量**：无。
- **活动墙钟**：~5 min。
- **下一步**：主 agent 按「再设计」处理账本中唯一 `open` 项 `B-01`（先 `snapshot design-d1`），完成后再次派发首次立项独立评审。

## d1 · 主 agent（再设计，闭合 `B-01`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已按 `d0` 独立评审结论先存快照 `design-d1`，一次性闭合阻塞问题 `B-01` 及其全部同类位置：在 `D-07` 定义 `pub suberror SsrError` 并将 `render_to_string` / `render_to_string_el` / `render_to_string_stateless` / `assert_no_raw_text_terminator` 改为受检 `raise SsrError`；同步在 `D-02`（`with_ssr_style_sink`）与 `D-04`（`with_ssr_mode`）贯通 `() -> R raise?` 与 `defer` 无条件清理（对齐 `@delta` 与 `Context::with_value`）；账本 `B-01` 已标记 `closed`，非阻塞注意事项 `N-01`..`N-03` 留存账本不改设计。
- **对上一轮预期的核对**：上一轮预期独立评审通过或指出具体阻塞项进入 `d1` 修订 — **命中**（`d0` 独立评审精准指出 `B-01` `abort` 不触发 `defer` 问题，其余 3 项评审条件均已通过）。
- **本轮预期与预计投入**：预期 `d1` 独立评审核验 `diff design-d1` 确认 `B-01` 完全闭合后给出 `通过`，将状态头推进至 `status: 实现中`、`next-step: M-01.1`；预计独立评审投入 `2–4 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-ssr-hydration/evidence/snapshots/design-d1/`、`docs/facet-ssr-hydration/evidence/d1/raise-defer-verification.log`、`docs/facet-ssr-hydration/facet-ssr-hydration.md`、`docs/facet-ssr-hydration/facet-ssr-hydration-review.md`。
- **本轮用量**：无。
- **活动墙钟**：~2 min。
- **下一步**：派发 `d1` 独立评审（进入方式：首次立项的评审）。

## d1-dispatch-reviewer · 主 agent（派发 `d1` 首次立项独立评审）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已通过 `prompt/skill/cycle.mjs` 落盘 `B-01` 为 `closed` 并确认状态头为 `status: 立项中`、`design-round: 1/3`、`next-step: 待评审`，派发新独立评审（模型 Gemini 4 Neon / High，进入方式：首次立项的评审）。
- **本轮用量**：无。
- **下一步**：等待 `d1` 独立评审结论。

## d1 · 独立评审（首次立项的评审）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`需要修订`（核验 `diff design-d1` 确认 `B-01` 闭合成立；新增 1 项明文约束冲突阻塞问题 `B-02` 攻击 `M-01` 及同类位置 `契约 1`/`契约 3`；`design-round` 更新为 `2/3`，`status` 保持 `立项中`）。
- **对上一轮预期的核对**：
  - 上一轮主 agent 预期「核验 `diff design-d1` 确认 `B-01` 完全闭合后给出 `通过`」：**部分未命中** — `B-01` 确已完全闭合（命中），但审查 `M-01.1` 与 `R-09` / 契约 3 对齐时发现 `M-01.1` 要求修改 `src/core_browser_test/` 与 `R-09` 允许改动目录集合（容忍 `0`）直接冲突，故新增 `B-02` 并判 `需要修订`（证据：`docs/facet-ssr-hydration/facet-ssr-hydration-review.md`、`docs/facet-ssr-hydration/facet-ssr-hydration.md:151,191,195,216`、`docs/facet-ssr-hydration/facet-ssr-hydration-task.md:361`）。
- **本轮预期与预计投入**：预期主 agent 在 `d2` 闭合 `B-02`（将 `M-01.1` 的真实 Chromium `Portal` 用例归属到允许目录 `src/ssr_hydration_browser_test/` 并保持 `src/core_browser_test/` 只读作为零退化门禁，同步对齐 `契约 1`/`契约 3` 表述），下一轮 `d2` 评审即可全部满足 4 项评审条件并通过转入 `实现中`；预计 `d2` 修订 + 复审总投入 `~3–5 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-ssr-hydration/facet-ssr-hydration-review.md`、`docs/facet-ssr-hydration/facet-ssr-hydration.md`、`docs/facet-roadmap/facet-roadmap.md:166`、`src/core/root.mbt`、`src/core/context.mbt`、`delta/src/core/pkg.generated.mbti`（独立复跑 `bash scripts/ci.sh` 全绿 `1323/1323`）。
- **本轮用量**：无。
- **活动墙钟**：~4 min。
- **下一步**：主 agent 按「再设计」先 `snapshot design-d2`，闭合 `B-02`（含 `M-01.1`/`契约 1`/`契约 3` 同类位置）后再次派发首次立项独立评审。

## d2 · 主 agent（再设计，闭合 `B-02`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已按 `d1` 独立评审结论先存快照 `design-d2`，一次性闭合阻塞问题 `B-02` 及其全部同类位置（`M-01.1`、`M-01.2`、`契约 1`、`契约 3`）：将 `M-01.1` 的真实 Headless Chromium `Portal` 用例归属调整到允许目录 `src/ssr_hydration_browser_test/`（`M-01.1` 新建基础套件、`M-01.2` 扩展 SSR/Hydration 用例），保持 `src/core_browser_test/` 严格只读仅作为零退化门禁，与 `R-09` 及 `契约 3` 第 4 条完全对齐；账本 `B-02` 已标记 `closed`。
- **对上一轮预期的核对**：上一轮预期 `d1` 独立评审核验 `B-01` 闭合后通过 — **部分命中**（`B-01` 经核验关闭成立，但新检出 `B-02` `src/core_browser_test/` 范围冲突）。
- **本轮预期与预计投入**：预期 `d2` 独立评审核验 `diff design-d2` 确认 `B-02` 闭合且四项评审条件全部满足后给出 `通过`，将状态头推进至 `status: 实现中`、`next-step: M-01.1`；预计独立评审投入 `2–3 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-ssr-hydration/evidence/snapshots/design-d2/`、`docs/facet-ssr-hydration/facet-ssr-hydration.md`、`docs/facet-ssr-hydration/facet-ssr-hydration-review.md`。
- **本轮用量**：无。
- **活动墙钟**：~1 min。
- **下一步**：派发 `d2` 独立评审（进入方式：首次立项的评审）。

## d2-dispatch-reviewer · 主 agent（派发 `d2` 首次立项独立评审）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已通过 `prompt/skill/cycle.mjs` 落盘 `B-02` 为 `closed` 并确认状态头为 `status: 立项中`、`design-round: 2/3`、`next-step: 待评审`，派发新独立评审（模型 Gemini 4 Neon / High，进入方式：首次立项的评审）。
- **本轮用量**：无。
- **下一步**：等待 `d2` 独立评审结论。

## d2 · 独立评审（首次立项的评审）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`通过`（核验 `diff design-d2` 确认 `B-02` 及其全部同类位置闭合成立，四项评审条件全部满足；已通过 runner 更新状态头为 `status: 实现中`、`next-step: M-01.1`，并初始化 `facet-ssr-hydration-acceptance.md`）。
- **对上一轮预期的核对**：
  - 上一轮 `d1` 独立评审与 `d2` 主 agent 预期「核验 `diff design-d2` 确认 `B-02` 闭合且四项评审条件全部满足后给出 `通过`，将状态头推进至 `status: 实现中`、`next-step: M-01.1`」：**命中**（证据：`docs/facet-ssr-hydration/facet-ssr-hydration-review.md`、`docs/facet-ssr-hydration/facet-ssr-hydration.md`、`scripts/browser-test.mjs`）。
- **本轮预期与预计投入**：
  - 预期 1：`M-01.1` 完成后，`./src/dom ./src/core` 在 `js`/`native`/`wasm-gc` 三后端 `moon check --deny-warn` 与 `moon test` 全绿、`src/core/pkg.generated.mbti` 跨三后端逐字节一致且 `src/core/` 零 `extern "js"` 声明。
  - 预期 2：`bash scripts/ci.sh` 全绿且 `node scripts/browser-test.mjs` 报告 `suites=3`（新增 `ssr_hydration_browser_test` 覆盖 `Portal` 全场景与双层零残留，`core_browser_test` 保持只读且 `1322/1322` 全绿）、`failed=0`。
  - 预期 3：`git diff --name-only fb8bde7..HEAD` 严守 `R-09` 允许目录，`m01-checks-open` 由 `5` 降至 `4`。
  - 预计投入：工作者 `M-01.1` `~10–15 min` + 验收者 `cycle 1` `~5 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-ssr-hydration/facet-ssr-hydration-review.md`、`docs/facet-ssr-hydration/facet-ssr-hydration.md`、`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`、`scripts/browser-test.mjs`、`scripts/ci.sh`、`src/dom/pkg.generated.mbti`（独立复跑 `bash scripts/ci.sh` 全绿 `suites=2 passed=1323 failed=0`，三后端 `./src/dom ./src/core` 全部 `23/23` 通过）。
- **本轮用量**：无。
- **活动墙钟**：~2 min。
- **下一步**：主 agent 进入「派发一步」，派发工作者执行 `M-01.1`。

## c1-dispatch-worker · 主 agent（派发工作者 `M-01.1`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`d2` 首次立项独立评审结论为 `通过`（`status: 实现中`、`next-step: M-01.1`）；已核对状态头与验收记录「下一步要达成的结果」一致，派发新工作者（模型 Gemini 4 Neon / High）执行 `M-01.1`。
- **本轮用量**：无。
- **下一步**：等待工作者完成 `M-01.1` 检查点提交与「工作者提案」。

## c1 · 工作者（`M-01.1`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-01.1` 全部实现、三后端单测、真实 Chromium `Portal` 浏览器测试套件、负向资格化自查及检查点提交 `a70cfb173380ed046ebcfd4fb8a6eaad2b21ab01`（`M-01` 保持 `开放` 等待 `M-01.2` 完成竖切片），交验收者独立核验。
- **对上一轮预期的核对**：本步自测已覆盖 `d2` 独立评审写下的全部 3 条预期（待验收者在干净克隆上独立判定）：`./src/dom ./src/core` 三后端 `28/28` 通过且 `.mbti` 逐字节一致、`src/core/` 零 `extern "js"`；`bash scripts/ci.sh` 全 6 道门禁通过（`suites=3 passed=1418 failed=0`，`core_browser_test` `1322/1322` 只读零退化，`ssr_hydration_browser_test` `95/95`）；`git diff --name-only fb8bde7..HEAD` 严守 `R-09`。
- **本轮预期与预计投入**：预期验收者 `cycle 1` 在干净克隆复验后接受 `M-01.1` 并将 `m01-checks-open` 推进至 `4`、`next-step` 设为 `M-01.2`；预计验收者投入 `~5 min`。
- **偏离说明**：无。
- **证据位置**：检查点提交 `a70cfb173380ed046ebcfd4fb8a6eaad2b21ab01`、`docs/facet-ssr-hydration/evidence/cycle-1/m01-1-tri-backend.log`、`docs/facet-ssr-hydration/evidence/cycle-1/m01-1-static-checks.log`、`docs/facet-ssr-hydration/evidence/cycle-1/m01-1-ci.log`、`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`（末尾「工作者提案」）。
- **本轮用量**：无。
- **活动墙钟**：~17 min。
- **下一步**：验收者独立复验 `cycle 1`（`M-01.1`）。

## c1-dispatch-acceptor · 主 agent（派发第 1 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-01.1` 检查点提交 `a70cfb1`（15 个文件，均位于 `src/core/` 与 `src/ssr_hydration_browser_test/`）与验收记录「工作者提案」齐全，`M-01` 按计划保持 `开放`；派发第 1 圈验收者（模型 Gemini 4 Neon / High）在干净克隆上独立复验。
- **本轮用量**：无。
- **下一步**：等待第 1 圈验收者返回验收结论。

## c1 · 验收者（`M-01.1` 独立复验）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`不接受`（干净克隆复验既有门禁全绿，但对抗审查在 `M-01.1` 新建的 `src/core/host.mbt` 中捕获可复现阻塞实现缺陷 `DEF-01`：`mount_function_host_hydrate` 在 `placeholder` 为 `null_handle()` 时过早挂接 autorun 导致子组件 `use_effect` 同步重入崩溃与双层诊断泄漏，及同类位置 `mount_atom_host_hydrate` 认领期同步更新静默丢失；`m01-checks-open` 维持 `5`，`cycle` 推进至 `1/8`，`next-step` 保持 `M-01.1`）。
- **对上一轮预期的核对**（核对 `d2` 独立评审写下的 3 条预期）：
  1. `./src/dom ./src/core` 三后端 `moon check --deny-warn` & `moon test` 全绿、`.mbti` 跨三后端逐字节一致、`src/core/` 零 `extern "js"`：**命中**（干净克隆 `/tmp/facet-ssr-accept-1` 实测三后端均 `28/28` 通过，`diff -u` `.mbti` 零差异，`rg` 0 匹配）。
  2. `bash scripts/ci.sh` 全绿、`suites=3`、`core_browser_test` 保持 `1322/1322` 只读未改、`ssr_hydration_browser_test` `failed=0`：**命中**（干净克隆实测 `suites=3 passed=1418 failed=0`，其中 `browser_smoke` `1/1`、`core_browser_test` `1322/1322`、`ssr_hydration_browser_test` `95/95`）。
  3. `git diff --name-only fb8bde7..HEAD` 严守 `R-09` 且 `m01-checks-open` 由 `5` 降至 `4`：**部分未命中**（`R-09` 15 个改动文件均在允许集合内，但因对抗审查检出阻塞缺陷 `DEF-01`，`M-01` 第 1 项未闭合，`m01-checks-open` 维持 `5`）。
- **本轮预期与预计投入**：
  - 预期 1：干净克隆运行 `bash scripts/ci.sh` 全绿，`ssr_hydration_browser_test` 通过数高于 `95`（覆盖 `DEF-01` 两类重入回归）且 `failed=0`，`core_browser_test` 保持 `1322/1322` 只读未改。
  - 预期 2：独立对抗验证 `FunctionHost`（元素内与宿主位，含结构→结构、结构→文本与连续多次重入修改）和 `AtomHost` 认领期同步重入均无崩溃、DOM 与最新状态一致、且 `root.destroy()` 后 `is_clean() == true`。
  - 预期 3：三后端 `./src/dom ./src/core` `check --deny-warn`/`test`/`.mbti` 逐字节一致、零 `extern "js"` 与 `R-09` 范围审计全绿，`m01-checks-open` 由 `5` 降至 `4` 并进入 `M-01.2`。
  - 预计投入：工作者续做修复 `~4–6 min` + 验收者 `cycle 2` `~4–5 min`。
- **偏离说明**：无（已核对工作者与此前独立评审均无偏离）。
- **证据位置**：`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`（`DEF-01` 卡片与 `adv1`/`adv4` 实测失败输出）、`docs/facet-ssr-hydration/facet-ssr-hydration.md`（状态头 `cycle: 1/8`、`progress: 5, 5`、`next-step: M-01.1`）、检查点提交 `a70cfb173380ed046ebcfd4fb8a6eaad2b21ab01`。
- **本轮用量**：无。
- **活动墙钟**：~6 min。
- **下一步**：主 agent 续用同一工作者执行 `M-01.1`（转述 `facet-ssr-hydration-acceptance.md` 的「未闭合缺陷」`DEF-01` 与「下一步要达成的结果」）。

## c2-resume-worker · 主 agent（续用 `M-01.1` 工作者，第 1/2 次续用）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 1 圈验收结论为 `不接受`（`m01-checks-open(down): 5`，门禁全绿但对抗审查检出 1 项阻塞缺陷 `DEF-01`：`异步竞态 · src/core`，含 `mount_function_host_hydrate` 与 `mount_atom_host_hydrate` 两处同类位置）；按「派发一步」续用同一 `M-01.1` 工作者（第 1/2 次续用），转述验收记录中的「未闭合缺陷」与「下一步要达成的结果」。
- **本轮用量**：无。
- **下一步**：等待工作者提交闭合 `DEF-01` 的检查点与更新「工作者提案」。

## c2 · 工作者（`M-01.1` 续做修复 `DEF-01`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已按先红后绿纪律一次性闭合 `DEF-01` 的两处同类位置（`mount_function_host_hydrate` 与 `mount_atom_host_hydrate`），补充 39 个真实 Chromium 重入回归断言并提交检查点 `33adcf7062cc9b0bd3f55e0be3b8294961f262e9`（`M-01` 保持 `开放` 等待 `M-01.2`），交验收者 `cycle 2` 独立核验。
- **对上一轮预期的核对**：本步先在旧提交 `a70cfb1` 稳定复现 `DEF-01` 两类失败（`failed=21`，证据：`evidence/cycle-2/def01-repro-red.log`），修复后自测已覆盖 `cycle 1` 验收者写下的全部 3 条预期（待验收者在干净克隆上独立判定）：`bash scripts/ci.sh` 全绿（`suites=3 passed=1457 failed=0`，`ssr_hydration_browser_test` `134/134`，`core_browser_test` `1322/1322` 只读未改）；三后端 `./src/dom ./src/core` `28/28` 通过且 `.mbti` 逐字节一致、`src/core/` 零 `extern "js"`、`R-09` 范围零越界。
- **本轮预期与预计投入**：预期验收者 `cycle 2` 在干净克隆复验后闭合 `DEF-01`、接受 `M-01.1`、将 `m01-checks-open` 由 `5` 降至 `4` 并推进 `next-step` 至 `M-01.2`；预计验收者投入 `~4–5 min`。
- **偏离说明**：无。
- **证据位置**：检查点提交 `33adcf7062cc9b0bd3f55e0be3b8294961f262e9`、`docs/facet-ssr-hydration/evidence/cycle-2/def01-repro-red.log`、`docs/facet-ssr-hydration/evidence/cycle-2/def01-fix-tri-backend.log`、`docs/facet-ssr-hydration/evidence/cycle-2/def01-fix-ci.log`、`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`（末尾「工作者提案」）。
- **本轮用量**：无。
- **活动墙钟**：~5 min。
- **下一步**：验收者独立复验 `cycle 2`（`M-01.1` / `DEF-01`）。

## c2-dispatch-acceptor · 主 agent（派发第 2 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-01.1` 续做检查点提交 `33adcf7`（2 个文件：`src/core/host.mbt`、`src/ssr_hydration_browser_test/main.mbt`，严守 `R-09`）与验收记录「工作者提案」齐全；派发第 2 圈验收者（模型 Gemini 4 Neon / High）在干净克隆上独立复验 `DEF-01` 闭合。
- **本轮用量**：无。
- **下一步**：等待第 2 圈验收者返回验收结论。

## c2 · 验收者（`M-01.1` / `DEF-01` 独立复验）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（在检查点 `33adcf7062cc9b0bd3f55e0be3b8294961f262e9` 的干净克隆 `/tmp/facet-ssr-accept-2` 独立复验全部门禁与对抗验证通过，`DEF-01` 两处同类位置闭合且无新阻塞缺陷；`m01-checks-open` 实测推进至 `4`，`cycle` 推进至 `2/8`，`next-step` 设为 `M-01.2`，`M-01` 按计划保持 `开放` 待 `M-01.2` 完成竖切片后标 `待审`）。
- **对上一轮预期的核对**（核对 `cycle 1` 验收者写下的 3 条预期）：
  1. 干净克隆运行 `bash scripts/ci.sh` 退出码 `0`，`ssr_hydration_browser_test` 通过数高于 `95`（包含 `DEF-01` 两类重入回归）且 `failed=0`，`core_browser_test` 保持 `1322/1322` 只读未改：**命中**（实测 `suites=3 passed=1457 failed=0`，其中 `browser_smoke` `1/1`、`core_browser_test` `1322/1322` 只读未改、`ssr_hydration_browser_test` `134/134` 含新增 39 个 `DEF-01` 回归断言）。
  2. 独立对抗验证 `FunctionHost`（元素内与宿主位，含结构→结构、结构→文本与连续多次重入修改）和 `AtomHost` 认领期同步重入均无崩溃、DOM 与最新状态一致且 `root.destroy()` 后 `is_clean() == true`：**命中**（39 个新增回归断言全绿，且额外 7 组对抗场景覆盖宿主位 `Text→Struct`、切换依赖集与切静态作用域清理、重入期 `next_view`/`source()`/初始子树/`AtomHost::claim_text` 同步 `root.destroy()` 均零崩溃、DOM 同步且 `is_clean() == true`；另记录 1 条非阻塞时机观察：`pending_recompute` 挂载第二代组件时其 `use_layout_effect` 早于 `finish_root` 执行但无崩溃无泄漏）。
  3. 三后端 `./src/dom ./src/core` `check --deny-warn`/`test`/`.mbti` 逐字节一致、零 `extern "js"` 与 `R-09` 范围审计全绿，`m01-checks-open` 由 `5` 降至 `4` 并推进至 `M-01.2`：**命中**（三后端均 `28/28` 通过，`diff -u` `.mbti` 零差异，`rg` 0 匹配，`git diff --name-only fb8bde7..HEAD` 全 15 文件均在 `R-09` 允许集合内）。
- **本轮预期与预计投入**：
  - 预期 1：干净克隆运行 `bash scripts/ci.sh`（自动触发第 4 步 `src/ssr/` `native`/`wasm-gc` 检查单测与第 6 步真实 Chromium `suites=3`）退出码 `0`、`failed=0`，`ssr_hydration_browser_test` 通过数显著高于 `134`（新增 SSR→Hydration 主树与 Portal 认领/交互/零残留断言），`core_browser_test` 保持 `1322/1322` 只读未改。
  - 预期 2：显式三后端 `./src/dom ./src/core ./src/ssr` `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致，`src/core/` 与 `src/ssr/` 均零 `extern "js"`，正常与 `raise SsrError` 异常 SSR 后 `@delta` 严格零残留。
  - 预期 3：干净克隆独立对抗验证确认 `render_to_string` → `hydrate_root` 主树与 Portal 节点引用同一性 `100%`、无残留 `<!--facet:*-->`、卸载双层诊断 `is_clean() == true`、严守 `R-09`，`M-01` 可推进至 `已完成`、`R-03` 退休、`m01-checks-open` 降至 `0` 并切换至 `M-02`。
  - 预计投入：工作者 `M-01.2` 首做 `~15–20 min` + 验收者 `cycle 3`（`M-01` 里程碑终验）`~5–6 min`。
- **偏离说明**：无（已核对工作者与此前独立评审均无偏离）。
- **证据位置**：`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`、`docs/facet-ssr-hydration/facet-ssr-hydration.md`（状态头 `cycle: 2/8`、`progress: 5, 5, 4`、`next-step: M-01.2`）、检查点提交 `33adcf7062cc9b0bd3f55e0be3b8294961f262e9`。
- **本轮用量**：无。
- **活动墙钟**：~5 min。
- **下一步**：主 agent 派发新工作者执行 `M-01.2`。

## c3-dispatch-worker · 主 agent（派发工作者 `M-01.2`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 2 圈验收结论为 `接受`（`DEF-01` 已闭合，`m01-checks-open(down): 4`，`next-step: M-01.2`）；已核对状态头与验收记录一致，派发新工作者（模型 Gemini 4 Neon / High）执行 `M-01.2`（`src/ssr/` 与 `src/hydration/` 端到端竖切及 `ssr_hydration_browser_test` Chromium 扩展，达成后标 `M-01` 为 `待审`）。
- **本轮用量**：无。
- **下一步**：等待工作者完成 `M-01.2` 检查点提交与「工作者提案」。

## c3 · 工作者（`M-01.2`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已完成 `M-01.2` 全部交付（新建零 DOM 依赖三后端同构 `src/ssr/`、新建客户端游标认领引擎 `src/hydration/`、在 `src/core/host.mbt` 做两处最小收敛、扩展 `src/ssr_hydration_browser_test/` 至 `217` 个真实 Headless Chromium 断言并通过两项负向资格化自查），提交检查点 `70b4cdd2649689b8fd2ad484e0f599bacb5e635a`，已将 `M-01` 标为 `待审`，交验收者 `cycle 3` 独立核验。
- **对上一轮预期的核对**：自测已覆盖 `cycle 2` 验收者写下的全部 3 条预期（待验收者在干净克隆上独立判定）：(1) `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（第 4 步自动执行 `src/ssr/` `native`/`wasm-gc` `7/7`，第 6 步真实 Chromium `suites=3 passed=1540 failed=0`，其中 `ssr_hydration_browser_test` `217/217`、`core_browser_test` `1322/1322` 只读未改）；(2) 三后端 `./src/dom ./src/core ./src/ssr` `35/35` 通过且 `.mbti` 跨三后端逐字节一致，`src/core`/`src/ssr`/`src/hydration` 均 `0` 处 `extern "js"`，正常与 `raise SsrError` 异常后 `@delta` 零残留；(3) 端到端主树与 Portal 100% 保持节点与文本引用同一性、零残留 `<!--facet:*-->`、双层诊断 `is_clean() == true`、严守 `R-09`（23 个文件均在允许集合内）。
- **本轮预期与预计投入**：预期验收者 `cycle 3` 在干净克隆复验通过后将 `M-01` 标为 `已完成`、退休 `R-03`、`m01-checks-open` 降至 `0` 并切换 `next-step` 至 `M-02.1`；预计验收者投入 `~5–6 min`。
- **偏离说明**：无。
- **证据位置**：检查点提交 `70b4cdd2649689b8fd2ad484e0f599bacb5e635a`、`docs/facet-ssr-hydration/evidence/cycle-3/m01-2-gates.log`、`docs/facet-ssr-hydration/evidence/cycle-3/m01-2-post-commit-ci.log`、`docs/facet-ssr-hydration/evidence/cycle-3/negative-self-check.log`、`docs/facet-ssr-hydration/evidence/cycle-3/r09-scope-audit.log`、`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`（末尾「工作者提案」）。
- **本轮用量**：无。
- **活动墙钟**：~15 min。
- **下一步**：验收者 `cycle 3` 在干净克隆上对 `M-01` 执行独立终验。

## c3-dispatch-acceptor · 主 agent（派发第 3 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-01.2` 检查点提交 `70b4cdd`（11 个文件，基线起全量 23 个文件严守 `R-09`）与验收记录「工作者提案」齐全，`M-01` 已标为 `待审`；派发第 3 圈验收者（模型 Gemini 4 Neon / High）在干净克隆上执行 `M-01` 里程碑全量独立复验。
- **本轮用量**：无。
- **下一步**：等待第 3 圈验收者返回 `M-01` 验收结论。

## c3 · 验收者（`M-01.2` / `M-01` 独立复验）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`不接受`（干净克隆 `/tmp/facet-ssr-accept-3` 复验全部既定门禁退出码 `0`，`m01-checks-open` 实测由 `4` 推进至 `2`；但对抗审查在 `M-01` 新建代码中捕获 2 项同属「`多副本漂移` · `跨模块`」的阻塞实现缺陷 `DEF-02` 与 `DEF-03`，触发结构性单源收敛要求；`M-01` 已由 `待审` 恢复为 `开放`，`R-03` 保持 `开放`，`cycle` 推进至 `3/8`，`next-step` 维持 `M-01.2`）。
- **对上一轮预期的核对**（核对 `cycle 2` 验收者写下的 3 条预期）：
  1. 干净克隆运行 `bash scripts/ci.sh`（自动触发第 4 步 `src/ssr/` `native`/`wasm-gc` 检查单测与第 6 步真实 Chromium `suites=3`）退出码 `0`、`failed=0`，`ssr_hydration_browser_test` 通过数显著高于 `134`，`core_browser_test` 保持 `1322/1322` 只读未改：**命中**（实测 `suites=3 passed=1540 failed=0`，其中 `browser_smoke` `1/1`、`core_browser_test` `1322/1322` 只读未改、`ssr_hydration_browser_test` `217/217`；`src/ssr/` `native`/`wasm-gc` 均 `7/7` 通过）。
  2. 显式三后端 `./src/dom ./src/core ./src/ssr` `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致，`src/core/` 与 `src/ssr/` 均零 `extern "js"`，正常与 `raise SsrError` 异常 SSR 后 `@delta` 严格零残留：**命中**（实测三后端均 `35/35` 通过，`diff -u` `.mbti` 零差异，`rg` 0 匹配，含非 BMP emoji 代理对三后端转义实测通过）。
  3. 干净克隆独立对抗验证确认 `render_to_string` → `hydrate_root` 主树与 Portal 节点引用同一性 `100%`、无残留 `<!--facet:*-->`、卸载双层诊断 `is_clean() == true`、严守 `R-09`，`M-01` 可推进至 `已完成`、`R-03` 退休、`m01-checks-open` 降至 `0` 并切换至 `M-02`：**部分未命中**（`R-09` 23 文件零越界、主树/Portal/嵌套 Portal/离线 `attach`/SVG/特殊文本引用同一性与双层诊断归零均命中；但对抗审查复现 `DEF-02` 与 `DEF-03` 共 10 项真实 Chromium 失败：`dangerouslySetInnerHTML` 静/动在匹配 Hydration 时被 `exit_element` 清空内部 DOM 并误报 `OrphanNode`、`textarea` `attr("value")` 误报 `OrphanNode`、`attr("style")+style()` 在 SSR 丢失 `attr("style")` 且在 Hydration 误报 `AttrDrift`、`htmlFor`+`for` 及 `attr`+`form_bindings` 遮蔽组合均误报 `AttrDrift`，故 `M-01` 恢复为 `开放`，`m01-checks-open` 实测推进至 `2`）。
- **本轮预期与预计投入**：
  - 预期 1：干净克隆运行 `bash scripts/ci.sh`（含 `src/ssr/` `native`/`wasm-gc` 与真实 Chromium `suites=3`）退出码 `0`、`failed=0`，`ssr_hydration_browser_test` 通过数高于 `217`（覆盖 `DEF-02`/`DEF-03` 全部回归与正向 `AttrDrift` 对照），`core_browser_test` 保持 `1322/1322` 只读未改。
  - 预期 2：显式三后端 `./src/dom ./src/core ./src/ssr` `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致、`src/core/` 与 `src/ssr/` 零 `extern "js"`、`git diff --name-only fb8bde7..HEAD` 严守 `R-09`。
  - 预期 3：干净克隆独立代码审查与对抗验证确认 `DEF-02`/`DEF-03` 两类规则已收敛至 `src/core/` 单一事实源、全部 10 项 `cycle 3` 复现失败与同类衍生变体均 `0` 误报且真实漂移仍被捕获，`M-01` 可标为 `已完成`、`R-03` 退休、`m01-checks-open` 降至 `0` 并推进至 `M-02.1`。
  - 预计投入：工作者续做修复 `~5–8 min` + 验收者 `cycle 4` 独立复验 `~4–5 min`。
- **偏离说明**：无（已核对工作者与此前独立评审均无偏离）。
- **证据位置**：`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`（`DEF-02`、`DEF-03` 卡片与 `ADV-1/2/3/13/14/15/16/17` 实测失败输出）、`docs/facet-ssr-hydration/facet-ssr-hydration.md`（状态头 `cycle: 3/8`、`progress: 5, 5, 4, 2`、`next-step: M-01.2`、`M-01` 恢复为 `开放`）、检查点提交 `70b4cdd2649689b8fd2ad484e0f599bacb5e635a`。
- **本轮用量**：无。
- **活动墙钟**：~6 min。
- **下一步**：主 agent 续用同一 `M-01.2` 工作者（第 1/2 次续用），转述 `facet-ssr-hydration-acceptance.md` 的「未闭合缺陷」（`DEF-02`、`DEF-03` 及结构性单源收敛要求）与「下一步要达成的结果」。

## c4-resume-worker · 主 agent（续用 `M-01.2` 工作者，第 1/2 次续用）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 3 圈验收结论为 `不接受`（`m01-checks-open(down): 2`，既有门禁全绿但对抗审查检出 2 项同属「`多副本漂移` · `跨模块`」的阻塞缺陷 `DEF-02`、`DEF-03` 并触发结构性单源收敛要求，`M-01` 恢复为 `开放`）；按「派发一步」续用同一 `M-01.2` 工作者（第 1/2 次续用），转述验收记录中的「未闭合缺陷」与「下一步要达成的结果」。
- **本轮用量**：无。
- **下一步**：等待工作者提交闭合 `DEF-02`/`DEF-03` 与结构性收敛的检查点、重新标 `M-01` 为 `待审` 并更新「工作者提案」。

## c4 · 工作者（`M-01.2` 续做修复 `DEF-02` & `DEF-03` 结构性收敛）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已按先红后绿纪律完成 `DEF-02` 与 `DEF-03` 的结构性单一事实源收敛（`src/core/ssr_hooks.mbt` 新增 `ElementChildrenMode`/`ElementBlueprint::children_mode`、`canonical_attr_key`、`ElementBlueprint::is_static_attr_shadowed`，消除 `src/core/host.mbt`、`src/ssr/ssr.mbt`、`src/hydration/hydration.mbt` 全部重复副本；修正 SSR `attr("style")+style()` 叠加与 `style_text` 基线重置语义），补充三后端单测与 43 个真实 Chromium 回归及正向 `AttrDrift` 对照断言，提交检查点 `2c557c9e51a73a3f5c8a1c2ad38c03f5193d54fa`，已将 `M-01` 重新标为 `待审`，交验收者 `cycle 4` 独立核验。
- **对上一轮预期的核对**：修复前在 `70b4cdd` 上稳定复现 `src/ssr` 1 项与 Chromium 11 项失败（证据：`evidence/cycle-4/def02-def03-repro-red.log`）；修复后自测已覆盖 `cycle 3` 验收者写下的全部 3 条预期（待验收者在干净克隆独立判定）：(1) `bash scripts/ci.sh` 全 6 道门禁通过（`suites=3 passed=1583 failed=0`，`ssr_hydration_browser_test` `260/260`，`core_browser_test` `1322/1322` 只读未改）；(2) 三后端 `./src/dom ./src/core ./src/ssr` `37/37` 通过且 `.mbti` 跨三后端逐字节一致，零 `extern "js"`，`R-09` 23 文件零越界；(3) `src/ssr/ssr.mbt` 与 `src/hydration/hydration.mbt` 零重复 `htmlFor`/`xlink:`/`normalize_svg_attr_name`/`is_void_html_tag` 副本，全部 `DEF-02`/`DEF-03` 与正向 `AttrDrift` 对照用例全绿。
- **本轮预期与预计投入**：预期验收者 `cycle 4` 在干净克隆复验后闭合 `DEF-02` 与 `DEF-03`、确认结构性单一事实源、将 `M-01` 标为 `已完成`、退休 `R-03`、`m01-checks-open` 降至 `0` 并推进 `next-step` 至 `M-02.1`；预计验收者投入 `~4–5 min`。
- **偏离说明**：无。
- **证据位置**：检查点提交 `2c557c9e51a73a3f5c8a1c2ad38c03f5193d54fa`、`docs/facet-ssr-hydration/evidence/cycle-4/def02-def03-repro-red.log`、`docs/facet-ssr-hydration/evidence/cycle-4/def02-def03-fix-green.log`、`docs/facet-ssr-hydration/evidence/cycle-4/post-commit-ci.log`、`docs/facet-ssr-hydration/evidence/cycle-4/r09-scope-audit.log`、`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`（末尾「工作者提案」）。
- **本轮用量**：无。
- **活动墙钟**：~5 min。
- **下一步**：验收者 `cycle 4` 在干净克隆上独立复验 `M-01`（`DEF-02`、`DEF-03` 与结构性单一事实源）。

## c4-dispatch-acceptor · 主 agent（派发第 4 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-01.2` 续做检查点提交 `2c557c9`（8 个文件，基线起全量 23 个文件严守 `R-09`）与验收记录「工作者提案」齐全，`M-01` 已重新标为 `待审`；派发第 4 圈验收者（模型 Gemini 4 Neon / High）在干净克隆上独立复验 `DEF-02`/`DEF-03` 结构性闭合与 `M-01` 全量门禁。
- **本轮用量**：无。
- **下一步**：等待第 4 圈验收者返回 `M-01` 验收结论。

## c4 · 验收者（`M-01.2` / `M-01` 独立终验）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（在检查点 `2c557c9e51a73a3f5c8a1c2ad38c03f5193d54fa` 的干净克隆 `/tmp/facet-ssr-accept-4` 完成 `M-01` 全量门禁、结构性单一事实源审计与 36 项额外衍生对抗验证，全部通过；`DEF-02` 与 `DEF-03` 闭合、`M-01` 标为 `已完成`、`R-03` 标为 `已退休`（`risks: 3/5`、`milestones: 1/3`）、`m01-checks-open` 实测归 `0`、切换至 `M-02` 并换量 `m02-checks-open(down): 5`、`cycle` 推进至 `4/8`、`next-step` 设为 `M-02.1`）。
- **对上一轮预期的核对**（核对 `cycle 3` 验收者写下的 3 条预期）：
  1. 干净克隆运行 `bash scripts/ci.sh`（含 `src/ssr/` `native`/`wasm-gc` 与真实 Chromium `suites=3`）退出码 `0`、`failed=0`，`ssr_hydration_browser_test` 通过数高于 `217`（包含 `DEF-02`/`DEF-03` 全部回归与正向 `AttrDrift` 对照），`core_browser_test` 保持 `1322/1322` 只读未改：**命中**（实测 `suites=3 passed=1583 failed=0`，其中 `browser_smoke` `1/1`、`core_browser_test` `1322/1322` 只读未改、`ssr_hydration_browser_test` `260/260`，`src/ssr/` `native`/`wasm-gc` `8/8`）。
  2. 显式三后端 `./src/dom ./src/core ./src/ssr` `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致、`src/core/` 与 `src/ssr/` 零 `extern "js"`、`git diff --name-only fb8bde7..HEAD` 严守 `R-09`：**命中**（三后端均 `37/37` 通过，`diff -u` `.mbti` 零差异，`rg` 零 `extern "js"` 与零非注释 AOP 符号，`R-09` 全 23 文件零越界）。
  3. 干净克隆独立代码审查与对抗验证确认 `DEF-02`/`DEF-03` 两类规则已收敛至 `src/core/` 单一事实源、全部 10 项 `cycle 3` 复现失败与同类衍生变体均 `0` 误报且真实漂移仍被捕获，`M-01` 可标为 `已完成`、`R-03` 退休、`m01-checks-open` 降至 `0` 并推进至 `M-02.1`：**命中**（`rg` 审计确认 `src/ssr/` 与 `src/hydration/` 零重复副本，统一收口在 `src/core/ssr_hooks.mbt`；在干净克隆上额外注入 36 个未列出衍生变体断言覆盖反序 `for`+`htmlFor`、`xlink:href`+`xlinkHref`、`stroke-width`↔`strokeWidth`、`class`↔`className`、`attr("style")` 尾随空白+响应式 `rx_style_prop`/`rx_style_text`、`attr_opt`/`rx_attr_computed`/`rx_attr_fn` 的 `dangerouslySetInnerHTML`、`<textarea>` `attr_opt("value")`、响应式表单遮蔽与 SVG 正向 `AttrDrift`，全部 `296/296` 通过、`0` 误报、`is_clean() == true`）。
- **换量与估算核对说明**：
  - 换量：`M-01` 完成（`m01-checks-open` 归 `0`），按设计进入 `M-02` 并通过 `progress redefine "m02-checks-open(down)" 5` 切换至 `M-02` 进度量（初值实测为 `5`）。
  - `M-01` 估算核对点记录：`M-01` 实际消耗 4 圈（预计 3 圈：2 首做步 + 2 轮对抗收敛修复 `DEF-01`、`DEF-02`/`DEF-03`；首做均值 `~16 min/步`、修复均值 `~5 min/轮`、验收均值 `~5.3 min/圈`），当前进展健康且已完成结构性单源收敛，无需复评。
- **本轮预期与预计投入**：
  - 预期 1：干净克隆运行显式三后端 `./src/dom ./src/core ./src/ssr` `moon check --deny-warn`/`moon test`/`moon info` 退出码 `0`、`src/ssr/` 单测数高于 `8`（覆盖全 13 类 `ViewNode`、受控表单、RCDATA/RAWTEXT、`<table>`、嵌套与非单元素 `RxList`、`Reusable`、`lazy` 零触发及异常 `@delta` 零残留），跨三后端 `.mbti` 逐字节一致且 `src/core/`/`src/ssr/` 零 `extern "js"`。
  - 预期 2：干净克隆运行 `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`suites=3`、`failed=0`，`core_browser_test` 保持 `1322/1322` 只读未改，`ssr_hydration_browser_test` 保持 `>= 260` 无退化），`git diff --name-only fb8bde7..HEAD` 严守 `R-09`。
  - 预期 3：干净克隆独立代码审查与三后端对抗单测（嵌套 `<select>` 重置、`<option>` 隐式文本匹配、RAWTEXT 全标签集与混合大小写终止序列、`<table>` 穿透 `Fragment`/`ContextProvider` 边界、`lazy` 嵌套零触发及异常清理）无阻塞缺陷，`m02-checks-open` 实测由 `5` 推进至 `3` 并进入 `M-02.2`。
  - 预计投入：工作者 `M-02.1` 首做 `~10–15 min` + 验收者 `cycle 5` 独立复验 `~4–5 min`。
- **偏离说明**：无（已核对工作者与此前独立评审均无偏离）。
- **证据位置**：`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`、`docs/facet-ssr-hydration/facet-ssr-hydration.md`（状态头 `cycle: 4/8`、`milestones: 1/3`、`risks: 3/5`、`current-milestone: M-02`、`progress: m02-checks-open(down): 5, 5, 4, 2, 0 || 5`、`next-step: M-02.1`）、检查点提交 `2c557c9e51a73a3f5c8a1c2ad38c03f5193d54fa`。
- **本轮用量**：无。
- **活动墙钟**：~4 min。
- **下一步**：主 agent 派发新工作者执行 `M-02.1`。

## c5-dispatch-worker · 主 agent（派发工作者 `M-02.1`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 4 圈验收结论为 `接受`（`DEF-02`/`DEF-03` 结构性单一事实源闭合、`M-01` 标为 `已完成`、`milestones: 1/3`、`R-03` 退休、`risks: 3/5`、已换量 `m02-checks-open(down): 5`、`next-step: M-02.1`）；已核对状态头与验收记录一致，派发新工作者（模型 Gemini 4 Neon / High）执行 `M-02.1`（补全 `src/ssr/` 全家族 13 类 `ViewNode`/受控表单/RCDATA/RAWTEXT/`<table>`/`RxList`/`Reusable`/`lazy` 同构序列化与三后端单测矩阵）。
- **本轮用量**：无。
- **下一步**：等待工作者完成 `M-02.1` 检查点提交与「工作者提案」。

## c5 · 工作者（`M-02.1`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已完成 `M-02.1` 全部实现、单一事实源收敛（`ElementTextMode`/`element_text_mode`）、RAWTEXT 全量拼接与 `dangerouslySetInnerHTML` 守卫、RCDATA 专用无注释序列化、Run-Once `<option>` 隐式文本捕获、7 组完整三后端单测矩阵（`src/ssr/` `8 -> 15` 组测试，三后端 `./src/dom ./src/core ./src/ssr` 均 `44/44` 通过）及负向资格化自查，提交检查点 `66a9c98cc44d329b47022335ffa1cb5cd06b65a8`（`M-02` 按计划保持 `开放` 等待 `M-02.2`），交验收者 `cycle 5` 独立核验。
- **对上一轮预期的核对**：自测已覆盖 `cycle 4` 验收者写下的全部 3 条预期（待验收者在干净克隆上独立判定）：(1) 三后端 `./src/dom ./src/core ./src/ssr` `44/44` 全绿（`src/ssr/` `15/15`）、`.mbti` 跨三后端逐字节一致、`src/core/` 与 `src/ssr/` 零 `extern "js"`；(2) `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`suites=3 passed=1583 failed=0`，`core_browser_test` `1322/1322` 只读未改，`ssr_hydration_browser_test` `260/260`），`R-09` 全 23 文件零越界；(3) 负向自查禁用 `assert_no_raw_text_terminator` 立即触发 `4/15` 失败，还原后全绿。
- **本轮预期与预计投入**：预期验收者 `cycle 5` 在干净克隆复验与三后端对抗测试通过后接受 `M-02.1`、将 `m02-checks-open` 由 `5` 推进至 `3` 并切换 `next-step` 至 `M-02.2`；预计验收者投入 `~4–5 min`。
- **偏离说明**：无。
- **证据位置**：检查点提交 `66a9c98cc44d329b47022335ffa1cb5cd06b65a8`、`docs/facet-ssr-hydration/evidence/cycle-5/m02-1-tri-backend.log`、`docs/facet-ssr-hydration/evidence/cycle-5/m02-1-post-commit-ci.log`、`docs/facet-ssr-hydration/evidence/cycle-5/negative-self-check.log`、`docs/facet-ssr-hydration/evidence/cycle-5/r09-scope-audit.log`、`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`（末尾「工作者提案」）。
- **本轮用量**：无。
- **活动墙钟**：~11 min。
- **下一步**：验收者 `cycle 5` 在干净克隆上独立复验 `M-02.1`。

## c5-dispatch-acceptor · 主 agent（派发第 5 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-02.1` 检查点提交 `66a9c98`（6 个文件，基线起全量 23 个文件严守 `R-09`）与验收记录「工作者提案」齐全，`M-02` 按计划保持 `开放`；派发第 5 圈验收者（模型 Gemini 4 Neon / High）在干净克隆上独立复验。
- **本轮用量**：无。
- **下一步**：等待第 5 圈验收者返回验收结论。


## c5 · 验收者（`M-02.1` 独立复验）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（在检查点 `66a9c98cc44d329b47022335ffa1cb5cd06b65a8` 的干净克隆 `/tmp/facet-ssr-accept-5` 独立复验全部门禁、`ElementTextMode` 单一事实源、13 类 `ViewNode` 三位置边界对齐与 3 组未列出三后端衍生对抗单测，全部通过且无阻塞缺陷；`m02-checks-open` 实测由 `5` 推进至 `3`，`cycle` 推进至 `5/8`，`next-step` 设为 `M-02.2`，`M-02` 按计划保持 `开放` 待 `M-02.2` 补齐真实 Chromium Hydration 闭环后标 `待审`）。
- **对上一轮预期的核对**（核对 `cycle 4` 验收者写下的 3 条预期）：
  1. 干净克隆运行显式三后端 `./src/dom ./src/core ./src/ssr` `moon check --deny-warn`/`moon test`/`moon info` 退出码 `0`、`src/ssr/` 单测数高于 `8`、跨三后端 `.mbti` 逐字节一致且 `src/core/`/`src/ssr/` 零 `extern "js"`：**命中**（实测三后端均 `44/44` 通过，其中 `src/ssr/` `15/15`；`diff -u` `.mbti` 零差异；`rg` `0` 匹配）。
  2. 干净克隆运行 `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`suites=3`、`failed=0`，`core_browser_test` 保持 `1322/1322` 只读未改，`ssr_hydration_browser_test` 保持 `>= 260` 无退化），`git diff --name-only fb8bde7..HEAD` 严守 `R-09`：**命中**（实测 `suites=3 passed=1583 failed=0`，其中 `browser_smoke` `1/1`、`core_browser_test` `1322/1322` 只读未改、`ssr_hydration_browser_test` `260/260`；`R-09` 全 23 个文件全部位于允许目录集合内）。
  3. 干净克隆独立代码审查与三后端对抗单测无阻塞缺陷，`m02-checks-open` 实测由 `5` 推进至 `3` 并进入 `M-02.2`：**命中**（`rg` 审计确认 `ElementTextMode`/`element_text_mode` 单源收敛至 `src/core/ssr_hooks.mbt`，零重复副本与零 AOP 符号；13 类 `ViewNode` × 3 位置边界与 `src/core/` 逐项对齐；额外注入 `ADV-1`/`ADV-2`/`ADV-3` 覆盖大写 `<SELECT>`/`<OPTGROUP>`/`<OPTION>`、空串 `<select value="">`、`<option>` 内 `Portal` 隔离 `option_text_capture`、3 层嵌套 `<select>` 恢复外层 `SelectContext`、4 路跨子节点 RAWTEXT 拆分、假匹配后紧跟真匹配 + UTF-16 代理对边界截断预览、脏 `Computed` `dangerouslySetInnerHTML` RAWTEXT 守卫、RAWTEXT `Dynamic` 局部 `@delta` 异常清零、深层 `Fragment`/`ContextProvider` `<table>` 穿透与大写 `<TBODY>`/SVG `<tr/>`、以及 `Lazy` 嵌套遇 `DuplicatePortalKey` 异常展开，三后端均 `18/18` 通过，零阻塞缺陷）。
- **本轮预期与预计投入**：
  - 预期 1：干净克隆运行 `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`suites=3`、`failed=0`，`core_browser_test` 保持 `1322/1322` 只读未改，`ssr_hydration_browser_test` 通过数显著高于 `260` 且覆盖 `M-02` 全部 5 类真实 Chromium 场景）。
  - 预期 2：显式三后端 `./src/dom ./src/core ./src/ssr` `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致、`src/core/` 与 `src/ssr/` 零 `extern "js"`、JS 检查 `./src/hydration` 与浏览器套件全绿、`git diff --name-only fb8bde7..HEAD` 严守 `R-09`。
  - 预期 3：干净克隆独立代码审查与真实 Chromium 对抗验证无阻塞缺陷，`M-02` 可标为 `已完成`、`R-04` 退休、`m02-checks-open` 降至 `0` 并切入 `M-03`（`M-03.1`）。
  - 预计投入：工作者 `M-02.2` 首做 `~15–20 min` + 验收者 `cycle 6`（`M-02` 里程碑终验）`~5–6 min`。
- **偏离说明**：无（已核对工作者与此前独立评审均无偏离）。
- **证据位置**：`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`、`docs/facet-ssr-hydration/facet-ssr-hydration.md`（状态头 `cycle: 5/8`、`progress: m02-checks-open(down): 5, 5, 4, 2, 0 || 5, 3`、`next-step: M-02.2`）、检查点提交 `66a9c98cc44d329b47022335ffa1cb5cd06b65a8`。
- **本轮用量**：无。
- **活动墙钟**：~5 min。
- **下一步**：主 agent 派发新工作者执行 `M-02.2`。

## c6-dispatch-worker · 主 agent（派发工作者 `M-02.2`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 5 圈验收结论为 `接受`（`M-02.1` 一次通过，`m02-checks-open(down): 3`，`next-step: M-02.2`）；已核对状态头与验收记录一致，派发新工作者（模型 Gemini 4 Neon / High）执行 `M-02.2`（补全全家族 13 类 `ViewNode`/受控表单/RCDATA/RAWTEXT/`<table>`/`RxList`/`ReusableHost`/`lazy` 与同步重入自销毁的真实 Chromium Hydration 端到端闭环，达成后标 `M-02` 为 `待审`）。
- **本轮用量**：无。
- **下一步**：等待工作者完成 `M-02.2` 检查点提交与「工作者提案」。

## c6 · 工作者（`M-02.2`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-02.2` 全部实现、RCDATA/RAWTEXT 原位拆分与受控 `<select>` 单源对齐、认领期同步自销毁防护、真实 Headless Chromium 端到端与对抗测试矩阵（`+197` 断言，总计 `457/457`）、3 项负向资格化自查及检查点提交 `8ec4f8de057a65bb1cb376a15d9d7209cafba456`，已将 `M-02` 标为 `待审`，交 `cycle 6` 验收者独立复验。
- **对上一轮预期的核对**：本步自测已覆盖 `cycle 5` 验收者写下的全部 3 条预期（待验收者在干净克隆上独立判定）：`bash scripts/ci.sh` 全 6 道门禁全绿（`suites=3 passed=1780 failed=0`，`core_browser_test` `1322/1322` 只读未改，`ssr_hydration_browser_test` `457/457`）；显式三后端 `./src/dom ./src/core ./src/ssr` 全部 `44/44` 通过且 `.mbti` 逐字节一致、`src/core/` 与 `src/ssr/` 零 `extern "js"`；`git diff --name-only fb8bde7..HEAD` 全 24 个文件严守 `R-09`；3 项负向资格化自查（破坏 `enter_table_tbody`、关闭 RCDATA/RAWTEXT 前缀拆分、关闭受控 `<select>` `<option selected>` 豁免）均立即转红并在还原后恢复全绿。
- **本轮预期与预计投入**：预期 `cycle 6` 验收者在干净克隆独立复验与对抗审查后接受 `M-02.2`、将 `M-02` 标为 `已完成`、退休风险 `R-04`、将 `m02-checks-open` 推进至 `0` 并切入 `M-03.1`；预计验收者投入 `~5–6 min`。
- **偏离说明**：无。
- **证据位置**：检查点提交 `8ec4f8de057a65bb1cb376a15d9d7209cafba456`、`docs/facet-ssr-hydration/evidence/cycle-6/ci.log`、`docs/facet-ssr-hydration/evidence/cycle-6/tri-backend-and-static.log`、`docs/facet-ssr-hydration/evidence/cycle-6/r09-scope.log`、`docs/facet-ssr-hydration/evidence/cycle-6/negative-qualification.log`、`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`（末尾「工作者提案」）。
- **本轮用量**：无。
- **活动墙钟**：~15 min。
- **下一步**：验收者 `cycle 6` 在干净克隆上执行 `M-02` 全量终验。

## c6-dispatch-acceptor · 主 agent（派发第 6 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-02.2` 检查点提交 `8ec4f8d`（9 个文件，基线起全量 24 个文件严守 `R-09`）与验收记录「工作者提案」齐全，`M-02` 已标为 `待审`；派发第 6 圈验收者（模型 Gemini 4 Neon / High）在干净克隆上执行 `M-02` 里程碑全量独立复验。
- **本轮用量**：无。
- **下一步**：等待第 6 圈验收者返回 `M-02` 验收结论。


## c6 · 验收者（`M-02.2` / `M-02` 独立复验）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`不接受`（在检查点 `8ec4f8de057a65bb1cb376a15d9d7209cafba456` 的干净克隆 `/tmp/facet-ssr-accept-6` 独立复验全部既定门禁退出码 `0`，`m02-checks-open` 实测由 `3` 推进至 `2`；但独立对抗审查在真实 Headless Chromium 中捕获 3 项可稳定复现的阻塞实现缺陷 `DEF-04`（`状态模型缺维度` · `src/core`）、`DEF-05`（`手工注册表遗漏` · `src/core`）与 `DEF-06`（`跨边界丢字段` · `src/ssr`），共计 14 项失败断言；`M-02` 已由 `待审` 恢复为 `开放`，`R-04` 保持 `开放`，`cycle` 推进至 `6/8`，`next-step` 保持 `M-02.2`）。
- **对上一轮预期的核对**（核对 `cycle 5` 验收者写下的 3 条预期）：
  1. 干净克隆运行 `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`suites=3`、`failed=0`，`core_browser_test` 保持 `1322/1322` 只读未改，`ssr_hydration_browser_test` 通过数显著高于 `260` 且覆盖 `M-02` 全部 5 类场景）：**命中**（实测 `suites=3 passed=1780 failed=0`，其中 `browser_smoke` `1/1`、`core_browser_test` `1322/1322` 只读未改、`ssr_hydration_browser_test` `457/457`）。
  2. 显式三后端 `./src/dom ./src/core ./src/ssr` `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致、`src/core/` 与 `src/ssr/` 零 `extern "js"`、JS 检查 `./src/hydration` 与浏览器套件全绿、`git diff --name-only fb8bde7..HEAD` 严守 `R-09`：**命中**（三后端均 `44/44` 通过，`diff -u` `.mbti` 零差异，`rg` 零 `extern "js"`，JS 检查与 `src/hydration` 单测 `1/1` 全绿，`R-09` 全 24 个文件均在允许目录集合内）。
  3. 干净克隆独立代码审查与真实 Chromium 对抗验证无阻塞缺陷，`M-02` 可标为 `已完成`、`R-04` 退休、`m02-checks-open` 降至 `0` 并切入 `M-03`（`M-03.1`）：**未命中**（额外注入 14 组未列出真实 Chromium 对抗用例中，`ADV-4`/`5`/`6`/`7`/`8`/`9`/`10a`/`10b`/`11`/`12` 全通过，确认检查项 #2/#4/#5 闭合；但 `ADV-1a/1b/1c/1d` 复现 `DEF-04` 嵌套/宿主槽位 `RxList` 同名结束注释歧义导致 6 次误报并破坏后续元素身份、`ADV-2` 复现 `DEF-05` 受控 `<select>` 内 `<option>` 的 `StaticStr`/`StaticOptStr` `"selected"` 误报 2 次 `AttrDrift`、`ADV-3`/`3b` 复现 `DEF-06` HTML `<textarea>` 前导 `\n` 被 HTML5 解析器剥离导致预水合丢换行及误报 `TextMismatch`/重建文本节点，共 14 项失败；因此 `M-02` 恢复为 `开放`，`m02-checks-open` 推进至 `2`）。
- **本轮预期与预计投入**：
  - 预期 1：干净克隆运行 `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`suites=3`、`failed=0`，`core_browser_test` 保持 `1322/1322` 只读未改，`ssr_hydration_browser_test` 通过数高于 `457` 且覆盖 `DEF-04`/`DEF-05`/`DEF-06` 回归与正向对照）。
  - 预期 2：显式三后端 `./src/dom ./src/core ./src/ssr` `moon check --deny-warn`/`moon test`/`moon info` 退出码 `0`、`src/ssr/` 单测数高于 `15`、跨三后端 `.mbti` 逐字节一致、`src/core/` 与 `src/ssr/` 零 `extern "js"`、`git diff --name-only fb8bde7..HEAD` 严守 `R-09`。
  - 预期 3：干净克隆独立对抗验证确认 `DEF-04`、`DEF-05`、`DEF-06` 及其同类变体全部通过且无新阻塞缺陷，`M-02` 可标为 `已完成`、`R-04` 退休、`m02-checks-open` 降至 `0` 并切入 `M-03.1`。
  - 预计投入：工作者 `M-02.2` 续做修复 `~5–8 min` + 验收者 `cycle 7` 复验终验 `~4–5 min`。
- **偏离说明**：无（已核对工作者与此前独立评审均无偏离）。
- **证据位置**：`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`（`DEF-04`、`DEF-05`、`DEF-06` 卡片与 `ADV-1a..1d`/`ADV-2`/`ADV-3`/`ADV-3b` 实测失败输出）、`docs/facet-ssr-hydration/facet-ssr-hydration.md`（状态头 `cycle: 6/8`、`progress: m02-checks-open(down): 5, 5, 4, 2, 0 || 5, 3, 2`、`next-step: M-02.2`、`M-02` 恢复为 `开放`）、检查点提交 `8ec4f8de057a65bb1cb376a15d9d7209cafba456`。
- **本轮用量**：无。
- **活动墙钟**：~8 min。
- **下一步**：主 agent 续用同一 `M-02.2` 工作者（第 1/2 次续用），转述 `facet-ssr-hydration-acceptance.md` 的「未闭合缺陷」（`DEF-04`、`DEF-05`、`DEF-06`）与「下一步要达成的结果」。

## c7-resume-worker · 主 agent（续用 `M-02.2` 工作者，第 1/2 次续用）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 6 圈验收结论为 `不接受`（`m02-checks-open(down): 2`，`M-02` 检查项 #2/#4/#5 已核验闭合，但独立对抗审查检出 3 项阻塞缺陷：`DEF-04` 嵌套/宿主槽位 `RxList` 空容器首注释歧义、`DEF-05` 受控 `<select>` 内 `<option>` `StaticStr`/`StaticOptStr` `"selected"` 误报 `AttrDrift`、`DEF-06` HTML `<textarea>` 前导 `\n` 跨 HTML5 解析边界丢失，`M-02` 恢复为 `开放`）；按「派发一步」续用同一 `M-02.2` 工作者（第 1/2 次续用），转述验收记录中的「未闭合缺陷」与「下一步要达成的结果」。
- **本轮用量**：无。
- **下一步**：等待工作者提交闭合 `DEF-04`/`DEF-05`/`DEF-06` 的检查点、重新标 `M-02` 为 `待审` 并更新「工作者提案」。

## c7 · 工作者（`M-02.2` 续做修复 `DEF-04`/`DEF-05`/`DEF-06`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：按先红后绿纪律一次性闭合 `DEF-04`（非单元素 `RxList` 行 LL(1) 前缀标记 `<!--facet:r-->` 及其深度平衡清理，保单元素行零注释 `CompactElementHost`）、`DEF-05`（受控 `<select>` `<option>` 全静态 `selected` 变体单点豁免）与 `DEF-06`（HTML5 `<textarea>` 前导 `\n` 三路径保真），提交检查点 `e52bb197f4a28c30b7a3a8bfd359ab71aa0000a1` 并将 `M-02` 重新标为 `待审`，交 `cycle 7` 验收者独立复验。
- **对上一轮预期的核对**：修复前在 `8ec4f8d` 稳定复现 19 项红灯失败（证据：`evidence/cycle-7/def04-05-06-repro-red.log`）；修复后自测覆盖 `cycle 6` 验收者全部 3 条预期（待验收者在干净克隆独立判定）：`bash scripts/ci.sh` 全 6 道门禁通过（`suites=3 passed=1825 failed=0`，`core_browser_test` `1322/1322` 只读未改，`ssr_hydration_browser_test` `502/502`）；显式三后端 `./src/dom ./src/core ./src/ssr` 均 `45/45` 通过（`src/ssr/` `16/16`）、跨三后端 `.mbti` 逐字节一致、`src/core/` 与 `src/ssr/` 零 `extern "js"`；`git diff --name-only fb8bde7..HEAD` 全 24 个文件严守 `R-09`。
- **本轮预期与预计投入**：预期 `cycle 7` 验收者在干净克隆复验与对抗审查后闭合 `DEF-04`/`DEF-05`/`DEF-06`、将 `M-02` 标为 `已完成`、退休风险 `R-04`、将 `m02-checks-open` 降至 `0` 并切入 `M-03.1`；预计验收者投入 `~4–5 min`。
- **偏离说明**：无。
- **证据位置**：检查点提交 `e52bb197f4a28c30b7a3a8bfd359ab71aa0000a1`、`docs/facet-ssr-hydration/evidence/cycle-7/def04-05-06-repro-red.log`、`docs/facet-ssr-hydration/evidence/cycle-7/tri-backend-and-static.log`、`docs/facet-ssr-hydration/evidence/cycle-7/ci.log`、`docs/facet-ssr-hydration/evidence/cycle-7/r09-scope.log`、`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`（末尾「工作者提案」）。
- **本轮用量**：无。
- **活动墙钟**：~6 min。
- **下一步**：验收者 `cycle 7` 在干净克隆上复验 `DEF-04`/`DEF-05`/`DEF-06` 闭合并执行 `M-02` 全量终验。

## c7-dispatch-acceptor · 主 agent（派发第 7 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-02.2` 续做检查点提交 `e52bb19`（9 个文件，基线起全量 24 个文件严守 `R-09`）与验收记录「工作者提案」齐全，`M-02` 已重新标为 `待审`；派发第 7 圈验收者（模型 Gemini 4 Neon / High）在干净克隆上独立复验 `DEF-04`/`DEF-05`/`DEF-06` 闭合与 `M-02` 全量门禁。
- **本轮用量**：无。
- **下一步**：等待第 7 圈验收者返回 `M-02` 验收结论。


## c7 · 验收者（`M-02.2` / `M-02` 独立终验）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（在检查点 `e52bb197f4a28c30b7a3a8bfd359ab71aa0000a1` 的干净克隆 `/tmp/facet-ssr-accept-7` 完成 `M-02` 全量门禁、先红后绿回归核查与额外 33 项衍生真实 Chromium 对抗验证，全部通过且无新阻塞缺陷；`DEF-04`、`DEF-05`、`DEF-06` 闭合，`M-02` 标为 `已完成`（`milestones: 2/3`），风险 `R-04` 标为 `已退休`（`risks: 4/5`），`m02-checks-open` 实测归 `0`，切换当前里程碑至 `M-03` 并换量 `m03-checks-open(down): 4`，`cycle` 推进至 `7/8`，`next-step` 设为 `M-03.1`）。
- **对上一轮预期的核对**（核对 `cycle 6` 验收者写下的 3 条预期）：
  1. 干净克隆运行 `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`suites=3`、`failed=0`，`core_browser_test` 保持 `1322/1322` 只读未改，`ssr_hydration_browser_test` 通过数高于 `457` 且覆盖 `DEF-04`/`DEF-05`/`DEF-06` 回归与正向对照）：**命中**（实测 `suites=3 passed=1825 failed=0`，其中 `browser_smoke` `1/1`、`core_browser_test` `1322/1322` 只读未改、`ssr_hydration_browser_test` `502/502`，含 `+45` 项 `DEF-04`/`DEF-05`/`DEF-06` 回归与正向对照；先红复现日志 `evidence/cycle-7/def04-05-06-repro-red.log` 确认旧提交 `8ec4f8d` 稳定红灯 `failed=19`）。
  2. 显式三后端 `./src/dom ./src/core ./src/ssr` `moon check --deny-warn`/`moon test`/`moon info` 退出码 `0`、`src/ssr/` 单测数高于 `15`、跨三后端 `.mbti` 逐字节一致、`src/core/` 与 `src/ssr/` 零 `extern "js"`、`git diff --name-only fb8bde7..HEAD` 严守 `R-09`：**命中**（实测三后端均 `45/45` 通过，其中 `src/ssr/` `16/16`；`diff -u` `.mbti` 零差异且 `git diff --exit-code` 零漂移；`rg` `0` 处 `extern "js"` 声明；JS 检查 `./src/hydration ./src/core_browser_test ./src/ssr_hydration_browser_test` 与 `src/hydration` 单测 `1/1` 全绿；`R-09` 全 24 个文件均在允许目录集合内）。
  3. 干净克隆独立对抗验证确认 `DEF-04`、`DEF-05`、`DEF-06` 及其同类变体全部通过且无新阻塞缺陷，`M-02` 可标为 `已完成`、`R-04` 退休、`m02-checks-open` 降至 `0` 并切入 `M-03.1`：**命中**（在干净克隆额外注入未列出真实 Chromium 对抗用例 `C7-1a..1d`、`C7-2a..2b`、`C7-3a` 覆盖根级 `RxList` 混合空容器/空文本/布尔/`Empty`/`Element`/`Fragment`、`<table>` 隐式 `<tbody>` 下 `RxList` 非单元素行、`ReusableHost`+`Portal` 嵌套空容器 `RxList`、混合多余行（`CompactElementHost` + 3 层嵌套非单元素行）清理且保尾随兄弟身份、大写 `<SELECT>`+`attr("value")`+`<OPTGROUP>`+多选 `rx_select_values`+受控 `<option>` 非 `selected` 属性漂移正向对照、以及大写 `<TEXTAREA>`/多文本拆分首项 `"\n"`/`<textarea>` 内 `RxList` 首非空行 `"\n"`，全部 `33/33` 通过、`0` 残留 `<!--facet:*-->`、`CompactElementHost` 零行注释且 `is_clean() == true`；另记 1 条非阻塞边缘观察：`<textarea value="\r\nhello">` 因 HTML5 文本流先规范化 CRLF 再剥离前导 LF 致预水合为 `"hello"`，但 `hydrate_root` 0 漂移且激活后值为 `"\nhello"`）。
- **换量说明**：`M-02` 全部 5 项进度检查与量外完成条件闭合（`m02-checks-open` 归 `0`），按设计切换至 `M-03` 并以 `progress redefine "m03-checks-open(down)" 4` 切入 `M-03` 进度量（4 项漂移矩阵与终验检查项均尚未闭合，实测初值 `4`）。`M-02` 实际耗时 3 圈（`cycle 5`–`7`，与预计 3 圈一致），总进展按 `C = 8` 健康推进。
- **本轮预期与预计投入**：
  - 预期 1：干净克隆运行 `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`suites=3`、`failed=0`，`core_browser_test` 保持 `1322/1322` 只读未改，`ssr_hydration_browser_test` 通过数显著高于 `502` 且覆盖全部 8 类 `HydrationMismatchKind` 与 `<style data-facet-ssr>` 保留断言）。
  - 预期 2：显式三后端 `./src/dom ./src/core ./src/ssr` `moon check --deny-warn`/`moon test`/`moon info` 退出码 `0`、跨三后端 `.mbti` 逐字节一致、`src/core/` 与 `src/ssr/` 零 `extern "js"`、JS 检查 `./src/hydration` 与浏览器套件全绿、`git diff --name-only fb8bde7..HEAD` 严守 `R-09`。
  - 预期 3：干净克隆独立代码审查与真实 Chromium 对抗漂移验证无阻塞缺陷，`M-03` 可标为 `已完成`、`R-05` 退休、`m03-checks-open` 降至 `0`，全任务终验通过并将状态头置为 `status: 已完成`。
  - 预计投入：工作者 `M-03.1` 首做 `~12–16 min` + 验收者 `cycle 8`（`M-03` 与全任务终验）`~5–6 min`。
- **偏离说明**：无（已核对工作者与此前独立评审均无偏离）。
- **证据位置**：`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`、`docs/facet-ssr-hydration/facet-ssr-hydration.md`（状态头 `cycle: 7/8`、`milestones: 2/3`、`risks: 4/5`、`current-milestone: M-03`、`progress: m03-checks-open(down): 5, 5, 4, 2, 0 || 5, 3, 2, 0 || 4`、`next-step: M-03.1`）、检查点提交 `e52bb197f4a28c30b7a3a8bfd359ab71aa0000a1`。
- **本轮用量**：无。
- **活动墙钟**：~5 min。
- **下一步**：主 agent 派发新工作者执行 `M-03.1`。

## c8-dispatch-worker · 主 agent（派发工作者 `M-03.1`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 7 圈验收结论为 `接受`（`DEF-04`/`DEF-05`/`DEF-06` 闭合、`M-02` 标为 `已完成`、`milestones: 2/3`、`R-04` 退休、`risks: 4/5`、已换量 `m03-checks-open(down): 4`、`next-step: M-03.1`）；已核对状态头与验收记录一致，派发新工作者（模型 Gemini 4 Neon / High）执行 `M-03.1`（完善全 8 类 `HydrationMismatchKind` 诊断、游标处局部自愈与真实 Headless Chromium 漂移及兄弟保真矩阵，达成后标 `M-03` 为 `待审`）。
- **本轮用量**：无。
- **下一步**：等待工作者完成 `M-03.1` 检查点提交与「工作者提案」。


## c8 · 工作者（`M-03.1`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已完成 `M-03.1` 全部实现、8 处 `src/core/` & `src/hydration/` 漂移自愈结构性收敛（`PortalHydrateTarget::Missing` 非致命上报、`FunctionHost` 双向分支漂移与 `<!--fragment start-->` 块级清理、`RxList` 非单元素行漂移与 `reconcile_rx_list_tail` 前瞻防误删兄弟、空/非空文本缺失防吞兄弟、根/Portal `<style data-facet-ssr>` 全路径保护、`apply_element_attrs` `skip_class_attrs` 去误报及 `hydrate_into_root` 公开入口）、真实 Headless Chromium 全 8 类 `HydrationMismatchKind` 与兄弟引用保真测试矩阵（`+167` 断言，总计 `669/669`）及 3 项负向资格化自查，提交检查点 `8ce8ebf10f2faf1c977bb33d4b5359799cf9f7c1`，已将 `M-03` 标为 `待审`，交验收者 `cycle 8` 在干净克隆上执行 `M-03` 与全任务独立终验。
- **对上一轮预期的核对**：自测已覆盖 `cycle 7` 验收者写下的全部 3 条预期（待验收者在干净克隆独立判定）：(1) `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`suites=3 passed=1992 failed=0`，`browser_smoke` `1/1`、`core_browser_test` `1322/1322` 只读未改、`ssr_hydration_browser_test` `669/669` 覆盖全 8 类 `HydrationMismatchKind` 与 `<style data-facet-ssr>` 保留断言）；(2) 显式三后端 `./src/dom ./src/core ./src/ssr` 全部 `45/45` 通过且 `.mbti` 跨三后端逐字节一致、`src/core/` 与 `src/ssr/` 零 `extern "js"`、JS 检查 `./src/hydration ./src/core_browser_test ./src/ssr_hydration_browser_test` 与 `src/hydration` 单测 `1/1` 全绿、`moon fmt --check` 全绿、`git diff --name-only fb8bde7..HEAD` 全 25 文件严守 `R-09`；(3) 3 项负向资格化自查（屏蔽 `on_mismatch`、破坏 `is_ssr_style_element`、跳过 `exit_element` 尾部孤儿清理）均立即转红并在还原后恢复全绿。
- **本轮预期与预计投入**：预期 `cycle 8` 验收者在干净克隆复验与对抗漂移验证通过后将 `M-03` 标为 `已完成`、退休 `R-05`、`m03-checks-open` 降至 `0` 并完成全任务终验（`status: 已完成`）；预计验收者投入 `~5–6 min`。
- **偏离说明**：无。
- **证据位置**：检查点提交 `8ce8ebf10f2faf1c977bb33d4b5359799cf9f7c1`、`docs/facet-ssr-hydration/evidence/cycle-8/ci.log`、`docs/facet-ssr-hydration/evidence/cycle-8/tri-backend.log`、`docs/facet-ssr-hydration/evidence/cycle-8/fmt-check.log`、`docs/facet-ssr-hydration/evidence/cycle-8/static-audit.log`、`docs/facet-ssr-hydration/evidence/cycle-8/js-hydration-check.log`、`docs/facet-ssr-hydration/evidence/cycle-8/r09-diff-committed.log`、`docs/facet-ssr-hydration/evidence/cycle-8/neg1-suppress-mismatch-callback.log`、`docs/facet-ssr-hydration/evidence/cycle-8/neg2-break-ssr-style-preservation.log`、`docs/facet-ssr-hydration/evidence/cycle-8/neg3-skip-exit-element-orphans.log`、`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`（末尾「工作者提案」）。
- **本轮用量**：无。
- **活动墙钟**：~19 min。
- **下一步**：验收者 `cycle 8` 在干净克隆上执行 `M-03` 与全任务最终独立核验。

## c8-dispatch-acceptor · 主 agent（派发第 8 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-03.1` 检查点提交 `8ce8ebf`（9 个文件，基线起全量 25 个文件严守 `R-09`）与验收记录「工作者提案」齐全，`M-03` 已标为 `待审`；派发第 8 圈验收者（模型 Gemini 4 Neon / High）在干净克隆上执行 `M-03` 独立对抗漂移复验与全任务终验。
- **本轮用量**：无。
- **下一步**：等待第 8 圈验收者返回 `M-03` 与全任务终验结论。


## c8 · 验收者（`M-03.1` / `M-03` 独立复验）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`不接受`（在检查点 `8ce8ebf10f2faf1c977bb33d4b5359799cf9f7c1` 的干净克隆 `/tmp/facet-ssr-accept-8` 独立复验全部既定门禁退出码 `0`，`m03-checks-open` 实测由 `4` 推进至 `2`；但独立对抗审查在真实 Headless Chromium 中捕获 2 项稳定可复现的阻塞实现缺陷 `DEF-07`（`状态模型缺维度` · `跨模块`，11 项失败）与 `DEF-08`（`状态模型缺维度` · `src/hydration`，1 项失败），共计 12 项未失配兄弟节点身份破坏；`M-03` 已由 `待审` 恢复为 `开放`，`R-05` 保持 `开放`，`cycle` 推进至 `8/8`，`next-step` 保持 `M-03.1`）。
- **对上一轮预期的核对**（核对 `cycle 7` 验收者写下的 3 条预期）：
  1. 干净克隆运行 `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`suites=3`、`failed=0`，`core_browser_test` 保持 `1322/1322` 只读未改，`ssr_hydration_browser_test` 通过数显著高于 `502` 且覆盖全部 8 类 `HydrationMismatchKind` 与 `<style data-facet-ssr>` 保留断言）：**命中**（实测 `suites=3 passed=1992 failed=0`，其中 `browser_smoke` `1/1`、`core_browser_test` `1322/1322` 只读未改、`ssr_hydration_browser_test` `669/669`，`src/ssr/` `native`/`wasm-gc` `16/16`，3 项负向资格化日志 `evidence/cycle-8/neg1..neg3` 核实有效）。
  2. 显式三后端 `./src/dom ./src/core ./src/ssr` `moon check --deny-warn`/`moon test`/`moon info` 退出码 `0`、跨三后端 `.mbti` 逐字节一致、`src/core/` 与 `src/ssr/` 零 `extern "js"`、JS 检查 `./src/hydration` 与浏览器套件全绿、`git diff --name-only fb8bde7..HEAD` 严守 `R-09`：**命中**（实测三后端均 `45/45` 通过，`diff -u` `.mbti` 零差异且 `git diff --exit-code` 零漂移，`rg` 零 `extern "js"` 声明与零非注释 AOP 符号，JS 检查与 `src/hydration` 单测 `1/1` 全绿，`R-09` 全 25 文件均在允许目录内）。
  3. 干净克隆独立代码审查与真实 Chromium 对抗漂移验证无阻塞缺陷，`M-03` 可标为 `已完成`、`R-05` 退休、`m03-checks-open` 降至 `0`，全任务终验通过并将状态头置为 `status: 已完成`：**未命中**（额外注入 16 组真实 Headless Chromium 对抗探针中，`ADV-5a`/`ADV-5b`/`PX4`/`PX5`/`PX6` 全通过，确认检查项 #1 与 #2 闭合、`m03-checks-open` 推进至 `2`；但 `ADV-1a`/`1b`/`1c(el)`/`1c(host-frag)`/`1d(comp)`/`1d(arr)`/`ADV-2`/`ADV-4`/`PX1`/`PX2`/`PX3` 复现 `DEF-07` 11 项失败、`ADV-3` 复现 `DEF-08` 1 项失败，全部破坏紧随未失配兄弟元素或连续 `Dynamic`/后续行的 DOM 引用同一性，故 `M-03` 恢复为 `开放`）。
- **本轮预期与预计投入**：
  - 预期 1：干净克隆运行 `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`suites=3`、`failed=0`，`core_browser_test` 保持 `1322/1322` 只读未改，`ssr_hydration_browser_test` 通过数高于 `669` 且覆盖 `DEF-07`/`DEF-08` 全部先红后绿回归断言）。
  - 预期 2：干净克隆运行显式三后端 `./src/dom ./src/core ./src/ssr` `moon check --deny-warn`/`moon test`/`moon info` 退出码 `0`、跨三后端 `.mbti` 逐字节一致、`src/core/` 与 `src/ssr/` 零 `extern "js"`、JS 检查 `./src/hydration` 与浏览器套件全绿、`git diff --name-only fb8bde7..HEAD` 严守 `R-09`。
  - 预期 3：干净克隆独立代码审查与真实 Headless Chromium 对抗验证确认 `DEF-07`/`DEF-08` 及其全部未列出衍生变体均 100% 保持未失配兄弟 DOM 身份、零残留 `<!--facet:*-->` 且双层诊断归零，无新阻塞缺陷，`M-03` 标为 `已完成`、`R-05` 退休、`m03-checks-open` 降至 `0`，全任务终验通过并将状态头置为 `status: 已完成`。
  - 预计投入：工作者 `M-03.1` 续做修复 `~6–10 min` + 验收者 `cycle 9`（`M-03` 与全任务终验）`~5–6 min`。
- **偏离说明**：无（已核对工作者与此前独立评审均无偏离）。
- **证据位置**：`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`（`DEF-07`、`DEF-08` 卡片与 12 项真实 Chromium 失败证据）、`docs/facet-ssr-hydration/facet-ssr-hydration.md`（状态头 `cycle: 8/8`、`progress: m03-checks-open(down): 5, 5, 4, 2, 0 || 5, 3, 2, 0 || 4, 2`、`next-step: M-03.1`、`M-03` 恢复为 `开放`）、检查点提交 `8ce8ebf10f2faf1c977bb33d4b5359799cf9f7c1`。
- **本轮用量**：无。
- **活动墙钟**：~10 min。
- **下一步**：主 agent 续用同一 `M-03.1` 工作者（第 1/2 次续用），转述 `facet-ssr-hydration-acceptance.md` 的「未闭合缺陷」（`DEF-07`、`DEF-08`）与「下一步要达成的结果」。

## c9-resume-worker · 主 agent（续用 `M-03.1` 工作者，第 1/2 次续用）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 8 圈验收结论为 `不接受`（`m03-checks-open(down): 2`，`M-03` 检查项 #1 与 #2 已闭合，但独立对抗审查检出 2 项阻塞缺陷：`DEF-07` `FunctionHost` 结构↔文本/异构结构/文本→多节点结构漂移破坏匹配兄弟身份、`DEF-08` `RxList` 非单元素行漂移为带静态 `id` `CompactElementHost` 行跨越 `<!--facet:r-->` 拆行破坏下一行身份，`M-03` 恢复为 `开放`）；按「派发一步」续用同一 `M-03.1` 工作者（第 1/2 次续用），转述验收记录中的「未闭合缺陷」与「下一步要达成的结果」。
- **本轮用量**：无。
- **下一步**：等待工作者提交闭合 `DEF-07`/`DEF-08` 的检查点、重新标 `M-03` 为 `待审` 并更新「工作者提案」。


## c9 · 工作者（`M-03.1` 续做修复 `DEF-07` & `DEF-08`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：按先红后绿纪律一次性结构性闭合 `DEF-07`（SSR `Dynamic` 结构分支引入 LL(1) 平衡开括号 `<!--facet:d-->` 配对 `<!--computed node-->`，在 `src/hydration/` 引入 `CursorFrame.function_bounds` 精确边界清扫与平衡深度跳过，彻底删除 `view_expects_non_text_start` 漏项白名单）与 `DEF-08`（引入 `is_structural_unit_start_comment` 阻断 `claim_element` 与 `find_later_exact_id_sibling` 穿透 `<!--facet:r-->`/`<!--facet:d-->`/`<!--fragment start-->`），同步将 `facet:d` 纳入 `has_residual_facet_marker_comments`，提交检查点 `c5569d967d838f01a06ed7642f2227616a5ea2b9` 并将 `M-03` 重新标为 `待审`，交 `cycle 9` 验收者独立复验。
- **对上一轮预期的核对**：修复前在提交 `8ce8ebf` 上稳定复现 `DEF-07` 与 `DEF-08` 共 14 项红灯失败（证据：`evidence/cycle-9/def07-def08-repro-red.log`）；修复后自测已覆盖 `cycle 8` 验收者全部 3 条预期（待验收者在干净克隆独立判定）：(1) `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`suites=3 passed=2018 failed=0`，`browser_smoke` `1/1`、`core_browser_test` `1322/1322` 只读未改、`ssr_hydration_browser_test` `695/695` 覆盖 `DEF-07`/`DEF-08` 全部先红后绿回归与正向对照）；(2) 显式三后端 `./src/dom ./src/core ./src/ssr` 均 `46/46` 通过（`src/ssr/` `17/17`）、跨三后端 `.mbti` 逐字节一致、`src/core/` 与 `src/ssr/` 零 `extern "js"`、`moon fmt --check` 与 JS 检查全绿、`git diff --name-only fb8bde7..HEAD` 全 25 文件严守 `R-09`。
- **本轮预期与预计投入**：预期 `cycle 9` 验收者在干净克隆复验与对抗验证后闭合 `DEF-07`/`DEF-08`、将 `M-03` 标为 `已完成`、退休 `R-05`、`m03-checks-open` 降至 `0` 并完成全任务终验（`status: 已完成`）；预计验收者投入 `~5–6 min`。
- **偏离说明**：无。
- **证据位置**：检查点提交 `c5569d967d838f01a06ed7642f2227616a5ea2b9`、`docs/facet-ssr-hydration/evidence/cycle-9/def07-def08-repro-red.log`、`docs/facet-ssr-hydration/evidence/cycle-9/ci.log`、`docs/facet-ssr-hydration/evidence/cycle-9/tri-backend.log`、`docs/facet-ssr-hydration/evidence/cycle-9/fmt-check.log`、`docs/facet-ssr-hydration/evidence/cycle-9/static-audit.log`、`docs/facet-ssr-hydration/evidence/cycle-9/js-hydration-check.log`、`docs/facet-ssr-hydration/evidence/cycle-9/r09-diff-committed.log`、`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`（末尾「工作者提案」）。
- **本轮用量**：无。
- **活动墙钟**：~9 min。
- **下一步**：验收者 `cycle 9` 在干净克隆上复验 `DEF-07`/`DEF-08` 闭合与全任务终验。

## c9-dispatch-acceptor · 主 agent（派发第 9 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-03.1` 续做检查点提交 `c5569d9`（9 个文件，基线起全量 25 个文件严守 `R-09`）与验收记录「工作者提案」齐全，`M-03` 已重新标为 `待审`；派发第 9 圈验收者（模型 Gemini 4 Neon / High）在干净克隆上执行 `DEF-07`/`DEF-08` 闭合复验及全任务最终独立验收。
- **本轮用量**：无。
- **下一步**：等待第 9 圈验收者返回最终验收结论。


## c9 · 验收者（`M-03.1` / `M-03` 独立复验）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`提请复评`（在检查点 `c5569d967d838f01a06ed7642f2227616a5ea2b9` 的干净克隆 `/tmp/facet-ssr-accept-9` 独立复验全部既定门禁退出码 `0`，确认 `DEF-07` 与 `DEF-08` 及全部 `Dynamic`/前瞻穿透衍生对抗探针 `C9-2..C9-8`/`C9-11` 全部闭合；但对抗普查检出与 `DEF-08` 同「机制·模块」（`状态模型缺维度` · `src/hydration`）二次复现的阻塞实现缺陷 `DEF-09`——共 11 项真实 Chromium 兄弟 DOM 身份破坏，涵盖已有平衡括号 `<!--facet:r-->..<!--rx list item-->` 的 `RxList` 非单元素行跨结构漂移 `C9-1a..1d`（5 项）与无开括号宿主槽位 `StaticArray`/`Component`/`Reusable` 嵌套子树漂移 `C9-9/10/12/13/14/15`（6 项）。因 `m03-checks-open` 连续两圈停滞于 `2`、`cycle` 推进至 `9/8` 超出原估算 `C = 8`、连续两圈预期终验未兑现，且 `DEF-09` 结构性闭合与既有 `CommentAnchorMissing` 契约的权衡直接触及冻结决定 `D-03`/`D-06`，将 `M-03` 恢复为 `开放`、`R-05` 保持 `开放` 并提请运行期独立评审裁定）。
- **对上一轮预期的核对**（核对 `cycle 8` 验收者写下的 3 条预期）：
  1. 干净克隆运行 `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`suites=3`、`failed=0`，`core_browser_test` 保持 `1322/1322` 只读未改，`ssr_hydration_browser_test` 通过数高于 `669` 且覆盖 `DEF-07`/`DEF-08` 全部先红后绿回归断言）：**命中**（实测 `suites=3 passed=2018 failed=0`，其中 `browser_smoke` `1/1`、`core_browser_test` `1322/1322` 只读未改、`ssr_hydration_browser_test` `695/695`；核查 `evidence/cycle-9/def07-def08-repro-red.log` 确认修复前在 `8ce8ebf` 稳定复现 14 项红灯）。
  2. 干净克隆运行显式三后端 `./src/dom ./src/core ./src/ssr` `moon check --deny-warn`/`moon test`/`moon info` 退出码 `0`、跨三后端 `.mbti` 逐字节一致、`src/core/` 与 `src/ssr/` 零 `extern "js"`、JS 检查 `./src/hydration` 与浏览器套件全绿、`git diff --name-only fb8bde7..HEAD` 严守 `R-09`：**命中**（实测三后端均 `46/46` 通过，`src/ssr/` `17/17`；`diff -u` `.mbti` 零差异且 `git diff --exit-code` 零漂移；`rg` 零 `extern "js"` 声明与零非注释 AOP 符号；JS 检查与 `src/hydration` 单测 `1/1` 全绿；`R-09` 全 25 文件无越界）。
  3. 干净克隆独立代码审查与真实 Headless Chromium 对抗验证确认 `DEF-07`/`DEF-08` 及其全部未列出衍生变体均 100% 保持未失配兄弟 DOM 身份、零残留 `<!--facet:*-->` 且双层诊断归零，无新阻塞缺陷，`M-03` 标为 `已完成`、`R-05` 退休、`m03-checks-open` 降至 `0` 并置 `status: 已完成`：**部分未命中**（`DEF-07`/`DEF-08` 及 `C9-2a/2b`/`C9-3`/`C9-4`/`C9-5`/`C9-6a/6b`/`C9-7`/`C9-8`/`C9-11` 全通过并闭合；但对抗普查在真实 Chromium 中检出 `DEF-09` 共 11 项失败：`C9-1a..1d` `RxList` 非单元素行跨结构漂移 5 项失败、`C9-9/10/12/13/14/15` `StaticArray`/`Component`/`Reusable` 宿主位嵌套子树漂移 6 项失败，故 `M-03` 恢复为 `开放`，`m03-checks-open` 维持 `2`）。
- **本轮预期与预计投入**：
  - 预期 1：独立评审在运行期复评中校准 `C`、明确裁定 `DEF-09`（`RxList` `facet:r..rx list item` 平衡边界栈及无开括号宿主槽位 `StaticArray`/`Component`/`Reusable` 的 `D-03`/`D-06` 有界结构口径），并同步处理 `facet:r`/`facet:d` 与 `D-03` 正文对齐，给出可直接执行并一次收口的 `M-03.1` 最终步。
  - 预计投入：运行期独立评审 `~4–6 min`。
- **偏离说明**：无（已核对工作者与此前独立评审均未在运行记录中声明偏离；另记录可核对事实：工作者在 `c7` 引入 `<!--facet:r-->`、在 `c9` 引入 `<!--facet:d-->` 作为内部 SSR 平衡开括号，均在匹配与自愈路径 `0` 残留，已一并提交运行期独立评审统一审视并同步 `D-03` 正文）。
- **证据位置**：`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`（`DEF-09` 卡片、全 6 类宿主锚点同类普查与 11 项真实 Chromium 失败输出）、`docs/facet-ssr-hydration/facet-ssr-hydration.md`（状态头 `cycle: 9/8`、`progress: m03-checks-open(down): 5, 5, 4, 2, 0 || 5, 3, 2, 0 || 4, 2, 2`、`next-step: 复评：...`、`M-03` 恢复为 `开放`）、检查点提交 `c5569d967d838f01a06ed7642f2227616a5ea2b9`。
- **本轮用量**：无。
- **活动墙钟**：~8 min。
- **下一步**：主 agent 派发独立评审（进入方式：运行期复评）。

## c10-dispatch-reviewer · 主 agent（派发运行期独立复评）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 9 圈验收结论为 `提请复评`（`DEF-07`/`DEF-08` 已验证闭合，但检出同「机制·模块」二次复现阻塞缺陷 `DEF-09`：`状态模型缺维度 · src/hydration` 触及冻结决定 `D-03`/`D-06`，`m03-checks-open(down): 4, 2, 2`，`cycle: 9/8`）；按「派发一步」第 5 条派发独立评审（模型 Gemini 4 Neon / High，进入方式：运行期复评）。
- **本轮用量**：无。
- **下一步**：等待独立评审完成运行期复评并写入账本与状态头。


## c10 · 独立评审（运行期复评）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`继续`（先存快照 `evidence/snapshots/review-c9`，正式修订 `D-03`、`D-06`、`M-03` 与第 7 节估算：将全框架封闭的 5 类非根宿主位闭合锚点统一收口为 `src/core/` 单一事实源 1:1 平衡 LL(1) 括号表 `facet:d`↔`computed node` / `facet:r`↔`rx list item` / `facet:a`↔`array item` / `facet:u`↔`reusable` / `facet:c`↔`unhandledChild` 及 `src/hydration/` 通用平衡边界栈，正式补记 `c7` `facet:r` 与 `c9` `facet:d` 消除文档漂移，同时保持 `CompactElementHost` 零行注释、RCDATA/RAWTEXT 零注释、`bound == None` 回退 `CommentAnchorMissing` 不吞兄弟与激活后通用 `facet:` 前缀零残留；预计总圈数 `C` 由 `8` 校准为 `11`；`cycle` 推进至 `10/11`，`next-step` 设为 `M-03.1`，`status` 保持 `实现中`）。
- **对上一轮及历次预期的核对**：
  - 上一轮 `c9` 验收者预期（复评校准 `C`、明确裁定 `DEF-09` 的 `D-03`/`D-06` 有界结构口径、对齐 `facet:r`/`facet:d` 正文并给出一次收口的 `M-03.1` 最终步）：**命中**（本轮全部逐项裁定落盘，证据：`facet-ssr-hydration-review.md`、`facet-ssr-hydration.md`、`facet-ssr-hydration-acceptance.md`）。
  - 历次预期区分核对：门禁类预期 `c1..c9` **9/9 命中**；推进/零缺陷终验预期在 `M-01`（4 圈）与 `M-02`（3 圈）均经单源结构收敛闭合，而 `M-03` 在 `c8`–`c9` 连续两圈终验未兑现的原因在于 `c7`/`c9` 仅局部引入 `facet:r`/`facet:d`，未覆盖全部封闭的 6 类宿主位闭合锚点；本次经源码穷举确认全框架无第 7 类宿主位闭合锚点，且 `facet:d` 已在 `c9` 实证 100% 有效，故依据与前两圈有本质区别。
  - 偏差与主 agent 决定审计：`c1..c9` 无主 agent 新增未登记决定；工作者在 `c7`/`c9` 声明外引入的 `facet:r`/`facet:d` 均零残留且服务 `D-03` 目标，本轮已正式纳入 `D-03` 统一规范。
- **本轮预期与预计投入**：
  - 预期 1：干净克隆运行 `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`suites=3`、`failed=0`，`core_browser_test` 保持 `1322/1322` 只读未改，`ssr_hydration_browser_test` 通过数显著高于 `695` 且包含 `DEF-09` 全部 11 项先红后绿回归、通用 `facet:` 前缀零残留校验与既有 `CommentAnchorMissing` 全部用例）。
  - 预期 2：干净克隆运行显式三后端 `./src/dom ./src/core ./src/ssr` `moon check --deny-warn`/`moon test`/`moon info` 退出码 `0`、跨三后端 `.mbti` 逐字节一致、`src/core/` 与 `src/ssr/` 零 `extern "js"`、JS 检查 `./src/hydration` 与浏览器套件及 `moon fmt --check` 全绿、`git diff --name-only fb8bde7..HEAD` 严守 `R-09`。
  - 预期 3：干净克隆独立代码审计与真实 Headless Chromium 对抗验证确认全 5 类非根宿主槽位已收口至 `src/core/` 单一事实源表与 `src/hydration/` 单一通用边界栈、无新阻塞缺陷，`M-03` 标为 `已完成`、`R-05` 退休、`m03-checks-open` 降至 `0`，全任务终验通过并将状态头置为 `status: 已完成`。
  - 预计投入：工作者 `M-03.1` 最终收口步 `~10–14 min` + 验收者 `cycle 11`（`M-03` 与全任务终验）`~5–6 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-ssr-hydration/evidence/snapshots/review-c9/`、`docs/facet-ssr-hydration/facet-ssr-hydration-review.md`（`c10` 复评结论）、`docs/facet-ssr-hydration/facet-ssr-hydration.md`（状态头 `cycle: 10/11`、`next-step: M-03.1` 与修订后的 `D-03`/`D-06`/`M-03`/第 7 节）、`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`（更新后的「下一步要达成的结果」与「门禁」）；独立复跑 `bash scripts/ci.sh` 全绿（`suites=3 passed=2018 failed=0`）。
- **本轮用量**：无。
- **活动墙钟**：~7 min。
- **下一步**：主 agent 按「执行独立评审的结论」→「派发一步」派发新工作者执行 `M-03.1` 最终收口步。

## c11-dispatch-worker · 主 agent（派发工作者 `M-03.1` 最终收口步）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`c10` 运行期独立复评结论为 `继续`（已存快照 `review-c9`，修订 `D-03`/`D-06` 确立全部 5 类非根宿主槽位单一事实源平衡括号表与单一通用平衡边界栈，校准 `C: 8 -> 11`，状态头更新为 `status: 实现中`、`cycle: 10/11`、`next-step: M-03.1`）；已核对状态头与验收记录一致，派发新工作者（模型 Gemini 4 Neon / High）执行 `M-03.1` 最终结构性收口步，闭合 `DEF-09` 全部 11 项失败并将 `M-03` 重新标为 `待审`。
- **本轮用量**：无。
- **下一步**：等待工作者完成 `M-03.1` 收口检查点提交与「工作者提案」。

## c11 · 工作者（`M-03.1` 最终结构性收口 — 统一 5 对平衡宿主槽位与闭合 `DEF-09`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已按 `c10` 修订后的 `D-03`/`D-06` 与先红后绿纪律完成全 5 类非根宿主槽位的单一事实源平衡括号表（`src/core/ssr_hooks.mbt` `ssr_slot_open_marker`/`ssr_slot_close_anchor`）、`HydrateAdapter` 统一 `enter_slot`/`exit_slot`（`SlotEnter`）、`src/ssr/ssr.mbt` 单源 `emit_slot_open` 与 `src/hydration/hydration.mbt` 单一通用 `CursorFrame.slot_bounds` 边界栈重构，将 `has_residual_facet_marker_comments` 改为通用 `has_prefix("facet:")` 机检，一次闭合 `DEF-09` 全部 11 项及衍生变体失败；已提交检查点 `4350a55559901342afcd111417036da5592adca9` 并将 `M-03` 标为 `待审`，交 `cycle 11` 验收者执行干净克隆终验。
- **对上一轮预期的核对**：修复前在 `c5569d9` 上稳定复现 13 项真实 Chromium 红灯（`DEF-09` 全 11 项 + `Element <-> Component` 双向 2 项，证据：`evidence/cycle-11/def09-repro-red.log`）；修复后自测已覆盖 `c10` 独立评审写下的全部 3 条预期（待 `cycle 11` 验收者在干净克隆独立判定）：(1) `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`suites=3 passed=2044 failed=0`，`core_browser_test` `1322/1322` 只读未改，`ssr_hydration_browser_test` `721/721`）；(2) 显式三后端 `./src/dom ./src/core ./src/ssr` 均 `48/48` 通过、跨三后端 `.mbti` 逐字节一致、零 `extern "js"`、`./src/hydration` 与浏览器套件 JS 检查及 `moon fmt --check` 全绿、`R-09` 全 25 文件零越界；(3) 代码静态审计确认零 `function_bounds` 与硬编码 `facet:d/r/a/u/c` 白名单，全 5 类非根宿主槽位均由单一事实源表与通用边界栈驱动。
- **本轮预期与预计投入**：预期 `cycle 11` 验收者在干净克隆独立复验与对抗审查通过后闭合 `DEF-09`、将 `M-03` 标为 `已完成`、退休 `R-05`、`m03-checks-open` 降至 `0` 并将任务状态头置为 `status: 已完成`；预计验收者投入 `~5–6 min`。
- **偏离说明**：无。
- **证据位置**：检查点提交 `4350a55559901342afcd111417036da5592adca9`、`docs/facet-ssr-hydration/evidence/cycle-11/def09-repro-red.log`、`docs/facet-ssr-hydration/evidence/cycle-11/full-gates-green.log`、`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`（末尾「工作者提案」）、`docs/facet-ssr-hydration/facet-ssr-hydration.md`（`M-03` 标为 `待审`）。
- **本轮用量**：无。
- **活动墙钟**：~18 min。
- **下一步**：验收者 `cycle 11` 在提交 `4350a55559901342afcd111417036da5592adca9` 的干净克隆上执行 `M-03` 与全任务独立终验。

## c11-dispatch-acceptor · 主 agent（派发第 11 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-03.1` 最终结构性收口检查点提交 `4350a55`（14 个文件，基线起全量 25 个文件严守 `R-09`）与验收记录「工作者提案」齐全，`M-03` 已标为 `待审`；派发第 11 圈验收者（模型 Gemini 4 Neon / High）在干净克隆上执行 `DEF-09` 闭合复验、单一事实源结构核验及全任务最终独立验收。
- **本轮用量**：无。
- **下一步**：等待第 11 圈验收者返回最终验收结论。

## c11 · 验收者（`M-03.1` / `M-03` 与全任务最终独立核验）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`已完成`（在检查点 `4350a55559901342afcd111417036da5592adca9` 的干净克隆 `/tmp/facet-ssr-accept-11` 完成 `M-03` 与全任务全部 3 份核心目标验收契约、`R-01`..`R-09`、单一事实源结构审计及 12 组 20 项未列出衍生真实 Headless Chromium 对抗探针 `C11-1..C11-12` 独立复验，全部通过且无新阻塞缺陷；`DEF-09` 闭合，`M-03` 标为 `已完成`（`milestones: 3/3`），`R-05` 标为 `已退休`（`risks: 5/5`），`m03-checks-open` 实测归 `0`，`cycle` 推进至 `11/11`，状态头已置为 `status: 已完成`，临时克隆目录已清理）。
- **对上一轮预期的核对**（核对 `c10` 运行期独立评审写下的 3 条预期）：
  1. 干净克隆运行 `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`suites=3`、`failed=0`，`core_browser_test` 保持 `1322/1322` 只读未改，`ssr_hydration_browser_test` 通过数显著高于 `695` 且包含 `DEF-09` 全部 11 项先红后绿回归、通用 `facet:` 前缀零残留校验与既有 `CommentAnchorMissing` 全部用例）：**命中**（实测 `suites=3 passed=2044 failed=0`，其中 `browser_smoke` `1/1`、`core_browser_test` `1322/1322` 只读未改、`ssr_hydration_browser_test` `721/721`；核查 `evidence/cycle-11/def09-repro-red.log` 确认修复前在 `c5569d9` 稳定红灯 `13` 项；核查 `main.mbt:1655` 确认 `has_residual_facet_marker_comments` 已改为通用 `c.data().has_prefix("facet:")`）。
  2. 干净克隆运行显式三后端 `./src/dom ./src/core ./src/ssr` `moon check --deny-warn`/`moon test`/`moon info` 退出码 `0`、跨三后端 `.mbti` 逐字节一致、`src/core/` 与 `src/ssr/` 零 `extern "js"`、JS 检查 `./src/hydration` 与浏览器套件及 `moon fmt --check` 全绿、`git diff --name-only fb8bde7..HEAD` 严守 `R-09`：**命中**（实测三后端均 `48/48` 通过，`src/ssr/` 每后端 `18/18`；三后端 `.mbti` `diff -u` 零差异且 `git diff --exit-code` 零漂移；`rg` 零 `extern "js"` 声明与零非注释 AOP 符号；JS 检查 `./src/hydration ./src/core_browser_test ./src/ssr_hydration_browser_test` 与 `src/hydration` 单测 `1/1` 及 `moon fmt --check` 全绿；`R-09` 全 25 文件全部位于允许目录内）。
  3. 干净克隆独立代码审计与真实 Headless Chromium 对抗验证确认全 5 类非根宿主槽位已收口至 `src/core/` 单一事实源表与 `src/hydration/` 单一通用边界栈、无新阻塞缺陷，`M-03` 标为 `已完成`、`R-05` 退休、`m03-checks-open` 降至 `0`，全任务终验通过并将状态头置为 `status: 已完成`：**命中**（静态审计确认零 `function_bounds`、全 5 对开闭标记唯一收口于 `src/core/ssr_hooks.mbt` 且 `src/ssr/ssr.mbt`/`src/hydration/hydration.mbt` 零硬编码副本；在干净克隆额外注入 12 组 20 项未列出衍生对抗探针 `C11-1..C11-12` 覆盖嵌套 `StaticArray`/`Component`/`Reusable`/`Dynamic`、`Reusable` 活↔毁双向、`enter_slot` `node.next_sibling() == close_anchor` 边界、跨槽位 `Dynamic↔Component`、`<table>` 隐式 `<tbody>` 非单元素行漂移、元素直接 `RxList` 多余 `Fragment([RxList])` 平衡深度清扫与 `Component(RxList)` 增行、外层完好 `Component` 内层删除 `<!--array item-->` 不吞兄弟、根级 `Fragment` 缩容保双 `<style data-facet-ssr>`、无 `id` `CompactElementHost↔Fragment` 双向与 Portal 嵌套 `Component` 漂移，全部 `741/741` 通过、`0` 残留 `facet:` 注释、`is_clean() == true`）。
- **本轮预期与预计投入**：无（任务已达 `status: 已完成` 终态；本圈实际投入：工作者 `M-03.1` 收口 `~18 min` + 验收者 `cycle 11` 终验 `~7 min`，与预计投入接近且一次收口）。
- **偏离说明**：无（已核对工作者与此前独立评审均无偏离）。
- **证据位置**：`docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`、`docs/facet-ssr-hydration/facet-ssr-hydration.md`（状态头 `status: 已完成`、`cycle: 11/11`、`milestones: 3/3`、`risks: 5/5`、`progress: m03-checks-open(down): 5, 5, 4, 2, 0 || 5, 3, 2, 0 || 4, 2, 2, 0`）、检查点提交 `4350a55559901342afcd111417036da5592adca9`、`docs/facet-ssr-hydration/evidence/cycle-11/def09-repro-red.log`。
- **本轮用量**：无。
- **活动墙钟**：~7 min。
- **下一步**：主 agent 读验收结论 `已完成`，按「运行记录」补充终止总结、向用户报告并执行队列接力条款。

## 终态总结（主 agent）

- **终止状态与原因**：`已完成`。全部 3 份核心目标验收契约、全部编号要求 `R-01`..`R-09`、全部 3 个里程碑（`M-01`..`M-03`）与全部 5 项风险（`R-01`..`R-05`）均在第 11 圈基于提交 `4350a55559901342afcd111417036da5592adca9` 的干净克隆上独立复验通过，真实 Headless Chromium `2044/2044`（含额外 20 项未列出对抗探针 `741/741`）与三后端 `./src/dom ./src/core ./src/ssr` `48/48` 全绿，双层存活诊断严格归零。
- **立项轮数、圈数与各里程碑最终状态**：
  - 立项轮数：`design-round: 2/3`（`d0` 闭合 `B-01`、`d1` 闭合 `B-02`、`d2` 通过）；
  - 圈数：`11` 圈（初估 `C = 8`，`c10` 运行期独立复评按实测校准为 `C = 11`；其中 `10` 圈为工作者+验收者闭环、`1` 圈为 `c10` 运行期复评）；
  - 里程碑最终状态：`M-01` `已完成`（`c4`）、`M-02` `已完成`（`c7`）、`M-03` `已完成`（`c11`）；`milestones: 3/3`、`risks: 5/5`。
- **预期核对命中情况**：全流程独立角色共核对 `34` 条可二元判定预期（立项 3 条 + 10 圈验收 × 3 + `c10` 复评 1 条），**命中 `28` 条**（含全部 20 条门禁类预期 100% 命中）、**部分未命中 `3` 条**、**未命中 `3` 条**（未命中与部分未命中均来自独立评审/对抗验证捕获真实设计或实现缺陷并收敛闭合）。
- **评审账本统计**：阻塞问题 `2` 项（`B-01`、`B-02`，均已 `closed`）、注意事项 `3` 项（`N-01`..`N-03`）、驳回 `0` 项、转换为风险 `0` 项；运行期独立复评 `1` 次（`c10`，结论 `继续` 并修订 `D-03`/`D-06` 与 `C = 11`）。
- **再入次数与原因**：`0` 次（`reentries: 0`）。
- **实现缺陷、验证缺口与结构性修改**：
  - 实现缺陷共 `9` 项（`DEF-01`..`DEF-09`，全部已先红后绿闭合，逃逸类别均为 **B 类：用例不足**）；验证缺口 `0` 项；
  - 机制·模块分布与完成的结构性修改：
    1. `异步竞态 · src/core`（`DEF-01`）：在 `mount_function_host_hydrate` 与 `mount_atom_host_hydrate` 增加认领期同步重入延迟/回写守卫；
    2. `多副本漂移 · 跨模块`（`DEF-02`、`DEF-03`，触发结构性单源收敛）：在 `src/core/ssr_hooks.mbt` 收口唯一权威 `ElementChildrenMode`/`ElementBlueprint::children_mode`、`canonical_attr_key`、`ElementBlueprint::is_static_attr_shadowed` 与 `ElementTextMode`/`element_text_mode`，消除 `src/ssr/` 与 `src/hydration/` 全部重复副本；
    3. `手工注册表遗漏 · src/core`（`DEF-05`）：基于单源 `canonical_attr_key` 统一豁免受控 `<select>` 内 `<option>` 的 `StaticStr`/`StaticOptStr`/`StaticBool` `"selected"` 静态校验；
    4. `跨边界丢字段 · src/ssr`（`DEF-06`）：在 `write_textarea_body_ssr` 按 HTML5 §13.3 规范对非 SVG `<textarea>` 前导 `\n` 补发单个 `\n`；
    5. `状态模型缺维度 · src/core / 跨模块 / src/hydration`（`DEF-04`、`DEF-07`、`DEF-08`、`DEF-09`，经 `c10` 复评完成全局结构性收敛）：在 `src/core/ssr_hooks.mbt` 建立全 5 类非根宿主槽位唯一权威双射平衡括号表（`facet:d`/`facet:r`/`facet:a`/`facet:u`/`facet:c`），在 `src/core/hydrate.mbt` 统一为 `SlotEnter` + `enter_slot`/`exit_slot`（`defer` 保护），在 `src/hydration/hydration.mbt` 移除 `function_bounds` 与硬编码白名单收敛为单一通用 `CursorFrame.slot_bounds` 边界栈（`bound_node == None` 回退 `CommentAnchorMissing` 不吞兄弟），并升级 `has_residual_facet_marker_comments` 为通用 `has_prefix("facet:")` 机检。
- **进度量完整序列**：`m01-checks-open(down): 5, 5, 4, 2, 0 || m02-checks-open(down): 5, 3, 2, 0 || m03-checks-open(down): 4, 2, 2, 0`
- **主干既有缺陷及登记**：无新增主干既有缺陷；`c7` 验收记录 1 条 HTML5 规范边缘备忘（`<textarea value="\r\nhello">` 原始 CRLF 经 HTML5 输入流预处理后预水合为 `"hello"`，但 `hydrate_root` `0` 漂移且激活后 `.value === "\nhello"`），无阻塞。
- **对编号要求的全部取舍、理由与证据位置**：`R-01`..`R-09` 核心契约与残余容忍（全项 `0`）零放宽；按 Task 降级分支对静态类型 API 做强类型具名化（`PortalTarget`、`HydrateOptions`、`StyleSheetEntry`，登记于 `D-08`）；`c10` 运行期独立复评经 `evidence/snapshots/review-c9` 正式修订 `D-03`（确立 5 对非根宿主槽位平衡括号）与 `D-06`（明确全 6 类宿主槽位边界栈与无槽位展平兄弟有界契约，详见 `facet-ssr-hydration-review.md`）。
- **各角色用量合计与实测单位成本（供下一任务估算引用）**：
  - Token/费用报告：执行环境不报告，均为「无」；付费验证硬预算已用量：`0 美元`（上限 `0 美元`）；
  - 主 agent（立项 + 再设计 3 轮）：合计 `~8.0 min`，均值 `~2.7 min/轮`；
  - 独立评审（立项 3 轮 + 运行期复评 1 轮）：合计 `~18.0 min`，均值 `~4.5 min/轮`；复评次数与圈数之比 `1/11 = 0.09`；
  - 工作者（10 轮：6 次首做/收口步 + 4 次修复续做）：合计 `~120.0 min`，总均值 `~12.0 min/轮`（首做/收口步均值 `~15.8 min/步`，修复续做均值 `~6.2 min/轮`）；
  - 验收者（10 圈，每圈含干净克隆与对抗性 Headless Chromium/三后端套件）：合计 `~64.0 min`，均值 `~6.4 min/圈`。
- **人工介入次数**：`0`。
- **对协议的改进建议（附证据）**：
  1. 在跨层序列化/解析类任务（如 SSR ↔ Hydration）立项时，将「结构边界是否具备 1:1 平衡括号文法」列为立项期返工检验必查项，避免实现期先为单个 Host 局部补括号再由运行期复评统一推广（证据：`c7` 引入 `facet:r`、`c9` 引入 `facet:d`、`c10` 复评统一至全 5 对宿主槽位，共耗费 3 圈收敛）。
  2. 建议在后续任务 `Q-03`–`Q-06` 估算中继续采用实测双档工作者成本（首做步 `~15 min`、修复续做 `~6 min`、对抗验收 `~6 min/圈`）并为高耦合里程碑默认预留 1–2 圈对抗收敛与 10% 复评预算（证据：`Q-02` 实测 `11` 圈，含 `1` 次高价值 `c10` 复评将 `DEF-09` 一次性结构收口）。
  3. 延续 `Q-01` 建议，在 `Q-06` 中增强 `scripts/ci.sh` 自动遍历 `src/*/moon.pkg` 执行格式化、静态检查与三后端单测，减少各任务手写显式子包检查命令清单的维护负担。
