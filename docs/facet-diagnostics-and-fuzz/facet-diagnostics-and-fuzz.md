```text
status: 实现中
design-round: 1/3
cycle: 6/8
current-milestone: M-03
milestones: 2/3
risks: 4/5
progress: m03-checks-open(down): 5, 3, 0 || 5, 4, 2, 1, 0 || 3
reentries: 0
next-step: M-03.1：执行并行包边界终审（确认零越界与零 .mbti 漂移），合并最新 origin/main（git fetch origin && git merge origin/main，禁 rebase），复跑全套门禁（bash scripts/ci.sh + 显式子包门禁 + 受影响基础包三后端 ./src/dom ./src/core ./src/ssr），推送分支并完成 gh pr create --fill 与 gh pr merge --merge，标 M-03 为待审交验收者在 origin/main 干净克隆执行最终独立验收
```

# Facet 诊断硬化与双轨差分 Fuzz 验证套件 — 设计文档

## 1. 背景与基线

- **仓库基线**：
  - 分支与 worktree：隔离 worktree `/Users/camus/Work/fluxionlab/facet-diagnostics-and-fuzz`（分支 `facet-diagnostics-and-fuzz`，自 `origin/main` 切出）。
  - 初始 Git revision：`b8a5fd3afa067cfc47f921098bfd41254d983082`（`git diff --name-only origin/main..HEAD` 为空；仅新建本任务目录 `docs/facet-diagnostics-and-fuzz/`）。
  - 远端与 PR 工具：`origin` 为 `https://github.com/fluxionlab/facet.git`，`gh auth status` 已认证可用（`evidence/d0/baseline-slice.log`）。
- **已有能力与基线测试结果**（详见 `evidence/d0/baseline-slice.log`、`evidence/d0/audit-snapshot.log`）：
  - `Q-01`（`src/dom/`、`src/core/`、`src/core_browser_test/`）与 `Q-02`（`src/ssr/`、`src/hydration/`、`src/ssr_hydration_browser_test/`）已完成并合入 `main`。
  - `bash scripts/ci.sh` 基线全绿（总耗时 `1.07s`）：格式化、`.mbti` 零漂移、`moon check --deny-warn --target js ./src`、`src/ssr` 三后端（`native`/`js`/`wasm-gc` 各 `18/18`）、JS 单测及真实 Headless Chromium 3 套件共 `2044` 断言全部通过（`browser_smoke: 1`、`core_browser_test: 1322`、`ssr_hydration_browser_test: 721`）。
  - 显式三后端 `./src/dom ./src/core ./src/ssr` 各 `48/48` 通过；`./src/hydration` JS 单测 `1/1` 通过。
  - 上游 `@delta`（`/Users/camus/Work/fluxionlab/delta`）已核实具备全部 12 种 `RxList` 变更原语（`push`/`pop`/`shift`/`unshift`/`splice`/`set`/`reorder`/`swap`/`reposition`/`sort_self`/`clear`/`replace_data`）及 `Runtime::diagnostics()` / `RetainedDiagnostics::is_clean()`，无框架阻塞缺口。
- **当前缺口审计事实**（`evidence/d0/audit-snapshot.log`）：
  1. 现有 `src/core_browser_test/rx_list_fuzz.mbt` 仅覆盖单轨 CSR `RxListHost`，尚未建立独立可重放差分引擎 `src/fuzz/` 与多层复合（嵌套 `RxListHost` + 五态 `FunctionHost` + `AtomHost` + 跨行 `ReusableHost` + 动态 `Portal`）CSR × SSR/Hydrate 双轨差分套件 `src/fuzz_browser_test/`。
  2. `scripts/browser-test.mjs` 对单个浏览器套件有 `15000ms` 超时硬限（line 100），双轨 Fuzz 需控制列表界限与序列化开销以留出充足余量。
  3. 诊断与异常边界现状：`src/core/rx_list.mbt` 已在 `is_dev_diagnostics_enabled()` 下校验列表顺序与删除区间，但非列表根 Host 销毁路径（`Root::destroy`、`StaticHost`、`StaticArrayHost`）尚未在 `dev_diagnostics` 开启时检测根区间倒置，且 `src/core/host.mbt:24` `safe_delete_range` 在 `last` 位于 `first` 之前时直接调用 `document.createRange()` 会静默空操作而残留 DOM 节点；`src/core/root.mbt:183`（`Root::dispatch_error`）、`src/core/host.mbt:2038-2220`（`ComponentHost`/`FunctionHost`）与 `src/core/rx_list.mbt:568-636`（`RxListHost` 行渲染）尚未做回调异常隔离，抛错可能中断清理或造成双层存活泄漏。

## 2. 目标与完成定义

### 核心目标与编号要求对应表

| 编号 | 对应核心目标 | 要求摘要 | 确立方式 |
|---|---|---|---|
| **R-01** | 核心目标 1（承重） | 独立 `src/fuzz/`：纯确定性 PRNG、复合状态模型、参考模型（Oracle）与 `seed / step / op` 失败格式 | `moon test --target js ./src/fuzz` 确定性重放、操作/形态命中统计与负向失败格式断言 |
| **R-02** | 核心目标 1（承重） | 覆盖全部 5 类复合结构：嵌套 `RxListHost`、行内五态 `FunctionHost`、`AtomHost`、跨行 `ReusableHost`、动态 `Portal` | `src/fuzz/` 结构模型单测 + `src/fuzz_browser_test/` 真实 Chromium 32 种子双轨差分 |
| **R-03** | 核心目标 1（承重） | 覆盖全部 12 种 `RxList` 操作 + 行内 `Atom` 翻转；真实 Chromium ≥30 确定性种子，每种子 50–100 步 | `src/fuzz/` 操作分布单测 + `src/fuzz_browser_test/` 32 种子 × 60–100 步真实 Chromium 运行 |
| **R-04** | 核心目标 1（承重） | CSR × SSR/Hydrate 双轨同步差分（含 Portal 容器与初始零 `HydrationMismatch`）+ 负向 `seed/step/op` 校验 | `src/fuzz_browser_test/` 每步三方断言（`csr == hyd == oracle`）+ 负向注入测试 |
| **R-05** | 核心目标 1、2（承重） | 每轮 Fuzz 与每组硬化测试销毁后 `facet` 与 `@delta` 双层存活诊断归零且容器零残留节点 | 每轮末尾刚性断言 `get_retained_diagnostics(rt).is_clean() == true` 与容器 `child_count() == 0` |
| **R-06** | 核心目标 2（承重） | 开发诊断开关关闭时零额外状态驻留且跳过 `O(N)` 扫描；开启时精准捕获全类非法 DOM 篡改且后续会话可恢复 | `src/fuzz_browser_test/` 开关关闭/开启正负向篡改 + 销毁后新会话恢复与归零断言 |
| **R-07** | 核心目标 2（承重） | 回调异常隔离清理与后续会话可恢复 + 对照 `fatalBugs*.spec.tsx` 深水区边界回归（排除 AOP/`Form`） | `src/fuzz_browser_test/` 回调异常与 `fatalBugs` 回归断言；若命中核心缺口先红后绿修复 |
| **R-08** | 核心目标 3（承重） | 严守并行 worktree 包边界（禁触 `style`/`style_dom`/`dom_state`/根 `.mbti`/队列文档）；基础包修复须先红后绿且三后端零退化 | `git diff --name-only` 审计 + 显式三后端 `./src/dom ./src/core ./src/ssr` 与既有浏览器全套复验 |
| **R-09** | 核心目标 3（承重） | 全门禁通过、合入 `origin/main`、`gh pr create --fill` + `gh pr merge --merge` 及 `origin/main` 干净克隆验收 | `bash scripts/ci.sh` + 显式子包门禁 + PR 合入后干净克隆全绿验证 |

### 完成定义

全部 3 份核心目标验收契约通过，全部风险（`R-01`..`R-05`）标为 `已退休`，全部里程碑（`M-01`..`M-03`）标为 `已完成`，且最后一个里程碑在 `origin/main` 干净克隆上复验退出码 `0`。

## 3. 决定登记

- **D-01（独立子包划分与并行隔离策略）**
  - **结论**：新建 `src/fuzz/`（纯确定性差分引擎、Oracle、结构化 DOM 序列化器与失败诊断格式，附带 `moon test` 单测）与 `src/fuzz_browser_test/`（`pkgtype(kind: "executable")`，自动纳入 `scripts/browser-test.mjs`）；默认只改动 `src/fuzz/`、`src/fuzz_browser_test/` 与 `docs/facet-diagnostics-and-fuzz/`。仅当 Fuzz 或硬化复现真实打出 `src/core/`、`src/ssr/`、`src/hydration/`（或最小 `src/dom/` 异常捕获原语）的深水区 Bug 时，在提交先红后绿最小回归测试后实施最小根因修复，同步保证三后端与既有浏览器测试零退化。严禁触碰 `src/style/`、`src/style_dom/`、`src/dom_state/`、根包 `src/moon.pkg`/`src/pkg.generated.mbti` 与主仓库队列文档。
  - **理由**：契合 Q-05 并行 worktree 边界条款，避免与并行推进的 Q-03/Q-04 产生包级或 `.mbti` 合并冲突，同时保持 Fuzz 模型可脱离浏览器在 `moon test` 中高速自检。
  - **证据位置**：`docs/facet-roadmap/facet-roadmap.md` Q-05 正文、`scripts/browser-test.mjs:27-49`。
  - **被否替代方案**：把双轨 Fuzz 直接塞进 `src/core_browser_test/` 或 `src/ssr_hydration_browser_test/`（违反 Q-05 独立 `src/fuzz/` + `src/fuzz_browser_test/` 交付要求且不利于回归隔离）。
  - **错误返工后果**：越界触碰其它子包或根包 `.mbti` 将导致与 Q-03/Q-04 合并冲突或违反 `R-08`。

- **D-02（双轨完全状态隔离 + 单一确定性操作流驱动）**
  - **结论**：每个 Fuzz 种子构建三套完全独立的状态实例——`OracleState`（纯 MoonBit 参考模型）、CSR 轨道（独立 `@delta.Runtime`、外/内层 `RxList`、`Atom`、独立 `ReusableHandle`、独立主容器与 Portal 槽位容器）与 SSR/Hydrate 轨道（独立 `@delta.Runtime`、同初值 `RxList`/`Atom`、独立 `ReusableHandle`、独立主容器与 Portal 槽位容器）。SSR/Hydrate 轨道先调用 `@ssr.render_to_string`，将 `html` 与各 `portals[k].html` 写入 Hydrate 容器，再用 `@hydration.hydrate_root(..., options=HydrateOptions::new(portals=..., on_mismatch=...))` 激活，断言初始 `0` 条 `HydrationMismatch` 且初始 DOM 元素引用 100% 保持同一性；此后每步对三方施加同一个 `FuzzOp`。
  - **理由**：`src/core/reusable.mbt:8-14` 显示 `ReusableHandle` 内部维护可变 `host : ReusableHost?`，不可跨双轨共享；独立 `Runtime` 也保证两条轨道的 `RetainedDiagnostics` 独立严格归零，互不掩盖泄漏。
  - **证据位置**：`src/core/reusable.mbt:8-14`、`src/hydration/pkg.generated.mbti:19-24`。
  - **被否替代方案**：双轨共享同一 `@delta.Runtime` 或 `RxList`/`ReusableHandle`（会导致 `ReusableHandle` 抢占同一 `ReusableHost` 实例并混叠诊断计数）。
  - **错误返工后果**：导致虚假双轨分歧或漏检单轨泄漏，需重写双轨驱动器。

- **D-03（5 类复合结构 × 12 种 `RxList` 操作的有界随机状态机）**
  - **结论**：外层 `RxList[OuterRow]` 每行同时组合：① `row_id` 与行内 `Atom[String]`（驱动 `AtomHost` 文本与动态属性）；② 行内 `Atom[Int32]` 驱动的五形态 `FunctionHost`（`0: Empty`、`1: Text`、`2: Single Element`、`3: Multi-node Fragment`、`4: 嵌套内层 RxList[InnerItem]`，内层列表混合单元素 `CompactElementHost` 行与动态/多节点行）；③ 顶层 `reusable_owner : Atom[Int32]` 控制的跨行搬移 `ReusableHost`（值为持有行 `row_id` 或 `-1` 暂存卸载，行内 `FunctionHost` 响应切换挂载点，每步验证轨道内 `ReusableHost` 内部 DOM 元素 `same_element` 同一性及输入框值保留）；④ 顶层固定槽位池（2 个槽位 `p0`/`p1`，各自有 `portal_owner : Atom[Int32]` 与内容 `Atom[String]`，确保同一时刻每槽位至多被 1 行挂载，天然杜绝非法 `DuplicatePortalKey` 并支持跨行/显隐/行删插的动态挂载卸载）。
  - 操作生成器采用纯确定性 32 位 PRNG（Mulberry32 / Xorshift32），覆盖全部 12 种 `@delta.RxList` 方法（外层与内层列表均执行：`push`、`pop`、`shift`、`unshift`、`splice` 含负/越界整型索引、`set`、`reorder`、`swap`、`reposition`、`sort_self`、`clear`、`replace_data`）以及行内 `Atom` 翻转（文本、五形态切换、Reusable 跨行搬移、Portal 槽位切换与内容更新）。为匹配 `15s` Chromium 超时预算，设定外层列表软上限 `MAX_OUTER = 12`、内层列表软上限 `MAX_INNER = 6`，达到上限时收敛至删除/替换/重排/翻转操作。
  - **理由**：完整覆盖 Q-05 规定的全部 5 类复合结构与 12 种列表操作，同时严格满足 SSR `Portal` 唯一键契约与浏览器超时安全界限。
  - **证据位置**：`src/ssr/ssr.mbt:1158-1165`（`DuplicatePortalKey`）、`evidence/d0/audit-snapshot.log`（12 种 `@delta.RxList` 原语及 `timeout: 15000`）。
  - **被否替代方案**：每行无限制随机分配同名 `portal_key` 或无上限增长列表（前者触发预期外的 `DuplicatePortalKey` 中断 SSR，后者触发 Chromium `15s` 超时）。
  - **错误返工后果**：随机树状态失控或 SSR 报错，需重构模型与 Oracle。

- **D-04（结构化 DOM 规范化序列化与精确 `seed / step / op` 失败诊断）**
  - **结论**：在 `src/fuzz/` 实现唯一的结构化 DOM 序列化器 `serialize_dom_snapshot(main_container, portal_containers)`：跳过注释锚点（`node_type == 8`）、忽略空文本节点、输出元素标签/类/`id`/`data-*` 属性与非空文本及所有 Portal 槽位容器快照；`OracleState::expected_snapshot()` 产出逐字节同格式字符串。每步断言 `csr == oracle && hyd == oracle`，失败时输出 `seed=<seed> step=<step> op=<op_desc> ...` 并记录期望与双轨实测差异；通过负向注入单测与浏览器用例验证报告器能拒绝篡改并精确打印 `seed / step / op`。
  - **理由**：CSR 与 SSR/Hydrate 虽在正常路径应一致，但跳过纯内部注释节点（如 `<!--root-->` / `<!--facet:*-->`）而保留完整语义 DOM 结构（元素、属性、文本与 Portal 容器）既能严格捕获所有节点错位/遗漏/重复/属性错误，又能与纯内存 `OracleState` 逐字比对。同时单独保留对 Hydration 零 `facet:*` 残留注释（由现有 `hydrate_root` 与 `dev_diagnostics` 校验）及初始匹配零漂移的断言。
  - **证据位置**：`src/core_browser_test/rx_list_fuzz.mbt:38-90`（已有结构化序列化范式）。
  - **被否替代方案**：直接比较 `innerHTML` 字符串（会因内部注释锚点命名差异如 `<!--computed node-->` 与 `<!--empty-->` 造成误报，且无法与无 DOM 的 `OracleState` 直接等价比对）。
  - **错误返工后果**：产生大量假阳性或漏检属性/Portal 结构差异。

- **D-05（32 种子 × 60–100 步默认矩阵与开关交替验证）**
  - **结论**：`src/fuzz_browser_test/` 默认运行 **32 个不同确定性种子**（`seed = 1..32`）：其中 `28` 个种子运行 `60` 步、`4` 个高压力种子运行 `100` 步（覆盖 50–100 步全区间，满足 `≥ 30` 种子要求）；偶数种子开启 `set_dev_diagnostics_enabled(true)`（兼作全过程不变量零误报校验），奇数种子关闭 `set_dev_diagnostics_enabled(false)`（兼作关闭开关正确性与零额外状态驻留校验）；全 32 种子每轮结束后开启/核对双层存活诊断归零（关闭 `retained_diagnostics` 的专门零驻留用例置于 `M-02`）。
  - **理由**：满足 Q-05「至少 30 个不同确定性种子、50–100 步」刚性要求，同时把 Chromium 执行总时长控制在 `≤ 5s`（留出 `3×` 以上安全余量）。
  - **证据位置**：`evidence/d0/baseline-slice.log`（基线 3 套件 2044 断言仅 `1.07s`）、`scripts/browser-test.mjs:100`（`15000ms` 超时）。
  - **被否替代方案**：每种子跑 500 步或 100 个种子（显著增加逼近 15s 超时的风险而无额外结构覆盖收益）。
  - **错误返工后果**：触发 `browser-test.mjs` 超时导致 CI 红灯。

- **D-06（开发诊断开关硬化与 DOM 边界篡改捕获设计）**
  - **结论**：
    1. 关闭诊断路径：`set_dev_diagnostics_enabled(false)` 与 `disable_retained_diagnostics()` 下运行复合渲染、变更与销毁，断言 `get_retained_diagnostics(rt)` 中 `facet` 计数均为 `0`（零额外追踪状态驻留）、正常操作零误报、人为篡改 DOM 时跳过 `O(N)` 扫描不报错；
    2. 开启诊断路径：`set_dev_diagnostics_enabled(true)` 下覆盖 5 类人为 DOM 篡改（`RxListHost` 相邻/跨行乱序、行节点移至 `<!--rx list-->` 锚点之后、多节点行 `last_node` 移至 `first_node` 之前、行节点外部移除，以及非列表 `StaticHost` Fragment / `StaticArrayHost` 根区间 `last_node` 移至 `first_node` 之前的边界倒置），验证注册 `Root::on_error` 时上报清晰错误、未注册时抛错，同时严格区分两类恢复契约：
       - **已捕获路径（注册 `Root::on_error`）与非 `@delta::flush` 路径（如 `Root::destroy` 期间未注册 `on_error` 抛错）**：不触发 `@delta::flush` 逃逸，销毁受损 `Root` 后在**同一 `@delta.Runtime`** 上新建 `Root` 并执行后续 `Atom`/`RxList` 响应式更新完全可恢复且双层存活诊断归零；
       - **未注册 `Root::on_error` 且 `abort` 故意逃逸 `@delta::flush` 路径**（如无监听器时 `RxListHost::on_change` 触发 `abort` 报告非法篡改）：MoonBit JS 下 `abort` 跳过外层 `defer` 与 `@delta::flush` 的 `flushing = false` 复位（`delta/src/core/runtime.mbt:1710,1755,1853,2535-2551`），验证外层捕获该异常并销毁受损 `Root` 后双层存活诊断归零，并在独立新 `@delta.Runtime` + 新 `Root` 上完全可恢复正常会话；
    3. 非列表根区间倒置检测架构：保持热路径 `StaticHost` 与 `StaticArrayHost` **零新增 `Root` 字段开销**（遵守项目画像 §3.1），直接在持有 `self : Root` 的 `Root::destroy` 入口（调用 `h.destroy(false)` 之前，仅当 `is_dev_diagnostics_enabled() == true` 时）校验 `h.first_node()` 可经 `next_sibling` 到达 `h.last_node()`，覆盖 `StaticHost` Fragment、`StaticArrayHost` 及全部其它根 Host；检测到倒置时调用 `self.dispatch_error("DOM boundary broken: ...")`，若无监听器则在完整执行完 `h.destroy(false)` 与 `gen.dispose()` 之后再 `abort(msg)`（确保零泄漏）。同时加固 `safe_delete_range(first, last)`：当 `first` 不可经 `next_sibling` 到达 `last` 时显式移除 `first` 与 `last`（而非任由 `Range.deleteContents()` 静默空操作残留 DOM）。
  - **理由**：完整覆盖 `axii/__tests__/listInvariant.spec.tsx` 与 `errorHandling.spec.tsx` 契约（含 `StaticArrayHost::destroy(false)` 不经过 `safe_delete_range` 的真实路径），不给热路径 `StaticHost` 增加任何字段开销，且如实对齐 MoonBit JS `abort` 与 `@delta::flush` 语义。
  - **证据位置**：`src/core/rx_list.mbt:407-520`、`src/core/host.mbt:24-41,415-441,1431-1443`、`src/core/root.mbt:347-368`、`src/dom/dom_js.mbt:321-335`、`delta/src/core/runtime.mbt:1710,1755,2535-2551`。
  - **被否替代方案**：仅在 `safe_delete_range` 中检测或向 `StaticHost` 新增 `root : Root` 字段（前者漏检 `StaticArrayHost`，后者违背画像 §3.1 热路径零冗余字段约束）。
  - **错误返工后果**：漏检 `StaticArrayHost` 根区间篡改，或误假设未捕获 `abort` 逃逸 `@delta::flush` 后同 `Runtime` 仍可响应式刷新导致 `M-02` 返工。

- **D-07（回调异常隔离清理与 `fatalBugs` 深水区硬化策略）**
  - **结论**：
    1. 在 `M-02` 建立真实 Headless Chromium 复现测试，覆盖全部 6 类回调异常场景：① `Root::on_error` 钩子自身抛错（不掩盖原始错误、不阻断后续监听器与外层 Portal `parent_error_root` 转发）；② `ComponentHost` 卸载中 `use_layout_effect` / `use_effect` / `on_cleanup` 回调抛错（仍继续其余兄弟清理、`detach_refs`、`comp_scope.dispose()`、`inner_host.destroy()` 且双层诊断归零）；③ `ComponentHost` 渲染/effect 抛错（不提交副作用、不泄漏 `comp_scope`/`Context`）；④ `FunctionHost` 重算/清理抛错（通过 `on_error` 隔离不逃逸 `@delta::flush`，不泄漏 `OwnerScope`/`Context`，同一 `Runtime` 后续正常重算与新 `Root` 完全可恢复）；⑤ `RxListHost` 行 `render` 回调抛错（覆盖初始挂载、`Splice`、`SetAt`、`ReplaceAll`，释放失败行的 `row_scope`/`idx_atom` 与本批已挂前序行，不破坏 `host.rows` 长度与 DOM 顺序不变量，通过 `on_error` 隔离不逃逸 `@delta::flush`，同一 `Runtime` 后续变更与新 `Root` 完全可恢复）；⑥ 以上全部场景在注册 `Root::on_error` 捕获后销毁均满足双层存活诊断严格归零且同一 `Runtime` 含后续响应式更新完全可恢复。
    2. 按 `R-08` 在 `src/dom/` 添加最小同构原语 `run_catching_abort(f : () -> Unit) -> String?`（`dom_js.mbt` 使用 JS `try/catch`，`dom_stub.mbt` 直接执行返回 `None`，保持 `src/core/` 零 `extern "js"` 且三后端通过），在 `src/core/root.mbt`、`src/core/host.mbt` 与 `src/core/rx_list.mbt` 做最小根因修复。**强制放置不变量**：因为 MoonBit JS 编译的 `defer` 无 `try/finally`，所有 `run_catching_abort` 调用**必须严格置于 `with_scope`、`untrack`、`with_context_env`、`enter_dep_probe` 与 `@delta::flush` 回调的最内层**，确保用户回调 `abort` 在离开任何栈帧/清理帧之前即被捕获转为 `String?`，绝不跳过任何外层 `defer` 或将 `@delta.Runtime::flushing` 锁死为 `true`。
    3. 对照 `fatalBugs*.spec.tsx` 选取全部适用于 `facet` 的高危深水区模式建立回归用例：F52（`ReusableHost` 在 `Fragment` 分支切换与 `RxList` 行移除中存活）、BUG 4a/4b（带前导兄弟的 `RxList` `sort_self` 与 `set(0)` 保持兄弟位置）、F33/F39/F46/F49（`<select>`/`<optgroup>`/`checkbox`/`range`/空值表单边界）、同步重入修改与自销毁。对原版依赖弱类型/AOP/`Form`（如小数 `splice` 索引 `0.5`、`as` AOP、`Form`）在 MoonBit 强类型下静态不可构造的条目，按降级分支以强类型整型负/越界索引等价覆盖，不引入无意义动态模拟。
  - **理由**：直接兑现 `R-07`（承重：核心目标 2）全部回调异常对象（含 `RxListHost`）与 `fatalBugs` 深水区回归，严守 `src/core/` 零 `extern "js"` 同构纪律，并从结构上杜绝 `abort` 逃逸导致 `@delta` `flushing` 锁死或 `Context`/`Scope` 栈泄漏。
  - **证据位置**：`src/core/root.mbt:183-197`、`src/core/host.mbt:2038-2220`、`src/core/rx_list.mbt:568-636`、`delta/src/core/runtime.mbt:1710,1755,2535-2551`、`/Users/camus/Work/axii/axii/__tests__/errorHandling.spec.tsx:159-171`、`fatalBugs13.spec.tsx`、`fatalBugs15.spec.tsx`。
  - **被否替代方案**：仅在测试层用 `js_run_catching` 包裹外层调用或遗漏 `RxListHost` 行渲染隔离（前者会跳过内层 `defer` 并锁死 `@delta.Runtime::flushing`，后者漏覆 `R-07` 必需成员）。
  - **错误返工后果**：异常发生后 `@delta` `OwnerScope`/`flushing` 或 `facet` Host 永久损坏，后续同 `Runtime` 会话静默失效。

- **D-08（显式子包门禁与 `origin/main` 合入验收规范）**
  - **结论**：因当前根包 `src/moon.pkg` 尚未导入各子包（归 `Q-06`），所有检查点与验收均须执行「`bash scripts/ci.sh` + 显式子包门禁」：
    - 基础集合：`moon fmt --check ./src/fuzz ./src/fuzz_browser_test`、`moon info ./src/fuzz ./src/fuzz_browser_test` + `git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`、`moon check --deny-warn --target js ./src/fuzz ./src/fuzz_browser_test`、`moon test --target js ./src/fuzz`。
    - 若改动触及 `src/dom/`、`src/core/`、`src/ssr/` 或 `src/hydration/`，额外执行 `native`/`js`/`wasm-gc` 三后端 `moon check --deny-warn` 与 `moon test` 于 `./src/dom ./src/core ./src/ssr`（及跨三后端 `.mbti` 零差异核对）、`--target js` 于 `./src/hydration` 与 `./src/core_browser_test ./src/ssr_hydration_browser_test`。
    - `M-03` 完成 `git fetch origin && git merge origin/main`（禁 rebase）、全门禁通过、推送分支、`gh pr create --fill` 与 `gh pr merge --merge`，验收者在 `origin/main` 干净克隆上复验全绿。
  - **理由**：避免 MoonBit 1.0 单包 `./src` 漏检未导入子包的编译警告、格式偏差或 `.mbti` 漂移（沿用 `Q-01`/`Q-02` 复盘教训）。
  - **证据位置**：`scripts/ci.sh:12-46`、`docs/facet-core-spine/retro.md`（范围外门禁缺口记录）。
  - **被否替代方案**：只跑 `bash scripts/ci.sh` 而不显式检查 `./src/fuzz`（可能漏掉 `src/fuzz` 单元测试或未生成 `.mbti`）。
  - **错误返工后果**：在 `Q-06` 聚合根包时才暴露 `src/fuzz` 警告或 `.mbti` 漂移。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖决定 | 消除方式与分支 | 状态 |
|---|---|---|---|---|
| **R-01** | `@delta` 是否缺少 Q-05 所需 12 种 `RxList` 原语或诊断接口，`gh`/Chromium 环境是否就绪（立项期义务） | `D-01`、`D-03`、`D-08` | 立项期核查 `delta/src/list/pkg.generated.mbti`、`delta/src/core/pkg.generated.mbti`、`gh auth status` 与基线 `bash scripts/ci.sh`。全部就绪（见 `evidence/d0/baseline-slice.log`、`audit-snapshot.log`）。 | **已退休**（`d0`） |
| **R-02** | 5 类复合结构 × 12 种操作 × CSR/Hydrate 双轨差分是否会打出 `src/core/`、`src/ssr/` 或 `src/hydration/` 未知深水区边界 Bug | `D-01`、`D-02`、`D-03` | `M-01` 竖切先跑通 5 种子再扩至 32 种子（60–100 步）；实证 32 种子（`2080` 步、外层 `879` + 内层 `455` 全 12 操作与 5 形态全覆盖）双轨差分 `0` 分歧、`0` 漂移、`0` `dev_errors`、`0` 存活残留，未触发基础包 Bug。 | **已退休**（`c2`） |
| **R-03** | 32 种子 × 60–100 步双轨差分 + 硬化测试在 Headless Chromium 中是否会逼近 `scripts/browser-test.mjs` 的 `15000ms` 超时 | `D-03`、`D-05` | `M-01.1` 5 种子实测 `42.7–43.3 ms`，`M-01.2` 32 种子（`28×60 + 4×100` 步）干净克隆独立 Chromium 实测 `151.8–152.6 ms`（含负向注入总计 `168.8–169.5 ms`，宿主墙钟 `205.9–206.7 ms`），远低于 `5000ms` 目标与 `15000ms` 硬限。 | **已退休**（`c2`） |
| **R-04** | `src/core/` 非列表根 DOM 边界破坏（`Root::destroy` + `safe_delete_range`）与 6 类回调异常（`on_error`/`ComponentHost`/`FunctionHost`/`RxListHost`）修复是否在 `native`/`js`/`wasm-gc` 三后端或 `@delta` 栈帧清理引入副作用 | `D-06`、`D-07` | `M-02` 已按先红后绿纪律在 `src/dom/` 新增三后端同构 `run_catching_abort` 并在 `src/core/` 完成最小根因修复（`StaticHost`/`StaticArrayHost` 零新增字段、`core`/`ssr` 零 `extern "js"`、闭合 `DEF-01..04`）；第 6 圈干净克隆独立复验三后端 `./src/dom ./src/core ./src/ssr` 各 `48/48` 且跨三后端 `.mbti` 零漂移，`bash scripts/ci.sh` 4 套件 `3418/3418` 全绿，96 条独立对抗探针全过，无副作用。 | **已退休**（`c6`） |
| **R-05** | 并行任务 `Q-03`/`Q-04` 先行合入 `main` 后，本分支合入 `origin/main` 与 PR 合并是否出现冲突或越界改动 | `D-01`、`D-08` | `M-03.1` 审计 `git diff --name-only` 严守目录白名单，执行 `git merge origin/main`（禁用 rebase）解决任何共享台账并集，重跑全门禁后 `gh pr create --fill` + `gh pr merge --merge`，由验收者在 `origin/main` 干净克隆核验。 | 开放（`M-03` 退休） |

## 5. 验收契约

本任务准入分类为 **A 类**，全部 3 条核心目标均由确定性可执行命令与真实浏览器断言确立。

### 契约 C-01（对应核心目标 1：多层复合结构 CSR × SSR/Hydrate 双轨差分 Fuzz）

- **人口的权威来源**：
  - `src/fuzz/` 与 `src/fuzz_browser_test/` 中定义的全部 5 类复合结构（嵌套 `RxListHost`、五态 `FunctionHost`、`AtomHost`、跨行 `ReusableHost`、动态 `Portal`）、全部 12 种 `@delta.RxList` 操作、至少 30 个不同确定性种子（默认 32 种子 × 60–100 步）及负向失败报告注入用例。
- **信任基**：MoonBit 1.0 编译器与测试运行器、Node.js v26、Playwright Headless Chromium、仓库既有门禁 `scripts/ci.sh` 与 `scripts/browser-test.mjs`、`@delta.Runtime::diagnostics()`。
- **未知即失败**：任一操作分支未命中、任一种子任一步双轨或参考模型快照不一致、初始 `HydrationMismatch > 0`、`ReusableHost` 搬移丢失元素引用、负向注入未精确包含 `seed / step / op`、或任一轮销毁后 `is_clean() != true` / 容器子节点非 `0`，一律判失败。
- **残余容忍**（抄录自 Task 价值判断）：双轨 DOM 不一致容忍 `0`；初始 SSR/Hydrate 匹配漂移容忍 `0`；销毁存活残留容忍 `0`；编译警告与 `.mbti` 漂移容忍 `0`。
- **资格化方式**：正向运行全 32 种子（50–100 步）通过 + 负向注入（篡改 DOM / 期望模型）证明差分校验器拒绝不一致并精确输出 `seed / step / op`。
- **可执行命令清单与预期结果**：
  1. `moon fmt --check ./src/fuzz ./src/fuzz_browser_test` → 退出码 `0`
  2. `moon info ./src/fuzz ./src/fuzz_browser_test && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'` → 退出码 `0`
  3. `moon check --deny-warn --target js ./src/fuzz ./src/fuzz_browser_test` → 退出码 `0`
  4. `moon test --target js ./src/fuzz` → 退出码 `0`（全通过，验证 PRNG 确定性、12 操作与 5 形态全覆盖、Oracle 一致性及失败格式化器）
  5. `bash scripts/ci.sh` → 退出码 `0`（含 `[chromium] fuzz_browser_test: passed>0 failed=0`，覆盖 ≥30 确定性种子双轨差分、负向 `seed/step/op` 与每轮双层零残留）
- **立项期真实切片运行与单位成本**（`evidence/d0/baseline-slice.log`）：
  - 在当前基线切片（既有 `core_browser_test` 单轨 Fuzz + `ssr_hydration_browser_test` + `browser_smoke`，共 3 套件 2044 断言）上运行 `bash scripts/ci.sh`：通过 `2044`、失败 `0`、未知 `0`，实测总耗时 `1.07s`（单位成本 `~0.52 ms/断言`）。`src/fuzz` 与 `src/fuzz_browser_test` 尚未创建，作为 `M-01` 初始待建成员（`m01-checks-open = 5`）。

### 契约 C-02（对应核心目标 2：开发诊断开关零驻留、DOM 篡改捕获与回调异常/边界硬化）

- **人口的权威来源**：
  - `src/fuzz_browser_test/` 中全部诊断与硬化测试组：关闭开关零驻留组、开启开关全分支 DOM 篡改负向捕获组（含列表 4 类篡改 + 非列表 `Root::destroy` 对 `StaticHost` Fragment 与 `StaticArrayHost` 根区间倒置检测）、回调异常隔离清理与后续会话恢复组（`on_error` 钩子抛错、`ComponentHost` 清理/渲染/effect 抛错、`FunctionHost` 重算/清理抛错、`RxListHost` 初始挂载/`Splice`/`SetAt`/`ReplaceAll` 行渲染抛错，分别验证已捕获/非 `flush` 路径同 `Runtime` 含响应式更新可恢复与未捕获 `abort` 逃逸 `@delta::flush` 路径清理归零 + 独立新 `Runtime` 恢复）、以及 `fatalBugs*.spec.tsx` 适用边界回归组（`ReusableHost` 存活、带前导兄弟列表、表单控件边界、同步重入）。
- **信任基**：同 C-01。
- **未知即失败**：关闭开关仍有额外计数驻留或触发扫描、开启开关漏报任一构造篡改、任一回调异常导致清理中断/存活泄漏/后续会话不可恢复、或任一 `fatalBugs` 回归失败，一律判失败。
- **残余容忍**（抄录自 Task 价值判断）：存活残留容忍 `0`；篡改漏检容忍 `0`；编译警告与 `.mbti` 漂移容忍 `0`。
- **资格化方式**：每个开关与篡改/异常场景均含正向（正常行为无误报）与负向（人为篡改/抛错被精准捕获并恢复）双对照；若触及基础包修复须附先红后绿证据日志。
- **可执行命令清单与预期结果**：
  1. `bash scripts/ci.sh` → 退出码 `0`（`fuzz_browser_test` 全部诊断/篡改/异常恢复/`fatalBugs` 组 `failed=0`，`core_browser_test` ≥1322 与 `ssr_hydration_browser_test` ≥721 零退化）
  2. 若触及基础包：`for t in native js wasm-gc; do moon check --deny-warn --target $t ./src/dom ./src/core ./src/ssr && moon test --target $t ./src/dom ./src/core ./src/ssr; done` 与 `moon check --deny-warn --target js ./src/hydration && moon test --target js ./src/hydration` → 全部退出码 `0`，且 `src/core/` 与 `src/ssr/` 零 `extern "js"`。
- **立项期真实切片运行与单位成本**（`evidence/d0/baseline-slice.log`、`audit-snapshot.log`）：
  - 在当前基线运行显式三后端 `./src/dom ./src/core ./src/ssr` 各 `48/48` 通过、`./src/hydration` `1/1` 通过、`core_browser_test` 中既有列表诊断 5 分支通过（总耗时 `< 4s`）；已定位 `safe_delete_range` 与回调异常两处待验证缺口（列为 `R-04`，由 `M-02` 消除）。

### 契约 C-03（对应核心目标 3：并行隔离纪律与 PR 合入 `main` 干净克隆验收）

- **人口的权威来源**：本分支相对 `origin/main`（及任务基线 `b8a5fd3a`）的全部变更文件集合，以及合入后的 `origin/main` 干净克隆。
- **信任基**：`git`、`gh` CLI、仓库 `scripts/ci.sh` 与 `scripts/ensure-deps.sh`。
- **未知即失败**：出现任何位于 `src/style/`、`src/style_dom/`、`src/dom_state/`、根 `src/moon.pkg`、`src/pkg.generated.mbti` 或 `docs/facet-roadmap/` 的改动、基础包改动缺少先红后绿回归、PR 未合入 `main`、或 `origin/main` 干净克隆上任一门禁退出非 `0`，一律判失败。
- **残余容忍**：越界文件容忍 `0`；门禁失败与编译警告容忍 `0`。
- **资格化方式**：由验收者在 `origin/main` 独立 `/tmp` 干净克隆上执行完整命令集与 `git diff --name-only` 审计。
- **可执行命令清单与预期结果**：
  1. `git diff --name-only b8a5fd3afa067cfc47f921098bfd41254d983082..HEAD` → 零越界目录
  2. `git fetch origin && git merge-base --is-ancestor HEAD origin/main`（或合入 PR commit 位于 `origin/main`）→ 退出码 `0`
  3. 在 `origin/main` 干净克隆执行 `bash scripts/ci.sh` + 显式子包门禁（`./src/fuzz`、`./src/fuzz_browser_test` 及受影响基础包三后端）→ 全部退出码 `0`。
- **立项期真实切片运行与单位成本**（`evidence/d0/baseline-slice.log`）：
  - `git diff --name-only origin/main..HEAD` 为 `0` 文件，`gh auth status` 正常登录，`bash scripts/ci.sh` 实测 `1.07s`。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 覆盖要求 | 退休风险 | 进度量 | 估算圈数及依据 |
|---|---|---|---|---|---|---|
| **M-01** | 已完成 | 无 | `R-01..R-05`, `R-08`(部分) | `R-02`, `R-03` | `m01-checks-open(down)`（初值 `5`） | `3` 圈（2 步实现 + 1 圈预留深水区 Bug/对抗收敛；实测 `2` 圈完成） |
| **M-02** | 已完成 | `M-01` | `R-05..R-08` | `R-04` | `m02-checks-open(down)`（初值 `5`） | `3` 圈（2 步实现 + 1 圈预留异常恢复/三后端对抗收敛；实测 `4` 圈完成，闭合 `DEF-01..04`） |
| **M-03** | 开放 | `M-02` | `R-08`, `R-09` | `R-05` | `m03-checks-open(down)`（初值 `3`） | `2` 圈（1 步合并 `origin/main` + PR 合入 + 1 圈预留冲突/收尾） |

### M-01：竖切核心 — `src/fuzz/` 双轨差分引擎与 `src/fuzz_browser_test/` 32 种子复合 Fuzz

- **可观察结果**：`src/fuzz/` 提供确定性 PRNG、5 类复合结构模型、12 种操作生成器、Oracle、结构化 DOM 序列化器与 `seed/step/op` 失败格式化器；`src/fuzz_browser_test/` 在真实 Headless Chromium 中跑通 32 个确定性种子（60–100 步）CSR × SSR/Hydrate 双轨差分校验、负向失败诊断校验与每轮双层诊断归零；总运行耗时安全低于 `15s` 超时红线（目标 `≤ 5s`）。
- **进度量 `m01-checks-open(down)` 对应的 5 项完成条件**（初值 `5`）：
  1. `src/fuzz/` 包创建完成且 `moon test --target js ./src/fuzz` 全绿（覆盖 PRNG 确定性、12 操作与 5 形态全覆盖、Oracle 自洽与 `seed/step/op` 失败格式）；
  2. `src/fuzz_browser_test/` 竖切跑通 5 类复合结构（嵌套 `RxListHost`、五态 `FunctionHost`、`AtomHost`、跨行 `ReusableHost` 含元素引用同一性、动态 `Portal`）CSR × SSR/Hydrate 双轨差分与初始零漂移；
  3. 扩充至 ≥30（默认 32）个不同确定性种子（每种子 60–100 步，交替开关 `dev_diagnostics`），双轨 DOM 差异为 `0` 且每轮销毁后双层存活诊断严格归零；
  4. 负向注入测试验证人为制造双轨/模型不一致时准确捕获并输出精确 `seed / step / op` 复现信息，且 `fuzz_browser_test` Chromium 实测耗时 `< 10s`（目标 `≤ 5s`）；
  5. 全部显式子包门禁（`./src/fuzz`、`./src/fuzz_browser_test`）+ `bash scripts/ci.sh` 全绿，若 Fuzz 暴露基础包 Bug 已附先红后绿回归完成最小根因修复并通过三后端与既有浏览器全套。
- **验收命令**：契约 `C-01` 全部 5 条命令（若触及基础包，追加 `C-02` 三后端检查命令）。
- **初始步划分**：
  - `M-01.1`（竖切首步）：创建 `src/fuzz/` 全套核心模块与 `moon test` 单测 + 创建 `src/fuzz_browser_test/` 跑通 5 种子 × 60 步双轨差分并实测单种子耗时（验证 `R-03` 耗时模型）。
  - `M-01.2`（扩至全量 32 种子与收口）：扩充至 32 种子（28 × 60 步 + 4 × 100 步、交替开关 `dev_diagnostics`、含 `ReusableHost` 引用同一性 & 负向 `seed/step/op` 注入）、修复任何 Fuzz 打出的深水区 Bug，跑通全门禁并标 `M-01` `待审`。

### M-02：开发诊断开关零驻留、DOM 篡改捕获、回调异常恢复与 `fatalBugs` 深水区硬化

- **可观察结果**：在 `src/fuzz_browser_test/` 补齐开发诊断开关关闭零驻留、开启全分支 DOM 篡改捕获、回调异常隔离清理与后续会话恢复、以及 `fatalBugs*.spec.tsx` 深水区边界回归；对先红后绿证实的 `src/core/` / `src/dom/` 诊断或异常隔离缺口完成最小根因修复并通过三后端与全浏览器套件。
- **进度量 `m02-checks-open(down)` 对应的 5 项完成条件**（初值 `5`）：
  1. 关闭 `dev_diagnostics` / `retained_diagnostics` 零额外状态驻留、零误报且跳过 `O(N)` 扫描用例通过；
  2. 开启 `dev_diagnostics` 精准捕获列表 4 类 DOM 篡改 + 非列表 `Root::destroy`（`StaticHost` Fragment / `StaticArrayHost`）根区间倒置破坏（有/无 `on_error` 两种路径，且 `StaticHost`/`StaticArrayHost` 零新增 `Root` 字段、`safe_delete_range` 倒置不留残余 DOM），销毁后按 `D-06` 对应路径验证后续会话可恢复与双层归零；
  3. 全 6 类回调异常隔离清理与恢复用例通过（`on_error` 钩子抛错、`ComponentHost` `use_layout_effect`/`use_effect`/`on_cleanup`/render 抛错、`FunctionHost` 重算/清理抛错、`RxListHost` 初始挂载/`Splice`/`SetAt`/`ReplaceAll` 行渲染抛错，均满足 `run_catching_abort` 位于最内层不逃逸 `@delta::flush`、不泄漏 `facet`/`@delta` 且同一 `Runtime` 含后续响应式更新完全可恢复）；
  4. 对照 `fatalBugs*.spec.tsx` 的深水区回归用例全通过（`ReusableHost` in `Fragment`/`RxList` teardown、带前导兄弟 `RxList` `sort_self`/`set(0)`、`<select>`/`<optgroup>`/`checkbox`/`range`/空值表单边界、同步重入变更）；
  5. 全部显式子包门禁、三后端 `./src/dom ./src/core ./src/ssr`（零 `extern "js"` 于 `core`/`ssr`）与 `bash scripts/ci.sh` 全绿。
- **验收命令**：契约 `C-01` + 契约 `C-02` 全部命令。
- **初始步划分**：
  - `M-02.1`：实现诊断开关零驻留、全分支 DOM 篡改（含 `Root::destroy` 根区间倒置检测与 `safe_delete_range` 残余清理）与全 6 类回调异常（含 `RxListHost`）隔离清理恢复用例；对先红后绿复现出的核心缺口做最小根因修复（`src/dom/` 同构 `run_catching_abort` 置于最内层）并验证三后端全绿。
  - `M-02.2`：补齐 `fatalBugs*.spec.tsx` 典型深水区回归套件，完成全门禁与双层归零自查，标 `M-02` `待审`。

### M-03：并行边界终审、合入 `origin/main` 与干净克隆最终验收

- **可观察结果**：分支与最新 `origin/main` 清洁合并，包边界审计零越界，全门禁全绿，PR 创建并合入 `main`，验收者在 `origin/main` 干净克隆上复验全部契约全绿。
- **进度量 `m03-checks-open(down)` 对应的 3 项完成条件**（初值 `3`）：
  1. `git diff --name-only` 边界审计零越界（无 `style`/`style_dom`/`dom_state`/根 `.mbti`/队列文档改动）且 `.mbti` 零漂移；
  2. 完成 `git fetch origin && git merge origin/main`（禁用 rebase），全门禁（`bash scripts/ci.sh` + 显式子包 + 受影响基础包三后端）退出码 `0`；
  3. 完成 `gh pr create --fill` 与 `gh pr merge --merge`，验收者在 `origin/main` 干净克隆上运行全门禁全部通过。
- **验收命令**：契约 `C-01` + `C-02` + `C-03` 全部命令。
- **初始步划分**：
  - `M-03.1`：边界审计、`git merge origin/main`、全门禁复验、推送分支、`gh pr create --fill` + `gh pr merge --merge`，标 `M-03` `待审` 交验收者在 `origin/main` 干净克隆执行最终独立验收。

## 7. 估算与硬预算

- **预计总圈数**：`C = 8`（`M-01`: `3` 圈、`M-02`: `3` 圈、`M-03`: `2` 圈）。
- **估算依据（引用本项目 `Q-01` 与 `Q-02` 终止总结实测单位成本）**：
  - 首做步工作者墙钟：`~11–16 min/步`（`Q-01` `11.3 min`、`Q-02` `15.8 min`）；
  - 缺陷修复续做工作者墙钟：`~4–6 min/轮`（`Q-01` `4.0 min`、`Q-02` `6.2 min`）；
  - 验收者每圈干净克隆对抗核验墙钟：`~5.3–6.4 min/圈`；
  - 独立评审墙钟：`~4.0–4.5 min/轮`，历史复评频率 `0.00–0.09`；
  - 本机基线全门禁 `bash scripts/ci.sh` 实测 `1.07s`（`evidence/d0/baseline-slice.log`）；
  - 假设：5 个计划实现步各需 1 圈，另为 `M-01`（深水区双轨 Fuzz 打出基础包 Bug）、`M-02`（异常隔离与边界对抗收敛）与 `M-03`（合入 `origin/main` 收尾）共预留 3 圈收敛缓冲，合计 `8` 圈；下一次核对点为 `M-01` 完成时。
- **硬预算**（来源于 Task 价值判断，不随估算上调）：
  - **付费验证费用上限**：`0 美元`（已用量：`0 美元`）。
  - **单浏览器套件硬超时**（来源于 `scripts/browser-test.mjs:100`）：`15000ms`（设计目标 `≤ 5000ms`）。
