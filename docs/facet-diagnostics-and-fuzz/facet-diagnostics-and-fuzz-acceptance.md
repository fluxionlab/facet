# 验收记录 — `facet-diagnostics-and-fuzz`

## 未闭合缺陷

第 4 圈（`M-02.1` 续做）独立验收结论：**`接受`**（`cycle` 推进至 `4/8`，`progress` 更新为 `m02-checks-open(down): 5, 3, 0 || 5, 4, 2`，`M-02` 按计划保持 `开放`，`next-step` 推进至 `M-02.2`）。

- 当前未闭合阻塞缺陷：**`0` 项**。
- 当前里程碑（`M-02`）已闭合缺陷卡片存档（第 3 圈检出，第 4 圈在 commit `28e05e1` / 代码提交 `1a2830f` 干净克隆 `/tmp/facet-accept-c4` 上经全门禁与 53 条新增对抗探针断言独立复验全部闭合）：
  - **`DEF-01`（已闭合 · `c4`）**：`生命周期未闭合 · src/core/rx_list.mbt`。`dev_diagnostics == false` 时单行及多行倒置多节点 `Fragment` 行 `splice`/`clear`/`root.destroy()` 零孤立 DOM 节点、零误差、双层归零（实测覆盖 `def01_single_frag`、`def01_multi_frag` 及独立对抗探针 `C4_PROBE_1` 3 行 `splice(0, 2)` 仅倒置末删行 `r1` 全部通过）。
  - **`DEF-02`（已闭合 · `c4`）**：`生命周期未闭合 · src/core/rx_list.mbt`。`RxListHost` 初始挂载/`Splice`/`SetAt`/`ReplaceAll`/Hydrate 行渲染抛错触发 `on_error` 同步调用 `root.destroy()` 时零回退 `EmptyHost` 泄漏、容器子节点归零、双层归零且同 `Runtime` 可恢复（实测覆盖 `def02_*` 及独立对抗探针 `C4_PROBE_2a/2b/2c` `FunctionHost`/`ComponentHost` `on_error` 同步销毁全部通过）。
  - **`DEF-03`（已闭合 · `c4`）**：`生命周期未闭合 · src/core/host.mbt`（含 `rx_list.mbt`、`portal.mbt`、`reusable.mbt` 同类路径）。未注册 `on_error` 时各 Host 挂载/附着 `abort` 回滚释放全部已分配 Host、绑定、监听器、Scope 与前序兄弟（实测覆盖 `def03_*` CSR+Hydrate 及独立对抗探针 `C4_PROBE_3` `FunctionHost` 重算分支切入 `div([SibOk, SibBoom])`、`C4_PROBE_4a/4b/4c` CSR/Hydrate `RxList` 与 Portal Hydrate 无 `on_error` 挂载 `abort` 全部通过）。

## 根因与范围

- **第 4 圈（`M-02.1` 续做）干净克隆独立复验事实**：
  - 独立干净克隆 `/tmp/facet-accept-c4`（commit `28e05e1`，确认 `1a2830f..28e05e1` 在 `src/` 下零差异）全套门禁一次全过：
    - `moon fmt --check ./src/dom ./src/core ./src/ssr ./src/hydration ./src/fuzz ./src/fuzz_browser_test`：退出码 `0`；
    - 三后端（`native`、`js`、`wasm-gc`）`moon check --deny-warn` + `moon test` + `moon info` + `.mbti` 零漂移于 `./src/dom ./src/core ./src/ssr`：各 `48/48` 通过；
    - `--target js` `moon info` + `.mbti` 零漂移 + `moon check --deny-warn` + `moon test` 于 `./src/hydration ./src/fuzz ./src/fuzz_browser_test`：`8/8` 通过；
    - `bash scripts/ci.sh`：退出码 `0`，4 套件 `3164/3164`（`browser_smoke=1`、`core_browser_test=1322`、`fuzz_browser_test=1120`、`ssr_hydration_browser_test=721`，既有 3 套件零退化）；
    - 独立 2 轮 Headless Chromium 计时：`fuzz_browser_test` 32 种子 `150.90–152.60 ms`（`4.72–4.77 ms/seed`），全套件页面总耗时 `190.10–192.40 ms`，宿主墙钟 `230.94–236.20 ms`，`pageErrors=[]`，远低于 `5000ms` 目标与 `15000ms` 硬限；
    - 静态与边界审计：`src/core/` 与 `src/ssr/` 零 `extern "js"` 声明、`StaticHost`/`StaticArrayHost` 零新增 `Root` 字段、`git diff --name-only b8a5fd3a..HEAD` 零越界目录。
- **独立对抗性探针复验（`/tmp/facet-accept-c4` 新增 53 条断言，运行结果 `1173/1173 failed=0`，已清理临时克隆）**：
  - `C4_PROBE_1`：`dev_diagnostics == false` 下 3 行多节点 `Fragment` 仅倒置末删行 `r1`（保持 `r0.first_node` 到 `r1.last_node` 可达）执行 `splice(0, 2)`，确认零孤立节点（仅余 5 节点）且销毁双层归零；
  - `C4_PROBE_2a/2b/2c`：`on_error` 同步调用 `root.destroy()` 扩展验证至 `FunctionHost` 初始挂载、`FunctionHost` 重算与 `ComponentHost` `use_effect`，均零泄漏、容器空且同 `Runtime` 可恢复；
  - `C4_PROBE_3`：`FunctionHost` 无 `on_error` 重算切换至 `div([SibOk, SibBoom])` 抛出未捕获 `abort`，销毁后容器空且双层归零；
  - `C4_PROBE_4a/4b/4c`：无 `on_error` 下 CSR `RxList`、Hydrate `RxList` 与 Hydrate `PortalHost` 挂载 `abort`，销毁后双层归零且同 `Runtime` 可恢复。
- **历史逃逸与复现记录（`M-02`）**：`DEF-01`..`DEF-03` 均属 `c3` 检出的 `B 用例不足`（`生命周期未闭合` · `src/core/rx_list.mbt` / `src/core/host.mbt`），已在 `c4` 按同类普查一次性闭合全部 CSR 与 Hydrate 入口，本圈无新缺陷或跨圈复现。
- **非阻塞范围外观察**：审计 `src/core/light_binding.mbt:79-81` 时注意到反应式属性/样式闭包求值位于 `rt.enter_dep_probe(deps)` / `rt.exit_dep_probe()` 之间（未归属 `R-07`/`DEF-03` 回调异常人口且当前树无受影响成员）；若后续 `M-02.2` 触发同类路径再按先红后绿处置。

## 下一步要达成的结果

- **归属里程碑与步**：`M-02` / `M-02.2`（`M-02` 最终收口步；完成后将设计文档中 `M-02` 状态标为 `待审` 交第 5 圈验收者执行 `M-02` 全量独立验收并退休 `R-04`）
- **要成立的不变量**：
  1. **`fatalBugs*.spec.tsx` 深水区边界回归全覆盖（`R-07`，排除已废弃 Component AOP 与 `Form`）**：
     - **F52（`ReusableHost` 存活）**：`ReusableHost` 在 `Fragment` 条件分支切换及 `RxList` 行卸载/重插（含单元素与多节点行）过程中保持同一真实 DOM 元素引用（`same_element == true`）及内部控件状态（如 `<input>` 值），不提前销毁内部组件状态，且在所属 `Root` / 组件销毁后彻底释放不泄漏；
     - **BUG 4a/4b（带前导/后置静态兄弟的 `RxList` 边界）**：同一父容器内 `RxList` 前后存在静态兄弟节点时，执行 `sort_self`、`set(0, ...)`、`reorder`、`splice`（含空列表插入/全删再插）、`clear` 与 `replace_data`（以及强类型负索引/越界整型索引等价边界），静态兄弟节点位置与顺序始终不被破坏，开启 `dev_diagnostics` 时零不变量误报；
     - **F33/F39/F46/F49（受控表单控件与值/约束边界）**：`<select>`（含 `<optgroup>` 与动态 `RxList` `<option>` 增删/默认选中）、`<input type="checkbox">` 响应式 `checked` 切换、`<input type="range">` `min`/`max`/`value` 约束顺序与边界值、以及空值/布尔文本归一化属性与表单值更新在真实 Chromium DOM 中表现精确；
     - **同步重入变更与自销毁**：在 `FunctionHost` / `RxListHost` / `ComponentHost` 回调或事件/响应式更新中触发同步重入状态修改或自销毁 `Root`，不崩溃、不出现陈旧节点或悬空订阅；
  2. **双层存活诊断严格归零与零容器残留（`R-05`）**：
     - 新增全部 `fatalBugs` 回归组结束后销毁所有 `Root` 并释放测试 `OwnerScope`，必须满足容器 `child_count() == 0` 且 `@core.get_retained_diagnostics(rt).is_clean() == true`。
  3. **先红后绿根因修复纪律与包边界（`R-08`）**：
     - 若上述任一 `fatalBugs` 深水区回归真实打出 `src/core/`、`src/ssr/`、`src/hydration/` 或 `src/dom/` 的既有缺陷，必须先将失败复现日志留档至 `evidence/cycle-5/`，再做最小根因修复并保证 `src/core/` 与 `src/ssr/` 零 `extern "js"`、`StaticHost`/`StaticArrayHost` 零新增 `Root` 字段及三后端零退化；严禁触碰 `src/style/`、`src/style_dom/`、`src/dom_state/`、根包 `src/moon.pkg`/`src/pkg.generated.mbti` 或主仓库队列文档。
  4. **`M-02` 全量门禁达标并标 `待审`**：
     - 运行 `M-02` 全部验收命令（契约 `C-01` + `C-02` 全套，含三后端 `./src/dom ./src/core ./src/ssr`、显式 JS 子包、`bash scripts/ci.sh` 与 Chromium 计时），留档至 `evidence/cycle-5/`，自查通过后将设计文档 `M-02` 标为 `待审`。
- **输入范围与判定标准**：
  - 在 `src/fuzz_browser_test/` 新增确定性 `fatalBugs` 深水区回归测试并纳入 `fuzz_browser_test` 入口；
  - `fuzz_browser_test` 在真实 Headless Chromium 中全绿（`passed > 1120, failed = 0`，总耗时 `< 10000ms`，目标 `≤ 5000ms`），`pageErrors = []`；
  - 全部 `C-01` + `C-02` 门禁退出码 `0`。
- **下一圈可二元判定的预期与预计投入**：
  1. 预期 1：`src/fuzz_browser_test/` 补齐 `fatalBugs` 全部 4 大类深水区回归用例（F52、BUG 4a/4b、表单控件约束边界、同步重入与自销毁，含强类型越界整型索引边界），在真实 Headless Chromium 中全部通过（`fuzz_browser_test: passed>1120 failed=0`，耗时 `< 5000ms`），每组结束后容器清空且双层存活诊断严格归零；
  2. 预期 2：全套 `C-01` + `C-02` 门禁（三后端 `./src/dom ./src/core ./src/ssr`、`--target js ./src/hydration ./src/fuzz ./src/fuzz_browser_test`、`.mbti` 零漂移、`bash scripts/ci.sh` 既有 3 套件零退化、`git diff --name-only b8a5fd3a..HEAD` 零越界目录）全部退出码 `0`（若暴露基础包 Bug 附 `evidence/cycle-5/` 先红后绿证据），设计文档中 `M-02` 标为 `待审`；
  3. 预计投入：新工作者 `1` 步（`~10–14 min`）+ 验收者 `1` 圈（`~5–6 min`）。

## 门禁

- **当前应红（待 `M-02.2` 新增验证）**：
  - `src/fuzz_browser_test/` 尚未覆盖 `fatalBugs*.spec.tsx` 深水区回归套件（F52 `ReusableHost` in `Fragment`/`RxList` teardown、BUG 4a/4b 带前导兄弟 `RxList` `sort_self`/`set(0)`、F33/F39/F46/F49 表单控件约束边界、同步重入变更与自销毁）。
- **本步完成应绿（`M-02` 待审全量门禁）**：
  - `moon fmt --check ./src/dom ./src/core ./src/ssr ./src/hydration ./src/fuzz ./src/fuzz_browser_test`
  - `moon info ./src/dom ./src/core ./src/ssr ./src/hydration ./src/fuzz ./src/fuzz_browser_test && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `for t in native js wasm-gc; do moon check --deny-warn --target $t ./src/dom ./src/core ./src/ssr && moon test --target $t ./src/dom ./src/core ./src/ssr; done`
  - `moon check --deny-warn --target js ./src/hydration ./src/fuzz ./src/fuzz_browser_test && moon test --target js ./src/hydration ./src/fuzz`
  - `bash scripts/ci.sh`（须包含 `[chromium] fuzz_browser_test: passed>1120 failed=0`，总耗时 `< 10000ms`）
  - 静态边界检查：`src/core/` 与 `src/ssr/` 零 `extern "js"`，`StaticHost`/`StaticArrayHost` 无新增 `Root` 字段，`git diff --name-only b8a5fd3afa067cfc47f921098bfd41254d983082..HEAD` 零越界目录
- **不得退化**：
  - `bash scripts/ci.sh` 中 `browser_smoke`（≥1）、`core_browser_test`（≥1322）、`ssr_hydration_browser_test`（≥721）、`fuzz_browser_test` 既有 1120 条断言全绿；
  - `./src/dom ./src/core ./src/ssr` 三后端（`native`/`js`/`wasm-gc`）全绿。

## 工作者提案

- **本步做了什么（`M-02.2`）**：
  1. 新增 `src/fuzz_browser_test/fatal_bugs.mbt`（`+210` 条真实 Headless Chromium 断言）并在 `src/fuzz_browser_test/main.mbt` 接入 `run_fatal_bugs_regression_suite`，完整覆盖 `axii/__tests__/fatalBugs*.spec.tsx` 适用深水区回归 4 大类（排除已废弃 Component AOP 与 `Form`）：
     - **F52 & F50（`ReusableHost` 存活）**：`Fragment` 条件分支切换（`A <-> B <-> A`）、`Fragment` 内 `RxList` 卸载/重挂、`RxList` 多节点 `Fragment` 行 `splice(0, 1)`、`CompactElementHost` 单元素行 `clear()`（`is_sole_content` 路径）、直接 `Reusable` 行 `replace_data`、祖先 `Context::provide` 可见性（F50）以及 SSR + Hydrate 下 SSR DOM 节点认领与搬移存活；全程断言 `same_element == true`、`<input>` 值保留、内部组件仅渲染一次且不在搬移时提前清理、`root.destroy()` 后清理恰好触发一次且双层归零；
     - **BUG 4a/4b + F22 + F47（带前导/后置静态兄弟的 `RxList` 与越界索引边界）**：在 `<h1>` 前导兄弟 + `RxList` + `<footer>` 后置兄弟下（同时覆盖 `CompactElementHost` 单元素行与多节点 `Fragment` 行及独占子列表对照），全覆盖 `sort_self`、`set(0, ...)`（含单元素列表）、`reorder`、`swap`、`reposition`、`splice`（空插/全删再插/负索引 `-1,-2,-100`/越界正索引 `999`/超大与负 `delete_count`）、`clear`、`replace_data` 及强类型 `set(-1 / len / len+5)` 越界拒绝保护；全程开启 `dev_diagnostics` 零误报且静态兄弟引用与首尾位置不变；
     - **F33 / F34 / F35 / F37 / F39 / F46 / F49（受控表单控件与值/约束边界 + SSR/Hydrate 对齐）**：`<select>` 内 `<optgroup>` + `RxList`/响应式 `<option value>`/`FunctionHost` 动态选项/响应式选项文本（F33/F37）、未受控与 `value_opt(None)`（F9）、`<select multiple>` 顺序无关 `select_values` 与响应式 `multiple`（F35/F39）、`<input type="checkbox">` 顺序无关 `checked` 与响应式 `rx_checked`（F39c/F49）、`<input type="range">` `value` 先于 `type`/`max`、响应式 `max`/`min`/`step` 变更与移除恢复及用户交互值不被覆盖（F39d/F46）、`<progress>`/`<meter>`/`<option>`/`<button>` 空值安全与回退（F49）、非祖先 `form` 属性关联（F34）、布尔/空值文本与布尔属性归一化，以及 `<select>/<optgroup>/checkbox/range` SSR + Hydrate 零漂移；
     - **同步重入变更与自销毁 + BUG 1a/1b/5**：`FunctionHost` 初始挂载 `use_effect` 与 `on_cleanup` 同步重入修改驱动 `Atom`、`FunctionHost`/`ComponentHost`（含根组件第 2 个 `use_effect`）同步自销毁、`RxListHost`（CSR 与 Hydrate）初始行 `use_effect`/`use_layout_effect` 同步重入 `push`/`clear`/`set` 与缓冲 patch 异常零泄漏、`RxList` 行自销毁、事件处理器自卸载与自销毁后同 `Root` 同步重渲染、`on_change`+`on_input` 并存（BUG 5）、以及 detached 容器挂载后在 `notify_attach` 前销毁不触发 `layoutEffect`/不重绑 `Ref`（BUG 1a/1b）。
  2. **先红后绿真实根因修复（2 处深水区 Bug，`evidence/cycle-5/red-repro.log` 实证 7 项红灯）**：
     - **`src/dom/dom_js.mbt`（`raw_remove_html_prop_or_attr`）**：当 `<input type="range">` 响应式移除 `min`/`max`/`step` 属性（如 `rx_attr_opt("min", Some("100") -> None)`）且用户未改写值时，同步复用 `raw_set_html_prop_or_attr` 的 `replayRange` 逻辑回放声明值（同时保护用户手选值不被覆写）；
     - **`src/core/rx_list.mbt`（`mount_rx_list_typed` & `mount_rx_list_typed_hydrate`）**：将 `list.on_change(...)` 提前至初始行挂载之前并采用惰性 `queued_patches : Array[ListPatch[T]]? = None`（零热路径分配）缓冲初始行 `render`/`use_effect` 同步触发的列表变更，待初始行与锚点提交后按 FIFO 回放，并在全部早退/异常/自销毁路径正确释放订阅，消除 CSR 与 Hydrate 双端初始挂载重入丢变更及后续不变量失步缺陷。
  3. **代码检查点提交**：`dfe07bdc030582f5c5f9e444337874ad587053fb`（`.mbti` 零漂移、`src/core/` 与 `src/ssr/` 零 `extern "js"`、`StaticHost`/`StaticArrayHost` 零新增 `Root` 字段、`git diff --name-only b8a5fd3a..HEAD` 零越界目录）。
- **实际投入**：活动墙钟 `~13 min`（命中预计投入 `~10–14 min`），付费验证费用 `0 美元`。
- **对照预期的完成情况**：
  1. 预期 1（补齐 `fatalBugs` 全部 4 大类深水区回归、`fuzz_browser_test: passed>1120 failed=0`、总耗时 `< 5000ms`、每组双层归零与容器清空）：**已达成** — `fuzz_browser_test: passed=1330 failed=0`（`+210` 断言），3 轮独立 Headless Chromium 计时页面总耗时 `217.2–226.5 ms`（32 种子 `163.8–171.0 ms`，宿主墙钟 `264.6–275.7 ms`，`pageErrors=[]`，见 `evidence/cycle-5/chromium-timing.json`），每组销毁后容器清空且双层存活诊断严格归零；
  2. 预期 2（全套 `C-01` + `C-02` 门禁退出码 `0`、基础包修复附先红后绿证据、设计文档 `M-02` 标为 `待审`）：**已达成** — 三后端（`native`/`js`/`wasm-gc`）`./src/dom ./src/core ./src/ssr` 均 `48/48` 通过，`--target js` `./src/hydration ./src/fuzz ./src/fuzz_browser_test` 零警告且 `8/8` 通过，`.mbti` 零漂移，`bash scripts/ci.sh` 全绿（4 套件 `3374/3374`，既有 3 套件 `1 / 1322 / 721` 零退化，见 `evidence/cycle-5/m02-2-gates.log`），先红后绿日志 `evidence/cycle-5/red-repro.log` 与负向自查日志 `evidence/cycle-5/self-check-negative.log` 齐全，已将设计文档中 `M-02` 标为 `待审`。
- **进度量的本步值及来源**：建议 `m02-checks-open(down)` 降至 **`0`**（5 项完成条件全达标：#1–#3 已于 `c4` 闭合，#4 `fatalBugs` 4 大类深水区回归与 #5 全套 `C-01`+`C-02` 门禁已于本步全绿，来源：`evidence/cycle-5/m02-2-gates.log`、`chromium-timing.json`、`red-repro.log`、`self-check-negative.log`；由第 5 圈验收者独立复验裁定）。
- **下一步提案及理由**：交第 5 圈验收者在干净克隆上执行 `M-02` 全量独立验收（契约 `C-01` + `C-02`）；通过后将 `M-02` 标为 `已完成`、退休风险 `R-04`（`risks: 4/5`），并将 `next-step` 推进至 `M-03.1`（并行边界终审、`git merge origin/main`、全门禁复验及 PR 合入 `main`）。
- **复评或换量提案**：无需复评；`M-02` 验收通过后按圈计划将进度量切换为 `m03-checks-open(down): 3`。
- **向主 agent 提过的问题及得到的回答**：无。
