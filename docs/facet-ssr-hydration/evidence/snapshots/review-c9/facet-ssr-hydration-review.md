# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | D-07 | D-07 将 render_to_string（及 render_to_string_el/render_to_string_stateless）声明为无 raise 错误通道的 -> SsrResult，但同段主张经 defer 保证“即使发生异常也能无条件销毁临时 OwnerScope、弹出 ContextFrame 与恢复 SSR 标志/样式桶，使 rt.diagnostics() 严格归零”，且 R-01/R-03/R-04 要求对非法/空 portal_key、重复 portal_key 与 RAWTEXT 终止序列（</style、</script 等）明确报错并在 native/js/wasm-gc 三后端及浏览器可执行套件中验证零残留。在 MoonBit 1.0 中，无 raise 签名只能通过 abort(...) 报错，而 abort 属于不可恢复 panic（不执行 defer 清理块，且在 native/wasm-gc 单测与 browser_test fn main 中无法捕获后继续校验 rt.diagnostics().is_clean()、is_ssr_mode()==false 与 Context::stack_depth()==0）；上游 @delta（Runtime::untrack/with_scope/without_owner）与 src/core（Context::with_value）均已专门采用 () -> R raise? 以支撑受检错误与 defer 清理。同类检查范围：D-07 全部 SSR 入口签名，以及 D-02（with_ssr_style_sink）与 D-04（with_ssr_mode）的闭包参数与返回类型是否支持 raise?。后果：1) 关键技术主张（异常时 defer 保证零残留）与函数签名直接矛盾；2) render_to_string 与 with_ssr_mode/with_ssr_style_sink 是跨 M-01/M-02/M-03 及下游 Q-03/Q-05/Q-06 的核心公开接口，若在 M-01 按无 raise 签名落地，验证报错与异常后零残留时将被迫破坏性变更跨里程碑公开签名并返工已完成里程碑与 .mbti。 | closed | d1: 修：在 D-07 定义 pub suberror SsrError 并将 render_to_string / render_to_string_el / render_to_string_stateless / assert_no_raw_text_terminator 统一改为 raise SsrError，同步将 D-02 with_ssr_style_sink 与 D-04 with_ssr_mode 统一改为 () -> R raise? + defer 无条件清理（对齐 @delta 与 Context::with_value，证据 evidence/d1/raise-defer-verification.log）。 |
| N-01 | d0 | note | D-06 | exit_element 清理游标之后未认领 Element/Text 节点并报告 OrphanNode 时，需豁免受控 <textarea>（经 FormBinding::StaticValue/RxValue* 渲染转义正文而 bp.children 为空）以及 dangerouslySetInnerHTML 元素的服务端 DOM 子节点，避免在 M-03 误报 OrphanNode 并清除合法初始内容。 | note | |
| N-02 | d0 | note | D-04 | LazyComponentWith::view 中的 is_ssr_mode() 分支应位于 component(name=self.name, fn(ctx) { ... }) 渲染闭包内部而非外层 view() 构造期，确保先构造 ViewNode 再调用 render_to_string 时同样不触发 ensure_started 并保持 ComponentHost + FunctionHost 边界对齐。 | note | |
| N-03 | d0 | note | 契约:1/2 | 验收契约 1 与 2 的静态 extern "js" 扫描正则 ^\s*(pub\s+)?extern\s+"js" 未覆盖 priv extern "js"；建议一并覆盖 priv（或匹配非注释行的 extern "js"）以与 Task 准入扫描口径完全一致。 | note | |
| B-02 | d1 | blocking | M-01 | M-01.1 明确要求工作者在 src/core_browser_test/ 补充 Portal 完整浏览器用例（且契约 3 第 195 行写明 ssr_hydration_browser_test 待 M-01.2 创建、契约 1 第 151 行将 src/core_browser_test/ 列为 Portal 断言人口），但这与 Task 明文约束 R-09（改动严格限定于 src/ssr/、src/hydration/、src/ssr_hydration_browser_test/、src/core/ 及 docs/facet-ssr-hydration/，范围外文件修改容忍为 0）、队列 Q-02 正文边界（不修改 src/core_browser_test/，仅同步通过既有 core_browser_test）以及本设计契约 3 第 4 条（git diff --name-only 允许前缀集合 {src/core/, src/ssr/, src/hydration/, src/ssr_hydration_browser_test/, docs/facet-ssr-hydration/}）直接冲突。同类检查范围：M-01.1 步划分、契约 1 人口权威来源、契约 3 切片说明中涉及 src/core_browser_test/ 与 src/ssr_hydration_browser_test/ 归属的所有位置。后果：若工作者按 M-01.1 修改 src/core_browser_test/，将在第 1 圈验收必然触发 R-09 与契约 3 第 4 条越界失败并被迫返工；须将 M-01.1 的真实 Chromium Portal 浏览器用例归属到允许目录 src/ssr_hydration_browser_test/（在 M-01.1 创建基础套件、M-01.2 扩展 SSR/Hydration 用例），保持 src/core_browser_test/ 只读作为零退化门禁。 | closed | d2: 修：统一 M-01.1、M-01.2、契约 1 与契约 3，在 M-01.1 创建允许目录 src/ssr_hydration_browser_test/ 承载真实 Chromium Portal 用例并在 M-01.2 扩展 SSR/Hydration 用例，保持 src/core_browser_test/ 严格只读仅作为零退化门禁，与 R-09 及契约 3 第 4 条完全一致。 |

## d0 首次立项评审结论：需要修订

- **评审四条件核验**：
  1. **条件 1（无未反驳阻塞问题）**：**不满足** — 存在 1 项阻塞问题 `B-01`（攻击对象：`D-07`，同类检查范围含 `D-02` `with_ssr_style_sink` 与 `D-04` `with_ssr_mode` 的 `raise?` 签名）。
  2. **条件 2（核心目标验收契约与编号要求确立方式齐全、残余容忍与 Task 一致）**：**满足** — 3 条核心目标各有完整 A 类验收契约，`R-01`..`R-09` 确立方式清晰，残余容忍与 Task「价值判断」逐项一致（`0`）。
  3. **条件 3（每份契约真实切片实测有计数与单位成本、估算基于实测并区分硬预算）**：**满足** — 已独立复跑验证基线（`fb8bde78`，`./src/dom ./src/core` 三后端 `23/23` 全绿，`bash scripts/ci.sh` 全绿 `1323/1323`，`src/core/` 零 `extern "js"` 声明，零外部 `ElementBlueprint` 字面量构造），5 次中位单位成本与 `Q-01` 实测参照有效，硬预算（`0 美元`）与估算（`C = 8`）分离。
  4. **条件 4（风险清单消除方式完备、立项期义务已退休、M-01 为竖切片）**：**满足** — `R-01`、`R-02` 实测证据核验成立，`R-03`..`R-05` 分别锚定 `M-01`..`M-03`；`M-01` 为 `Portal` + `core` + `ssr` + `hydration` + 真实 Chromium 的完整端到端竖切片。
- **独立核验事实**：
  - 源码与上游契约核验：`src/dom/pkg.generated.mbti`、`src/core/host.mbt`、`src/core/rx_list.mbt`、`src/core/lazy.mbt`、`src/core/root.mbt`、`src/core/context.mbt`、`src/core/diagnostics.mbt`、`delta/src/core/pkg.generated.mbti`（确认 `Runtime::untrack`/`with_scope`/`without_owner` 与 `Context::with_value` 均为 `() -> T raise?`）。
  - 实测命令：`moon check --deny-warn` + `moon test`（`js`/`native`/`wasm-gc` 三后端 `./src/dom ./src/core` 全部 `23/23` 通过），`bash scripts/ci.sh` 退出码 `0`（`suites=2 passed=1323 failed=0`）。
- **状态头更新**：`status` 保持 `立项中`，`design-round` 已通过 runner 更新为 `1/3`。请主 agent 进入 `d1` 再设计，一次闭合 `B-01`（含 `D-07`/`D-02`/`D-04` 同类位置）后重新提请独立评审；`N-01`..`N-03` 为注意事项，不阻塞通过。

## d1 首次立项评审结论：需要修订

- **上一轮 `open` 项核验（`node prompt/skill/cycle.mjs docs/facet-ssr-hydration diff design-d1`）**：
  - `B-01`（`D-07`，同类检查范围含 `D-02`、`D-04`）：**关闭成立**。`D-07` 已定义 `pub suberror SsrError` 并将 `render_to_string` / `render_to_string_el` / `render_to_string_stateless` / `assert_no_raw_text_terminator` 统一改为受检 `raise SsrError`，`D-02`（`with_ssr_style_sink`）与 `D-04`（`with_ssr_mode`）同步贯通 `() -> R raise?` 与 `defer` 无条件清理（且 `D-04` 明确 `is_ssr_mode()` 位于渲染闭包内）。经独立核验 `/Users/camus/Work/fluxionlab/delta/src/core/pkg.generated.mbti`（`CoreError`、`Runtime::untrack`/`with_scope`/`without_owner`、`OwnerScope::with_scope`）与 `src/core/context.mbt`（`Context::with_value` + `defer`），语义完全成立。
- **本轮新增阻塞问题**：
  - `B-02`（攻击对象：`M-01`，同类检查范围含 `契约 1` 与 `契约 3`）：`M-01.1` 明确要求修改 `src/core_browser_test/` 补充 `Portal` 完整用例，与 Task 明文约束 `R-09`（允许改动目录不含 `src/core_browser_test/`，范围外文件修改容忍 `0`）、队列 `Q-02` 正文边界及本设计 `契约 3` 第 4 条（`git diff --name-only` 允许前缀集合 `{src/core/, src/ssr/, src/hydration/, src/ssr_hydration_browser_test/, docs/facet-ssr-hydration/}`）直接冲突，按设计执行 `M-01.1` 将在首圈验收必然触发越界失败。
- **评审四条件核验**：
  1. **条件 1（无未反驳阻塞问题）**：**不满足** — `B-01` 已验证闭合，但存在新发现的明文约束冲突 `B-02`（`open`）。
  2. **条件 2（核心目标验收契约与编号要求确立方式齐全、残余容忍与 Task 一致）**：**满足**（`B-02` 修正时同步对齐 `契约 1` 与 `契约 3` 中 `src/core_browser_test/` 只读与 `src/ssr_hydration_browser_test/` 归属表述）。
  3. **条件 3（每份契约真实切片实测有计数与单位成本、估算基于实测并区分硬预算）**：**满足** — 已独立复跑当前基线 `fb8bde78cc33b397f8863cd885ecfaf8aab91fb5` 下 `bash scripts/ci.sh` 全 6 道门禁通过（`suites=2 passed=1323 failed=0`），并核对 `src/core/root.mbt`、`src/core/host.mbt`、`src/core/rx_list.mbt`、`src/core/reusable.mbt` 中全部边界注释锚点与 `D-03` 一致。
  4. **条件 4（风险清单消除方式完备、立项期义务已退休、M-01 为竖切片）**：**满足** — `R-01`、`R-02` 已退休（`risks: 2/5`），`R-03`..`R-05` 各有消除方式与分支；`M-01` 为端到端竖切片。
- **状态头更新**：`status` 保持 `立项中`，`design-round` 已通过 runner 更新为 `2/3`。请主 agent 进入 `d2` 再设计（先 `snapshot design-d2`），一次闭合 `B-02`（统一 `M-01.1`、`契约 1` 与 `契约 3` 中 `src/ssr_hydration_browser_test/` 归属并保持 `src/core_browser_test/` 只读）后再次提请独立评审。

## d2 首次立项评审结论：通过

- **上一轮 `open` 项核验（`node prompt/skill/cycle.mjs docs/facet-ssr-hydration diff design-d2`）**：
  - `B-02`（`M-01`，同类检查范围含 `契约 1` 与 `契约 3`）：**关闭成立**。`M-01.1`、`M-01.2`、`契约 1`（第 151 行）与 `契约 3`（第 195 行）已统一对齐：在允许目录 `src/ssr_hydration_browser_test/` 中于 `M-01.1` 创建基础浏览器套件承载 `Portal` 完整 Chromium 用例、于 `M-01.2` 扩展 SSR/Hydration 用例，`src/core_browser_test/` 严格保持只读作为零退化门禁。经全设计检索 `core_browser_test|ssr_hydration_browser_test` 核验无遗漏冲突，且已核对 `scripts/browser-test.mjs` 自动发现所有 `*_browser_test` 可执行套件并在页面壳中预置 `#app` 与 `#portal-root`。
- **评审四条件核验**：
  1. **条件 1（无未反驳阻塞问题）**：**满足** — 账本中全部阻塞项（`B-01`、`B-02`）经独立核验均已关闭，无开放阻塞项（`N-01`..`N-03` 为注意事项，不阻塞通过）。
  2. **条件 2（核心目标验收契约与编号要求确立方式齐全、残余容忍与 Task 一致）**：**满足** — 3 条核心目标各有完整 A 类验收契约（人口权威来源、信任基、未知即失败、残余容忍、可执行命令、资格化方式、切片实测齐全），残余容忍全项 `0` 与 Task「价值判断」逐项一致，`R-01`..`R-09` 确立方式明确且无范围冲突。
  3. **条件 3（每份契约真实切片实测有计数与单位成本、估算基于实测并区分硬预算）**：**满足** — 独立复跑基线 `fb8bde78cc33b397f8863cd885ecfaf8aab91fb5` 核验通过：`bash scripts/ci.sh` 全 6 道门禁通过（`suites=2 passed=1323 failed=0`），`./src/dom ./src/core` 在 `js`/`native`/`wasm-gc` 三后端 `moon check --deny-warn` 与 `moon test` 全部 `23/23` 通过；3 份契约 5 次中位单位成本（`0.181s`/`0.372s`/`0.790s`）与 `Q-01` 实测参照有效，估算 `C = 8` 与用户硬预算（`0 美元`）清晰分离。
  4. **条件 4（风险清单消除方式完备、立项期义务已退休、M-01 为竖切片）**：**满足** — `R-01`、`R-02` 立项期义务均已实测退休（`risks: 2/5`），`R-03`..`R-05` 分别锚定 `M-01`..`M-03` 并给出消除分支；`M-01` 为 `Portal` + `core` + `ssr` + `hydration` + 真实 Chromium 的完整端到端竖切片。
- **状态头与验收记录更新**：
  - 已通过 `prompt/skill/cycle.mjs` 将 `status` 更新为 `实现中`、`next-step` 更新为 `M-01.1`；
  - 已初始化 `docs/facet-ssr-hydration/facet-ssr-hydration-acceptance.md`，在「下一步要达成的结果」写明 `M-01.1` 的不变量、判定标准、可二元判定预期与预计投入。
