# facet-core-spine 运行记录

本任务属于队列 `/Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）向用户报告之后，使用 `prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat，prompt 为 `Please execute /Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`，启动参数 `-w /Users/camus/Work/fluxionlab/facet`，只要启动就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

- 生成印记：`generated-by: orchestrated-task | template-sha256: 3fd969da1032 | generated-at: 2026-12-07`
- 执行环境说明：Antigravity；子角色通过原生 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`）与 `send_message` 执行；执行环境不自动报告子 agent token/费用时「本轮用量」记为「无」。

## d0 · 主 agent（首次立项）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成任务文件生成与首次立项设计文档七部分，完成 3 项立项验证实验（退休立项期风险 `R-01`、`R-02`，实测 `bash scripts/ci.sh` 基线单位成本 `662ms`），初始化状态头为 `立项中`，准备派发首次独立评审。
- **对上一轮预期的核对**：无（首轮）。
- **本轮预期与预计投入**：预期独立评审核验设计四条件并给出 `通过`（或明确阻塞项），预计评审墙钟 `2 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/evidence/d0/exp1-moon-targets.log`、`docs/facet-core-spine/evidence/d0/exp2-delta-primitives.log`、`docs/facet-core-spine/evidence/d0/ci-baseline.log`。
- **本轮用量**：无。
- **活动墙钟**：~4 min。
- **下一步**：派发「独立评审」（进入方式：首次立项的评审）。

## d0 · 独立评审（首次立项）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`需要修订`（2 项阻塞问题 `B-01`、`B-02`；3 项注意事项 `N-01`..`N-03`；`design-round` 更新为 `1/3`）。
- **对上一轮预期的核对**：主 agent 预期「评审给出通过（或明确阻塞项），预计墙钟 2 min」——核对：**命中（给出明确阻塞项）**，实际用时略高于 2 min（含 MoonBit 1.0 三后端编译实测、`@delta` 源码核验与 `bash scripts/ci.sh` 复跑，证据见 `docs/facet-core-spine/facet-core-spine-review.md`）。
- **本轮预期与预计投入**：预期主 agent 在 `d1` 修订中：(1) 将 `D-01` 修正为显式文件名 `targets` 与三后端零分叉类型声明并重跑可复核的 Exp 1（含 `js`/`native`/`wasm-gc` `check`、`test`、`moon info` 与耗时）；(2) 将 `D-07`（及同类 `expose`/`Ref[T]`）改为纯 MoonBit 三后端类型安全方案并跑通三后端最小验证实验；预计 `d1` 修订+复评墙钟 `4–6 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/facet-core-spine-review.md`（独立实测：MoonBit 1.0 `moon check --deny-warn` 三后端验证 `*_js.mbt` glob 失败、`moon info --target native` 验证接口分叉与统一 `#external pub type` 零分叉；复跑 `bash scripts/ci.sh` 全绿；核对 `/Users/camus/Work/fluxionlab/delta/src/{core,list,patch}/pkg.generated.mbti` 与 `runtime.mbt`）。
- **本轮用量**：无。
- **活动墙钟**：~5 min。
- **下一步**：交回主 agent 按「再设计」处理 `B-01`、`B-02` 后再次提交独立评审。

## d1 · 主 agent（再设计）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：保存快照 `design-d1`，逐项修复并关闭 `B-01`（`D-01` 改为显式文件名 `targets` + 共享 `pub struct { priv raw }` 三后端 `.mbti` 零分叉包装，重跑可复核 Exp 1 v2 实测 `2831ms`）与 `B-02`（`D-05`/`D-07` 改为纯 MoonBit 泛型 `Context[T]` 栈式 `ContextFrame` + 强类型 `expose_to[H]` 惰性闭包，新增并退休 `R-05`，Exp 3 三后端零分叉实测 `1093ms`）；账本 `open` 项归零，重新提请独立评审。
- **对上一轮预期的核对**：独立评审预期「(1) 修正 `D-01` 并重跑可复核 Exp 1；(2) 改写 `D-07` 与同类 `expose`/`Ref[T]` 为纯 MoonBit 三后端类型安全方案并跑通三后端实验」——已按预期完成并附完整可复核日志。
- **本轮预期与预计投入**：预期 `d1` 独立评审确认 `B-01`、`B-02` 均成立且四条件全部满足，推进至 `status: 实现中` 与 `next-step: M-01.1`；预计评审墙钟 `2–3 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/evidence/snapshots/design-d1/`、`docs/facet-core-spine/evidence/d1/exp1-moon-targets-v2.log`、`docs/facet-core-spine/evidence/d1/exp3-context-and-expose.log`。
- **本轮用量**：无。
- **活动墙钟**：~3 min。
- **下一步**：派发「独立评审」（进入方式：首次立项的评审，`d1`）。

## d1 · 独立评审（首次立项）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`通过`（`B-01`、`B-02` 均经 `diff design-d1` 与独立三后端实测确认关闭成立；新增非阻塞注意事项 `N-04`；四项评审条件全部满足；状态头更新为 `status: 实现中`、`next-step: M-01.1`）。
- **对上一轮预期的核对**：主 agent 预期「`d1` 独立评审确认 `B-01`、`B-02` 均成立且四条件全部满足，推进至 `status: 实现中` 与 `next-step: M-01.1`；预计评审墙钟 `2–3 min`」——核对：**命中**（四条件全部成立，已推进至 `实现中` 与 `M-01.1`，实际墙钟约 `3 min`；证据见 `docs/facet-core-spine/facet-core-spine-review.md`）。
- **本轮预期与预计投入**：预期第 1 圈（`M-01.1`）：(1) `src/dom/` 在 `js`/`native`/`wasm-gc` 三后端 `moon check --deny-warn`、`moon test` 零警告全绿且三后端 `moon info` 产出的 `pkg.generated.mbti` 逐字节一致；(2) `bash scripts/ci.sh` 全 6 道门禁退出码 `0`；(3) `m01-checks-open(down)` 从 `5` 降至 `4`。预计投入：工作者 `3–6 min`、验收者 `1.5–3 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/facet-core-spine-review.md`、`docs/facet-core-spine/facet-core-spine-acceptance.md`、`docs/facet-core-spine/evidence/d1/exp1-moon-targets-v2.log`、`docs/facet-core-spine/evidence/d1/exp3-context-and-expose.log`（及独立复现的 MoonBit 1.0 `js`/`native`/`wasm-gc` 三后端编译、单测与 `.mbti` `diff -u` 零差异验证）。
- **本轮用量**：无。
- **活动墙钟**：~3 min。
- **下一步**：交回主 agent 进入「派发一步」，派发工作者执行 `M-01.1`。

## c1-dispatch-worker · 主 agent（派发工作者 `M-01.1`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对状态头（`status: 实现中`, `next-step: M-01.1`）与验收记录一致；派发工作者（模型 Gemini 4 Neon / High）执行 `M-01.1`。
- **本轮用量**：无。
- **下一步**：等待工作者完成 `M-01.1` 检查点提交与「工作者提案」。

## c1 · 工作者（`M-01.1`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-01.1`（`src/dom/` 三后端显式 `targets` 隔离的 DOM 绑定层与单一事实源分类谓词），检查点提交 `8c6fa58`；`M-01` 保持 `开放`，待验收者第 1 圈独立核验。
- **对上一轮预期的核对**：（由第 1 圈验收者独立核对；本步自测已通过三后端 `moon check --deny-warn`/`moon test`/`moon info` 零分叉与 `bash scripts/ci.sh`，并完成 `is_event_name` 放宽负向红灯自查及还原）。
- **本轮预期与预计投入**：预期验收者核验 `8c6fa58` 后接受 `M-01.1` 并将 `next-step` 推进至 `M-01.2`（`m01-checks-open` 5 → 4）。
- **偏离说明**：无（额外在 `./src/dom` 显式运行了 `moon fmt --check ./src/dom`，因实测 MoonBit 1.0 `moon fmt/test ./src` 不自动递归子包，已记入工作者提案供核对）。
- **证据位置**：`docs/facet-core-spine/evidence/cycle-1/dom-tri-backend.log`、`docs/facet-core-spine/evidence/cycle-1/ci-m01-1.log`、`docs/facet-core-spine/facet-core-spine-acceptance.md`（工作者提案段）、提交 `8c6fa58`。
- **本轮用量**：无。
- **活动墙钟**：~10 min。
- **下一步**：交由主 agent 派发第 1 圈验收者核验 `M-01.1`。

## c1-dispatch-acceptor · 主 agent（派发第 1 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-01.1` 工作者检查点提交 `8c6fa58` 与验收记录末尾「工作者提案」齐全；派发第 1 圈验收者（模型 Gemini 4 Neon / High）独立核验。
- **本轮用量**：无。
- **下一步**：等待第 1 圈验收者返回验收结论。

## c1 · 验收者（第 1 圈，核验 `M-01.1`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`不接受`（发现阻塞实现缺陷 `DEF-01`，`M-01` 保持 `开放`，`next-step` 保持 `M-01.1`，进度量 `m01-checks-open(down)` 记录为 `5`，`cycle` 推进为 `1/6`）。
- **对上一轮预期的核对**：
  1. `moon check --deny-warn` 与 `moon test` 在 `js`/`native`/`wasm-gc` 三后端对 `./src/dom` 全部零警告通过，且三后端 `moon info` 产出的 `src/dom/pkg.generated.mbti` 逐字节一致：**命中**（在提交 `8c6fa58` 的干净克隆 `/tmp/facet-accept-1` 复跑，三后端均 `8/8` 通过、零警告、`diff -u` 零差异）。
  2. `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（含 `browser_smoke` 不退化）：**命中**（在 `/tmp/facet-accept-1` 复跑退出码 `0`，`facet` 单测 `1/1`、`browser_smoke` `1/1`；同时实测证实 `scripts/ci.sh` 传入 `./src` 不覆盖未导入子包 `./src/dom`，已登记为范围外验证缺口并在门禁中显式补充 `./src/dom` 全套命令）。
  3. `m01-checks-open(down)` 从 `5` 下降为 `4`：**未命中**（干净克隆真实 Headless Chromium 对抗验证 `src/dom/` FFI 时，25 项中有 2 项失败，暴露 `src/dom/types.mbt` 中 `DomElement::set_smart_attribute` 在 SVG 元素上绕过 `is_class_attr` 的阻塞缺陷 `DEF-01`；进度量维持 `5`）。
  - 工作者投入核对：工作者实际用时 `~10 min` 高于预计 `3–6 min` 且主要预期 3 未命中。
  - 偏离核对：工作者无协议偏离（额外显式对 `./src/dom` 运行 `moon fmt --check` 与三后端检查符合目的）。
- **本轮预期与预计投入**：预期第 2 圈续用同一工作者修复 `DEF-01` 与 `raw_insert_range_before` 自我前插边界并补齐属性路由三后端单测后：(1) 干净克隆真实 Chromium 中 SVG `set_smart_attribute("className", Some/None, true)` 与 `insert_range_before(n1, n2, n1)` 全部通过；(2) `moon fmt --check ./src/dom`、三后端 `check`/`test`/`moon info` 零分叉与 `bash scripts/ci.sh` 全绿；(3) `m01-checks-open(down)` 从 `5` 降至 `4` 并推进至 `M-01.2`。预计投入：工作者 `2–4 min`，验收者 `1.5–2.5 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/facet-core-spine-acceptance.md`（`DEF-01` 缺陷卡片、逃逸证明与范围外验证缺口）、`docs/facet-core-spine/facet-core-spine.md`（状态头更新为 `cycle: 1/6`, `progress: 5, 5`, `next-step: M-01.1`）；独立核验基于提交 `8c6fa58` 干净克隆 `/tmp/facet-accept-1` 完成并已清理临时目录。
- **本轮用量**：无。
- **活动墙钟**：~4 min。
- **下一步**：交回主 agent 续用 `M-01.1` 工作者修复 `DEF-01` 并补齐单测，随后派发第 2 圈验收者复验。

## c2-resume-worker · 主 agent（续用 `M-01.1` 工作者，第 1 次续用）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 1 圈验收结论为 `不接受`（阻塞缺陷 `DEF-01`），按「派发一步」续用同一 `M-01.1` 工作者（第 1/2 次续用）并转述验收记录中的「未闭合缺陷」与「下一步要达成的结果」。
- **本轮用量**：无。
- **下一步**：等待工作者提交修复检查点与更新「工作者提案」。

## c2 · 工作者（`M-01.1` 续做，闭合 `DEF-01`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：先在 `8c6fa58` 复现红灯（Chromium `5` 项失败），再通过单一事实源 `resolve_smart_attr_action` 闭合 `DEF-01`、加固 `raw_insert_range_before` 自我前插与原位前插空操作边界、补齐三后端属性路由单测（`9/9`），提交检查点 `7d8cdaa`；`M-01` 保持 `开放`，待第 2 圈验收者复验。
- **对上一轮预期的核对**：（由第 2 圈验收者独立核对；本轮已在 `7d8cdaa` 干净隔离 worktree 实测 Chromium `21/21` 全绿、三后端 `check`/`test`/`moon info` 零分叉及 `bash scripts/ci.sh` 全绿）。
- **本轮预期与预计投入**：预期第 2 圈验收者独立复验 `7d8cdaa` 后接受 `M-01.1`，将 `m01-checks-open(down)` 从 `5` 降至 `4` 并推进 `next-step` 至 `M-01.2`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/evidence/cycle-2/repro-before-fix.log`、`docs/facet-core-spine/evidence/cycle-2/dom-tri-backend.log`、`docs/facet-core-spine/evidence/cycle-2/chromium-dom-ffi.log`、`docs/facet-core-spine/evidence/cycle-2/ci-m01-1.log`、`docs/facet-core-spine/facet-core-spine-acceptance.md`（工作者提案段）、提交 `7d8cdaa`。
- **本轮用量**：无。
- **活动墙钟**：~3 min。
- **下一步**：交由主 agent 派发第 2 圈验收者复验 `M-01.1`。

## c2-dispatch-acceptor · 主 agent（派发第 2 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-01.1` 续做检查点提交 `7d8cdaa` 与验收记录「工作者提案」齐全；派发第 2 圈验收者（模型 Gemini 4 Neon / High）独立复验。
- **本轮用量**：无。
- **下一步**：等待第 2 圈验收者返回验收结论。

## c2 · 验收者（第 2 圈，复验 `M-01.1`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`DEF-01` 已闭合，无新增阻塞缺陷；`m01-checks-open(down)` 从 `5` 降至 `4`，`cycle` 推进为 `2/6`，`M-01` 保持 `开放`，`next-step` 推进至 `M-01.2`）。
- **对上一轮预期的核对**：
  1. 在提交 `7d8cdaa` 干净克隆 `/tmp/facet-accept-2` 执行真实 Headless Chromium `src/dom/` FFI 对抗测试（SVG `className`/`class` `Some`/`None`、HTML `className`/`class`、`insert_range_before` 自我前插与原位前插等）：**命中**（独立编写 34 项 Chromium FFI 断言 `dom_accept_browser_test`，`34/34` 全绿、`0` 失败，已清理临时目录）。
  2. `moon fmt --check ./src/dom`、三后端 `moon check --deny-warn ./src/dom` / `moon test ./src/dom` / `moon info` `.mbti` 逐字节一致性检查，以及 `bash scripts/ci.sh` 全部退出码 `0`：**命中**（在 `/tmp/facet-accept-2` 独立复跑全部退出码 `0`，三后端单测均 `9/9` 通过，三后端 `.mbti` `diff -u` 零差异，`bash scripts/ci.sh` 6 道门禁全绿、`browser_smoke` `1/1` 通过；`R-09` 核查 `git diff --name-only a0331b2..7d8cdaa` 仅含 `src/dom/` 7 个文件）。
  3. `m01-checks-open(down)` 从 `5` 降至 `4` 并推进 `next-step` 至 `M-01.2`：**命中**。
  - 投入与偏离核对：工作者实际墙钟 `~3 min` 符合预计 `2–4 min` 且全部预期命中；无协议偏离。
- **本轮预期与预计投入**：预期第 3 圈（`M-01.2`）：(1) `moon fmt --check`、三后端（`js`/`native`/`wasm-gc`）对 `./src/dom` 与 `./src/core` 的 `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 零分叉检查以及 `./src/core_browser_test` JS 检查全部退出码 `0`；(2) `bash scripts/ci.sh` 全 6 道门禁退出码 `0`，`node scripts/browser-test.mjs` 执行 `browser_smoke` 与 `core_browser_test` 均 `0` 失败（含静态/SVG/Fragment/插槽/Modifier/局部更新父节点 `===`/受控表单/事件单次绑定/双层诊断挂载非零与销毁归零）；(3) `m01-checks-open(down)` 从 `4` 降至 `0` 且 `M-01` 标为 `已完成`，推进至 `M-02` / `M-02.1`。预计投入：工作者 `6–10 min`，验收者 `2.5–4 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/facet-core-spine-acceptance.md`（`DEF-01` 闭合记录与 `M-01.2` 完成条件）、`docs/facet-core-spine/facet-core-spine.md`（状态头更新为 `cycle: 2/6`, `progress: 5, 5, 4`, `next-step: M-01.2`）；独立核验基于提交 `7d8cdaa` 干净克隆 `/tmp/facet-accept-2` 完成并已清理临时目录。
- **本轮用量**：无。
- **活动墙钟**：~2 min。
- **下一步**：交回主 agent 派发新工作者执行 `M-01.2`。

## c3-dispatch-worker · 主 agent（派发工作者 `M-01.2`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 2 圈验收结论为 `接受`（`DEF-01` 已闭合，`m01-checks-open(down): 4`，`next-step: M-01.2`）；已核对状态头与验收记录一致，派发新工作者（模型 Gemini 4 Neon / High）执行 `M-01.2`。
- **本轮用量**：无。
- **下一步**：等待工作者完成 `M-01.2` 检查点提交与「工作者提案」。

## c3 · 工作者（`M-01.2`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-01.2`（`src/core/` 宿主解耦 `ViewNode` 蓝图与全局静态级联 DSL、`LightBindingEffect`、双层 `RetainedDiagnostics`、扁平 `StaticHost`/`PrimitiveHost`/`EmptyHost`/`StaticArrayHost`/`AtomHost`、`Ref`/`RxRef`、`create_root` 及 `src/core_browser_test/` `206` 项真实 Chromium 断言），检查点提交 `bdb4a03`；已通过全部三后端检查/单测/`.mbti` 零分叉校验、`bash scripts/ci.sh` 与负向变异自查，将 `M-01` 标为 `待审`。
- **对上一轮预期的核对**：（由第 3 圈验收者独立核对；本步自测已通过全部 `M-01` 门禁：`./src/dom` + `./src/core` 三后端 `14/14` 单测与 `.mbti` 逐字节一致、`bash scripts/ci.sh` 含 `browser_smoke` `1/1` + `core_browser_test` `206/206` 全绿、`R-09` 范围严格受控）。
- **本轮预期与预计投入**：预期第 3 圈验收者在干净克隆独立复验 `bdb4a03` 后接受 `M-01`，将 `m01-checks-open(down)` 降至 `0` 并推进至 `M-02` / `M-02.1`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/evidence/cycle-3/tri-backend-dom-core.log`、`docs/facet-core-spine/evidence/cycle-3/ci-m01-2.log`、`docs/facet-core-spine/evidence/cycle-3/self-check-negative.log`、`docs/facet-core-spine/facet-core-spine-acceptance.md`（工作者提案段）、提交 `bdb4a03`。
- **本轮用量**：无。
- **活动墙钟**：~13 min。
- **下一步**：交由主 agent 派发第 3 圈验收者独立复验 `M-01`。

## c3-dispatch-acceptor · 主 agent（派发第 3 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-01.2` 检查点提交 `bdb4a03`（仅含 `src/core/` 与 `src/core_browser_test/` 13 个文件）与验收记录「工作者提案」齐全，`M-01` 已标 `待审`；派发第 3 圈验收者（模型 Gemini 4 Neon / High）执行 `M-01` 全量独立验收。
- **本轮用量**：无。
- **下一步**：等待第 3 圈验收者返回验收结论。

## c3 · 验收者（第 3 圈，全量复验 `M-01.2` 与 `M-01`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-01` 全量独立复验通过、无阻塞缺陷；`m01-checks-open(down)` 从 `4` 降至 `0`，`M-01` 标为 `已完成`，`milestones` 更新为 `1/3`，`current-milestone` 推进至 `M-02`，换量为 `m02-checks-open(down): 5`，`cycle` 推进为 `3/6`，`next-step` 推进至 `M-02.1`）。
- **对上一轮预期的核对**：
  1. `moon fmt --check ./src/dom ./src/core ./src/core_browser_test`、三后端（`js`/`native`/`wasm-gc`）对 `./src/dom` 与 `./src/core` 的 `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致性检查，以及 `moon check --deny-warn --target js ./src/core_browser_test` 全部退出码 `0`：**命中**（在提交 `bdb4a03` 的干净克隆 `/tmp/facet-accept-3` 独立复跑全部退出码 `0`，三后端单测均为 `14/14` 通过，`diff -u` 确认 `src/dom/pkg.generated.mbti` 与 `src/core/pkg.generated.mbti` 跨三后端逐字节一致）。
  2. `bash scripts/ci.sh` 全 6 道门禁退出码 `0`，`node scripts/browser-test.mjs` 执行 `browser_smoke` 与 `core_browser_test` 均 `0` 失败，覆盖静态/SVG/Fragment/插槽/Modifier/局部更新父节点 `===`/受控表单/事件单次绑定与卸载/挂载诊断 `> 0` + 销毁双层诊断 `== 0`：**命中**（在 `/tmp/facet-accept-3` 独立复跑 `bash scripts/ci.sh` 退出码 `0`，`facet` 单测 `1/1`、`browser_smoke` `1/1`、`core_browser_test` `206/206`；另独立编写并执行 `51` 项真实 Headless Chromium 对抗用例覆盖 `Root` 重渲染、空/深层嵌套 `Fragment`/`StaticArray`、混用 `class`/`rx_attr_opt`/`rx_class_toggle` 与 `fixed_atom` 零 effect、`lazy_atom` 动态分支剪枝、`Computed` 早截断/`batch`、`<select>` `StaticArray` 选项与 `<option>` `rx_value` 重放、`attr("value")` 先于 `range`/`max` 及 `rx_style_text`，`51/51` 全绿；`R-09` 核查 `git diff --name-only a0331b2..bdb4a03` 严格仅含 `src/dom/`、`src/core/`、`src/core_browser_test/` 20 个文件，且 `src/core/` 零 `extern "js"`、零 `PathContext`/`hostPath`/AOP）。
  3. `m01-checks-open(down)` 从 `4` 降至 `0` 且 `M-01` 标为 `已完成`，推进至 `M-02` / `M-02.1`：**命中**。
  - 投入与估算核对点校验：工作者 `M-01.2` 实际墙钟 `~13 min` 略高于预计 `6–10 min`（一次补齐全部 HTML/SVG 级联 DSL 与 206 项 Chromium 断言，且零阻塞缺陷）；`M-01` 整体用 3 圈完成（较初始预计 2 圈多 1 圈用于修复 `DEF-01`），据此已将 `M-02.1` 工作者投入预计校准为 `8–12 min`；进度量按里程碑切换换量为 `m02-checks-open(down): 5`（`M-02` 5 项检查当前均未实现，初值实测为 `5`）。无协议偏离。
- **本轮预期与预计投入**：预期第 4 圈（`M-02.1`）：(1) `moon fmt --check`、三后端（`js`/`native`/`wasm-gc`）对 `./src/dom` 与 `./src/core` 的 `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致检查及 `./src/core_browser_test` JS 检查全部退出码 `0`；(2) `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`browser_smoke` 与 `core_browser_test` 均 `0` 失败），覆盖 `FunctionHost`（文本原地复用/分支切换/`on_cleanup`）、`ComponentHost`（Run-Once `== 1`、惰性 `use_layout_effect`/`use_effect`/`on_cleanup`/强类型 `expose_to` 与严格销毁顺序）及纯 MoonBit 栈式 `Context[T]`（跨层透传/覆盖/隔离/`FunctionHost` 延迟重算重放）与挂载非零 + 销毁双层诊断严格归零；(3) `m02-checks-open(down)` 从 `5` 降至 `2` 并推进 `next-step` 至 `M-02.2`。预计投入：工作者 `8–12 min`，验收者 `2.5–4 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/facet-core-spine-acceptance.md`（`M-01` 复验记录与 `M-02.1` 完成条件）、`docs/facet-core-spine/facet-core-spine.md`（状态头更新为 `cycle: 3/6`, `current-milestone: M-02`, `milestones: 1/3`, `progress: m02-checks-open(down): 5, 5, 4, 0 || 5`, `next-step: M-02.1`，`M-01` 标为 `已完成`）；独立核验基于提交 `bdb4a03` 干净克隆 `/tmp/facet-accept-3` 完成并已清理临时目录。
- **本轮用量**：无。
- **活动墙钟**：~5 min。
- **下一步**：交回主 agent 派发新工作者执行 `M-02.1`。

## c4-dispatch-worker · 主 agent（派发工作者 `M-02.1`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 3 圈验收结论为 `接受`（`M-01` 标为 `已完成`，`milestones: 1/3`，已换量 `m02-checks-open(down): 5`，`next-step: M-02.1`）；已核对状态头与验收记录一致，派发新工作者（模型 Gemini 4 Neon / High）执行 `M-02.1`。
- **本轮用量**：无。
- **下一步**：等待工作者完成 `M-02.1` 检查点提交与「工作者提案」。

## c4 · 工作者（`M-02.1`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-02.1`（`src/core/` 扁平 `FunctionHost`、`ComponentHost` Run-Once 生命周期与强类型 `expose_to`/`expose_to_rx`、纯 MoonBit 三后端栈式 `Context[T]` 与 `ContextProvider`、容器销毁时序与 `force_handle_element` 透传加固，以及三后端单测 `17/17` 与 `src/core_browser_test/` `381` 项真实 Chromium 断言），检查点提交 `5e29a08`；`M-02` 按计划保持 `开放`，交第 4 圈验收者独立核验。
- **对上一轮预期的核对**：（由第 4 圈验收者独立核对；本步自测已通过三后端 `moon check --deny-warn`/`moon test`/`moon info` 零分叉、`bash scripts/ci.sh` 全 6 道门禁、`R-09` 范围边界校验及 2 项负向变异红灯自查与还原）。
- **本轮预期与预计投入**：预期第 4 圈验收者在干净克隆独立复验 `5e29a08` 后接受 `M-02.1`，将 `m02-checks-open(down)` 从 `5` 降至 `2` 并推进 `next-step` 至 `M-02.2`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/evidence/cycle-4/tri-backend-dom-core.log`、`docs/facet-core-spine/evidence/cycle-4/ci-m02-1.log`、`docs/facet-core-spine/evidence/cycle-4/self-check-negative.log`、`docs/facet-core-spine/facet-core-spine-acceptance.md`（工作者提案段）、提交 `5e29a08`。
- **本轮用量**：无。
- **活动墙钟**：~12 min。
- **下一步**：交由主 agent 派发第 4 圈验收者独立复验 `M-02.1`。

## c4-dispatch-acceptor · 主 agent（派发第 4 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-02.1` 检查点提交 `5e29a08`（9 个文件，严守 `R-09`）与验收记录「工作者提案」齐全；派发第 4 圈验收者（模型 Gemini 4 Neon / High）独立复验。
- **本轮用量**：无。
- **下一步**：等待第 4 圈验收者返回验收结论。

## c4 · 验收者（第 4 圈，核验 `M-02.1`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`不接受`（独立对抗验证发现 2 项阻塞实现缺陷 `DEF-02` 与 `DEF-03`；`m02-checks-open(down)` 从 `5` 降至 `4`（`FunctionHost` 已独立复验通过），`cycle` 推进为 `4/6`，`M-02` 保持 `开放`，`next-step` 维持 `M-02.1`）。
- **对上一轮预期的核对**：
  1. `moon fmt --check ./src/dom ./src/core ./src/core_browser_test`、三后端（`js`/`native`/`wasm-gc`）对 `./src/dom` 与 `./src/core` 的 `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致检查及 `./src/core_browser_test` JS 检查全部退出码 `0`：**命中**（在提交 `5e29a08` 干净克隆 `/tmp/facet-accept-4` 独立复跑全部退出码 `0`，三后端单测均 `17/17` 通过，三后端 `.mbti` 与已提交版本零 diff）。
  2. `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`browser_smoke` 与 `core_browser_test` 均 `0` 失败）：**命中（门禁通过，但独立对抗审查暴露 2 项 B 类逃逸缺陷）**（在 `/tmp/facet-accept-4` 独立复跑 `bash scripts/ci.sh` 退出码 `0`，`browser_smoke` `1/1`、`core_browser_test` `381/381`；但独立编写并运行真实 Headless Chromium 对抗套件 `accept4_browser_test` 检出 2 项阻塞实现缺陷：`DEF-02` 跨分支重入时 `Context[T]` 栈状态泄漏致外部兄弟分支串读 `"dark-init"`/`"dark"` 而非 `"light"`；`DEF-03` `StaticArrayHost::destroy` 提前缓存动态 `first_node()` 致首项 `ComponentHost` 清理触发内部 `FunctionHost` 替换首节点时遗留 4 个孤儿 DOM 节点）。
  3. `m02-checks-open(down)` 从 `5` 降至 `2` 并推进 `next-step` 至 `M-02.2`：**未命中**（`FunctionHost` 经独立对抗验证无缺陷，`m02-checks-open` 降至 `4`；检查项 2 与 3 分别受 `DEF-03` 与 `DEF-02` 阻塞，`next-step` 维持 `M-02.1`）。
  - 投入与偏离核对：工作者实际墙钟 `~12 min` 处于预计 `8–12 min` 区间内，但主要预期 3 未命中；`R-09` 边界严守（`git diff --name-only bdb4a03..5e29a08` 仅含 `src/core/` 8 个文件与 `src/core_browser_test/main.mbt`，`src/core/` 零 `extern "js"`、零 `PathContext`/`hostPath`/AOP）；无协议偏离。
- **本轮预期与预计投入**：预期第 5 圈续用同一工作者闭合 `DEF-02` 与 `DEF-03` 后：(1) `src/core/core_test.mbt` 与 `src/core_browser_test/main.mbt` 中 `DEF-02`（跨分支重入 `Context` 隔离，含空环境、部分覆盖与嵌套 `Root::render`）与 `DEF-03`（`StaticArrayHost` 首项组件清理替换首节点后零孤儿 DOM 节点且不破坏连通销毁时序）回归用例先红后绿；(2) `moon fmt --check`、三后端 `check`/`test`/`moon info` `.mbti` 零分叉与 `bash scripts/ci.sh` 全 6 道门禁退出码 `0`；(3) `m02-checks-open(down)` 从 `4` 降至 `2` 并推进 `next-step` 至 `M-02.2`。预计投入：工作者 `4–7 min`，验收者 `2–3.5 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/facet-core-spine-acceptance.md`（`DEF-02`、`DEF-03` 缺陷卡片与 `M-02.1` 补齐不变量）、`docs/facet-core-spine/facet-core-spine.md`（状态头更新为 `cycle: 4/6`, `progress: 5, 5, 4, 0 || 5, 4`, `next-step: M-02.1`）；独立核验基于提交 `5e29a08` 干净克隆 `/tmp/facet-accept-4` 完成并已清理临时目录。
- **本轮用量**：无。
- **活动墙钟**：~6 min。
- **下一步**：交回主 agent 按「派发一步」续用 `M-02.1` 工作者（第 1 次续用）闭合 `DEF-02` 与 `DEF-03`，随后派发第 5 圈验收者复验。

## c5-resume-worker · 主 agent（续用 `M-02.1` 工作者，第 1 次续用）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 4 圈验收结论为 `不接受`（检出 2 项阻塞实现缺陷 `DEF-02`、`DEF-03`，`m02-checks-open(down): 4`），按「派发一步」续用同一 `M-02.1` 工作者（第 1/2 次续用）并转述验收记录中的「未闭合缺陷」与「下一步要达成的结果」。
- **本轮用量**：无。
- **下一步**：等待工作者提交闭合 `DEF-02`、`DEF-03` 的检查点与更新「工作者提案」。

## c5 · 工作者（`M-02.1` 续做，闭合 `DEF-02` / `DEF-03`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：先在 `5e29a08` 复现红灯（三后端白盒单测 `1` 项失败 + Chromium `13` 项失败覆盖 `DEF-02` 与 `DEF-03`），再以单一活跃帧状态 `active_context_state` + `push_context_frame` + 完整展开/重放 `with_context_env`（含 `Root::render` 隔离）闭合 `DEF-02`，以 `StaticArrayHost::destroy(false)` 逐子 `h.destroy(false)` 移除消除过期 `first_node()` 缓存闭合 `DEF-03`，提交检查点 `7a15791`；`M-02` 保持 `开放`，待第 5 圈验收者复验。
- **对上一轮预期的核对**：（由第 5 圈验收者独立核对；本轮已自测三后端 `check`/`test` `18/18`/`moon info` `.mbti` 零分叉与 `bash scripts/ci.sh` 含 `core_browser_test` `463/463` 全绿）。
- **本轮预期与预计投入**：预期第 5 圈验收者在干净克隆独立复验 `7a15791` 后闭合 `DEF-02` 与 `DEF-03`，将 `m02-checks-open(down)` 从 `4` 降至 `2` 并推进 `next-step` 至 `M-02.2`。
- **偏离说明**：无（`DEF-02` 三后端无 DOM 单测置于白盒测试 `src/core/context_wbtest.mbt` 直接测 `with_context_env`/`Context::with_value` 跨分支隔离，满足无 DOM 三后端运行目的；浏览器端全链路重入与嵌套 `Root::render` 由 `src/core_browser_test/main.mbt` 完整覆盖）。
- **证据位置**：`docs/facet-core-spine/evidence/cycle-5/repro-before-fix.log`、`docs/facet-core-spine/evidence/cycle-5/tri-backend-dom-core.log`、`docs/facet-core-spine/evidence/cycle-5/ci-m02-1-fix.log`、`docs/facet-core-spine/facet-core-spine-acceptance.md`（工作者提案段）、提交 `7a15791`。
- **本轮用量**：无。
- **活动墙钟**：~5 min。
- **下一步**：交由主 agent 派发第 5 圈验收者独立复验 `M-02.1`。

## c5-dispatch-acceptor · 主 agent（派发第 5 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-02.1` 续做检查点提交 `7a15791`（5 个文件，严守 `R-09`）与验收记录「工作者提案」齐全；派发第 5 圈验收者（模型 Gemini 4 Neon / High）独立复验 `DEF-02`/`DEF-03` 闭合。
- **本轮用量**：无。
- **下一步**：等待第 5 圈验收者返回验收结论。

## c5 · 验收者（第 5 圈，复验 `M-02.1` 闭合 `DEF-02` / `DEF-03`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`DEF-02` 与 `DEF-03` 均经干净克隆独立复验与 67 项对抗探针确认闭合、无新增阻塞缺陷；`m02-checks-open(down)` 从 `4` 降至 `2`，`cycle` 推进为 `5/6`，`M-02` 保持 `开放`，`next-step` 推进至 `M-02.2`）。
- **对上一轮预期的核对**：
  1. `DEF-02` 与 `DEF-03` 回归用例先红后绿且既有销毁时序不变量不退化：**命中**（核对 `docs/facet-core-spine/evidence/cycle-5/repro-before-fix.log` 确认修复前 `5e29a08` 稳定复现白盒 `1` 失败 + Chromium `13` 失败；在提交 `7a15791` 干净克隆 `/tmp/facet-accept-5` 复跑 `src/core/` 三后端单测 `18/18` 全绿、`core_browser_test` `463/463` 全绿；另独立编写并执行 67 项真实 Headless Chromium 对抗探针 `accept5_browser_test` 覆盖 3 层重入 `Context` + `with_value` + 嵌套 `Root::render` 双向触发 + 连通态 `use_layout_effect`/清理回调触发兄弟重算 + 嵌套 `StaticArray` 交叉清理/顶层 `Fragment`/元素内清理派生子组件，`67/67` 全绿、零孤儿节点、双层诊断归零）。
  2. `moon fmt --check ./src ./src/dom ./src/core ./src/core_browser_test`、三后端（`js`/`native`/`wasm-gc`）对 `./src/dom` 与 `./src/core` 的 `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致检查、`moon check --deny-warn --target js ./src/core_browser_test` 及 `bash scripts/ci.sh` 全 6 道门禁全部退出码 `0`：**命中**（在 `/tmp/facet-accept-5` 独立复跑全部退出码 `0`，三后端单测 `js: 19/19`、`native: 18/18`、`wasm-gc: 18/18`，三后端 `.mbti` `diff -u` 零差异，`bash scripts/ci.sh` 6 道门禁全绿，`browser_smoke` `1/1`、`core_browser_test` `463/463`；`R-09` 核查 `5e29a08..7a15791` 仅含 5 个允许文件、`src/core/` 零 `extern "js"`、零 `PathContext`/`hostPath`/AOP）。
  3. `m02-checks-open(down)` 从 `4` 降至 `2` 并推进 `next-step` 至 `M-02.2`：**命中**。
  - 投入与偏离核对：工作者实际墙钟 `~5 min` 符合预计 `4–7 min` 且全部预期命中；工作者将 `DEF-02` 三后端无 DOM 单测置于白盒测试 `src/core/context_wbtest.mbt`（替代 `core_test.mbt`）以直接验证内部 `with_context_env` 跨三后端隔离，经核对满足无 DOM 三后端回归目的。
- **本轮预期与预计投入**：预期第 6 圈（`M-02.2`）：(1) `moon fmt --check`、三后端（`js`/`native`/`wasm-gc`）对 `./src/dom` 与 `./src/core` 的 `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致校验及 `./src/core_browser_test` JS 检查全部退出码 `0`；(2) `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`browser_smoke` 与 `core_browser_test` 均 `0` 失败），真实 Chromium 完整验证 `ReusableHost`（跨父移动 `same_node === true`、`<input>` 保值、组件 Run-Once `== 1`、卸载保活再挂载、宿主销毁零残留，退休 `R-04`）与 `lazy`（未挂不加载、首次加载一次、fallback/成功/错误态、Context 透传、早卸载忽略迟到 settle 与双层诊断严格归零）；(3) `m02-checks-open(down)` 从 `2` 降至 `0`、`R-04` 退休、`M-02` 标为 `已完成` 并推进至 `M-03` / `M-03.1`。预计投入：工作者 `10–14 min`，验收者 `3–5 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/facet-core-spine-acceptance.md`（`DEF-02`/`DEF-03` 闭合归档与 `M-02.2` 完成条件）、`docs/facet-core-spine/facet-core-spine.md`（状态头更新为 `cycle: 5/6`, `progress: 5, 5, 4, 0 || 5, 4, 2`, `next-step: M-02.2`）；独立核验基于提交 `7a15791` 干净克隆 `/tmp/facet-accept-5` 完成并已清理临时目录。
- **本轮用量**：无。
- **活动墙钟**：~4 min。
- **下一步**：交回主 agent 派发新工作者执行 `M-02.2`。

## c6-dispatch-worker · 主 agent（派发工作者 `M-02.2`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 5 圈验收结论为 `接受`（`DEF-02`/`DEF-03` 已闭合，`m02-checks-open(down): 2`，`next-step: M-02.2`）；已核对状态头与验收记录一致，派发新工作者（模型 Gemini 4 Neon / High）执行 `M-02.2`。
- **本轮用量**：无。
- **下一步**：等待工作者完成 `M-02.2` 检查点提交与「工作者提案」。

## c6 · 工作者（`M-02.2`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-02.2`（`src/core/reusable.mbt` `ReusableHandle`/`ReusableHost`/`ReusableMountSlot` 跨父移动保活与全链路 `force_handle_element` 透传、`src/core/lazy.mbt` `lazy_component`/`lazy_component_with[P]` 延迟按需加载与早卸载安全清理、三后端无 DOM 单测 `js: 21/21` / `native: 20/20` / `wasm-gc: 20/20`、`src/core_browser_test/` `671/671` 真实 Headless Chromium 断言及两项负向变异自查），提交检查点 `daf51b2`，并将 `M-02` 标为 `待审`。
- **对上一轮预期的核对**：（由第 6 圈验收者独立核对；本步自测已全部通过 `moon fmt --check`、三后端 `check`/`test`/`moon info` `.mbti` 逐字节一致校验、`bash scripts/ci.sh` 全 6 道门禁、`R-09` 范围审计及负向变异自查）。
- **本轮预期与预计投入**：预期第 6 圈验收者在干净克隆独立复验 `daf51b2` 后接受 `M-02`，将 `m02-checks-open(down)` 降至 `0`、退休 `R-04`、将 `M-02` 标为 `已完成` 并推进至 `M-03` / `M-03.1`。
- **偏离说明**：无（`D-07` 中 `lazy` 概念签名在 MoonBit 下命名为 `lazy_component` / `lazy_component_with[P]` 且在定义期不要求传入 `rt`、不预分配模块级 `Atom`，仅在异步 pending 挂载实例的 `ComponentHost` `comp_scope` 内按需创建驱动 `Atom`，既满足「内部用 `@delta.Atom` 驱动切换」又彻底杜绝定义期/卸载后 `rt.diagnostics().active_atoms` 泄漏）。
- **证据位置**：`docs/facet-core-spine/evidence/cycle-6/m02-2-full-gates.log`、`docs/facet-core-spine/evidence/cycle-6/negative-self-check.log`、`docs/facet-core-spine/facet-core-spine-acceptance.md`（工作者提案段）、提交 `daf51b2`。
- **本轮用量**：无。
- **活动墙钟**：~12 min。
- **下一步**：交由主 agent 派发第 6 圈验收者全量独立复验 `M-02`。

## c6-dispatch-acceptor · 主 agent（派发第 6 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-02.2` 检查点提交 `daf51b2`（9 个文件，严守 `R-09`）与验收记录「工作者提案」齐全，`M-02` 已标 `待审`；派发第 6 圈验收者（模型 Gemini 4 Neon / High）执行 `M-02` 全量独立验收。
- **本轮用量**：无。
- **下一步**：等待第 6 圈验收者返回验收结论。

## c6 · 验收者（第 6 圈，全量复验 `M-02.2` 与 `M-02`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`M-02` 全量独立复验通过、无阻塞缺陷；`m02-checks-open(down)` 从 `2` 降至 `0`，`M-02` 标为 `已完成`，`milestones` 更新为 `2/3`，`R-04` 标为 `已退休`，`risks` 更新为 `4/5`，`current-milestone` 推进至 `M-03`，换量为 `m03-checks-open(down): 4`，`cycle` 推进为 `6/6`，`next-step` 推进至 `M-03.1`）。
- **对上一轮预期的核对**：
  1. `moon fmt --check ./src ./src/dom ./src/core ./src/core_browser_test`、三后端（`js`/`native`/`wasm-gc`）对 `./src/dom` 与 `./src/core` 的 `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致校验及 `./src/core_browser_test` JS 检查全部退出码 `0`：**命中**（在提交 `daf51b2` 干净克隆 `/tmp/facet-accept-6` 独立复跑全部退出码 `0`，三后端单测 `js: 21/21`、`native: 20/20`、`wasm-gc: 20/20`，三后端 `.mbti` `diff -u` 零差异）。
  2. `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`browser_smoke` 与 `core_browser_test` 均 `0` 失败），真实 Headless Chromium 完整验证 `ReusableHost` 与 `lazy` 并双层诊断归零：**命中**（在 `/tmp/facet-accept-6` 独立复跑 `bash scripts/ci.sh` 退出码 `0`，`facet` `1/1`、`browser_smoke` `1/1`、`core_browser_test` `671/671`；另独立编写并运行 16 组真实 Chromium 对抗探针 `accept6_browser_test`，涵盖离屏挂载→离屏摘除→连通 `notify_attach`→再挂载、兄弟 `FunctionHost` 正反双序重叠搬移、祖父所有 `ReusableHandle` 深层嵌套与直挂切换、属主先于外借兄弟卸载、首次挂载自销毁、兄弟 `on_cleanup` 抢先搬移、双并发 `lazy` 不同 `Context` + 冲突外层 `with_value` + 实例 1 同步卸载实例 2、`lazy` `fallback`→`target` 移交 `ReusableHandle`、`lazy` 嵌套 `ReusableHandle` 在 detached 态解析、`fallback` 内 `Component::render` 同步 settle、离屏解析后 `notify_attach` 与 `loader` 自卸载忽略迟到 settle，`103/103` 全绿且卸载零残留；并核验 `docs/facet-core-spine/evidence/cycle-6/negative-self-check.log` 两项负向红灯自查成立；`R-09` 核查 `7a15791..daf51b2` 仅含 9 个允许文件、基线起全量仅含 25 个允许文件、`src/core/` 零 `extern "js"`/零 `PathContext`/`hostPath`/AOP）。
  3. `m02-checks-open(down)` 从 `2` 降至 `0`、`R-04` 退休、`M-02` 标为 `已完成` 并推进至 `M-03` / `M-03.1`：**命中**。
  - 投入与偏离核对：工作者实际墙钟 `~12 min` 处于预计 `10–14 min` 区间内且全部预期命中；工作者将 `lazy` 命名为 `lazy_component`/`lazy_component_with[P]` 并在 pending 实例的 `comp_scope` 内按需创建驱动 `Atom`（而非定义期持有 `rt` 级 `Atom`），经核查完全满足目的且避免了卸载后 `active_atoms` 残留；另记录一项非阻塞观察（在纯 `fallback(None) -> ViewNode` 蓝图构造闭包内直接执行同步 `resolve` 副作用时因位于 `FunctionHost` 首次 `enter_dep_probe` 内会错过 `tick` 通知，而真实异步 Promise 与 `loader`/`Component::render`/`Component::use_effect` 同步 settle 均全通）。
  - 进度换量说明：`M-02` 全部 5 项检查已归零并标为 `已完成`，按里程碑切换换量为 `m03-checks-open(down): 4`（`M-03` 4 项检查尚未实现，初值实测为 `4`）。
- **本轮预期与预计投入**：预期第 7 圈（`M-03.1`）：(1) `moon fmt --check`、三后端（`js`/`native`/`wasm-gc`）对 `./src/dom` 与 `./src/core` 的 `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致校验及 `./src/core_browser_test` JS 检查全部退出码 `0`（含 LIS 与 `rx_list` 蓝图三后端单测通过）；(2) `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`browser_smoke` 与 `core_browser_test` 均 `0` 失败），真实 Chromium 验证单元素行 100% 落入无注释 `CompactElementHost`、`RxListHost` 全 5 类 `ListPatch`（含 `Swap`/`Reposition`/`Sort` LIS 节点引用保留）、行级 `OwnerScope` 回收、祖先 `Context` 透传与卸载后双层诊断严格归零；(3) `m03-checks-open(down)` 从 `4` 降至 `2` 并推进 `next-step` 至 `M-03.2`。预计投入：工作者 `10–15 min`，验收者 `3–5 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/facet-core-spine-acceptance.md`（`M-02` 全量复验记录与 `M-03.1` 完成条件）、`docs/facet-core-spine/facet-core-spine.md`（状态头更新为 `cycle: 6/6`, `current-milestone: M-03`, `milestones: 2/3`, `risks: 4/5`, `progress: m03-checks-open(down): 5, 5, 4, 0 || 5, 4, 2, 0 || 4`, `next-step: M-03.1`，`M-02` 标为 `已完成`，`R-04` 标为 `已退休`）；独立核验基于提交 `daf51b2` 干净克隆 `/tmp/facet-accept-6` 完成并已清理临时目录。
- **本轮用量**：无。
- **活动墙钟**：~8 min。
- **下一步**：交回主 agent 派发新工作者执行 `M-03.1`。

## c7-dispatch-worker · 主 agent（派发工作者 `M-03.1`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 6 圈验收结论为 `接受`（`M-02` 标为 `已完成`，`milestones: 2/3`，`R-04` 标为 `已退休`，`risks: 4/5`，已换量 `m03-checks-open(down): 4`，`next-step: M-03.1`）；已核对状态头与验收记录一致，派发新工作者（模型 Gemini 4 Neon / High）执行 `M-03.1`。
- **本轮用量**：无。
- **下一步**：等待工作者完成 `M-03.1` 检查点提交与「工作者提案」。

## c7 · 工作者（`M-03.1`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-03.1`（`src/core/rx_list.mbt` `CompactElementHost`、`RxListBlueprint` 与直驱 `@delta.RxList::on_change` 的 `RxListHost`（全 5 类 `ListPatch`、`O(k log k)` LIS 最小搬移、行级 `OwnerScope`、祖先 `Context` 重放、全链路 `force_handle_element` 透传与开发诊断 DOM 顺序不变量自检），三后端单测 `js: 24/24` / `native: 23/23` / `wasm-gc: 23/23` 与 `src/core_browser_test/` `872/872` 真实 Chromium 断言及 3 项负向变异自查），检查点提交 `d934c46`；`M-03` 按计划保持 `开放`，交第 7 圈验收者独立核验。
- **对上一轮预期的核对**：（由第 7 圈验收者独立核对；本步自测已全部通过 `moon fmt --check`、三后端 `check`/`test`/`moon info` `.mbti` 逐字节一致校验、`bash scripts/ci.sh` 全 6 道门禁、`R-09` 范围审计及 3 项负向变异红灯自查与还原）。
- **本轮预期与预计投入**：预期第 7 圈验收者在干净克隆独立复验 `d934c46` 后接受 `M-03.1`，将 `m03-checks-open(down)` 从 `4` 降至 `2` 并推进 `next-step` 至 `M-03.2`。
- **偏离说明**：无（开发期 DOM 顺序不变量自检直接基于 `src/dom/` 已有 `parent_node`/`child_nodes`/`same_node` 单趟 $O(M)$ 线性扫描完成，无需改动 `src/dom/`，严格遵守本步仅修改 `src/core/` 与 `src/core_browser_test/` 的范围边界）。
- **证据位置**：`docs/facet-core-spine/evidence/cycle-7/m03-1-full-gates.log`、`docs/facet-core-spine/evidence/cycle-7/negative-self-check.log`、`docs/facet-core-spine/facet-core-spine-acceptance.md`（工作者提案段）、提交 `d934c46`。
- **本轮用量**：无。
- **活动墙钟**：~12 min。
- **下一步**：交由主 agent 派发第 7 圈验收者独立复验 `M-03.1`。

## c7-dispatch-acceptor · 主 agent（派发第 7 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-03.1` 检查点提交 `d934c46`（8 个文件，严守 `R-09`）与验收记录「工作者提案」齐全；派发第 7 圈验收者（模型 Gemini 4 Neon / High）独立复验。
- **本轮用量**：无。
- **下一步**：等待第 7 圈验收者返回验收结论。


## c7 · 验收者（第 7 圈，核验 `M-03.1`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`不接受`（独立对抗验证检出 2 项阻塞实现缺陷 `DEF-04` 与 `DEF-05`；`m03-checks-open(down)` 从 `4` 降至 `3`（检查项 1 `CompactElementHost` 100% 命中与零行注释已独立复验通过），`cycle` 推进为 `7/6`，`M-03` 保持 `开放`，`next-step` 维持 `M-03.1`）。
- **对上一轮预期的核对**：
  1. `moon fmt --check ./src ./src/dom ./src/core ./src/core_browser_test`、三后端（`js`/`native`/`wasm-gc`）对 `./src/dom` 与 `./src/core` 的 `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致校验及 `./src/core_browser_test` JS 检查全部退出码 `0`：**命中**（在提交 `d934c46` 干净克隆 `/tmp/facet-accept-7` 独立复跑全部退出码 `0`，三后端单测 `js: 24/24`、`native: 23/23`、`wasm-gc: 23/23`，三后端 `.mbti` `diff -u` 零差异）。
  2. `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`browser_smoke` 与 `core_browser_test` 均 `0` 失败）且真实 Chromium 验证全 5 类 `ListPatch` 与零残留：**命中（门禁通过，但独立对抗审查暴露 2 项 B 类逃逸阻塞缺陷）**（在 `/tmp/facet-accept-7` 独立复跑 `bash scripts/ci.sh` 退出码 `0`，`browser_smoke` `1/1`、`core_browser_test` `872/872`；独立 Headless Chromium 对抗套件 `accept7_browser_test` 验证 `MutationObserver` 真实 LIS 最小 DOM 搬移、受控 `<select>`、直接嵌套 `RxList`、离屏挂载与开发诊断全分支均通过，但检出：`DEF-04` `apply_splice_patch`/`apply_set_at_patch`/`apply_replace_all_patch` 挂载新行后未检 `host.destroyed`，新行 `Component::use_effect` 触发 `root.destroy()` 时 `SetAt` 越界崩溃且三者均永久泄漏 2–3 个 Host 及 `@delta` 资源；`DEF-05` `destroy_removed_rows` 与 `RxListHost::destroy(false)` 先批量删除 DOM 再调 `row.destroy(true)`，导致 `Splice`/`Clear`/`ReplaceAll`/`Root::destroy()` 下行内 `ComponentHost` 清理回调观测到 `is_connected() == false`，与 `SetAt` 及 `D-05`/`M-02` 契约矛盾）。
  3. `m03-checks-open(down)` 从 `4` 降至 `2` 并推进 `next-step` 至 `M-03.2`：**未命中**（检查项 1 通过，`m03-checks-open` 降至 `3`；检查项 2 受 `DEF-04`/`DEF-05` 阻塞，`next-step` 维持 `M-03.1`）。
  - 投入与偏离核对：工作者实际墙钟 `~12 min` 处于预计 `10–15 min` 区间内，但主要预期 3 未命中；`R-09` 边界严守（`git diff --name-only daf51b2..d934c46` 仅含 8 个允许文件、`src/core/` 零 `extern "js"`/零 `PathContext`/`hostPath`/AOP）；工作者复用 `src/dom/` 已有原语完成开发诊断不改 `src/dom/` 满足目的。
- **本轮预期与预计投入**：预期第 8 圈续用同一工作者闭合 `DEF-04` 与 `DEF-05` 后：(1) 修复前基线 `d934c46` 稳定复现 `DEF-04`/`DEF-05` 红灯（日志落盘 `docs/facet-core-spine/evidence/cycle-8/repro-before-fix.log`），修复后 `src/core_browser_test/` 对应回归用例全绿且双层诊断严格归零；(2) `moon fmt --check`、三后端 `check`/`test`/`moon info` `.mbti` 零分叉与 `bash scripts/ci.sh` 全 6 道门禁退出码 `0`；(3) `m03-checks-open(down)` 从 `3` 降至 `2` 并推进 `next-step` 至 `M-03.2`。预计投入：工作者 `5–8 min`，验收者 `3–4 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/facet-core-spine-acceptance.md`（`DEF-04`、`DEF-05` 缺陷卡片、复现判断与结构性收敛要求）、`docs/facet-core-spine/facet-core-spine.md`（状态头更新为 `cycle: 7/6`, `progress: 5, 5, 4, 0 || 5, 4, 2, 0 || 4, 3`, `next-step: M-03.1`）；独立核验基于提交 `d934c46` 干净克隆 `/tmp/facet-accept-7` 完成并已清理临时目录。
- **本轮用量**：无。
- **活动墙钟**：~7 min。
- **下一步**：交回主 agent 按「派发一步」续用 `M-03.1` 工作者（第 1 次续用）闭合 `DEF-04` 与 `DEF-05`，随后派发第 8 圈验收者复验。

## c8-resume-worker · 主 agent（续用 `M-03.1` 工作者，第 1 次续用）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 7 圈验收结论为 `不接受`（`m03-checks-open(down): 3`，检查项 1 通过，检出 2 项阻塞实现缺陷 `DEF-04`、`DEF-05`），按「派发一步」续用同一 `M-03.1` 工作者（第 1/2 次续用）并转述验收记录中的「未闭合缺陷」与「下一步要达成的结果」。
- **本轮用量**：无。
- **下一步**：等待工作者提交闭合 `DEF-04`、`DEF-05` 的检查点与更新「工作者提案」。

## c8 · 工作者（`M-03.1` 续做，闭合 `DEF-04` / `DEF-05`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：先在修复前提交 `d934c46` 稳定复现 `DEF-04`/`DEF-05` 红灯（Chromium `36` 项失败），随后完成两项结构性收敛修复：(1) 以 `Root::is_render_alive` + 单一 `mount_rx_list_rows_guarded` 守卫收敛全部 4 处新行挂载路径闭合 `DEF-04`；(2) 以 `Host::has_lifecycle_cleanup` 全链路透传 + 唯一 `RxListHost::destroy_rows_and_dom` 卸载入口闭合 `DEF-05`（同时为纯 `rx_list`/`rx_list_indexed` `CompactElementHost` 行保留 O(1) 批量 DOM 删除快路径），并补充 `MutationObserver` LIS 最小 DOM 搬移验证与 2 项负向变异自查，提交检查点 `580e47c`；`M-03` 按计划保持 `开放`，交第 8 圈验收者复验。
- **对上一轮预期的核对**：（由第 8 圈验收者独立核对；本轮已自测三后端 `check`/`test`（`js: 24/24`, `native: 23/23`, `wasm-gc: 23/23`）/`moon info` `.mbti` 零分叉与 `bash scripts/ci.sh` 含 `core_browser_test` `1044/1044` 全绿）。
- **本轮预期与预计投入**：预期第 8 圈验收者在干净克隆独立复验 `580e47c` 后闭合 `DEF-04` 与 `DEF-05`，将 `m03-checks-open(down)` 从 `3` 降至 `2` 并推进 `next-step` 至 `M-03.2`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/evidence/cycle-8/repro-before-fix.log`、`docs/facet-core-spine/evidence/cycle-8/m03-1-fix-full-gates.log`、`docs/facet-core-spine/evidence/cycle-8/negative-self-check.log`、`docs/facet-core-spine/facet-core-spine-acceptance.md`（工作者提案段）、提交 `580e47c`。
- **本轮用量**：无。
- **活动墙钟**：~7 min。
- **下一步**：交由主 agent 派发第 8 圈验收者独立复验 `M-03.1`。

## c8-dispatch-acceptor · 主 agent（派发第 8 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-03.1` 续做检查点提交 `580e47c`（5 个文件，严守 `R-09`）与验收记录「工作者提案」齐全；派发第 8 圈验收者（模型 Gemini 4 Neon / High）独立复验 `DEF-04`/`DEF-05` 闭合与结构性收敛。
- **本轮用量**：无。
- **下一步**：等待第 8 圈验收者返回验收结论。


## c8 · 验收者（第 8 圈，复验 `M-03.1` 闭合 `DEF-04` / `DEF-05`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`不接受`（`DEF-04` 与 `DEF-05` 均经干净克隆独立复验确认完全闭合，但提交 `580e47c` 在 `src/core/root.mbt` 新增的初始渲染回滚分支引入 1 项阻塞实现缺陷 `DEF-06`；`m03-checks-open(down)` 维持 `3`，`cycle` 推进为 `8/6`，`M-03` 保持 `开放`，`next-step` 维持 `M-03.1`）。
- **对上一轮预期的核对**：
  1. 修复前基线 `d934c46` 稳定复现 `DEF-04` 与 `DEF-05` 红灯（`docs/facet-core-spine/evidence/cycle-8/repro-before-fix.log`），修复后 `src/core_browser_test/` 对应回归用例全绿且双层存活诊断严格归零：**命中**（核验 `repro-before-fix.log` 稳定复现 36 项失败、`negative-self-check.log` 两项负向变异均转红并还原全绿；在提交 `580e47c` 干净克隆 `/tmp/facet-accept-8` 独立复跑 `core_browser_test` `1044/1044` 全绿，且独立对抗探针 `P1`/`P2`/`P4`/`P5`/`P6`–`P10` 确认 `DEF-04` 与 `DEF-05` 全路径闭合，包括 `MutationObserver` 实测证明 `rx_list` 与 `rx_list_indexed` 纯行 `clear()` 均走 1 条 `MutationRecord` 的 O(1) `replaceChildren` 快路径）。
  2. `moon fmt --check ./src ./src/dom ./src/core ./src/core_browser_test`、三后端（`js`/`native`/`wasm-gc`）对 `./src/dom` 与 `./src/core` 的 `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致校验、`moon check --deny-warn --target js ./src/core_browser_test` 以及 `bash scripts/ci.sh` 全 6 道门禁全部退出码 `0`：**命中**（在 `/tmp/facet-accept-8` 独立复跑全部退出码 `0`，三后端单测 `js: 24/24`、`native: 23/23`、`wasm-gc: 23/23`，三后端 `.mbti` `diff -u` 零差异，`bash scripts/ci.sh` 全绿、`browser_smoke` `1/1`、`core_browser_test` `1044/1044`；`R-09` 核查 `d934c46..580e47c` 仅含 5 个允许文件、`src/core/` 零 `extern "js"`/零 `PathContext`/`hostPath`/AOP）。
  3. `m03-checks-open(down)` 从 `3` 降至 `2` 并推进 `next-step` 至 `M-03.2`：**未命中**（干净克隆独立对抗验证在 `src/core/root.mbt` 第 194–217 行检出阻塞缺陷 `DEF-06`：初始 `Root::render(view1)` 期间 `use_effect` 同步执行 `root.destroy(); root.render(view2)` 后，外层回滚分支未区分「无后继销毁」与「被新渲染取代」，无差别销毁属于活渲染 `view2` 的 `ReusableHandle`、释放 `view2` 的 `root_scope` 并清空 `error_handlers`/`attached`，导致 `P3a`/`P3b` 实测 `VIEW2:REUSE2` 退化为 `VIEW2:`；进度量维持 `3`）。
  - 投入与偏离核对：工作者实际墙钟 `~7 min` 处于预计 `5–8 min` 区间内且圆满闭合了 `DEF-04` 与 `DEF-05`；无协议偏离。
- **本轮预期与预计投入**：预期第 9 圈续用同一工作者（第 2/2 次续用）闭合 `DEF-06` 后：(1) 修复前基线 `580e47c` 稳定复现 `DEF-06` 红灯（日志落盘 `docs/facet-core-spine/evidence/cycle-9/repro-before-fix.log`），修复后 `src/core_browser_test/` 对应回归用例全绿且双层诊断严格归零；(2) `moon fmt --check`、三后端 `check`/`test`/`moon info` `.mbti` 零分叉与 `bash scripts/ci.sh` 全 6 道门禁退出码 `0`；(3) `m03-checks-open(down)` 从 `3` 降至 `2` 并推进 `next-step` 至 `M-03.2`。预计投入：工作者 `2–4 min`，验收者 `2–3 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/facet-core-spine-acceptance.md`（`DEF-04`/`DEF-05` 闭合归档与 `DEF-06` 缺陷卡片）、`docs/facet-core-spine/facet-core-spine.md`（状态头更新为 `cycle: 8/6`, `progress: 5, 5, 4, 0 || 5, 4, 2, 0 || 4, 3, 3`, `next-step: M-03.1`）；独立核验基于提交 `580e47c` 干净克隆 `/tmp/facet-accept-8` 完成并已清理临时目录。
- **本轮用量**：无。
- **活动墙钟**：~7 min。
- **下一步**：交回主 agent 按「派发一步」续用 `M-03.1` 工作者（第 2/2 次续用）闭合 `DEF-06`，随后派发第 9 圈验收者复验。

## c9-resume-worker · 主 agent（续用 `M-03.1` 工作者，第 2/2 次续用）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 8 圈验收结论为 `不接受`（`DEF-04`/`DEF-05` 已完全闭合，但提交 `580e47c` 在 `src/core/root.mbt` 引入阻塞缺陷 `DEF-06`），按「派发一步」续用同一 `M-03.1` 工作者（第 2/2 次续用）并转述验收记录中的「未闭合缺陷」与「下一步要达成的结果」。
- **本轮用量**：无。
- **下一步**：等待工作者提交闭合 `DEF-06` 的检查点与更新「工作者提案」。

## c9 · 工作者（`M-03.1` 续做，闭合 `DEF-06`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：先在修复前提交 `580e47c` 稳定复现 `DEF-06` 红灯（Chromium `16` 项失败），再以一等私有代次对象 `RenderGeneration { scope, reusables, attach_queue, alive }` 彻底隔离 `Root::render` 重入销毁与重渲染的代次归属（零 `.mbti` 变化），外层回滚仅清理失效代次而不触碰活后继 `view2`，并补齐 `6A`/`6B`(`v1_after`&`v1_before`)/`6C` 回归用例，提交检查点 `b316191`；`M-03` 按计划保持 `开放`，交第 9 圈验收者复验。
- **对上一轮预期的核对**：（由第 9 圈验收者独立核对；本轮已自测三后端 `check`/`test`（`js: 24/24`, `native: 23/23`, `wasm-gc: 23/23`）/`moon info` `.mbti` 零分叉与 `bash scripts/ci.sh` 含 `core_browser_test` `1108/1108` 全绿）。
- **本轮预期与预计投入**：预期第 9 圈验收者在干净克隆独立复验 `b316191` 后闭合 `DEF-06`，将 `m03-checks-open(down)` 从 `3` 降至 `2` 并推进 `next-step` 至 `M-03.2`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/evidence/cycle-9/repro-before-fix.log`、`docs/facet-core-spine/evidence/cycle-9/m03-1-def06-full-gates.log`、`docs/facet-core-spine/facet-core-spine-acceptance.md`（工作者提案段）、提交 `b316191`。
- **本轮用量**：无。
- **活动墙钟**：~3 min。
- **下一步**：交由主 agent 派发第 9 圈验收者独立复验 `M-03.1`。

## c9-dispatch-acceptor · 主 agent（派发第 9 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-03.1` 续做检查点提交 `b316191`（5 个文件，引入 `RenderGeneration`，严守 `R-09`）与验收记录「工作者提案」齐全；派发第 9 圈验收者（模型 Gemini 4 Neon / High）独立复验 `DEF-06` 闭合。
- **本轮用量**：无。
- **下一步**：等待第 9 圈验收者返回验收结论。


## c9 · 验收者（第 9 圈，复验 `M-03.1` 闭合 `DEF-06`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`接受`（`DEF-06` 经干净克隆独立复验与 81 项真实 Headless Chromium 对抗探针确认彻底闭合、无新增阻塞缺陷；`m03-checks-open(down)` 从 `3` 降至 `2`，`cycle` 推进为 `9/6`，`M-03` 保持 `开放`，`next-step` 推进至 `M-03.2`）。
- **对上一轮预期的核对**：
  1. 修复前基线 `580e47c` 稳定复现 `DEF-06` 红灯（`docs/facet-core-spine/evidence/cycle-9/repro-before-fix.log`），修复后 `src/core_browser_test/` 对应回归用例全绿且双层存活诊断严格归零：**命中**（核验 `repro-before-fix.log` 稳定复现 16 项红灯；在提交 `b316191` 干净克隆 `/tmp/facet-accept-9` 独立复跑 `core_browser_test` `1108/1108` 全绿；另独立编写并执行 7 组真实 Headless Chromium 对抗探针 `accept9_browser_test` `A1`–`A7` 覆盖 3 代链式同步重入渲染、连通与离屏 `notify_attach()` `use_layout_effect` 重入销毁/重渲染、挂载后 `root.destroy()` `on_cleanup` 触发重渲染、`ReusableHandle` 内部组件 `use_effect` 触发重渲染、死代兄弟 `RxList` 与兄弟 `ref_el`/`use_layout_effect` 隔离、跨代 `on_error` 退订隔离及离屏重渲染后 `notify_attach()`，`81/81` 全绿且全部场景双层诊断严格归零）。
  2. `moon fmt --check ./src ./src/dom ./src/core ./src/core_browser_test`、三后端（`js`/`native`/`wasm-gc`）对 `./src/dom` 与 `./src/core` 的 `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致校验、`moon check --deny-warn --target js ./src/core_browser_test` 以及 `bash scripts/ci.sh` 全 6 道门禁全部退出码 `0`：**命中**（在 `/tmp/facet-accept-9` 独立复跑全部退出码 `0`，三后端单测 `js: 24/24`、`native: 23/23`、`wasm-gc: 23/23`，三后端 `.mbti` `diff -u` 零差异，`bash scripts/ci.sh` 全绿、`browser_smoke` `1/1`、`core_browser_test` `1108/1108`；`R-09` 核查 `580e47c..b316191` 仅含 5 个允许文件、基线起全量仅含 27 个允许文件、`src/core/` 零 `extern "js"`/零 `PathContext`/`hostPath`/AOP）。
  3. `m03-checks-open(down)` 从 `3` 降至 `2`（闭合 `DEF-06`）并推进 `next-step` 至 `M-03.2`：**命中**。
  - 投入与偏离核对：工作者实际墙钟 `~3 min` 符合预计 `2–4 min` 且全部预期命中；无协议偏离。
- **本轮预期与预计投入**：预期第 10 圈（`M-03.2`）：(1) `src/core_browser_test/` 新增的 200 步确定性种子纯行与混合行（含嵌套 `RxList` 与 `ReusableHost` 跨行搬移）随机混合差分测试、3 类开发诊断负向篡改捕错测试全部通过，`list.clear()` 与 `root.destroy()` 后双层存活诊断严格归零，且负向自查日志落盘至 `docs/facet-core-spine/evidence/cycle-10/`；(2) `moon fmt --check`、三后端 `check`/`test`/`moon info` `.mbti` 逐字节一致校验、`./src/core_browser_test` JS 检查及 `bash scripts/ci.sh` 全 6 道门禁全部退出码 `0`（`R-09` 零越界）；(3) `m03-checks-open(down)` 从 `2` 降至 `0`、`R-03` 标为 `已退休`、`M-03` 标为 `已完成`，且全任务最终核验全部通过，状态头推进至 `已完成`。预计投入：工作者 `8–12 min`，验收者 `4–6 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/facet-core-spine-acceptance.md`（`DEF-06` 闭合归档、`A1`–`A7` 对抗核验摘要与 `M-03.2` 完成条件）、`docs/facet-core-spine/facet-core-spine.md`（状态头更新为 `cycle: 9/6`, `progress: 5, 5, 4, 0 || 5, 4, 2, 0 || 4, 3, 3, 2`, `next-step: M-03.2`）；独立核验基于提交 `b316191` 干净克隆 `/tmp/facet-accept-9` 完成并已清理临时目录。
- **本轮用量**：无。
- **活动墙钟**：~5 min。
- **下一步**：交回主 agent 派发新工作者执行 `M-03.2`。

## c10-dispatch-worker · 主 agent（派发工作者 `M-03.2`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 9 圈验收结论为 `接受`（`DEF-06` 已闭合，`m03-checks-open(down): 2`，`next-step: M-03.2`）；已核对状态头与验收记录一致，派发新工作者（模型 Gemini 4 Neon / High）执行最终步 `M-03.2`。
- **本轮用量**：无。
- **下一步**：等待工作者完成 `M-03.2` 检查点提交、标 `M-03` 为 `待审` 与写入「工作者提案」。


## c10 · 工作者（`M-03.2`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：完成 `M-03.2`（新增 `src/core_browser_test/rx_list_fuzz.mbt`，包含确定性 PRNG 驱动的 200 步纯 `rx_list` + 200 步 `rx_list_indexed` 差分套件、200 步混合 11 类行形态 + 嵌套 `RxList` + `ReusableHost` 跨行/跨列表搬移综合差分套件、开发诊断 4 类 DOM 篡改负向捕错与关闭零开销验证，并顺带修复 `src/core_browser_test/main.mbt` 中 `js_set_dirty_*` 脏写辅助使其真正作用于真实 DOM 元素），提交检查点 `1441233`；完成 2 项负向变异红灯自查与全量三后端/CI 门禁验证（`core_browser_test` `1235/1235` 全绿、`R-09` 严守），将 `M-03` 标为 `待审`。
- **对上一轮预期的核对**：（由第 10 圈验收者独立核对；本步自测已通过全部 `M-03` 与全任务门禁：`moon fmt --check`、三后端 `moon check --deny-warn`/`moon test`（`js: 24/24`、`native: 23/23`、`wasm-gc: 23/23`）/`moon info` `.mbti` 逐字节一致、`bash scripts/ci.sh` 全 6 道门禁含 `core_browser_test` `1235/1235`、两项负向变异自查转红与还原全绿）。
- **本轮预期与预计投入**：预期第 10 圈验收者在提交 `1441233` 的干净克隆完成 `M-03` 与全任务最终独立核验后，将 `m03-checks-open(down)` 降至 `0`、退休 `R-03`、标 `M-03` 为 `已完成` 并将任务状态推进至 `已完成`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/evidence/cycle-10/full-verification.log`、`docs/facet-core-spine/evidence/cycle-10/negative-mutation-check.log`、`docs/facet-core-spine/facet-core-spine-acceptance.md`（工作者提案段）、提交 `1441233`。
- **本轮用量**：无。
- **活动墙钟**：~9 min。
- **下一步**：交由主 agent 派发第 10 圈验收者执行 `M-03` 与全任务最终独立验收。

## c10-dispatch-acceptor · 主 agent（派发第 10 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-03.2` 检查点提交 `1441233`（2 个测试文件，严守 `R-09`）与验收记录「工作者提案」齐全，`M-03` 已标 `待审`；派发第 10 圈验收者（模型 Gemini 4 Neon / High）执行 `M-03` 与全任务最终独立核验。
- **本轮用量**：无。
- **下一步**：等待第 10 圈验收者返回最终验收结论。


## c10 · 验收者（第 10 圈，全量核验 `M-03.2` 与 `M-03`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`不接受`（工作者 `1441233` 新增的 200 步纯行/混合行随机差分测试与 4+1 类开发诊断篡改测试及 `P2`–`P5` 独立对抗探针全部通过，但独立对抗验证检出 1 项阻塞实现缺陷 `DEF-07`；`M-03` 从 `待审` 恢复为 `开放`，`m03-checks-open(down)` 维持 `2`，`cycle` 推进为 `10/6`，`next-step` 维持 `M-03.2`）。
- **对上一轮预期的核对**：
  1. `src/core_browser_test/` 新增的 200 步确定性种子纯行与混合行（含嵌套 `RxList` 与 `ReusableHost` 跨行搬移）随机混合差分测试、3 类开发诊断负向篡改捕错测试全部通过，`list.clear()` 与 `root.destroy()` 后双层存活诊断严格归零，且负向自查日志落盘至 `docs/facet-core-spine/evidence/cycle-10/`：**命中**（在提交 `1441233` 干净克隆 `/tmp/facet-accept-10` 独立复跑 `core_browser_test` `1235/1235` 全绿，核验 `negative-mutation-check.log` 两项负向变异自查成立，且独立对抗探针 `P2`–`P5` 覆盖顶层/Fragment 兄弟保留、双 `RxList` 重叠 `ReusableHandle` + 显式销毁、`rx_list_views`、受控 `<select>` + `rx_list` 选项及空/非空嵌套 `RxList` + `lazy` 重排全绿）。
  2. `moon fmt --check`、三后端（`js`/`native`/`wasm-gc`）对 `./src/dom` 与 `./src/core` 的 `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致校验、`./src/core_browser_test` JS 检查及 `bash scripts/ci.sh` 全 6 道门禁全部退出码 `0`（`R-09` 零越界）：**命中**（在 `/tmp/facet-accept-10` 独立复跑全部退出码 `0`，三后端单测 `js: 24/24`、`native: 23/23`、`wasm-gc: 23/23`，三后端 `.mbti` `diff -u` 零差异，`bash scripts/ci.sh` 6 道门禁全绿、`browser_smoke` `1/1`、`core_browser_test` `1235/1235`；`R-09` 核查 `b316191..1441233` 仅含 2 个测试文件、基线起全量仅含 28 个允许文件、`src/core/` 零 `extern "js"`/全 `src/` 零 `PathContext`/`hostPath`/AOP）。
  3. `m03-checks-open(down)` 从 `2` 降至 `0`、`R-03` 标为 `已退休`、`M-03` 标为 `已完成`，且全任务最终核验全部通过，状态头推进至 `已完成`：**未命中**（干净克隆独立对抗验证在 `src/core/rx_list.mbt` 与 `src/core/host.mbt` 检出阻塞缺陷 `DEF-07`：初始 `Root::render(v1)` 期间 `gen1.alive` 置 `false` 而 `host.destroyed` 仍为 `false` 的窗口内，`RxListHost` 10 处 patch/开发诊断检查仍查 `host.destroyed` 而非 `host.is_dead()`，导致 `P1` 向活代次 `v2` 误报 `RxListHost invariant broken`、`P1b` 无 `on_error` 时未捕获 `abort` 打断回滚并泄漏订阅与诊断计数，且同类 `FunctionHost`（6 处）与 `ComponentHost`（5 处）亦在失活窗口错误重算/续跑第 2 个 `use_effect`；因 `生命周期未闭合 · src/core` 在 `M-03` 复现，已将全仓代次存活判定结构性统一纳入 `M-03` 完成条件）。
  - 投入与偏离核对：工作者实际墙钟 `~9 min` 处于预计 `8–12 min` 区间内且 200 步差分与开发诊断测试质量扎实；无协议偏离。
- **本轮预期与预计投入**：预期第 11 圈续用 `M-03.2` 工作者（第 1/2 次续用）闭合 `DEF-07` 后：(1) 修复前基线 `1441233` 稳定复现 `DEF-07` 红灯（日志落盘 `docs/facet-core-spine/evidence/cycle-11/repro-before-fix.log`），修复后 `RxListHost`/`FunctionHost`/`ComponentHost` 非 `destroy()` 活性判定全部统一使用代次存活谓词且新增回归全绿、双层诊断归零；(2) `moon fmt --check`、三后端 `check`/`test`/`moon info` `.mbti` 零分叉与 `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`R-09` 零越界）；(3) `DEF-07` 闭合、`m03-checks-open(down)` 从 `2` 降至 `0`、`R-03` 标为 `已退休`、`M-03` 标为 `已完成`，且全任务最终核验通过、状态头推进至 `已完成`。预计投入：工作者 `3–5 min`，验收者 `3–4 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/facet-core-spine-acceptance.md`（`DEF-07` 缺陷卡片、同机制复现判断与结构性收敛完成条件）、`docs/facet-core-spine/facet-core-spine.md`（状态头更新为 `cycle: 10/6`, `progress: 5, 5, 4, 0 || 5, 4, 2, 0 || 4, 3, 3, 2, 2`, `next-step: M-03.2`，`M-03` 恢复为 `开放`）；独立核验基于提交 `1441233` 干净克隆 `/tmp/facet-accept-10` 完成并已清理临时目录。
- **本轮用量**：无。
- **活动墙钟**：~5 min。
- **下一步**：交回主 agent 按「派发一步」续用 `M-03.2` 工作者（第 1/2 次续用）闭合 `DEF-07` 并完成代次存活判定结构性收敛，随后派发第 11 圈验收者复验并完成全任务最终验收。

## c11-resume-worker · 主 agent（续用 `M-03.2` 工作者，第 1/2 次续用）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 10 圈验收结论为 `不接受`（200 步纯行/混合行差分与 4+1 类开发诊断测试全绿，但检出 1 项阻塞实现缺陷 `DEF-07` 并触发代次存活判定结构性收敛要求），按「派发一步」续用同一 `M-03.2` 工作者（第 1/2 次续用）并转述验收记录中的「未闭合缺陷」与「下一步要达成的结果」。
- **本轮用量**：无。
- **下一步**：等待工作者提交闭合 `DEF-07` 的检查点、重新标 `M-03` 为 `待审` 并更新「工作者提案」。


## c11 · 工作者（`M-03.2` 续做，闭合 `DEF-07`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：先在修复前提交 `1441233` 上稳定复现 `DEF-07` 全部 3 类红灯（`7A(P1)`/`7B(P1b)`/`7C(P6)` 共 `17` 项真实 Chromium 失败），随后完成 `RenderGeneration` 代次存活判定的结构性收敛：将 `RxListHost`、`FunctionHost` 与 `ComponentHost`（增私有 `render_gen` 字段，零 `.mbti` 变更）全部运行期活性检查统一收敛为 `is_dead()`（`self.destroyed || !self.render_gen.alive`），并加固 `schedule_element_refs` 代次守卫；静态核查确认 `src/core/rx_list.mbt` 与 `src/core/host.mbt` 除 `Host::destroy()` 幂等守卫与 `is_dead()` 定义外零散落 `.destroyed` 检查，提交检查点 `c6ba6c8`，全量三后端与 CI 门禁（`core_browser_test` `1272/1272`）全绿，将 `M-03` 重新标为 `待审`。
- **对上一轮预期的核对**：（由第 11 圈验收者独立核对；本轮已自测先红复现 `17` 项失败、静态机检零散落 `.destroyed`、三后端 `check`/`test`（`js: 24/24`、`native: 23/23`、`wasm-gc: 23/23`）/`moon info` `.mbti` 零 diff、`bash scripts/ci.sh` 全 6 道门禁含 `core_browser_test` `1272/1272` 与 `R-09` 审计全绿）。
- **本轮预期与预计投入**：预期第 11 圈验收者在提交 `c6ba6c8` 干净克隆独立复验后闭合 `DEF-07`、将 `m03-checks-open(down)` 降至 `0`、退休 `R-03`、标 `M-03` 为 `已完成` 并推进全任务终态至 `已完成`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/evidence/cycle-11/repro-before-fix.log`、`docs/facet-core-spine/evidence/cycle-11/full-verification.log`、`docs/facet-core-spine/facet-core-spine-acceptance.md`（工作者提案段）、提交 `c6ba6c8`。
- **本轮用量**：无。
- **活动墙钟**：~3 min。
- **下一步**：交由主 agent 派发第 11 圈验收者执行 `M-03` 复验与全任务最终独立验收。

## c11-dispatch-acceptor · 主 agent（派发第 11 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-03.2` 续做检查点提交 `c6ba6c8`（4 个文件，统一 `RenderGeneration` 代次存活谓词 `is_dead()`，严守 `R-09`）与验收记录「工作者提案」齐全，`M-03` 已重新标为 `待审`；派发第 11 圈验收者（模型 Gemini 4 Neon / High）执行 `DEF-07` 复验及全任务最终独立验收。
- **本轮用量**：无。
- **下一步**：等待第 11 圈验收者返回最终验收结论。

## c11 · 验收者（第 11 圈，复验 `DEF-07` 与全任务最终核验）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`不接受`（`DEF-07` 经干净克隆独立复现基线 `17` 项红灯与 `c6ba6c8` 全绿确认彻底闭合，结构机检确认零散落 `.destroyed` 活性绕过路径，`m03-checks-open(down)` 从 `2` 降至 `1`；但全任务最终独立对抗审查检出 1 项阻塞实现缺陷 `DEF-08`：`Q2c` 已销毁 `ComponentHost` 静默丢弃 `use_layout_effect` 返回清理闭包、`Q7` 死代 `v1` 尾随挂载从活 `v2` 窃取共享 `ReusableHandle`；`M-03` 恢复为 `开放`，`cycle` 推进为 `11/6`，`next-step` 维持 `M-03.2`）。
- **对上一轮预期的核对**：
  1. 修复前基线 `1441233` 稳定复现 `DEF-07` 红灯（`docs/facet-core-spine/evidence/cycle-11/repro-before-fix.log`），修复后 `RxListHost`/`FunctionHost`/`ComponentHost` 非 `destroy()` 活性判定统一使用代次存活谓词、新增回归全绿、双层诊断严格归零：**命中**（在提交 `c6ba6c8` 干净克隆 `/tmp/facet-accept-11` 临时检出 `1441233 -- src/core/` 独立复现完全一致的 `17` 项失败，恢复 `c6ba6c8` 后 `core_browser_test` `1272/1272` 全绿；静态 grep 核实零散落 `.destroyed` 活性检查；独立对抗探针 `Q1`/`Q2a`/`Q2b`/`Q3`/`Q4`/`Q5`/`Q6` 共 87 项断言全绿且双层诊断归零）。
  2. `moon fmt --check ./src ./src/dom ./src/core ./src/core_browser_test`、三后端（`js`/`native`/`wasm-gc`）对 `./src/dom` 与 `./src/core` 的 `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致校验、`moon check --deny-warn --target js ./src/core_browser_test` 及 `bash scripts/ci.sh` 全 6 道门禁全部退出码 `0`（`R-09` 零越界）：**命中**（在 `/tmp/facet-accept-11` 独立复跑全部退出码 `0`，三后端单测 `js: 24/24`、`native: 23/23`、`wasm-gc: 23/23`，三后端 `.mbti` `diff -u` 零差异，`bash scripts/ci.sh` 6 道门禁全绿、`browser_smoke` `1/1`、`core_browser_test` `1272/1272`；`R-09` 核查 `1441233..c6ba6c8` 仅含 4 个允许文件、基线起全量仅含 28 个允许文件、`src/core/` 零 `extern "js"`/全 `src/` 零 `PathContext`/`hostPath`/AOP）。
  3. `DEF-07` 闭合、`m03-checks-open(down)` 从 `2` 降至 `0`、`R-03` 标为 `已退休`、`M-03` 标为 `已完成`，且全任务最终核验通过、状态头推进至 `已完成`：**部分未命中**（`DEF-07` 已完全闭合且 `M-03` 检查项 3 验收通过，进度量 `2 -> 1`；但独立对抗验证 `accept11_browser_test` 检出阻塞缺陷 `DEF-08`：`Q2c` `ComponentHost::push_layout_cleanup`/`push_effect_cleanup` 在 `use_layout_effect` 同步自销毁后静默丢弃返回的 `Some(cleanup)`，`Q7` `mount_view`/`materialize_children_into`/`mount_static_array_host`/`mount_reusable_host` 未截断 `!ctx.gen.alive` 导致死代 `v1` 从活 `v2` 窃走共享 `ReusableHandle`；故 `M-03` 恢复为 `开放`）。
  - 投入与偏离核对：工作者实际墙钟 `~3 min` 符合预计 `3–5 min` 且圆满闭合 `DEF-07`；无协议偏离。
- **本轮预期与预计投入**：预期第 12 圈续用 `M-03.2` 工作者（第 2/2 次续用）闭合 `DEF-08` 后：(1) 修复前基线 `c6ba6c8` 稳定复现 `DEF-08` 红灯（`Q2c` 与 `Q7`，日志落盘 `docs/facet-core-spine/evidence/cycle-12/repro-before-fix.log`），修复后新增回归全绿、清理回调严格执行 `1` 次且双层诊断归零；(2) `moon fmt --check`、三后端 `check`/`test`/`moon info` `.mbti` 零分叉与 `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`R-09` 零越界）；(3) `DEF-08` 闭合、`m03-checks-open(down)` 从 `1` 降至 `0`、`R-03` 标为 `已退休`、`M-03` 标为 `已完成`，且全任务最终核验通过、状态头推进至 `已完成`。预计投入：工作者 `2–4 min`，验收者 `2–3 min`。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/facet-core-spine-acceptance.md`（`DEF-07` 闭合归档、`DEF-08` 缺陷卡片、结构性修改要求与 `accept11_browser_test` 核验摘要）、`docs/facet-core-spine/facet-core-spine.md`（状态头更新为 `cycle: 11/6`, `progress: 5, 5, 4, 0 || 5, 4, 2, 0 || 4, 3, 3, 2, 2, 1`, `next-step: M-03.2`，`M-03` 恢复为 `开放`）；独立核验基于提交 `c6ba6c8` 干净克隆 `/tmp/facet-accept-11` 完成并已清理临时目录。
- **本轮用量**：无。
- **活动墙钟**：~6 min。
- **下一步**：交回主 agent 按「派发一步」续用 `M-03.2` 工作者（第 2/2 次续用）闭合 `DEF-08`，随后派发第 12 圈验收者复验并完成全任务最终验收。

## c12-resume-worker · 主 agent（续用 `M-03.2` 工作者，第 2/2 次续用）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：第 11 圈验收确认 `DEF-07` 已彻底闭合（`m03-checks-open(down): 1`），但全任务最终对抗核验检出 1 项阻塞实现缺陷 `DEF-08`（`Q2c` 与 `Q7`），返回 `不接受`；按「派发一步」续用同一 `M-03.2` 工作者（第 2/2 次续用）并转述验收记录中的「未闭合缺陷」与「下一步要达成的结果」。
- **本轮用量**：无。
- **下一步**：等待工作者提交闭合 `DEF-08` 的检查点、重新标 `M-03` 为 `待审` 并更新「工作者提案」。


## c12 · 工作者（`M-03.2` 续做，闭合 `DEF-08`）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：先在修复前提交 `c6ba6c8` 上稳定复现 `DEF-08` 全部红灯（`8A(Q2c)`/`8B(Q2c)`/`8C(Q7 element_children & static_array)` 共 `14` 项真实 Chromium 失败），随后完成两项结构性闭合：(1) 在 `ComponentHost::push_layout_cleanup` 与 `push_effect_cleanup` 统一闭合 `self.destroyed == true` 时立即在 `without_owner` 下同步执行返回清理闭包（恰好 1 次）；(2) 在 `mount_view`、`materialize_children_into`、`mount_static_array_host` 与 `mount_reusable_host` 统一截断 `!ctx.gen.alive` 防止死代 `v1` 尾随挂载窃取活 `v2` 的共享 `ReusableHandle` 或执行尾随组件，提交检查点 `174a516`；全量三后端与 CI 门禁（`core_browser_test` `1322/1322`）全绿，将 `M-03` 重新标为 `待审`。
- **对上一轮预期的核对**：（由第 12 圈验收者独立核对；本轮已自测先红复现 `14` 项失败、结构守卫核实、三后端 `check`/`test`（`js: 24/24`、`native: 23/23`、`wasm-gc: 23/23`）/`moon info` `.mbti` 零 diff、`bash scripts/ci.sh` 全 6 道门禁含 `core_browser_test` `1322/1322` 与 `R-09` 审计全绿）。
- **本轮预期与预计投入**：预期第 12 圈验收者在提交 `174a516` 干净克隆独立复验后闭合 `DEF-08`、将 `m03-checks-open(down)` 降至 `0`、退休 `R-03`、标 `M-03` 为 `已完成` 并推进全任务终态至 `已完成`。
- **偏离说明**：无（`DEF-06 6B(v1_after)` 与 `6C` 中位于触发自销毁组件之后的尾随 `v1_reusable` 因 `Q7` 失活代次挂载截断而不再被挂载或触碰，已将对应断言更新为 `!is_mounted()`，前序已挂载的 `v1_reusable` 仍断言 `is_destroyed()`）。
- **证据位置**：`docs/facet-core-spine/evidence/cycle-12/repro-before-fix.log`、`docs/facet-core-spine/evidence/cycle-12/full-verification.log`、`docs/facet-core-spine/facet-core-spine-acceptance.md`（工作者提案段）、提交 `174a516`。
- **本轮用量**：无。
- **活动墙钟**：~3 min。
- **下一步**：交由主 agent 派发第 12 圈验收者执行 `DEF-08` 复验与全任务最终独立验收。

## c12-dispatch-acceptor · 主 agent（派发第 12 圈验收者）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：已核对 `M-03.2` 续做检查点提交 `174a516`（4 个文件，闭合 `DEF-08` `Q2c` 与 `Q7`，严守 `R-09`）与验收记录「工作者提案」齐全，`M-03` 已重新标为 `待审`；派发第 12 圈验收者（模型 Gemini 4 Neon / High）执行 `DEF-08` 复验及全任务最终独立验收。
- **本轮用量**：无。
- **下一步**：等待第 12 圈验收者返回最终验收结论。


## c12 · 验收者（第 12 圈，复验 `DEF-08` 与全任务最终验收）

- **模型与强度**：Gemini 4 Neon / High
- **结论**：`已完成`（`DEF-08` 经干净克隆先红复现 `14` 项失败与 `174a516` 全绿及独立对抗套件确认彻底闭合；`m03-checks-open(down)` 从 `1` 降至 `0`；`R-03` 标为 `已退休`（`risks: 5/5`）；`M-03` 标为 `已完成`（`milestones: 3/3`）；全任务最终核验涵盖 `R-01`..`R-09`、3 份核心目标验收契约、三后端零分叉与 `bash scripts/ci.sh` 全 6 道门禁全部通过；`cycle` 推进为 `12/6`，状态头更新为 `status: 已完成`、`next-step: 已完成`）。
- **对上一轮预期的核对**：
  1. 修复前基线 `c6ba6c8` 稳定复现 `DEF-08` 红灯（`Q2c` 与 `Q7`，日志落盘 `docs/facet-core-spine/evidence/cycle-12/repro-before-fix.log`），修复后新增回归全绿、清理回调严格执行 `1` 次且双层诊断归零：**命中**（在提交 `174a516` 干净克隆 `/tmp/facet-accept-12` 临时检出 `c6ba6c8 -- src/core/` 独立复现完全一致的 `14` 项红灯 `REPRO_EXIT_CODE=1`，恢复 `174a516` 后 `core_browser_test` `1322/1322` 全绿；另独立运行对抗套件 `accept12_browser_test` 与 `accept12b_browser_test` 覆盖离屏 `notify_attach()` `use_layout_effect` 自销毁、`RxListHost` 初始与动态行自清 `list.clear()`、父 `FunctionHost` `use_effect` 自卸载以及 `Q7` 跨 `Fragment`/`ContextProvider`/`Component::render`/`RxListHost` 四类容器截断与 `Context` 栈平衡，全部通过且双层存活诊断严格归零）。
  2. `moon fmt --check ./src ./src/dom ./src/core ./src/core_browser_test`、三后端（`js`/`native`/`wasm-gc`）对 `./src/dom` 与 `./src/core` 的 `moon check --deny-warn`/`moon test`/`moon info` `.mbti` 逐字节一致校验、`moon check --deny-warn --target js ./src/core_browser_test` 及 `bash scripts/ci.sh` 全 6 道门禁全部退出码 `0`（`R-09` 零越界）：**命中**（在 `/tmp/facet-accept-12` 独立复跑全部退出码 `0`，三后端单测 `js: 24/24`、`native: 23/23`、`wasm-gc: 23/23`，三后端 `.mbti` 零差异，`bash scripts/ci.sh` 6 道门禁全绿、`browser_smoke` `1/1`、`core_browser_test` `1322/1322`；`R-09` 核查 `c6ba6c8..174a516` 仅含 4 个允许文件、基线 `a0331b2..174a516` 全量仅含 28 个允许文件、`src/core/` 零 `extern "js"` 且非测试代码零中间派生 `RxList`、全 `src/` 零 `PathContext`/`hostPath`/`detachStyledChildren`/`listenerBoundArgs`）。
  3. `DEF-08` 闭合、`m03-checks-open(down)` 从 `1` 降至 `0`、`R-03` 标为 `已退休`、`M-03` 标为 `已完成`，且全任务最终核验通过、状态头推进至 `已完成`：**命中**。
  - 投入与偏离核对：工作者实际墙钟 `~3 min` 处于预计 `2–4 min` 区间内且三项预期全部命中；工作者将 `DEF-06 6B(v1_after)` 与 `6C` 尾随 `v1_reusable` 断言同步为 `!is_mounted()`（前序已挂载 `v1_reusable` 仍断言 `is_destroyed()`），经核查与 `DEF-08 / Q7` 失活代次挂载截断不变量完全一致，满足目的。
- **本轮预期与预计投入**：无（任务已进入终态 `已完成`）。
- **偏离说明**：无。
- **证据位置**：`docs/facet-core-spine/facet-core-spine-acceptance.md`（`DEF-08` 闭合归档与全任务最终核验摘要）、`docs/facet-core-spine/facet-core-spine.md`（状态头更新为 `status: 已完成`, `cycle: 12/6`, `milestones: 3/3`, `risks: 5/5`, `progress: 5, 5, 4, 0 || 5, 4, 2, 0 || 4, 3, 3, 2, 2, 1, 0`, `next-step: 已完成`，`R-03` 标为 `已退休`，`M-03` 标为 `已完成`）；独立核验基于提交 `174a516` 干净克隆 `/tmp/facet-accept-12` 与 `/tmp/facet-accept-12b` 完成并已清理全部临时目录。
- **本轮用量**：无。
- **活动墙钟**：~4 min。
- **下一步**：交回主 agent 按「运行记录」补充最终终止总结、向用户报告并执行队列接力条款。

## 终态总结（主 agent）

- **终止状态与原因**：`已完成`。全部 3 份核心目标验收契约、全部编号要求 `R-01`..`R-09`、全部 3 个里程碑（`M-01`..`M-03`）与全部 5 项风险（`R-01`..`R-05`）均在第 12 圈基于提交 `174a516` 的干净克隆上独立复验通过，双层存活诊断严格归零。
- **立项轮数、圈数与各里程碑最终状态**：
  - 立项轮数：`design-round: 1/3`（`d0` 修订、`d1` 通过）；
  - 圈数：`12` 圈（初始估算 `C = 6`，其中 `6` 圈为首做实现、`6` 圈为闭合独立对抗检出缺陷的续做收敛）；
  - 里程碑最终状态：`M-01` `已完成`（`c3`）、`M-02` `已完成`（`c6`）、`M-03` `已完成`（`c12`）；`milestones: 3/3`、`risks: 5/5`。
- **预期核对命中情况**：全流程共核对 `38` 条可二元判定预期（立项 2 条 + 12 圈 × 3 条），**命中 `32` 条**、**部分未命中 `1` 条**、**未命中 `5` 条**（未命中均来自独立对抗验证检出深层边界缺陷并推迟 1 圈验收）。
- **评审账本统计**：阻塞问题 `2` 项（`B-01`、`B-02`，均已 `closed`）、注意事项 `4` 项（`N-01`..`N-04`）、驳回 `0` 项、转换为立项期风险 `1` 项（`R-05`，已于 `d1` 退休）。
- **再入次数与原因**：`0` 次（`reentries: 0`）。
- **实现缺陷、验证缺口与结构性修改**：
  - 实现缺陷共 `8` 项（`DEF-01`..`DEF-08`，全部已闭合，逃逸类别均为 **B 类：用例不足**）；范围外验证缺口 `1` 项（MoonBit 1.0 下 `scripts/ci.sh` 传入 `./src` 不覆盖未导入子包，已登记交 `Q-06` 或后续 CI 修复，本任务全程显式检查全部子包）；
  - 机制·模块分布与完成的结构性修改：
    1. `多副本漂移 · src/dom`（`DEF-01`）：在 `src/dom/predicates.mbt` 建立目标无关单一事实源 `resolve_smart_attr_action` 统一 HTML/SVG 属性分派路由；
    2. `状态模型缺维度 · src/core`（`DEF-02`、`DEF-06`）：引入 `active_context_state` 严格隔离跨分支重入与嵌套 `Root::render` 的 `Context[T]` 栈；引入一等 `RenderGeneration` 载体彻底隔离跨代渲染的 `scope`/`reusables`/`attach_queue`；
    3. `生命周期未闭合 · src/core`（`DEF-03`、`DEF-04`、`DEF-05`、`DEF-07`、`DEF-08`）：完成四项结构性收敛——`StaticArrayHost::destroy(false)` 逐子销毁最新 DOM 区间；`RxListHost` 唯一守卫批量挂载入口 `mount_rx_list_rows_guarded` + 全链路 `Host::has_lifecycle_cleanup` 透传 + 唯一行销毁入口 `RxListHost::destroy_rows_and_dom`；`RxListHost`/`FunctionHost`/`ComponentHost` 全部运行期活性判定统一收敛至代次感知 `is_dead()`；`ComponentHost::push_layout_cleanup`/`push_effect_cleanup` 终态立即闭合且 `mount_view`/`materialize_children_into`/`mount_static_array_host`/`mount_reusable_host` 统一截断 `!ctx.gen.alive`。
- **进度量完整序列**：`m01-checks-open(down): 5, 5, 4, 0 || m02-checks-open(down): 5, 4, 2, 0 || m03-checks-open(down): 4, 3, 3, 2, 2, 1, 0`
- **主干既有缺陷及登记**：基线无既有源码缺陷；已登记 1 项范围外门禁缺口（`scripts/ci.sh` 单包 `./src` 不自动递归未导入子包，详见 `docs/facet-core-spine/facet-core-spine-acceptance.md`）。
- **对编号要求的取舍、理由与证据位置**：`R-01`..`R-09` 核心契约与质量要求零放宽；仅按 Task 降级分支允许的方式对静态类型 API 做具名拆分（`.text`/`.rx_text`、`.attr`/`.rx_attr`、`expose_to[H]`/`expose_to_rx[H]`、`lazy_component`/`lazy_component_with[P]`，登记于 `docs/facet-core-spine/facet-core-spine.md` `D-02`/`D-07` 与 `retro.md` `c6` 验收记录）。
- **各角色用量合计与实测单位成本（供下一任务估算引用）**：
  - Token/费用报告：执行环境不报告，均为「无」；付费验证硬预算已用量：`0 美元`（上限 `0 美元`）；
  - 主 agent（立项 + 再设计 2 轮）：合计 `~7 min`，均值 `~3.5 min/轮`；
  - 独立评审（首次立项 2 轮，运行期复评 `0` 次）：合计 `~8 min`，均值 `~4.0 min/轮`；复评次数与圈数之比 `0/12 = 0.00`；
  - 工作者（12 轮：6 次首做步 + 6 次缺陷修复续做）：合计 `~92 min`，总均值 `~7.7 min/轮`（首做步均值 `~11.3 min/步`，修复续做均值 `~4.0 min/轮`）；
  - 验收者（12 圈，每圈含干净克隆与对抗性 Headless Chromium 套件）：合计 `~63 min`，均值 `~5.3 min/圈`。
- **人工介入次数**：`0`。
- **对协议的改进建议（附证据）**：
  1. 建议仓库在 `Q-06` 或前置 CI 改进中更新 `scripts/ci.sh`，按 `src/*/moon.pkg` 自动遍历全部子包执行 `moon fmt --check`、`moon check --deny-warn` 与 `moon test`，避免根包尚未导入子包时漏检（证据：`c1` 验收者向 `src/dom/predicates.mbt` 注入语法错误后 `moon check ./src` 仍退出码 `0`）。
  2. 建议后续队列项（如 `Q-02`）在估算 `C` 时为每个涉及复杂状态/生命周期的里程碑额外预留 `1–2` 圈独立对抗收敛预算，并引用本任务实测单位成本（首做步 `~11 min`、续做修复 `~4 min`、对抗验收 `~5.3 min/圈`）（证据：本任务计划 `C = 6`，实测 `12` 圈，其中 `6` 圈为高价值对抗收敛）。
  3. 建议在后续同构渲染/生命周期任务中将「同步重入自销毁与渲染代次截断」直接列入初始验收不变量清单，前移发现窗口（证据：`DEF-04`..`DEF-08` 集中于 `c7`–`c12` 的对抗核验中暴露）。
