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

## c10 运行期复评结论：继续

- **独立源码与门禁核验事实**：
  - 亲自阅读 `src/ssr/ssr.mbt`、`src/hydration/hydration.mbt`、`src/core/hydrate.mbt`、`src/core/host.mbt`、`src/core/rx_list.mbt`、`src/core/reusable.mbt`、`src/core/ssr_hooks.mbt`、`src/ssr/ssr_test.mbt`、`src/ssr_hydration_browser_test/m03_tests.mbt`、`src/ssr_hydration_browser_test/main.mbt` 及只读参考 `/Users/camus/Work/axii/axii/__tests__/ssrHydrate.mismatch.spec.tsx`，并独立复跑 `bash scripts/ci.sh`（退出码 `0`：`suites=3 passed=2018 failed=0`，其中 `browser_smoke` `1/1`、`core_browser_test` `1322/1322`、`ssr_hydration_browser_test` `695/695`，`src/ssr/` `native`/`wasm-gc` 均 `17/17`）。
  - 核对 `src/core/host.mbt`（`mount_view_hydrate` + `hydrate_children_into`）与 `src/ssr/ssr.mbt`（`serialize_host_slot` + `serialize_children`）：全框架**有限且封闭的宿主位闭合锚点共 6 类**——`root`（已由 `finish_root` 覆盖）、`computed node`（已由 `facet:d` + `function_bounds` 闭合，`c9` 全绿）、`rx list item`（SSR 已有 `facet:r` 但未入边界栈）、`array item`（仅 `serialize_static_array_ssr` 引入）、`reusable`（仅未销毁 `Reusable` 引入）、`unhandledChild`（仅 `serialize_children` 7 个明确分支引入）。
- **历次预期核对与偏差审计**：
  - **上一圈预期（`c9` 验收者）**：预期本轮复评校准 `C`、明确裁定 `DEF-09` 的 `D-03`/`D-06` 有界结构口径、同步 `facet:r`/`facet:d` 正文并给出可一次收口的 `M-03.1` 最终步 → **命中**。
  - **历次核对（门禁类与推进类分开审视）**：门禁类预期 `c1..c9` **9/9 全部命中**；推进/对抗零缺陷预期在 `M-01`（4 圈闭合 `DEF-01`–`DEF-03`）与 `M-02`（3 圈闭合 `DEF-04`–`DEF-06`）均按结构性单源收口顺利完成；`M-03` 连续两圈（`c8`→`c9`）终验未命中且 `m03-checks-open` 停滞于 `2`，直接原因是 `c7` 仅局部引入 `facet:r`、`c9` 仅局部引入 `facet:d` + `function_bounds`，而未将同一平衡边界机制推广至全部 5 类非根宿主槽位。
  - **运行记录偏离与主 agent 决定审计**：`c1..c9` 期间工作者未向主 agent 触发新 `D-n` 决定；工作者在 `c7` 引入 `<!--facet:r-->`、在 `c9` 引入 `<!--facet:d-->` 作为内部 LL(1) 开括号，两者在匹配与自愈路径均 `0` 残留且完全服务 `D-03` 目标，本轮将其正式并入 `D-03` 统一 5 对平衡括号规范以消除文档漂移。
- **「复评与停止」两项核心问题裁定**：
  1. **当前完成条件是否仍能以有界工作达成？** **成立。** 宿主位闭合锚点全集严格封闭为上述 6 类（无第 7 类），`<!--facet:d-->` ↔ `<!--computed node-->` 已在 `c9` 真实 Chromium 验证 100% 闭合全部 `Dynamic` 漂移且不破坏 `CommentAnchorMissing`（`m03_tests.mbt:1783`）；将 5 类非根宿主槽位统一收口至单一事实源平衡括号表与单一 `CursorFrame` 通用边界栈，并在平衡深度扫描未命中闭合锚点（`bound == None`）时回退至既有 `CommentAnchorMissing` 不吞兄弟路径，经逐项推演可一次闭合 `DEF-09` 全部 11 项失败（`C9-1a..1d` + `C9-9/10/12/13/14/15`）并 100% 保留 `m03_tests.mbt:1745/1783/1846` 锚点缺失用例、`CompactElementHost` 零行注释及 RCDATA/RAWTEXT 零注释不变量；经 `rg` 盘点，既有单测中仅 `src/ssr/ssr_test.mbt` 13 处字面量快照受新增 `facet:a/u/c` 影响、`src/ssr_hydration_browser_test/` 0 处硬编码冲突。
  2. **按此继续推进是否仍是合理投入？** **成立。** 仅余 1 步结构性收口（工作者 `~10–14 min`）+ 1 圈干净克隆终验（验收者 `~5–6 min`）即可交付全部 3 项核心目标、退休 `R-05` 并完成 `Q-02`，无须再设计重开；硬预算（`0 美元`）严格保持零消耗。
- **本轮设计修订与状态头更新（先存快照 `evidence/snapshots/review-c9`）**：
  - 修订 `D-03`：正式确立 5 类非根宿主槽位 1:1 平衡 LL(1) 开闭括号文法（`facet:d`↔`computed node`、`facet:r`↔`rx list item`、`facet:a`↔`array item`、`facet:u`↔`reusable`、`facet:c`↔`unhandledChild`），配对映射表在 `src/core/` 单一事实源定义并跨包共享；明文维持 `CompactElementHost` 与普通元素零括号、RCDATA/RAWTEXT 零注释、激活后零 `facet:` 前缀残留注释（通用前缀机检）。
  - 修订 `D-06`：明确全 6 类宿主槽位统一通用边界栈自愈契约、`bound == None` 回退 `CommentAnchorMissing` 不吞兄弟契约，以及无槽位边界的元素展平兄弟有界契约。
  - 修订 `M-03` 与第 7 节估算：保留旧值 `C = 8`，按实测校准为 `C = 11`（`M-01` 4 圈 + `M-02` 3 圈 + `M-03` 4 圈含 `c10` 复评与 `c11` 终验）。
  - 状态头已通过 runner 推进至 `cycle: 10/11`、`next-step: M-03.1`（`status` 维持 `实现中`、`reentries: 0`），并更新 `facet-ssr-hydration-acceptance.md`「下一步要达成的结果」写明 `M-03.1` 的不变量、有界完成条件、3 条可二元判定预期与预计投入。
