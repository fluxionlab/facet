# 验收记录：`facet-facade-and-benchmark`

## 未闭合缺陷

无（`cycle 2` 在 `adfd2ce` 干净克隆上独立复验通过 `M-02` 全部验收命令、契约 `C-02`、`M-01` 不得退化项及 5 项对抗性负向探针，0 实现缺陷，0 验证缺口）。

## 根因与范围

无（本圈无缺陷卡片；`M-02` 已标为 `已完成`，风险 `R-04` 已退休）。

## 下一步要达成的结果

- **归属**：里程碑 `M-03`，步 `M-03.1`（退休风险 `R-05`，覆盖核心目标 3、`R-05`、`R-06`、`R-07`；完成后由验收者执行最终全量核验）。
- **要成立的不变量与输入范围**：
  1. **严格单导入与零警告边界**：`src/integration_browser_test/moon.pkg` 依赖集合保持严格等于 `{fluxionlab/delta, fluxionlab/facet}`（禁止引入任何 `fluxionlab/facet/*` 内部子包）；`moon fmt --check ./src/integration_browser_test` 零偏差；全仓 `moon check --deny-warn --target js` 零警告；既有 `FullIsomorphicApp` 与 `direct_hydrate_root_entry` 全部 106 条断言不得退化。
  2. **`js-framework-benchmark` 1,000/2,000 行 7 阶段不变量**（真实 Headless Chromium，在 `src/integration_browser_test/` 中按顺序执行并向 `window.__FACET_BROWSER_SUMMARY__.metrics` 输出全部 7 阶段的真实 ms 耗时摘要）：
     - **阶段 1（创建 1,000 行）**：`active_hosts_of(CompactElementHost) == 1000`；`<tbody>` 内行级 `<!--rx list item-->` 注释数 `== 0`，且 `<tbody>` 仅保留唯一 `RxListHost` 列表尾锚点 `<!--rx list-->`（总注释节点数 `== 1`）；`<tr>` 元素数 `== 1000`。
     - **阶段 2（每 10 行局部文本更新，100 行）**：对应 100 行文本精确更新、其余 900 行文本保持不变，且全部 1,000 个 `<tr>` DOM 元素引用 100% 保持原对象实例（0 销毁重建）。
     - **阶段 3（首尾行交换 `swap(0, 999)`）**：首尾 `<tr>` DOM 元素引用精确互换，且 `CompactElementHost` 活跃数保持 `1000`、零行销毁重建。
     - **阶段 4（追加 1,000 行至 2,000 行）**：`active_hosts_of(CompactElementHost) == 2000`；行级 `<!--rx list item-->` 注释数 `== 0`，`<tbody>` 总注释节点数 `== 1`；原前 1,000 个 `<tr>` DOM 引用 100% 保持不变。
     - **阶段 5（单行高亮 $O(1)$ 切换）**：基于 `@delta.create_single_selection`（或等价 $O(1)$ 选中机制）切换选中行，刚性断言单次切换仅触发旧选中行与新选中行 **严格 2 行** 响应式评估（评估增量 `== 2`，非 $O(N)$ 全表扫描），且 DOM `class` 仅该 2 行变化。
     - **阶段 6（整表 `clear()`）**：`active_hosts_of(CompactElementHost) == 0`，`<tbody>` 行元素数 `== 0` 且仅保留唯一 `<!--rx list-->` 锚点（总注释数 `== 1`），无残留行级绑定或监听器。
     - **阶段 7（`root.destroy()` 与四层诊断归零）**：卸载并释放基准顶层状态后，`facet`（`RetainedDiagnosticsSnapshot::is_clean()`）、`style_dom`（`StyleRetainedDiagnostics::is_clean()`）、`dom_state`（`DomStateDiagnostics::is_clean()`）、`@delta`（`rt.diagnostics().is_clean()`）以及页面 DOM 中动态/SSR `<style>` 节点计数全部严格归零。
  3. **debug 与 `--release` 双模式与全仓门禁不变量**：`bash scripts/ci.sh` 与 `node scripts/browser-test.mjs --release` 均在 15s 页面超时内稳定通过（`failed = 0`），并在控制台打印 `integration_browser_test` 全部 7 阶段的 ms 耗时摘要；`src/ssr` 与 `src/style` 保持零 `extern "js"` 且 `native`/`js`/`wasm-gc` 三后端零警告全绿；所有 `.mbti` 零未提交漂移；外部只读仓库 `/Users/camus/Work/fluxionlab/delta` 与 `/Users/camus/Work/axii/axii` 零改动。
- **判定标准与完成条件**：
  - `C-03` 全部验收命令（`moon fmt --check ./src/integration_browser_test`、`moon check --deny-warn --target js`、`bash scripts/ci.sh`、`node scripts/browser-test.mjs --release`、`moon test --target js --release ./src`、`moon test --target js`、`node docs/facet-facade-and-benchmark/reference/audit-facade-mbti.mjs`、外部只读仓库零改动检查）全部以退出码 `0` 通过，`m03-checks-open` 降至 `0`；
  - 交付前完成负向自查（临时将列表行改为非单元素 Fragment 验证 `CompactElementHost` 与 `<!--rx list item-->` 断言变红、临时改为全量订阅 `selected` 验证 $O(1)$ 严格 2 行计数断言变红，均在验证拦截后还原复绿），提交检查点并在文末「工作者提案」记录产出、提交标识、实测证据路径（`evidence/cycle-3/`）与里程碑标 `待审` 提案。
- **下一圈可二元判定的预期（供 `cycle 3` 验收者核对）**：
  1. `bash scripts/ci.sh` 与 `node scripts/browser-test.mjs --release` 均返回退出码 `0`（全部 7 个 Headless Chromium 套件 `failed = 0`，且控制台打印 `integration_browser_test` 基准全部 7 阶段的真实 ms 耗时摘要）。
  2. `src/integration_browser_test/` 保持严格单导入（`moon.pkg` 仅含 `fluxionlab/delta` 与 `fluxionlab/facet`），`moon fmt --check ./src/integration_browser_test`、全仓 `moon check --deny-warn --target js`、`moon test --target js --release ./src`、`moon test --target js` 与 `audit-facade-mbti.mjs` 均退出码 `0`。
  3. 基准 7 阶段刚性断言（`CompactElementHost` 1000/2000/0、0 个 `<!--rx list item-->`、`<tbody>` 总注释数 == 1、每 10 行更新零重建、`swap(0, 999)` 零重建、$O(1)$ 严格 2 行高亮切换、`clear()` 与 `root.destroy()` 四层归零）在干净克隆与对抗负向检查下全部成立，`M-03` 验收为 `已完成`、风险 `R-05` 退休并达成任务终态 `已完成`。
- **预计投入**：工作者 `~8–12 min`（1 步），验收者 `~3–4 min`（1 圈，含干净克隆终态全量核验与对抗检查）。

## 门禁

- **当前应红（完成 `M-03.1` 后应绿）**：
  - `src/integration_browser_test/` 中尚未实现 `js-framework-benchmark` 1,000/2,000 行 7 阶段基准断言与 7 阶段 ms 耗时摘要输出（当前 `0/7` 阶段）
- **完成应绿**：
  - `moon fmt --check ./src/integration_browser_test`
  - `moon check --deny-warn --target js`
  - `bash scripts/ci.sh`（7 个 Chromium 套件全绿、输出 7 阶段 ms 耗时摘要、`failed = 0`）
  - `node scripts/browser-test.mjs --release`（Release 模式 7 个 Chromium 套件全绿、输出 7 阶段 ms 耗时摘要、`failed = 0`）
  - `moon test --target js --release ./src`
  - `moon test --target js`
  - `node docs/facet-facade-and-benchmark/reference/audit-facade-mbti.mjs`
  - 静态核查 `src/integration_browser_test/moon.pkg` 仅含 `fluxionlab/delta` 与 `fluxionlab/facet` 及外部只读仓库零改动
- **不得退化**：
  - `src/integration_browser_test/` 既有 `FullIsomorphicApp` 与 `direct_hydrate_root_entry` 全部 106 条断言
  - `moon fmt --check ./src`
  - `moon info ./src && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `src/ssr` 与 `src/style` 零 `extern "js"` 且 `native`/`js`/`wasm-gc` 三后端 `29/29` 全绿
  - `moon test --target js -v ./src`（12/12 通过）

## 工作者提案

- **本步做了什么（`M-03.1`，代码检查点 `d9a8058cc1e8f73e400fd41fe3a2e9031982b043`）**：
  1. 在严格单导入的 `src/integration_browser_test/`（`moon.pkg` 保持仅含 `fluxionlab/delta` 与 `fluxionlab/facet`）新增 `src/integration_browser_test/benchmark_1000_rows.mbt` 并在 `src/integration_browser_test/main.mbt` 注册 `js_framework_benchmark_1000_rows` 用例（新增 67 条刚性断言，保留既有 `FullIsomorphicApp` 与 `direct_hydrate_root_entry` 全部 106 条断言，套件合计 `173/173` 通过）：
     - 行模型 `BenchRow { id : Int32; label : @delta.Atom[String] }` 按 `id` 实现 `Eq` 与 `Hash`，基于 `rows : @delta.RxList[BenchRow]`、`selected : @delta.Atom[BenchRow?]` 与 `row_pairs = @delta.create_single_selection(rows, selected)` 驱动；每行直接返回单元素 `@facet.tr()`（零包装组件、零 Fragment），含静态 ID 列、响应式文本 `rx_text(row.label)` 与 `on_click` 选中触发器，并以 `rx_class_fn` 仅订阅行级 `is_sel : Atom[Bool]` 精确统计重算次数；
     - 完整按顺序执行全部 7 阶段并通过 `Runner::add_metric` 写入 `window.__FACET_BROWSER_SUMMARY__.metrics`：
       1. `bench_1_create_1000`（debug `14.60ms` / release `14.00ms`）：断言 `active_hosts_of(CompactElementHost) == 1000`、`compact_hosts_active == 1000`、`dom_listeners_active == 1000`、`<tr>` 计数 `== 1000`、`<tbody>` 子节点 `== 1001`、递归统计行级 `<!--rx list item-->` `== 0`、唯一 `<!--rx list-->` `== 1` 且总注释数 `== 1`；
       2. `bench_2_update_every_10th`（debug `0.20ms` / release `0.20ms`）：批量更新 100 行 `label`，断言 100 行文本精确更新、900 行文本保持不变、全部 1,000 个 `<tr>` DOM 引用 100% 保持原对象，且 `CompactElementHost` 创建/销毁增量均为 `0`；
       3. `bench_3_swap_rows`（debug `1.30ms` / release `1.00ms`）：`rows.swap(0, 999)`，断言首尾 `<tr>` DOM 引用精确互换、`data-row-id` 与文本对应互换、中间 998 行引用全部保持原位，且 `CompactElementHost` 创建/销毁增量均为 `0`；
       4. `bench_4_append_1000`（debug `5.90ms` / release `6.60ms`）：`rows.push_all(...)` 至 2,000 行，断言 `active_hosts_of(CompactElementHost) == 2000`、`dom_listeners_active == 2000`、`<tr>` `== 2000`、递归统计 `<!--rx list item-->` `== 0`、`<!--rx list-->` `== 1`、总注释数 `== 1`，且原前 1,000 个 `<tr>` DOM 引用 100% 保持不变；
       5. `bench_5_select_row_o1`（debug `0.00ms` / release `0.10ms`）：初始选中断言 `1` 次评估；从行 10 切换至行 1500 刚性断言评估增量严格 `== 2`、全表 2,000 行中仅 1 行拥有 `"danger"` 且其余 1,999 行为 `""`；额外通过真实 DOM `.click()` 点击已交换到索引 0 的 `a.lbl` 再次验证评估增量严格 `== 2` 且旧/新行 class 精准切换；
       6. `bench_6_clear_2000`（debug `3.10ms` / release `3.30ms`）：`rows.clear()` 并释放 2,000 个行 `label` 原子，断言 `CompactElementHost == 0`、`AtomHost == 0`、`total_active_light_bindings == 0`、`dom_listeners_active == 0`、`StaticHost` 与 `total_active_hosts` 回到空表壳基线、`@delta` `active_atoms`/`active_effects`/`active_scopes` 回到空表壳基线、`<tr>` `== 0`、`<tbody>` 子节点 `== 1` 且仅保留唯一 `<!--rx list-->` 注释；
       7. `bench_7_destroy_root`（debug `0.10ms` / release `0.10ms`）：`root.destroy()` 并释放顶层 `row_pairs`/`rows`/`selected`，断言 `tbody_ref` 解绑、`#app` 子节点 `== 0`，且 `facet`、`style_dom`、`dom_state`、`@delta` 与页面 `<style>` 节点全部严格归零（`is_clean() == true`）。
  2. 完成 3 项交付前负向自查并全部还原复绿（证据：`docs/facet-facade-and-benchmark/evidence/cycle-3/self-check.txt`）：
     - 负向探针 1：临时将行包装为 `@facet.fragment([@facet.tr()...])` -> 精确触发 12 项失败（`stage1_compact_hosts_1000: actual=0 expected=1000`、`stage1_item_comments_0: actual=1000 expected=0`、`stage1_total_comments_1: actual=2001 expected=1` 等，退出码 `1`）；
     - 负向探针 2：临时在 `rx_class_fn` 中读取全局 `selected.get()` -> 精确触发 3 项 $O(1)$ 断言失败（`stage5_initial_select_1_eval: actual=2000 expected=1`、`stage5_switch_strictly_2_evals: actual=2000 expected=2`、`stage5_click_switch_strictly_2_evals: actual=2000 expected=2`，退出码 `1`）；
     - 负向探针 3：临时漏释放 1 个行 `label` 原子 -> 精确触发 2 项泄漏失败（`stage6_delta_atoms_back_to_shell_baseline: actual=2 expected=1` 与 `stage7_after_bench_destroy not clean (... delta_atoms=1 ...)`，退出码 `1`）；
     - 还原后正检 `173/173` 通过（退出码 `0`）。
- **实际投入**：活动墙钟 `~6 min`；无外部付费调用（`0 美元`）。
- **对照预期的完成情况**：
  1. `bash scripts/ci.sh` 与 `node scripts/browser-test.mjs --release` 均以退出码 `0` 通过（7 个 Headless Chromium 套件 `4,267/4,267` 通过，`failed = 0`，均完整打印 `integration_browser_test` 基准全部 7 阶段真实 ms 耗时摘要；证据：`evidence/cycle-3/ci.txt`、`evidence/cycle-3/browser-release.txt`）；
  2. `src/integration_browser_test/moon.pkg` 严格仅含 `fluxionlab/delta` 与 `fluxionlab/facet`，`moon fmt --check ./src/integration_browser_test`、`moon fmt --check ./src`、`moon info ./src && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`、`moon check --deny-warn --target js`、`moon test --target js --release ./src`（`12/12`）、`moon test --target js`（`576/576`）、`audit-facade-mbti.mjs`（`193/193`、`0` 泄漏/`0` 未知/`0` 缺失）、`src/ssr`+`src/style` 零 `extern "js"` 且三后端 `29/29`、外部只读仓库（`delta` / `axii`）零改动全部退出码 `0`（证据：`evidence/cycle-3/c03-checks.txt`）；
  3. 基准全部 7 阶段刚性断言及 3 项负向自查均已验证通过，已将 `M-03` 标为 `待审`。
- **进度量的本步值及来源**：`m03-checks-open(down)` 自测值 `0`（来源：`evidence/cycle-3/c03-checks.txt`、`evidence/cycle-3/ci.txt`、`evidence/cycle-3/browser-release.txt`、`evidence/cycle-3/self-check.txt`；待 `cycle 3` 验收者在 `d9a8058` 干净克隆上独立复验后记录正式值）。
- **下一步提案及理由**：`M-03.1` 全部验收命令、契约 `C-03`、负向自查与不得退化项均已全绿；提议由 `cycle 3` 独立验收者在代码检查点 `d9a8058` 干净克隆上复验 `M-03` 及终态全量核验，判定是否将 `M-03` 标为 `已完成`、退休风险 `R-05` 并将任务推进至终态 `已完成`。
- **复评或换量提案**：无（设计 `D-05`、`D-06` 与契约 `C-03` 全部按预期成立，无阻塞或换量需求）。
- **向主 agent 提过的问题及得到的回答**：无。
