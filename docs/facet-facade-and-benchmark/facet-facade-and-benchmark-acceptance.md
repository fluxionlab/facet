# 验收记录：`facet-facade-and-benchmark`

## 未闭合缺陷

无（`cycle 1` 在 `186d0e6` 干净克隆上独立复验通过 `M-01` 全部验收命令、契约 `C-01` 与对抗性审查，0 实现缺陷，0 验证缺口）。

## 根因与范围

无（本圈无缺陷卡片；`M-01` 已标为 `已完成`，风险 `R-03` 已退休）。

## 下一步要达成的结果

- **归属**：里程碑 `M-02`，步 `M-02.1`（退休风险 `R-04`，覆盖核心目标 2、`R-02`、`R-04`、`R-06`、`R-07`）。
- **要成立的不变量与输入范围**：
  1. `scripts/browser-test.mjs` 满足 `D-06` 向后兼容扩展约束：构建全部浏览器测试套件时强制启用 `--deny-warn`；当套件提供可选 `window.__FACET_BROWSER_SUMMARY__.metrics` 时在控制台输出可读摘要；支持 `--release` 参数在 Release 构建产物下运行真实 Chromium 套件；既有 6 个套件零改动且全绿。
  2. 新建 `src/integration_browser_test/`（`pkgtype(kind: "executable")`）严格遵守单导入边界：`src/integration_browser_test/moon.pkg` 的依赖集合严格等于 `{fluxionlab/facet, fluxionlab/delta}`，不得导入任何 `fluxionlab/facet/*` 内部子包；包内 `moon fmt --check ./src/integration_browser_test` 零偏差，全仓 `moon check --deny-warn --target js` 零警告。
  3. `src/integration_browser_test/` 在真实 Headless Chromium 中通过单个完整同构应用 `FullIsomorphicApp` 同时联调全部 7 大模块：
     - 纯函数组件（含具名可选插槽与 `Modifier` 扩展），组件体严格仅执行 `1` 次；
     - 内容寻址 `css(...)` 样式（含 `&:hover` 等伪类、嵌套选择器与 `@media` 媒体查询），SSR 产出 `<style data-facet-ssr>` 后由 `hydrate_root_with_styles` 原位认领且零重复 `<style>` 注入，`getComputedStyle` 校验主样式与 `@media` 真实生效、伪类规则存在于认领样式表；
     - `Portal`（SSR 分桶导出 `portals` + 客户端容器原位认领 + 真实交互更新）；
     - `Context`（跨层向深层组件及 Portal 子树透传）；
     - 原生 `<input>` 与 `<select>` 强类型 `@delta.Atom` 双向绑定（真实 DOM 事件派发驱动状态更新与反向视图同步）；
     - `RxDOMSize`（SSR 结束零泄漏，Hydrate 后读取初始尺寸并在真实改变元素尺寸时经 `ResizeObserver` 触发响应式更新）；
     - `@delta.create_single_selection` 驱动列表单选高亮（点击切换选中行，断言仅 2 行触发更新）。
  4. 同构激活与卸载零泄漏不变量：`render_to_string` 结束时无 `@delta` / `dom_state` 泄漏；注入真实 DOM 后 `hydrate_root_with_styles` 原位激活（同时至少覆盖一次最小 `hydrate_root` 直接入口），`on_mismatch` 回调触发次数严格为 `0`，激活前后关键 DOM 元素引用判等 100% 同一（0 重建）；真实交互更新完成后调用 `root.destroy()`，四层存活诊断（`@facet.get_retained_diagnostics(rt).is_clean()`、`@facet.get_style_diagnostics().is_clean()`、`@facet.get_dom_state_diagnostics().is_clean()`、`rt.diagnostics().is_clean()`）全部严格为 `true`。
  5. 范围与只读边界不变量：`src/ssr` 与 `src/style` 保持零 `extern "js"` 且三后端（`native`/`js`/`wasm-gc`）全绿；所有 `.mbti` 零未提交漂移；`audit-facade-mbti.mjs` 保持 0 泄漏/0 未知/0 缺失；外部只读仓库 `/Users/camus/Work/fluxionlab/delta` 与 `/Users/camus/Work/axii/axii` 零改动。
- **判定标准与完成条件**：
  - `C-02` 全部验收命令（`moon fmt --check ./src/integration_browser_test`、`moon check --deny-warn --target js`、`bash scripts/ci.sh`、`moon test --target js --release ./src`、`moon test --target js`、`node docs/facet-facade-and-benchmark/reference/audit-facade-mbti.mjs`、静态核查 `src/integration_browser_test/moon.pkg` 仅含 `fluxionlab/facet` 与 `fluxionlab/delta`）全部以退出码 `0` 通过，`m02-checks-open` 降至 `0`；
  - 交付前完成负向自查（人为破坏 SSR 内容或漏销毁资源确认对应断言必然变红后还原），提交检查点并在文末「工作者提案」记录产出、提交标识、实测证据路径（`evidence/cycle-2/`）与里程碑标 `待审` 提案。
- **下一圈可二元判定的预期（供 `cycle 2` 验收者核对）**：
  1. `src/integration_browser_test/moon.pkg` 仅包含 `fluxionlab/facet` 与 `fluxionlab/delta`，`moon fmt --check ./src/integration_browser_test` 与全仓 `moon check --deny-warn --target js` 均返回退出码 `0`（0 警告）。
  2. `bash scripts/ci.sh` 返回退出码 `0`（`scripts/browser-test.mjs` 以 `--deny-warn` 自动构建并运行全部 7 个真实 Headless Chromium 套件，其中 `integration_browser_test` 报告 `failed = 0, passed > 0`，且 `node scripts/browser-test.mjs --release` 同样退出码 `0`）。
  3. `FullIsomorphicApp` 覆盖 `R-04` 全部 7 大模块、节点引用 100% 同一、`on_mismatch == 0`、组件体执行 `1` 次、四层诊断归零，且 `M-02` 达到可验收为 `已完成` 的状态并退休风险 `R-04`。
- **预计投入**：工作者 `~8–12 min`（1 步），验收者 `~3–4 min`（1 圈，含干净克隆复验与对抗检查）。

## 门禁

- **当前应红（完成 `M-02.1` 后应绿）**：
  - `moon fmt --check ./src/integration_browser_test`（当前包尚未创建）
  - `src/integration_browser_test/` 作为第 7 个 Headless Chromium 套件在 `bash scripts/ci.sh` 中通过 `FullIsomorphicApp` 全链路断言
  - `node scripts/browser-test.mjs --release`（当前尚不支持 `--release` 与 `--deny-warn` 构建）
- **完成应绿**：
  - `moon fmt --check ./src/integration_browser_test`
  - `moon check --deny-warn --target js`
  - `bash scripts/ci.sh`（7 个 Chromium 套件全绿、`failed = 0`）
  - `node scripts/browser-test.mjs --release`
  - `静态核查 src/integration_browser_test/moon.pkg 仅含 fluxionlab/facet 与 fluxionlab/delta`
- **不得退化**：
  - `node docs/facet-facade-and-benchmark/reference/audit-facade-mbti.mjs`
  - `moon fmt --check ./src`
  - `moon info ./src && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `moon test --target js -v ./src`（12/12 通过）
  - `moon test --target js --release ./src`（12/12 通过）
  - `moon test --target js`（全仓零退化）

## 工作者提案

- **步编号与代码检查点**：`M-02.1`，代码检查点提交 `adfd2cec5f67d063984a3cc54f68ae70a82d4494`（`adfd2ce`），已将 `M-02` 在设计文档里程碑表中标为 `待审`。
- **本步完成内容**：
  1. 按 `D-06` 完成 `scripts/browser-test.mjs` 向后兼容扩展：构建浏览器测试套件强制传入 `--deny-warn`；支持 `--release` 参数构建并加载 `_build/js/release/build/...` 执行真实 Chromium Release 校验；支持在控制台摘要下方逐行输出可选 `window.__FACET_BROWSER_SUMMARY__.metrics`（兼容字符串数组与键值对象）；既有 6 个套件零改动且全部绿灯。
  2. 新建严格单导入的 `src/integration_browser_test/`（`pkgtype(kind: "executable")`，`moon.pkg` 严格仅包含 `fluxionlab/delta` 与 `fluxionlab/facet`，并由 `moon info ./src/integration_browser_test` 生成 `pkg.generated.mbti`）：
     - `runner.mbt`：极简测试驱动桥与异步测试队列（`js_report_summary`、`js_perf_now`、`js_after_raf`、`js_computed_style`、`js_has_claimed_cssom_rule`、`js_inject_ssr_style_in_head`、`js_prepend_ssr_style_in_id`、`check_four_layers_clean`）。
     - `full_isomorphic_app.mbt`：实现 `FullIsomorphicApp` 单应用 7 模块同构联调（纯函数组件具名可选插槽 `header?`/`footer?` + `Modifier` 扩展与严格 Run-Once 计数、内容寻址 `css(...)` 含 `&:hover` 伪类/`& > span` 嵌套/`@media (min-width: 600px)` + SSR `<style data-facet-ssr>` 无闪烁认领与零重复动态 `<style>` 注入、`Portal` SSR 分桶导出与客户端容器原位认领及跨树状态联动、`Context` 向深层组件与 Portal 子树双重透传、原生 `<input>` 与 `<select>` 双向 `@delta.Atom[String]` 绑定、`RxDOMSize` SSR 零泄漏与 Hydrate 后真实 `ResizeObserver` 尺寸变更更新、`@delta.create_single_selection` 点击切换严格仅 2 行重算），以及直接入口 `test_direct_hydrate_root_entry`（`@facet.hydrate_root`），全程 106/106 断言通过（0 mismatch、关键节点 100% `same_element` 同一、四层诊断严格归零）。
- **实际投入**：活动墙钟 `~7 min`（估算 `~8–12 min`）。
- **对照预期的完成情况**：
  1. `src/integration_browser_test/moon.pkg` 严格仅含 `fluxionlab/delta` 与 `fluxionlab/facet`，`moon fmt --check ./src/integration_browser_test` 与全仓 `moon check --deny-warn --target js` 均返回退出码 `0`（证据：`docs/facet-facade-and-benchmark/evidence/cycle-2/c02-checks.txt`）。
  2. `bash scripts/ci.sh` 返回退出码 `0`（7 个真实 Headless Chromium 套件 `4,200/4,200` 断言全过，`integration_browser_test` 报告 `passed=106 failed=0` 并输出 `metrics` 耗时摘要）；`node scripts/browser-test.mjs --release` 同样返回退出码 `0`（`4,200/4,200` 全过）（证据：`docs/facet-facade-and-benchmark/evidence/cycle-2/ci.txt`、`docs/facet-facade-and-benchmark/evidence/cycle-2/browser-release.txt`）。
  3. 负向自查全部按预期拦截并在还原后复绿：① 篡改 SSR `<header>` 为 `<aside>` 触发 `on_mismatch`（`TagMismatch`）与 `id_header` 失败（退出码 `1`）；② 遗漏释放 `username` 原子触发四层归零断言失败（`delta_atoms=1`，退出码 `1`）；③ 注入未使用局部变量触发 `scripts/browser-test.mjs` `--deny-warn` 构建失败（退出码 `1`）（证据：`docs/facet-facade-and-benchmark/evidence/cycle-2/self-check.txt`）。
  4. 不得退化项全绿：`audit-facade-mbti.mjs` 退出码 `0`（193/193、0 泄漏/0 未知/0 缺失）、`moon test --target js -v ./src` 与 `--release ./src` 均 `12/12` 通过、全仓 `moon test --target js` `576/576` 通过、`src/ssr` 与 `src/style` 零 `extern "js"` 且三后端 `29/29` 通过、外部只读仓库零改动。
- **进度量本步值及来源**：`m02-checks-open = 0`（`C-02` 全部验收命令及 `node scripts/browser-test.mjs --release` 实测退出码 `0`，见 `evidence/cycle-2/`）。
- **下一步提案及理由**：提请 `cycle 2` 独立验收者在 `adfd2ce` 干净克隆上复验 `M-02`；若验收通过并退休 `R-04`，推进至 `M-03.1`（在 `src/integration_browser_test/` 实现 `js-framework-benchmark` 1,000 行 7 阶段性能与零泄漏压力门禁并输出各阶段 ms 摘要）。
- **复评或换量提案**：无（无决定被证伪，进度量准确反映剩余工作）。
- **向主 agent 提过的问题及回答**：无。
