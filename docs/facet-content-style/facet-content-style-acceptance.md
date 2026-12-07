# 验收记录：facet-content-style

> 本文件由 `cycle 2` 独立验收者更新，保留四个常设段落与末尾「工作者提案」。

## 未闭合缺陷

无（`M-02.1` 已于 `cycle 2` 在干净克隆 `/tmp/facet-style-accept-2`（`eea0947` / 代码检查点 `96b45cb`）独立复验通过，0 阻塞实现缺陷，0 验证缺口；`M-02` 按计划保持 `开放`，待 `M-02.2` 交付真实 Headless Chromium 端到端套件 `src/style_browser_test/` 后再标 `待审`）。

- **非阻塞记录（供 `M-02.2` 场景设计参考，不阻塞 `M-02.1`）**：
  - 当 SSR 阶段主树 `<head>` 与位于 `<body>` 的 Portal 容器各自存在 `<style data-facet-ssr>` 且两者包含重叠低层级类（如 `<head>` 含 `s0(tier 0) + s1(tier 1)`，而 `<body>` 内 Portal `<style data-facet-ssr>` 同时含 `s0(tier 0) + s_portal`）时，在未触发任何动态样式插入的纯静态认领阶段，原生 HTML 文档序本身即表现为 `<body>` 内 `<style>` 位于 `<head>` 之后（`D-07` 按「匹配 Hydrate 零重复注入，仅在新增未覆盖动态样式或存在文档序冲突动态节点时按条件 (a)/(b) 同步晋升」契约工作）。`M-02.2` 应分别验证纯 `<head>`、根容器（`<body>`）、Portal 容器的匹配认领与新增动态样式触发条件 (a)/(b) 晋升后的 `getComputedStyle` 级联正确性。

## 根因与范围

- **上圈预期核对（`cycle 2` / `M-02.1`）**：
  1. 预期 1（`src/style_dom/` 在 `--target js` 下零警告通过 `moon fmt --check`、`moon check --deny-warn`、`moon test` 与 `moon info` `.mbti` 零漂移，公开 API 覆盖 `D-05`、`D-06`、`D-07` 全部核心能力）：**命中**（干净克隆 `eea0947` 实测 `moon fmt --check ./src/style ./src/style_dom` 通过、`moon check --deny-warn --target js ./src/style_dom` 零警告、`moon test --target js ./src/style_dom` `11/11` 全绿、`moon info ./src/style_dom` 零 diff；`pkg.generated.mbti` 完整导出 `StyleManager`、`StyleHandle`、`StyleRetainedDiagnostics`、`use_style*`/`apply_*style*`、`scan_ssr_style_classes`、`claim_ssr_styles`/`finish_ssr_handoff`/`hydrate_root_with_styles`；证据：`docs/facet-content-style/evidence/cycle-2/acceptor-c2-verification.txt`）。
  2. 预期 2（`src/style_dom/` 单测验证 SSR 零 DOM 透传与 `@ssr.render_to_string` 联调、词法安全 `axs-*` 扫描、`StyleRetainedDiagnostics` 负向/正向断言与 `StyleHandle::release()` 幂等性）：**命中**（黑盒 4 组 + MockDom 白盒 7 组全绿；此外独立验收者在临时干净克隆中构造并执行真实 Headless Chromium 对抗探针，在真实 `document.head` 与 `<body>` 上实测 `style_dom_js.mbt`、`ComponentHost`、`RxListHost`、`FunctionHost`、`ReusableHost`、预构建 SSR→`hydrate_root_with_styles` 条件 (a) 晋升、Case B 晚追加 SSR 晋升、多根共享 SSR 认领、域外误用拒收与三层存活诊断归零，38/38 核心浏览器断言 + 多根共享场景全部通过）。
  3. 预期 3（`bash scripts/ci.sh` 全 6 道门禁全绿无退化、`src/style/` 三后端零退化、`R-08` 越界文件数为 `0`）：**命中**（`! rg -n 'extern "js"' src/style` 零匹配、`src/style/` 三后端 `11/11` 且 `_build/{js,native,wasm-gc}/debug/check/fluxionlab/facet/style/style.mbti` 逐字节一致、`bash scripts/ci.sh` `native`/`wasm-gc` `29/29` × 2 + Chromium `suites=3 passed=2044 failed=0`、`git diff --name-only d5fdc1e2..HEAD` 越界文件数 `0`）。
  4. 偏离与投入核对：工作者将验证输出存为 `.txt` 规避 `.gitignore` 忽略 `*.log`，满足干净克隆可读目的；实测活动墙钟 `~14 min`（低于预计 `15–20 min` 且全部预期命中）。
- **进度与里程碑状态**：独立复算 `m02-checks-open(down)` 由 `6` 降至 `4`（核对点 (1) `StyleManager` 与 (2) `OwnerScope` 绑定已达成；剩余 (3)–(6) 为 `M-02.2` 真实 Headless Chromium 端到端套件与 `M-02` 整体验收）；`M-02`、`R-02`、`R-03` 按计划保持 `开放`。
- **复现与阻塞判断**：无实现缺陷卡片，无逃逸或复现项。

## 下一步要达成的结果

- **当前里程碑与步**：`M-02` / `M-02.2`（新建并交付真实 Headless Chromium 端到端契约套件 `src/style_browser_test/`，覆盖全部 `R-07` 与风险 `R-02`、`R-03` 场景，跑通 `M-02` 全部验收命令与契约后将 `M-02` 标为 `待审`）。
- **要成立的不变量与输入范围**：
  1. **真实 Chromium `getComputedStyle` 全特性验证（`R-07(a)`、`M-02(3)`）**：
     - 在独立可执行包 `src/style_browser_test/`（`pkgtype(kind: "executable")`，被 `node scripts/browser-test.mjs` 自动发现执行并设置 `window.__FACET_BROWSER_SUMMARY__`）中，通过 `getComputedStyle` 刚性断言：
       - 基础 CSS 属性、CSS 自定义属性（`--*`）、多值属性、自动补 `px` 数值属性（如 `width` / `padding` / `fontSize`）与无单位白名单属性（`opacity`、`zIndex`、`lineHeight`、`fontWeight`）；
       - `&` 嵌套子/后代选择器（如 `& > span`、`& .child`、逗号多选择器）与伪类（真实交互 `:focus`、`:checked`，以及样式表 CSSOM 规则解析校验 `:hover`）；
       - `@media` 媒体查询（至少同时覆盖命中的视口/特性分支与未命中的分支，验证样式生效与不生效）；
       - `@keyframes` 动画（`@self` 替换为确定性 `animation-<hash53>`，断言 `getComputedStyle(el).animationName` 严格匹配生成名）。
  2. **大规模共享去重、动态切换与多层级联顺序不变性（`R-07(b)`、`R-07(c)`、`M-02(4)`）**：
     - 100+ 行 `RxListHost` 共享同一静态或响应式样式时，DOM 中仅注入 `1` 个 `<style data-facet-style>` 节点且 `ref_count >= 100`；切换共享响应式样式（`Atom` / `Computed`）后 DOM 仍维持 `1` 个 `<style>` 节点且全部行计算样式即时更新；部分删除行时样式表保持活跃；全部删行或销毁后 `<style>` 节点数归 `0`；
     - 多层级联（`order_tier` / `css_layers` 与直接声明 `order_sub=0` vs 纯嵌套 `order_sub=1`）：后声明/高层级在 `getComputedStyle` 中稳定覆盖先声明/低层级，无论高层级早于还是晚于低层级创建、或低层级随后重新求值/重插，级联顺序与计算结果始终不变。
  3. **SSR → `<style data-facet-ssr>` → `hydrate_root_with_styles` 认领、级联晋升与 6 类宿主三层诊断归零（`R-06`、`R-07(d)`、`R-02`、`R-03`、`M-02(5)`）**：
     - 覆盖 `<style data-facet-ssr>` 位于 `document.head`、根容器（`<body>`）及 Portal 容器（含 `options.portals` 与 `portal_to_id` / `extra_containers`）三种位置：
       - 匹配 Hydrate 时已有 DOM 元素引用同一性 `100%` 保持（`same_element == true`），不向 DOM 注入重复 `<style data-facet-style>` 节点，已有计算样式无闪烁持续生效；
       - 激活后新增未覆盖高层级动态样式（触发 `<body>`/Portal 条件 (a) 晋升）以及在 `<head>` 单块 `[tier0, tier2]` 中插入 `tier1`（触发条件 (b) 晋升）与晚追加 SSR `<style>`（Case B 晋升）后，旧 `<style data-facet-ssr>` 被移除、新动态 `<style>` 按序生效、`getComputedStyle` 正确；
       - 多根共享同一 `<style data-facet-ssr>` 时，销毁其一仍保持另一根样式生效，全部销毁后彻底移除；
       - 覆盖全部 6 类宿主（`ComponentHost`、`FunctionHost` 条件分支切换、`RxListHost` 100+ 行增删、`ReusableHost` 跨分支搬移销毁、`Portal`、顶层预构建 `ViewNode` 先 `render_to_string` 再 `hydrate_root_with_styles` 复用），并涵盖 `use_style*` / `apply_style*` / `apply_rx_style*`（含 `Atom`、`Computed`、`Fn` 与显式 `*_in` 变体）及域外预构建嵌入 `without_owner` 子宿主的负向拒收断言（`unscoped_mount_rejections > 0`、`is_clean() == false`、零泄漏，清理后恢复 `is_clean() == true`）；
       - 全部组件/根容器销毁后，DOM 中动态 `<style data-facet-style>` 节点数、`style[data-facet-ssr]` 节点数、`StyleRetainedDiagnostics`、`@core.get_retained_diagnostics(rt)` 与 `rt.diagnostics()` 五者全部严格归零（`is_clean() == true`）。
  4. **严格边界隔离（`R-08`、`M-02(6)`）**：
     - 仅新建/修改 `src/style_browser_test/` 与 `docs/facet-content-style/`（若测试暴露出 `src/style_dom/` 或 `src/style/` 的真实缺陷，可按 `R-08` 允许范围在 `src/style_dom/` / `src/style/` 内一并修复并同步更新 `.mbti`），严禁触碰 `src/dom/`、`src/core/`、`src/ssr/`、`src/hydration/`、`src/moon.pkg`、`src/pkg.generated.mbti`、`scripts/` 或只读外部仓库。
- **判定标准与完成条件**：
  - 契约 `C-01` 与 `C-02` 全部命令通过，且 `bash scripts/ci.sh` 自动发现并运行 `src/style_browser_test` 及既有 3 组 Headless Chromium 套件全部 `failed=0`；
  - 显式子包门禁（`moon fmt --check`、`moon check --deny-warn --target js`、`moon info` `.mbti` 零漂移）覆盖 `./src/style`、`./src/style_dom`、`./src/style_browser_test` 全部通过；
  - `R-08` 越界文件数为 `0`；
  - 全量验证输出写入 `docs/facet-content-style/evidence/cycle-3/`，完成自查后在设计文档中将 `M-02` 标为 `待审`，提交检查点并推送 `origin facet-content-style`，在「工作者提案」写明提交标识、进度量实测值与自查结果。
- **下一圈（`cycle 3`）可二元判定的预期**：
  1. `src/style_browser_test/` 通过 `moon fmt --check`、`moon check --deny-warn --target js` 与 `moon info`（`.mbti` 零未提交漂移），并由 `node scripts/browser-test.mjs` 与 `bash scripts/ci.sh` 自动执行通过（`suites=4`、`style_browser_test` `failed=0` 且既有 3 组 2044 断言无退化）。
  2. `src/style_browser_test/` 真实 Chromium 断言完整覆盖 `R-07(a)-(d)` 及 `R-02`/`R-03` 风险消除条件（`getComputedStyle` 全语法、100+ `RxList` 共享去重与动态切换、多层级联、SSR `head`/根容器/Portal 认领与条件 (a)/(b) 晋升、6 类宿主生命周期、域外拒收负例及三层诊断归零）。
  3. 契约 `C-01`（`src/style/` 三后端 + `.mbti` 一致 + 零 `extern "js"`）、`src/style_dom/` JS 单测与 `R-08` 边界审计全部零失败、零警告、零越界文件，`M-02` 标为 `待审` 并推送 `origin facet-content-style`。
- **预计投入**：工作者 `M-02.2` 约 `15–20 min`；随后 `cycle 3` 独立验收（含 `M-02` 完整验收与 `R-02`/`R-03` 退休复核）约 `6–8 min`。

## 门禁

- **当前应红（待 `M-02.2` 建包后转绿）**：
  - `moon check --deny-warn --target js ./src/style_browser_test`
  - `node scripts/browser-test.mjs` 包含 `style_browser_test` 套件（当前仅 3 组）
- **完成应绿（`M-02` 标 `待审` 前必须全部通过）**：
  - `export PATH="$HOME/.moon/bin:/Users/camus/.nvm/versions/node/v26.11.1/bin:$PATH"`
  - `moon fmt --check ./src/style ./src/style_dom ./src/style_browser_test`
  - `moon check --deny-warn --target js ./src/style_dom ./src/style_browser_test`
  - `moon test --target js ./src/style_dom`
  - `moon info ./src/style_dom ./src/style_browser_test && git diff --exit-code -- 'src/style_dom/*.mbti' 'src/style_browser_test/*.mbti'`
  - `bash scripts/ci.sh`（自动运行 `src/style_browser_test` 及既有 3 组 Headless Chromium 套件，共 `suites=4` 全部 `failed=0`）
  - `git diff --name-only d5fdc1e2999f32b55f7094d905878ba6fcf80ff2..HEAD | grep -Ev '^(src/(style|style_dom|style_browser_test)/|docs/facet-content-style/)'`（必须无输出）
- **不得退化**：
  - `! rg -n 'extern "js"' src/style`
  - `for t in js native wasm-gc; do moon check --deny-warn --target "$t" ./src/style && moon test --target "$t" ./src/style && moon info --target "$t" ./src/style; done`
  - `diff -u _build/js/debug/check/fluxionlab/facet/style/style.mbti _build/native/debug/check/fluxionlab/facet/style/style.mbti && diff -u _build/js/debug/check/fluxionlab/facet/style/style.mbti _build/wasm-gc/debug/check/fluxionlab/facet/style/style.mbti`
  - 既有 3 组 Chromium 套件（`browser_smoke` `1/1`、`core_browser_test` `1322/1322`、`ssr_hydration_browser_test` `721/721`）与 `src/ssr` + `src/style` 三后端单测（`29/29` × 2）全绿

## 工作者提案

- **步编号与代码检查点**：`M-02.2`；代码检查点提交 `400587840abad2f34dc410a5941e38cef523c960`（`4005878`），连同本轮文档与证据提交一并推送至 `origin facet-content-style`；设计文档中已将 `M-02` 标为 `待审`。
- **本步做了什么**：
  - 新建独立可执行浏览器端到端契约包 `src/style_browser_test/`（`moon.pkg` 含 `pkgtype(kind: "executable")`、自动生成 `pkg.generated.mbti`、5 个源码模块 `harness.mbt` / `tests_features.mbt` / `tests_list_cascade.mbt` / `tests_ssr_hydrate.mbt` / `tests_hosts_neg.mbt` / `main.mbt`），共 **246 条真实 Headless Chromium 端到端断言**，由 `node scripts/browser-test.mjs` 与 `bash scripts/ci.sh` 自动发现执行：
    1. **Group 1（`R-07(a)` `getComputedStyle` 全特性与安全门禁）**：基础属性、camelCase→kebab-case、`--*` 自定义属性与 `var(...)`、`prop_list` 逗号/空格多值、`prop_opt`、`when`/`group`、自动补 `px`（`width`/`height`/`fontSize`/`borderWidth`）、显式单位（`rem`/`px`）、无单位白名单（`opacity`/`zIndex`/`fontWeight`/`lineHeight`/`flexGrow`）、单规则逃逸 `}` 与 `</style>` 防污染；`&` 嵌套子/后代/隐式后代/逗号/多层选择器、真实交互 `:focus` 与 `:checked`（含 `:checked + span`）、CSSOM 规则解析验证 `:hover`；`@media`（`1024x768` 视口命中与未命中分支、嵌套 `@media`）与 `@supports`；`@keyframes` `@self` 确定性 `animation-<hash53>` 替换（`getComputedStyle.animationName` + CSSOM `CSSKeyframesRule` 3 帧核验）。
    2. **Group 2（`R-07(b)`、`R-07(c)` 120 行去重与多层级联不变性）**：120 行 `RxListHost` 共享静态 + 响应式（`Atom`/`Computed`）样式去重为 2 张 `<style>`（`ref_count == 120`）、同类名重新求值零 DOM 变动（`same_element`）、`items.swap(0, 119)` 重排、共享主题切换、部分删行（`120 -> 50`）、`clear()` 归 0 与再 `push_all` 恢复；`css_layers`/`order_tier` 逆序创建（先 `tier 2` 后 `tier 0`/`1`）、低层释放重插、`[A, B]` vs `[B, A]` 同屏共存、同 `order_tier=0` 下 `order_sub=0` 直接声明与 `order_sub=1` 纯嵌套逆序创建。
    3. **Group 3（`R-06`、`R-07(d)`、`R-02` SSR 认领、级联晋升与多根共享）**：`<style data-facet-ssr>` 位于 `document.head`（纯无晋升认领 + 闲置未命中 SSR 清理 + 条件 (b) 单块 `[tier0, tier2]` 插入 `tier1` 晋升）、位于根容器 `<body>`/`#app`（条件 (a) 动态高层级晋升）、位于 Portal 容器（`options.portals` + 条件 (a) 晋升、静态 `portal_to_id` 无选项自动发现 + `hydrate_root_el_with_styles`、组件内 Portal + `extra_containers` + `hydrate_into_root_with_styles`）、Case B 晚追加 `<head>` SSR 倒序晋升、多根共享同一 `<style data-facet-ssr>` 顺序卸载、以及 Hydration 标签漂移回退重建后的零残留清理；匹配场景 100% 校验 `same_element == true`、0 漂移与 0 重复动态注入。
    4. **Group 4（`R-05`、`R-03`、`R-04` 6 类宿主、预构建复用与负向证明）**：完整覆盖 `ComponentHost`、`FunctionHost`（`dynamic`/`show`）、`RxListHost`、`ReusableHost`（跨分支搬移保 DOM 同一性与单引用）、CSR `Portal`、顶层预构建 `ViewNode` 复用（`render_to_string` → `hydrate_root_with_styles` → 响应式切换 → 销毁 → `create_root` 重挂 → 销毁）、全部 `use_style*`/`apply_*style*`（含显式 `*_in` 与默认全局 `StyleManager` 顶层包装）、独立目标容器 `StyleManager::new(target=...)`、`StyleHandle::release()` 幂等与真实 DOM 正负向诊断、以及预构建蓝图误嵌入 `ComponentHost`/`FunctionHost`/`RxListHost` 与已销毁显式作用域的 6 项 `unscoped_mount_rejections` 负向拒收（零泄漏）。每组用例结束后均执行 5 层严格归零检查（动态 `<style>` DOM 数、`style[data-facet-ssr]` DOM 数、`StyleRetainedDiagnostics::is_clean()`、`@core.get_retained_diagnostics(rt).is_clean()`、`rt.diagnostics().is_clean()`）。
- **自查（负向变异实测）**：按「交给验收前先自查」，临时将 `src/style_dom/manager.mbt` 中条件 (a) 判断 `!(self.ops.contains)(container, claim.el)` 变异为返回 `false` 后运行 `node scripts/browser-test.mjs`，`style_browser_test` 立即检出 7 项真实失败（`ssr-body-8` 与 `ssr-portal-9a` 均出现真实 `getComputedStyle` 颜色反转与 `<body>` SSR 节点未移除，退出码 `1`）；`git checkout -- src/style_dom/manager.mbt` 还原后 246/246 全部转绿。
- **实际投入**：活动墙钟 `~10 min`（低于预计 `15–20 min`）。
- **对照预期的完成情况**：
  1. 预期 1（`src/style_browser_test/` 零警告通过 `moon fmt --check`、`moon check --deny-warn --target js`、`moon info` `.mbti` 零漂移，并由 `node scripts/browser-test.mjs` 与 `bash scripts/ci.sh` 自动执行通过）：自测全部达成（`suites=4`, `style_browser_test: passed=246 failed=0`, 总计 `passed=2290 failed=0`，既有 3 组 2044 断言零退化）。
  2. 预期 2（完整覆盖 `R-07(a)-(d)` 及 `R-02`/`R-03` 风险消除条件）：自测全部达成。
  3. 预期 3（契约 `C-01`、`src/style_dom/` JS 单测与 `R-08` 边界审计全部零失败、零警告、零越界文件，`M-02` 标为 `待审`）：自测全部达成（`src/style/` 三后端 `11/11`、三份 `style.mbti` 各 `1965` 字节零差异、`! rg -n 'extern "js"' src/style` 零匹配、`src/style_dom/` `11/11`、`R-08` 越界文件数 `0`；完整输出见 `docs/facet-content-style/evidence/cycle-3/m02-2-verification.txt`）。
- **进度量的本步值及来源**：`m02-checks-open(down)` 自测值 `0`（原值 `4`，核对点 (3)–(6) 均已在 `docs/facet-content-style/evidence/cycle-3/m02-2-verification.txt` 验证通过；最终数值由 `cycle 3` 独立验收者在干净克隆上复算裁定）。
- **下一步提案及理由**：建议 `cycle 3` 独立验收者在干净克隆复验 `M-02` 全部验收契约（`C-01` + `C-02` + `bash scripts/ci.sh` + `R-08`），若通过则将 `M-02` 标为 `已完成`、退休 `R-02` 与 `R-03`、换量为 `m03-checks-open(down)` 并推进至 `M-03.1`（合并最新 `origin/main`、全门禁验证、创建并合入 PR 至 `main`）。
- **复评或换量提案**：无复评提案；`M-02` 验收通过后按里程碑切换规范由验收者换量为 `m03-checks-open(down)`。
- **向主 agent 提过的问题及得到的回答**：无。
