```text
status: 已完成
design-round: 1/3
cycle: 3/5
current-milestone: M-03
milestones: 3/3
risks: 5/5
progress: m03-checks-open(down): 5, 0 || 5, 0 || 5, 0
reentries: 0
next-step: 无（全部里程碑 M-01..M-03 已完成，全部风险 R-01..R-05 已退休，终态全量核验通过）
```

# 设计文档：`facet-facade-and-benchmark`（统一根包对外门面、可执行 README 文档与全模块集成及 1,000 行基准验证）

## 1. 背景与基线

- **任务起点 Git revision**：`d901d2119c9cdebca6155072a1cc155d381cd3a9`（分支 `main`，与 `origin/main` 同步，工作树在立项前干净；证据见 `docs/facet-facade-and-benchmark/evidence/d0/baseline.txt`）。
- **既有架构现状**：
  - `src/dom/`、`src/core/`、`src/ssr/`、`src/hydration/`、`src/style/`、`src/style_dom/`、`src/dom_state/`、`src/fuzz/` 与 6 个浏览器测试套件（`browser_smoke`、`core_browser_test`、`dom_state_browser_test`、`fuzz_browser_test`、`ssr_hydration_browser_test`、`style_browser_test`）均已在 `main` 就绪。
  - 根包 `src/`（`fluxionlab/facet`）当前仅有占位脚手架：`src/moon.pkg` 仅导入 `fluxionlab/delta`；`src/facet.mbt` 仅导出 `version()` 与 `delta_version()`（2 个公开符号）；`README.mbt.md` 仅有 9 行，无 `mbt check` 可执行示例，且尚无 `src/README.mbt.md` 链接；`src/integration_browser_test/` 尚未创建。
- **基线门禁实测结果**（证据：`evidence/d0/baseline.txt`、`evidence/d0/unit-costs.json`、`evidence/d0/readme-and-reexport-proof.txt`、`evidence/d0/mbti-audit-baseline.json`）：
  - `bash scripts/ci.sh`：全绿（墙钟 `2,732.21 ms`），其中 `src/ssr` + `src/style` 在 `native` / `wasm-gc` 各 `29/29` 通过，6 个 Headless Chromium 套件共 `4,094/4,094` 断言通过（`failed = 0`，总计 `2,184.01 ms`，单套件均值 `364.00 ms`）。
  - `moon test --target js ./src`：`1/1` 通过；`moon test --target js --release ./src`：`1/1` 通过（5 样本中位 `46.81 ms`）；全仓 `moon test --target js`：`565/565` 通过（`555.40 ms`）。
  - 逐包 `moon fmt --check`：14/15 包干净，仅 Q-00 既有 `src/browser_smoke/main.mbt` 存在历史格式差异（不在 `scripts/ci.sh` 覆盖内，不属本任务范围，作为基线事实记录）。
  - `node docs/facet-facade-and-benchmark/reference/audit-facade-mbti.mjs` 基线切片运行：`exported = 2`、`approved = 2`、`forbidden = 0`、`unknown = 0`、`missing_required = 95`（`subpkg_universe = 282`），5 样本中位 `24.90 ms`。
  - 只读上游仓库 `/Users/camus/Work/fluxionlab/delta` 与 `/Users/camus/Work/axii/axii` 均未改动，且 `@delta` 已完整提供本任务所需的全部响应式与集合原语（无框架缺口）。

## 2. 目标与完成定义

| Task 条目 | 承重关系 | 确立方式 | 残余容忍 |
|---|---|---|---|
| 核心目标 1 | 统一根包门面 + 可执行 `README.mbt.md` | 契约 `C-01`（`audit-facade-mbti.mjs` + 单导入 `src/facet_test.mbt` + `README.mbt.md` 6 场景 `mbt check` 在 debug/release 双模式下执行） | 泄漏 `0`、警告 `0` |
| 核心目标 2 | 全模块联动同构集成端到端验证 | 契约 `C-02`（`src/integration_browser_test/` 在真实 Headless Chromium 跑通全链路 SSR → Hydrate → 交互 → 卸载四层归零） | 节点重建 `0`、组件重执行 `0`、存活残留 `0` |
| 核心目标 3 | `js-framework-benchmark` 1,000 行性能与内存压力门禁 | 契约 `C-03`（`src/integration_browser_test/` 在真实 Headless Chromium 跑通 7 阶段基准、输出耗时摘要、断言 `CompactElementHost` 100% / $O(1)$ 2 行高亮 / 四层归零） | 非 Compact 行 `0`、多余重算 `0`、存活残留 `0` |
| `R-01` | 承重：核心目标 1 | `src/facade.mbt` + `moon info ./src` + `audit-facade-mbti.mjs`（0 forbidden、0 unknown、0 missing） | `0` |
| `R-02` | 承重：核心目标 1 | `src/facet_test.mbt`、`README.mbt.md`、`src/integration_browser_test/moon.pkg` 仅导入 `fluxionlab/facet` 与 `fluxionlab/delta`（静态检查 `moon.pkg` 无 `fluxionlab/facet/*` 依赖） | `0` |
| `R-03` | 承重：核心目标 1 | `README.mbt.md` + `src/README.mbt.md -> ../README.mbt.md` 覆盖 6 类场景 `mbt check`，由 `moon test --target js -v ./src` 与 `moon test --target js --release ./src` 实际执行 | `0` |
| `R-04` | 承重：核心目标 2 | `src/integration_browser_test/` 同构全链路套件（纯函数组件插槽+`Modifier`、`css(...)` 伪类与 `@media` + SSR 样式无闪烁认领、`Portal`、`Context`、`<input>`/`<select>` 双向 `Atom`、`RxDOMSize`、`@delta.create_single_selection`、`hydrate_root_with_styles` + `hydrate_root`） | `0` |
| `R-05` | 承重：核心目标 3 | `src/integration_browser_test/` 1,000 行 7 阶段基准套件 + `node scripts/browser-test.mjs`（debug 与 `--release`）输出各阶段 ms 摘要并断言全部不变量与四层归零（**口径明晰**，按概念 4 依据 `src/core/host.mbt:1536-1541` 与 `src/core_browser_test/main.mbt:4428-4446`：单元素行 100% 走无注释 `CompactElementHost` 即 `active_hosts_of(CompactElementHost) == 1000/2000/0` 且行级 `<!--rx list item-->` 注释数 `== 0`，`<tbody>` 仅保留 `RxListHost` 唯一的列表尾锚点 `<!--rx list-->` 即总注释数 `== 1`；核心目标 3 与 0 残余容忍不变） | `0` |
| `R-06` | 承重：核心目标 1、2、3 | `bash scripts/ci.sh` + `moon test --target js --release ./src` + `moon test --target js` + `src/ssr`/`src/style` 零 `extern "js"` 与三后端检查 | `0` |
| `R-07` | 范围与边界 | `git diff --name-only` 仅含根包 `src/`、`README.mbt.md`、`src/integration_browser_test/`、必要子包微调、`scripts/browser-test.mjs` 与 `docs/facet-facade-and-benchmark/`；外部只读仓库零改动、无非目标特性 | `0` |

**完成定义**：契约 `C-01`、`C-02`、`C-03` 全部通过；风险 `R-01`..`R-05` 全部标为 `已退休`；里程碑 `M-01`、`M-02`、`M-03` 全部标为 `已完成`；最终在 `main` 最后一个代码提交的干净克隆上复验通过全部门禁。

## 3. 决定登记

### D-01：根包门面重导出结构与防泄漏边界

- **结论**：在 `src/moon.pkg` 中导入 `fluxionlab/delta` 与全部 7 个前端/同构子包（`dom`、`core`、`ssr`、`hydration`、`style`、`style_dom`、`dom_state`），新增 `src/facade.mbt` 使用 MoonBit 1.0 原生 `pub using @<subpkg> { ... }` 按领域分组重导出用户级公开类型、错误、构建器、渲染/激活、样式、DOM 状态与诊断入口（同时保留 `src/facet.mbt` 的 `version()` / `delta_version()`）；所有内部实现类型（`*Host`、`trait Host`、`*Blueprint`、`*Binding`、`AtomTextSource`、`LightBindingEffect`、`HydrateAdapter`、`ClaimElementResult`、`SlotEnter`、`PortalHydrateTarget`、`DomStateBase` 等）与低层编排函数严禁重导出。精确的白名单与黑名单集合由可执行参考 `docs/facet-facade-and-benchmark/reference/audit-facade-mbti.mjs` 作为唯一权威维护。
- **理由**：`pub using` 与上游 `fluxionlab/delta/src/facade.mbt` 保持同一 MoonBit 1.0 惯用法，零运行时包装开销、保持底层类型同一性（`@facet.DomElement == @dom.DomElement`、`@facet.SsrError == @ssr.SsrError`），且跨 7 个子包 282 个顶层符号经实测零命名冲突；集中维护 `audit-facade-mbti.mjs` 防止人工遗漏或误导出内部类型。
- **证据位置**：`docs/facet-facade-and-benchmark/reference/audit-facade-mbti.mjs`、`docs/facet-facade-and-benchmark/evidence/d0/readme-and-reexport-proof.txt`、`/Users/camus/Work/fluxionlab/delta/src/facade.mbt`。
- **被否的替代方案**：① 为每个函数手写转发包装（重复维护签名与默认参数，易与子包漂移）；② 全量导出子包所有 `pub` 符号（会直接把 `*Host` / `*Blueprint` / `HydrateAdapter` 等内部实现类型泄漏到顶层 `.mbti`，违反 `R-01`）。
- **返工后果**：若 `pub using` 对个别类型或默认参数调用存在单导入编译缺口，仅需在 `M-01` 增补对应白名单重导出或薄包装，不波及子包实现。

### D-02：`README.mbt.md` 可执行示例接入机制与 Node/浏览器双兼容策略

- **结论**：参照 `fluxionlab/delta` 经实测有效的模式，建立 `src/README.mbt.md -> ../README.mbt.md` 相对符号链接，使根目录 `README.mbt.md` 中的全部 6 个 `mbt check` 示例块直接随 `moon test --target js ./src` 与 `moon test --target js --release ./src` 编译并执行。6 个示例在 Node 下直接运行无 DOM 的视图构建、`@delta` 响应式状态、强类型受控表单绑定、具名插槽与 `Modifier`、`css(...)` 伪类/`@media` 样式序列化及 `render_to_string`（输出与断言 `html` / `styles` / `portals`）完整断言；客户端 `create_root` / `hydrate_root` / `hydrate_root_with_styles` 接入写法在示例测试内以局部类型化函数（如 `fn mount_in_browser(...)`）编译检查完整签名而不触发 Node 下缺失 `document` 的运行时调用（真实 DOM 执行由 `M-02`/`M-03` Headless Chromium 套件覆盖）。
- **理由**：实测证明 MoonBit 1.0 的 `moon test --target js ./src` 对包内 `README.mbt.md` 会逐个编译执行所有 `mbt check` 块（`delta` 4/4 `readme:` 块实测运行通过），而直接调用 `create_root` 在 Node 中会因无 `window`/`document` 失败；用同构执行 + 强类型编译校验客户端挂载闭包既保证 100% 真实运行不跳测，又保证示例代码的每一行 API 签名均由编译器刚性护航。
- **证据位置**：`docs/facet-facade-and-benchmark/evidence/d0/readme-and-reexport-proof.txt`。
- **被否的替代方案**：① 使用普通 ` ```moonbit ` 静态代码块（不参与编译测试，易与真实 API 漂移，违反 `R-03`）；② 在 `README.mbt.md` 中伪造 fake DOM（违背项目拒绝替身夹具原则，且浏览器行为已有真实 Chromium 套件验证）。
- **返工后果**：若符号链接在干净克隆中未提交或路径不对，会在 `M-01` 干净克隆验收时立即暴露，修复成本极低。

### D-03：`src/integration_browser_test/` 严格单导入约束与最小浏览器测试桥

- **结论**：新建 `src/integration_browser_test/`（`pkgtype(kind: "executable")`），其 `moon.pkg` **仅导入 `fluxionlab/facet` 与 `fluxionlab/delta`**（严禁导入任何 `fluxionlab/facet/*` 子包），借此由编译器刚性验证 `R-02` 单导入门面完备性。测试包内仅允许保留极简测试驱动 `extern "js"`（如读取 `performance.now()`、读写测试容器 `innerHTML` / `<style data-facet-ssr>`、触发伪类或 `getComputedStyle` / 尺寸变化、派发 `<input>`/`<select>` 事件与写入 `window.__FACET_BROWSER_SUMMARY__`），所有业务视图、组件、样式、SSR、Hydrate、Portal、Context、RxDOMSize、Selection 与四层诊断断言全部通过 `@facet` 与 `@delta` 完成。
- **理由**：把 `src/integration_browser_test/` 本身作为最真实的单导入消费者，任何遗漏的公开类型或函数都会在编译期立刻报错，同时天然被 `scripts/browser-test.mjs` 自动发现执行。
- **证据位置**：`scripts/browser-test.mjs` 第 27–49 行。
- **被否的替代方案**：允许集成测试直接导入 `@core`、`@ssr`、`@style_dom`、`@dom_state`（无法真正证明单导入门面足够编写完整应用）。
- **返工后果**：若集成测试发现某常用方法在根包门面缺失（如某个 DOM 辅助或诊断入口），回补至 `src/facade.mbt` 并同步更新 `audit-facade-mbti.mjs` 与 `src/pkg.generated.mbti` 即可。

### D-04：全模块同构联调应用的组合方案与四层零残留断言

- **结论**：在 `src/integration_browser_test/` 中构建单个完整同构应用 `FullIsomorphicApp`，同时包含：
  1. 纯函数组件（含具名可选 `header? : @facet.ViewNode` / `footer? : @facet.ViewNode` 插槽与 `modify? : (@facet.ElementBuilder) -> Unit` 修饰闭包，通过计数器断言组件体严格仅执行 `1` 次）；
  2. 内容寻址 `css(...)` 样式（含 `&:hover` 伪类、`& > span` 嵌套与 `@media (min-width: 600px)` 媒体查询，通过 `apply_style` 挂载），SSR 阶段将 `res.styles` 与 `portal.styles` 以 `<style data-facet-ssr>` 注入，激活阶段用 `hydrate_root_with_styles` 完成零重复注入认领，并在浏览器中用 `getComputedStyle` 校验主样式与 `@media` 生效、校验伪类规则已存在于认领样式表（且额外覆盖一次最小 `hydrate_root` 直接入口验证）；
  3. `Portal`（`portal_to_id("portal-root", ...)` 导出独立 `portals["portal-root"]`，注入后被 `hydrate_root_with_styles` 原位认领且按钮点击触发状态更新）；
  4. `Context`（外层 `provide` 主题/配置，深层纯函数组件与 Portal 子树内 `use_context` 消费）；
  5. 原生 `<input>` 与 `<select>` 强类型 `@delta.Atom[String]` 双向绑定（`rx_value` + `on_input` / `on_change`）；
  6. `RxDOMSize`（绑定到尺寸可变盒子，先验证 `render_to_string` 结束即释放零泄漏，再验证 Hydrate 认领后读取初始尺寸、真实改变元素 CSS 宽高触发 `ResizeObserver` 更新 `RxDOMSize`）；
  7. `@delta.create_single_selection` 驱动行列表单选高亮（点击切换选中行，验证仅 2 行更新）。
  全流程顺序验证：`render_to_string` → 检查 SSR 后零 `@delta` / `dom_state` 泄漏 → 注入真实 DOM → 记录激活前关键 DOM 节点引用数组 → `hydrate_root_with_styles` 原位激活（0 mismatch，逐一 `same_element` / `same_node` 断言 100% 同一对象实例）→ 完整交互更新 → `root.destroy()` → 刚性断言四层诊断（`@facet.get_retained_diagnostics(rt).is_clean()`、`@facet.get_style_diagnostics().is_clean()`、`@facet.get_dom_state_diagnostics().is_clean()`、`rt.diagnostics().is_clean()`）全部为 `true`。
- **理由**：完整覆盖 `R-04` 全部 7 类模块交互边界，并验证 `RxDOMSize` 在 SSR 与 Hydrate 双路径下自动挂接 `OwnerScope` 的真实行为（已于立项期核实 `DomStateBase::new` 与 `render_to_string` 的 `root_scope` 自动释放链）。
- **证据位置**：`src/dom_state/base.mbt` 第 57–88 行、`src/ssr/ssr.mbt` 第 1549–1576 行、`src/style_dom/bind.mbt` 第 528–585 行。
- **被否的替代方案**：拆成 7 个互不相干的小用例（无法验证跨模块同时存在时的作用域清理、样式认领与游标顺序交互，不符合 Q-06“在单个应用中同时使用”的要求）。
- **返工后果**：若联调暴露某跨子包边界缺陷（例如 `RxDOMSize` 在 SSR 环境下读取或 `Portal` 样式认领细节），需先写最小先红后绿复现并在所属子包做最小根因修复（在 `R-07` 允许范围内）。

### D-05：`js-framework-benchmark` 1,000 行场景的数据模型与 $O(1)$ 校验设计

- **结论**：在 `src/integration_browser_test/` 中构建标准表体基准场景：
  - 行模型 `struct BenchRow { id : Int32; label : @delta.Atom[String] }`，按 `id` 实现 `Eq` 与 `Hash`；
  - 数据源为 `rows : @delta.RxList[BenchRow]`，单行选中源为 `selected : @delta.Atom[BenchRow?]`，派生视图列表 `row_pairs = @delta.create_single_selection(rows, selected)`（类型为 `RxList[(BenchRow, Atom[Bool])]`）；
  - 每行直接返回单个 `tr()` 元素（**零包装组件、零 Fragment**），使 `RxListHost` 100% 走 `CompactElementHost` 零注释快路径；`tr` 的高亮类通过 `rx_class_toggle_fn` 或受计数的 `rx_class_toggle` 绑定到行级 `is_selected : Atom[Bool]`，配合单行更新计数器统计每次 `selected.set(...)` 切换触发的响应式评估次数（刚性断言每次单行切换增量严格为 `2`：仅旧选中行由 `true -> false` 与新选中行由 `false -> true`）；
  - 每行文本通过 `td()..rx_text(row.label)` 细粒度绑定，使“每 10 行局部更新”直接调用 `row.label.set(...)` 而不重建任何 `<tr>`；
  - 7 阶段依次执行并用 `performance.now()` 记录各阶段耗时（ms）：① `create_1000`（断言 `active_hosts_of(CompactElementHost) == 1000`、行级 `<!--rx list item-->` 注释数 `== 0`，且 `<tbody>` 仅含唯一 `RxListHost` 列表尾锚点 `<!--rx list-->` 即总注释节点数 `== 1`，符合 `src/core/host.mbt:1536-1541` 与 `src/core_browser_test/main.mbt:4428-4446`）、② `update_every_10th`（100 行文本更新且全部 1,000 个 `<tr>` 引用 100% 同一）、③ `swap_rows`（`rows.swap(0, 999)` 断言首尾 `<tr>` 引用精确互换且 `CompactElementHost` 创建/销毁计数零增量）、④ `append_1000`（`rows.push_all(...)` 至 2,000 行，`active_hosts_of(CompactElementHost) == 2000`、行级 `<!--rx list item-->` 注释数 `== 0`、总注释节点数 `== 1` 且前 1,000 行引用不变）、⑤ `select_row_o1`（从行 `i` 切换至行 `j`，刚性断言重算计数增量严格 `== 2` 且 DOM `class` 仅该 2 行变化）、⑥ `clear_2000`（`rows.clear()` 并释放行 `label` 原子，断言 `active_hosts_of(CompactElementHost) == 0`、`<tbody>` 行元素数 `== 0` 且仅保留唯一 `<!--rx list-->` 锚点即总注释数 `== 1`）、⑦ `destroy_root`（`root.destroy()` + 销毁顶层 `rows`/`selected`/`row_pairs`，刚性断言四层诊断全部 `is_clean() == true`）。
- **理由**：直接基于 `@delta.create_single_selection` 的 `use_direct_single` 快路径与 `ListPatch::Reorder` 透传（已在立项期于 `delta/src/selection/selection.mbt` 源码核验），零黑科技、真实体现 `facet` + `@delta` 在 `js-framework-benchmark` 核心操作上的真实架构能力。
- **证据位置**：`/Users/camus/Work/fluxionlab/delta/src/selection/selection.mbt` 第 464–589 行、`src/core/rx_list.mbt` 第 1–60 行。
- **被否的替代方案**：在 `rx_class_fn` 中每行直接读全局 `selected.get()`（每次切换会触发 $O(N)$ 2,000 行全部重算，直接违背 `R-05` 的 $O(1)$ 仅 2 行重算要求）。
- **返工后果**：若 `rx_class_toggle` 无法挂载计数器，可在行内用轻量 `rx_class_fn(() => { eval_count += 1; if is_sel.get() { "danger" } else { "" } })` 严格只追踪该行专属 `is_sel : Atom[Bool]`（每行仅订阅自身 1 个 `Atom[Bool]`），既保持零额外中间对象又精准计数！

### D-06：`scripts/browser-test.mjs` 最小向后兼容扩展

- **结论**：对 `scripts/browser-test.mjs` 做三项极小、100% 向后兼容的增强：① 构建各浏览器测试套件时传入 `--deny-warn`（`moon build --deny-warn --target js ...`，已实测 MoonBit 1.0 支持，证据 `evidence/d1/b02-slice-check.json`），杜绝浏览器测试包警告漏检；② 当套件写入可选字段 `window.__FACET_BROWSER_SUMMARY__.metrics`（字符串数组或键值对象）时，将其逐行打印到控制台摘要下方，使 `bash scripts/ci.sh` 直接可见真实 Chromium 1,000 行基准各阶段耗时；③ 支持可选命令行参数 `--release`（不传时行为与现有完全一致，传 `--release` 时使用 `moon build --deny-warn --target js --release` 并加载 `_build/js/release/build/...` 执行真实 Chromium Release 校验与计时）。不修改 `scripts/ci.sh` 的现有 6 道门禁结构，亦不越界修改 Q-00 既有 `src/browser_smoke/main.mbt`；在 `C-02`、`C-03`、`M-02`、`M-03` 验收命令中显式纳入全仓 `moon check --deny-warn --target js` 与 `moon fmt --check ./src/integration_browser_test`。
- **理由**：`browser-test.mjs` 当前只打印 `passed` / `failed` / `failures`，不输出基准耗时；极小增量即可同时满足 `R-05` 耗时摘要输出与 Release 浏览器验证，且 6 个既有套件零改动。
- **证据位置**：`scripts/browser-test.mjs` 第 68–126 行。
- **被否的替代方案**：新建独立 benchmark 运行脚本（与 `scripts/browser-test.mjs` 形成两套 Playwright 逻辑副本，易漂移）。
- **返工后果**：极低；纯展示与可选标志扩展。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 状态 | 消除方式与分支 |
|---|---|---|---|---|
| `R-01` | 7 个子包顶层导出符号是否存在命名冲突，以及 MoonBit `pub using` 是否支持 `pub(all) enum` 构造器与 `suberror` 捕获 | `D-01` | **已退休**（`d0` 立项期义务） | 已执行跨 7 子包 282 符号冲突扫描（`0` 冲突）并验证 `delta` 中 `pub using` 对 `CoreError::*` 与 `SelectionSource::*` 均可单导入使用（`evidence/d0/readme-and-reexport-proof.txt`）。 |
| `R-02` | `@delta.create_single_selection` 是否在 `rows.swap` 时透传 `Reorder` 补丁、在选中切换时仅更新 2 个指标原子且 `clear()` 后无原子泄漏 | `D-05` | **已退休**（`d0` 立项期义务） | 已核验 `delta/src/selection/selection.mbt` 第 464–589 行：`use_direct_single` 走 $O(1)$ 直驱更新、`Reorder` 透传 `writer.reorder_with_info(info)`、`Clear` 调用 `spec.dispose_all_slots()`。 |
| `R-03` | 根包门面在单导入场景（仅 `@facet` + `@delta`）下是否存在遗漏的公开类型/方法，以及 `README.mbt.md` 全部 6 个 `mbt check` 块在 debug 与 `--release` 下是否均零警告通过 | `D-01`、`D-02` | **已退休**（`cycle 1` / `M-01` 消除） | 经 `cycle 1` 在 `186d0e6` 干净克隆上独立复验：`audit-facade-mbti.mjs` 通过（193/193 导出、0 泄漏、0 未知、0 缺失）、`README.mbt.md` 6 块与 `src/facet_test.mbt` 6 测试在 debug/`--release` 双模式 12/12 零警告通过，且独立外部单导入消费包（仅 import `fluxionlab/delta` + `fluxionlab/facet`）`--deny-warn` 检查与 12/12 测试全绿（`evidence/cycle-1/acceptor-verification.txt`）。 |
| `R-04` | 7 大模块在单一同构应用内同时运行（含 `RxDOMSize` 在 SSR 临时 scope 内创建与销毁、`<style data-facet-ssr>` 在主树+Portal 的无闪烁认领）是否存在跨包生命周期或游标交互边界缺陷 | `D-04` | **已退休**（`cycle 2` / `M-02` 消除） | 经 `cycle 2` 在 `adfd2ce` 干净克隆上独立复验：`src/integration_browser_test/`（严格仅导入 `fluxionlab/delta` + `fluxionlab/facet`）在真实 Headless Chromium debug 与 `--release` 双模式下跑通 `FullIsomorphicApp`（7 模块同构联调）与 `direct_hydrate_root_entry` 共 `106/106` 断言（0 mismatch、19+3 关键节点引用 100% 同一、组件体严格执行 1 次、`getComputedStyle`+CSSOM 验证常规/嵌套/`@media`/`:hover` 且 0 重复动态 `<style>`、真实 `ResizeObserver` 更新、$O(1)$ 2 行选中切换、四层诊断与 DOM 样式节点严格归零），且 5 项对抗负向探针全部精准拦截（`evidence/cycle-2/acceptor-verification.txt`）。 |
| `R-05` | 1,000/2,000 行真实 Chromium 基准在 `CompactElementHost` 计数、$O(1)$ 2 行高亮切换、`swap` 零重建、四层零泄漏及 15s 页面超时余量上是否全部稳定达标 | `D-05`、`D-06` | **已退休**（`cycle 3` / `M-03` 消除） | 经 `cycle 3` 在 `d9a8058` 干净克隆上独立复验：`src/integration_browser_test/` 在真实 Headless Chromium debug 与 `--release` 双模式下稳定跑通全部 7 阶段 1,000/2,000 行压力门禁（`integration_browser_test` `173/173`、全仓 7 套件 `4,267/4,267`、`failed = 0`，debug 7 阶段耗时 `14.00/0.80/1.30/6.20/0.00/3.10/0.00 ms`，release `13.90/0.10/0.90/6.30/0.00/3.20/0.10 ms`，远低于 15s 超时），`CompactElementHost` 1000/2000/0、0 个 `<!--rx list item-->`、`<tbody>` 总注释 == 1、每 10 行更新与 `swap(0, 999)` 零重建、$O(1)$ 严格 2 行高亮切换、`clear()` 与 `root.destroy()` 四层严格归零，且 5 项独立对抗负向探针全部精准拦截（`evidence/cycle-3/acceptor-verification.txt`）。 |

## 5. 验收契约

### 契约 C-01（对应核心目标 1：统一洁净根包门面与可执行 `README.mbt.md`）

- **人口的权威来源**：
  1. 符号人口：`src/pkg.generated.mbti` 全部顶层导出符号，对照结构性权威 `src/{dom,core,ssr,hydration,style,style_dom,dom_state}/pkg.generated.mbti` 的完整符号全集（282 个符号）；
  2. 文档与单导入人口：`README.mbt.md` 全部 `mbt check` 代码块（覆盖 6 类必需场景）及 `src/facet_test.mbt` 单导入用例。
- **信任基**：MoonBit 1.0 编译器（`moon info`、`moon fmt`、`moon check --deny-warn`、`moon test`）、Node.js v26 运行时及本仓库既有 `scripts/ci.sh` 门禁。
- **未知即失败**：`docs/facet-facade-and-benchmark/reference/audit-facade-mbti.mjs` 对 `src/pkg.generated.mbti` 中任何既不在 `APPROVED_FACADE_SYMBOLS` 也不在 `FORBIDDEN_INTERNAL_SYMBOLS` 的符号归类为 `unknown` 并直接以非零退出码失败；任何未覆盖的 `REQUIRED_FACADE_SYMBOLS` 或命中的 `FORBIDDEN_INTERNAL_SYMBOLS` 亦直接失败。
- **残余容忍**（抄录自 Task「价值判断」）：编译警告容忍 `0`；顶层 `src/pkg.generated.mbti` 内部私有辅助类型泄漏容忍 `0`。
- **资格化方式**：已运行 `node docs/facet-facade-and-benchmark/reference/audit-facade-mbti.mjs --qualify`（证据：`evidence/d0/mbti-audit-qualify.json`），正向对照（95 必需符号齐备、0 泄漏、0 未知 -> PASS）与 3 组负向对照（注入 `StaticHost` 内部类型 -> FAIL、注入未知符号 `secret_helper` -> FAIL、删除 `render_to_string` -> FAIL）全部验证有效。
- **验收命令与预期**：
  1. `node docs/facet-facade-and-benchmark/reference/audit-facade-mbti.mjs` -> 退出码 `0`（`forbidden: 0, unknown: 0, missing_required: 0`）；
  2. `moon check --deny-warn --target js ./src` -> 退出码 `0`（0 warning）；
  3. `moon test --target js -v ./src` -> 退出码 `0`，日志明确显示 `README.mbt.md` 全部 6 个 `mbt check` 块与 `src/facet_test.mbt` 全部通过；
  4. `moon test --target js --release ./src` -> 退出码 `0`；
  5. `moon info ./src && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'` -> 退出码 `0`。
- **真实切片运行（`d0` 基线）**：
  - 计数与清单位置：`evidence/d0/mbti-audit-baseline.json`（`exported = 2, approved = 2, forbidden = 0, unknown = 0, missing_required = 95, subpkg_universe = 282`）；`moon test --target js --release ./src` 基线 `1/1` 通过；
  - 单位成本（5 样本中位，证据：`evidence/d0/unit-costs.json`）：`audit-facade-mbti.mjs` 5 样本 `[25.91, 24.42, 27.48, 24.82, 24.90] ms`（中位 `24.90 ms`）；`moon test --target js --release ./src` 5 样本 `[45.68, 46.81, 47.99, 47.63, 46.70] ms`（中位 `46.81 ms`）。

### 契约 C-02（对应核心目标 2：全模块联动同构集成端到端验证）

- **人口的权威来源**：`src/integration_browser_test/` 中 `FullIsomorphicApp` 涵盖的 7 大模块联调矩阵（纯函数组件具名插槽+`Modifier`、`css(...)` 伪类+`@media`+SSR 样式认领、`Portal`、`Context`、`<input>`/`<select>` 双向 `Atom`、`RxDOMSize`、`@delta.create_single_selection`）及 `src/integration_browser_test/moon.pkg` 导入清单（仅 `fluxionlab/facet` 与 `fluxionlab/delta`）。
- **信任基**：Playwright Headless Chromium 真实浏览器渲染/布局/事件引擎、`scripts/browser-test.mjs`、`scripts/ci.sh` 以及 `facet` / `style_dom` / `dom_state` / `@delta` 四层诊断 API。
- **未知即失败**：`scripts/browser-test.mjs` 将任何 `pageerror`、未捕获异常、0 断言套件或 `failed > 0` 一律判失败；`FullIsomorphicApp` 对 `HydrateOptions::on_mismatch` 注册硬失败回调，任何未预期的 Hydration 漂移即刻失败；静态检查 `src/integration_browser_test/moon.pkg` 出现任何非 `{fluxionlab/facet, fluxionlab/delta}` 依赖即失败。
- **残余容忍**（抄录自 Task「价值判断」）：Hydration 匹配场景 DOM 节点意外重建容忍 `0`；组件重复执行容忍 `0`；卸载后 `facet` / `style_dom` / `dom_state` / `@delta` 存活残留容忍 `0`；编译警告容忍 `0`。
- **资格化方式**：正向由 `FullIsomorphicApp` 全部真实 DOM 引用判等、`getComputedStyle`、事件派发、ResizeObserver 回调与四层 `is_clean()` 断言确立；负向对照在 `M-02` 交付自查时通过人为破坏 SSR 内容或漏销毁资源验证对应断言必然变红后还原。
- **验收命令与预期**：
  1. `moon fmt --check ./src/integration_browser_test` -> 退出码 `0`（新建浏览器集成包格式零偏差）；
  2. `moon check --deny-warn --target js` -> 退出码 `0`（全仓含 `src/integration_browser_test/` 在内全部包 0 警告通过）；
  3. `bash scripts/ci.sh` -> 退出码 `0`（`integration_browser_test` 自动被发现并以 `--deny-warn` 构建，报告 `failed = 0` 且 `passed > 0`，全仓 7 套件全绿）；
  4. 静态核查 `src/integration_browser_test/moon.pkg` 仅包含 `fluxionlab/facet` 与 `fluxionlab/delta`。
- **真实切片运行（`d0` 基线 + `d1` 补测）**：
  - 计数与清单位置：`evidence/d0/baseline.txt`、`evidence/d0/unit-costs.json` 与 `evidence/d1/b02-slice-check.json`——当前 `node scripts/browser-test.mjs` 全量运行既有 6 个真实 Chromium 套件（`6 >= 5` 样本），共 `4,094` 条断言 `0` 失败；全仓 `moon check --deny-warn --target js`（覆盖 60 tasks）与 `moon fmt --check ./src/core_browser_test` 均 0 警告/0 偏差通过；`integration_browser_test` 尚未建立（`0/1`）；
  - 单位成本：全仓 `moon check --deny-warn --target js` 5 样本 `[20.77, 21.43, 21.37, 20.38, 21.07] ms`（中位 `21.07 ms`）；单浏览器包 `moon fmt --check` `6.72 ms`；既有 6 套件总墙钟 `2,184.01 ms`，单套件均值 `364.00 ms`；完整 `bash scripts/ci.sh` 墙钟 `2,732.21 ms`。

### 契约 C-03（对应核心目标 3：`js-framework-benchmark` 1,000 行性能与内存压力门禁）

- **人口的权威来源**：`src/integration_browser_test/` 中 `js-framework-benchmark` 7 阶段标准场景集合（① 1,000 行创建、② 每 10 行局部更新、③ 首尾行 `swap(0, 999)`、④ 追加 1,000 行至 2,000 行、⑤ 单行高亮 $O(1)$ 切换、⑥ 整表 `clear()`、⑦ `root.destroy()`）以及四层诊断接口与全仓门禁命令集。
- **信任基**：Playwright Headless Chromium 真实 DOM 与 `performance.now()` 计时、MoonBit debug 与 `--release` JS 后端编译、`scripts/browser-test.mjs` 与 `scripts/ci.sh`。
- **未知即失败**：任一阶段断言失败、`CompactElementHost` 活跃数偏离预期（1,000 / 2,000 / 0）、出现任意行级 `<!--rx list item-->` 注释节点、`<tbody>` 注释节点集合偏离唯一列表尾锚点 `<!--rx list-->`（总注释数 `!= 1`）、单行高亮重算计数 `!= 2`、任一层诊断 `is_clean() == false`、或缺失阶段耗时摘要输出，一律判失败。
- **残余容忍**（抄录自 Task「价值判断」）：1,000 行单元素列表行未落入 `CompactElementHost` 容忍 `0`；单行高亮切换多余行重算容忍 `0`（严格仅 2 行）；`clear()` 与 `root.destroy()` 后 `facet` / `style_dom` / `dom_state` / `@delta` 存活残留容忍 `0`；编译警告容忍 `0`。
- **资格化方式**：正向在真实 Headless Chromium（debug 与 `--release`）跑通全部 7 阶段刚性计数断言与耗时摘要；负向在 `M-03` 自查时临时将行改为 Fragment（非单元素，验证产生 `<!--rx list item-->` 且 `CompactElementHost` 计数变红）或全量订阅 `selected`（验证 $O(1)$ 计数断言变红）后还原。
- **验收命令与预期**：
  1. `moon fmt --check ./src/integration_browser_test` -> 退出码 `0`；
  2. `moon check --deny-warn --target js` -> 退出码 `0`（全仓含 `src/integration_browser_test/` 0 警告）；
  3. `bash scripts/ci.sh` -> 退出码 `0`（输出 7 阶段 ms 耗时摘要，`failed = 0`）；
  4. `node scripts/browser-test.mjs --release` -> 退出码 `0`（Release 模式下以 `--deny-warn` 构建并通过真实 Chromium 全部套件、输出基准耗时摘要）；
  5. `moon test --target js --release ./src` -> 退出码 `0`；
  6. `moon test --target js` -> 退出码 `0`（全仓单测零退化）。
- **真实切片运行（`d0` 基线 + `d1` 补测）**：
  - 计数与清单位置：`evidence/d0/unit-costs.json`、`evidence/d0/readme-and-reexport-proof.txt` 与 `evidence/d1/b02-slice-check.json`——基线 `moon test --target js` `565/565` 通过（`555.40 ms`），全仓 `moon check --deny-warn --target js` 0 警告（5 样本中位 `21.07 ms`），`bash scripts/ci.sh` 6 套件 `4,094/4,094` 通过（`2,732.21 ms`），基准 7 阶段尚未建立（`0/7`）；
  - 单位成本：`moon check --deny-warn --target js` 中位 `21.07 ms`；`moon test --target js --release ./src` 中位 `46.81 ms`；Chromium 单套件均值 `364.00 ms`；`bash scripts/ci.sh` 全门禁 `2,732.21 ms`。

## 6. 圈计划

| 里程碑 | 状态 | 覆盖要求 | 前置 | 退休风险 | 进度量 | 预计圈数 |
|---|---|---|---|---|---|---|
| `M-01` | `已完成` | 核心目标 1、`R-01`、`R-02`、`R-03`、`R-06`、`R-07` | 无 | `R-03` | `m01-checks-open(down)`（初值 `5`） | 1–2 圈 |
| `M-02` | `已完成` | 核心目标 2、`R-02`、`R-04`、`R-06`、`R-07` | `M-01` | `R-04` | `m02-checks-open(down)`（初值 `5`） | 1–2 圈 |
| `M-03` | `已完成` | 核心目标 3、`R-05`、`R-06`、`R-07` | `M-02` | `R-05` | `m03-checks-open(down)`（初值 `5`） | 1 圈 |

### M-01（竖切主干）：根包统一对外门面 `src/` 与可执行 `README.mbt.md`

- **可观察结果**：根包 `fluxionlab/facet` 完整重导出 7 大领域用户 API，顶层 `src/pkg.generated.mbti` 通过泄漏审计（0 泄漏、0 未知、0 缺失）；`src/facet_test.mbt` 单导入测试与 `README.mbt.md` 6 类可执行 `mbt check` 示例在 debug 与 `--release` 下全部零警告通过。
- **验收命令**：`node docs/facet-facade-and-benchmark/reference/audit-facade-mbti.mjs`、`moon fmt --check ./src`、`moon info ./src && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`、`moon check --deny-warn --target js ./src`、`moon test --target js -v ./src`、`moon test --target js --release ./src`、`bash scripts/ci.sh`。
- **量反映不了的完成条件**：① `README.mbt.md` 6 类示例均真实涵盖 Q-06 要求的 6 项主题且无跳过/空断言；② `src/facet_test.mbt` 与 `README.mbt.md` 代码均仅使用 `@facet` 与 `@delta`，无任何子包内部导入；③ `src/ssr` 与 `src/style` 零改动或保持零 `extern "js"` 三后端全绿。
- **初始步划分**：
  - `M-01.1`（1 步）：配置 `src/moon.pkg`、编写 `src/facade.mbt`、生成 `src/pkg.generated.mbti`、补齐 `src/facet_test.mbt` 单导入测试、编写 `README.mbt.md`（6 类可执行 `mbt check` 示例）并建立 `src/README.mbt.md -> ../README.mbt.md` 符号链接，运行 `C-01` 全部命令与自查后提交检查点。

### M-02：全模块联动同构集成端到端验证（`src/integration_browser_test/`）

- **可观察结果**：在真实 Headless Chromium 中，仅导入 `@facet` 与 `@delta` 的单个完整应用 `FullIsomorphicApp` 跑通 7 大模块同构联调（SSR → DOM 注入 → 零重建 Hydrate + 样式认领 → 真实交互与 `ResizeObserver` 更新 → `root.destroy()` 四层诊断归零）。
- **验收命令**：`moon fmt --check ./src/integration_browser_test`、`moon check --deny-warn --target js`、`bash scripts/ci.sh`（自动以 `--deny-warn` 构建并执行 `integration_browser_test`）、`moon test --target js --release ./src`、`moon test --target js`、`node docs/facet-facade-and-benchmark/reference/audit-facade-mbti.mjs`、静态核查 `src/integration_browser_test/moon.pkg` 仅含 `fluxionlab/facet` 与 `fluxionlab/delta`。
- **量反映不了的完成条件**：① 激活前后关键 DOM 元素引用判等 100% 同一且 `on_mismatch` 回调 0 触发；② 组件函数严格仅执行 1 次；③ `getComputedStyle` 验证 `css(...)` 常规/嵌套/`@media` 生效且 `<style data-facet-ssr>` 无重复注入；④ `RxDOMSize` 在 SSR 结束与 `root.destroy()` 后均零残留；⑤ 同时覆盖 `hydrate_root_with_styles` 与 `hydrate_root` 入口。
- **初始步划分**：
  - `M-02.1`（1 步）：按 `D-06` 完成 `scripts/browser-test.mjs` 最小向后兼容扩展（`--deny-warn` 构建、可选 `metrics` 打印与 `--release` 开关），创建 `src/integration_browser_test/`（`moon.pkg` 仅导入 `fluxionlab/facet` 与 `fluxionlab/delta`），实现 `FullIsomorphicApp` 全链路同构测试（含 SSR、Hydrate 节点同一性、样式认领、Portal、Context、表单双向绑定、RxDOMSize、SingleSelection 与四层归零断言），运行 `C-02` 全部命令并完成自查与负向验证后提交检查点。

### M-03：`js-framework-benchmark` 1,000 行性能与内存压力门禁及终态收口

- **可观察结果**：`src/integration_browser_test/` 完整跑通 `js-framework-benchmark` 7 阶段 1,000/2,000 行真实 Chromium 压力门禁（100% `CompactElementHost`、0 个 `<!--rx list item-->` 行注释且 `<tbody>` 仅保留唯一 `<!--rx list-->` 列表尾锚点、每 10 行局部更新、`swap(0, 999)` 零重建、追加 1,000 行、$O(1)$ 严格 2 行高亮切换、`clear()` 与 `root.destroy()` 四层诊断归零），`scripts/browser-test.mjs` 在 debug 与 `--release` 双模式均以 `--deny-warn` 构建并打印各阶段耗时摘要且全部通过。
- **验收命令**：`moon fmt --check ./src/integration_browser_test`、`moon check --deny-warn --target js`、`bash scripts/ci.sh`、`node scripts/browser-test.mjs --release`、`moon test --target js --release ./src`、`moon test --target js`、`node docs/facet-facade-and-benchmark/reference/audit-facade-mbti.mjs`、只读外部仓库零改动检查。
- **量反映不了的完成条件**：① 全部 7 阶段均输出可读的真实 ms 耗时摘要；② 负向自查证实违背单元素快路径或 $O(1)$ 切换会被刚性拦截；③ 全仓 7 个 Chromium 套件、三后端同构检查与所有 `.mbti` 零漂移全部绿灯。
- **初始步划分**：
  - `M-03.1`（1 步）：在 `src/integration_browser_test/` 中按 `D-05` 实现 7 阶段 1,000 行基准与四层零残留断言并向 `window.__FACET_BROWSER_SUMMARY__.metrics` 输出各阶段 ms 摘要，运行 `C-03` 全部 debug/`--release` 与 CI 门禁并完成负向自查后提交检查点。

## 7. 估算与硬预算

- **单位成本依据**（取自本仓库前两个已完成任务的终止总结实测值 + 本次 `d0` 门禁实测值）：
  - 工作者实测均值（参考 `docs/facet-dom-state/retro.md` 与 `docs/facet-diagnostics-and-fuzz/retro.md`）：`~8–11 min/步`；
  - 验收者实测均值（含干净克隆与对抗性 Headless Chromium 复验）：`~3–4 min/圈`；
  - 独立评审实测均值：`~3–4 min/轮`；历史复评次数/圈数之比：`0/3` ~ `0/7`（`0.00`）；
  - 本任务单次门禁实测：`audit-facade-mbti.mjs` 中位 `24.90 ms`，`moon test --target js --release ./src` 中位 `46.81 ms`，`bash scripts/ci.sh` `2,732.21 ms`。
- **圈数估算**：`C = 5`（3 个里程碑各预计 1 圈，预留 2 圈用于应对 `M-01` 单导入闭包缺口或 `M-02`/`M-03` 跨包边界对抗修复）。假设：3 个里程碑无须跨仓修改 `@delta`；下一次核对点为 `M-01` 首次验收后。
- **硬预算**（来自 Task「价值判断」，独立于估算、不得上调）：
  - 付费外部验证上限：`0 美元`（当前已用量：`0 美元`）。
  - 外部只读仓库修改额度：`0` 文件（`/Users/camus/Work/fluxionlab/delta` 与 `/Users/camus/Work/axii/axii` 严格只读）。
