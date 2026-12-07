# 验收记录：facet-content-style

> 本文件于 `d1` 首次立项评审通过时初始化，后续每圈由独立验收者覆盖更新，保留四个常设段落与末尾「工作者提案」。

## 未闭合缺陷

无（首次立项评审已通过，尚未进入实现圈）。

## 根因与范围

无（首次立项评审已通过，无实现缺陷或验证缺口）。

## 下一步要达成的结果

- **当前里程碑与步**：`M-01` / `M-01.1`（竖切片：零 DOM 三后端同构样式引擎 `src/style/` + `@ssr.render_to_string` 集成，退休风险 `R-01`）。
- **要成立的不变量与输入范围**：
  1. **零 DOM 与三后端同构（`R-01`）**：`src/style/` 严禁出现 `extern "js"` 或浏览器 DOM 访问，严禁包含任何 Component AOP 或 `PathContext` 路径选择器；复用 `@dom` 单一事实源 CSS 谓词与 `@core.StyleSheetEntry`（`D-01`）；在 `js`、`native`、`wasm-gc` 三后端全部零警告通过 `moon check --deny-warn` 与 `moon test`，且三后端生成的 `_build/{js,native,wasm-gc}/debug/check/fluxionlab/facet/style/style.mbti` 逐字节一致、`src/style/pkg.generated.mbti` 已由 `moon info ./src/style` 更新且无未提交漂移。
  2. **结构化 DSL、嵌套展开与规则防逃逸（`R-02`、`D-02`、`D-04`）**：`src/style/` 覆盖常规声明（字符串、可选、整数/浮点自动补单位与无单位白名单复用 `@dom`、显式单位校验、自定义属性 `--*`、多值属性）、`&` 嵌套选择器展开（伪类、子/后代、无 `&` 后代、逗号多选择器、多层嵌套、引号/注释/括号安全切分）、`@media` 与通用 `@` 嵌套规则、`@keyframes` 与 `@self` 确定性命名替换（`animation-<hash53>`）；单规则防逃逸门禁 `is_acceptable_single_css_rule` 与 RAWTEXT `</style` 守卫在正例与负例测试上均按契约成立（全空或全过滤声明返回 `StyleSheetEntry::new("", "")`）。
  3. **53 位跨端哈希、稳定排序与 SSR 集成（`R-03`、`D-03`、`R-01` 风险退休）**：`cyrb53` 在 `js`、`native`、`wasm-gc` 三后端对 `docs/facet-content-style/reference/cyrb53-vectors.json` 全部 6 组完整未截断向量输出逐字节一致结果；类名格式为 `axs-<hash53>F<tier>`（负 tier 为 `F_<abs>`）；`StyleSheetOrder` 四元组 `(order_tier, order_sub, order_key, class_name)` 与 `src/ssr/ssr.mbt` 完全对齐；与 `@ssr.render_to_string`（主树 + `Portal` 分桶）联调单测验证去重、确定性排序与 `styles` 输出正确。
  4. **严格边界隔离（`R-08`）**：仅新建/修改 `src/style/` 与 `docs/facet-content-style/`（及 `evidence/cycle-1/`），零越界改动其它子包、根包 `.mbti`、`scripts/` 或只读外部仓库。
- **判定标准与完成条件**：
  - 契约 `C-01` 全部验收命令及 `R-08` 边界检查全部退出码 `0`（`rg -n 'extern "js"' src/style` 退出码 `1` 零匹配）；
  - 进度量 `m01-checks-open(down)` 全部 5 项核对点归零（`0`），验证输出写入 `docs/facet-content-style/evidence/cycle-1/`；
  - 完成交给验收前自查，提交检查点并推送 `origin facet-content-style`，在「工作者提案」写明提交标识、进度量与自查结果，并将 `M-01` 标为 `待审`。
- **下一圈（`cycle 1`）可二元判定的预期**：
  1. `src/style/` 在 `js`、`native`、`wasm-gc` 三后端零警告通过 `moon check --deny-warn` 与 `moon test`，全部 6 组 `reference/cyrb53-vectors.json` 黄金向量逐字节一致，且三后端 `_build/{js,native,wasm-gc}/debug/check/fluxionlab/facet/style/style.mbti` `diff -u` 零差异、`rg -n 'extern "js"' src/style` 零匹配。
  2. `src/style/` 单测覆盖全语法分支（单位/无单位、`&` 嵌套、逗号多选择器、`@media`、`@keyframes` `@self`）、规则逃逸与 `</style` 负例拦截，以及与 `@ssr.render_to_string`（主树 + `Portal`）去重排序集成。
  3. `bash scripts/ci.sh` 全 6 道门禁全绿（含既有 3 组 Chromium 套件 2044 断言无退化），且 `git diff --name-only d5fdc1e2999f32b55f7094d905878ba6fcf80ff2..HEAD` 越界文件数为 `0`。
- **预计投入**：工作者 `M-01.1` 约 `15–20 min`（参照 `Q-02` 实测首做步 `~15.8 min/步`）；随后 `cycle 1` 独立验收约 `6–8 min`。

## 门禁

- **当前应红（待 `M-01.1` 建包后转绿）**：
  - `moon check --deny-warn --target js ./src/style`
  - `for t in js native wasm-gc; do moon check --deny-warn --target "$t" ./src/style && moon test --target "$t" ./src/style && moon info --target "$t" ./src/style; done`
  - `diff -u _build/js/debug/check/fluxionlab/facet/style/style.mbti _build/native/debug/check/fluxionlab/facet/style/style.mbti && diff -u _build/js/debug/check/fluxionlab/facet/style/style.mbti _build/wasm-gc/debug/check/fluxionlab/facet/style/style.mbti`
- **完成应绿（`M-01.1` 标 `待审` 必须全部通过）**：
  - `export PATH="$HOME/.moon/bin:/Users/camus/.nvm/versions/node/v26.11.1/bin:$PATH"`
  - `! rg -n 'extern "js"' src/style`
  - `moon fmt --check ./src/style`
  - `for t in js native wasm-gc; do moon check --deny-warn --target "$t" ./src/style && moon test --target "$t" ./src/style && moon info --target "$t" ./src/style; done`
  - `diff -u _build/js/debug/check/fluxionlab/facet/style/style.mbti _build/native/debug/check/fluxionlab/facet/style/style.mbti`
  - `diff -u _build/js/debug/check/fluxionlab/facet/style/style.mbti _build/wasm-gc/debug/check/fluxionlab/facet/style/style.mbti`
  - `moon info ./src/style && git diff --exit-code -- src/style/pkg.generated.mbti`
  - `git diff --name-only d5fdc1e2999f32b55f7094d905878ba6fcf80ff2..HEAD | grep -Ev '^(src/(style|style_dom|style_browser_test)/|docs/facet-content-style/)'`（必须无输出）
- **不得退化**：
  - `bash scripts/ci.sh`（全 6 道门禁含 `src/ssr/` 三后端与 3 组 Headless Chromium 套件 `2044` 断言全绿）

## 工作者提案

*(待 `M-01.1` 工作者填写)*
