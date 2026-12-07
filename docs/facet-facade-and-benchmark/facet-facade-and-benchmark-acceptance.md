# 验收记录：`facet-facade-and-benchmark`

## 未闭合缺陷

无（立项刚通过，尚未进入实现圈 `cycle 1`）。

## 根因与范围

无（立项刚通过，尚无实现缺陷或验证缺口）。

## 下一步要达成的结果

- **归属**：里程碑 `M-01`（竖切主干），步 `M-01.1`（退休风险 `R-03`，覆盖核心目标 1、`R-01`、`R-02`、`R-03`、`R-06`、`R-07`）。
- **要成立的不变量与输入范围**：
  1. 根包 `src/`（`fluxionlab/facet`）对外门面覆盖 7 大用户领域（`dom` 用户句柄/查找、`core`、`ssr`、`hydration`、`style`、`style_dom`、`dom_state`）并保留 `version()` / `delta_version()`；`src/pkg.generated.mbti` 经 `moon info ./src` 生成且无未提交漂移。
  2. 顶层门面严格满足零内部泄漏：`docs/facet-facade-and-benchmark/reference/audit-facade-mbti.mjs` 在 `src/pkg.generated.mbti` 上判定 `forbidden == 0`、`unknown == 0`、`missing_required == 0`（任何 `*Host`、`trait Host`、`*Blueprint`、`*Binding`、`AtomTextSource`、`LightBindingEffect`、`HydrateAdapter`、`ClaimElementResult`、`SlotEnter`、`PortalHydrateTarget`、`DomStateBase` 及低层编排函数均不得出现在顶层 `.mbti`）。
  3. 单导入可用性成立：`src/facet_test.mbt` 与 `README.mbt.md` 的业务示例代码均仅依赖 `fluxionlab/facet`（`@facet`）与 `fluxionlab/delta`（`@delta`），不直接引用 `@dom`/`@core`/`@ssr`/`@hydration`/`@style`/`@style_dom`/`@dom_state` 内部子包路径。
  4. `README.mbt.md` 已接入包级 `moon test` 执行路径（含 `src/README.mbt.md -> ../README.mbt.md` 符号链接），包含全部 6 类完整可执行 `mbt check` 示例（① 快速上手与 `@delta.Atom`；② `rx_list` / `RxList` 响应式列表；③ 强类型受控表单 `<input>` / `<select>` 绑定；④ 显式具名插槽与 `Modifier`/`.apply(...)` 组件定制；⑤ 内容寻址 `css(...)` 伪类与 `@media`；⑥ `render_to_string` 输出 `html`/`styles`/`portals` 及 `hydrate_root`/`hydrate_root_with_styles` 接入），无跳过与空断言，并在 debug 与 `--release` 下全部真实编译执行通过。
  5. 全仓零警告、格式零偏差、`src/ssr` 与 `src/style` 保持零 `extern "js"` 且三后端（`native`/`js`/`wasm-gc`）全绿，外部只读仓库 `/Users/camus/Work/fluxionlab/delta` 与 `/Users/camus/Work/axii/axii` 零改动。
- **判定标准与完成条件**：
  - `C-01` 全部 5 项验收命令与 `bash scripts/ci.sh` 全部以退出码 `0` 通过，`m01-checks-open` 降至 `0`；
  - 交付前完成自查（验证单导入边界与 `audit-facade-mbti.mjs` 负向拦截能力）并提交检查点，在文末「工作者提案」记录本步产出、提交标识、实测证据路径（`evidence/cycle-1/`）与里程碑标 `待审` 提案。
- **下一圈可二元判定的预期（供 `cycle 1` 验收者核对）**：
  1. `node docs/facet-facade-and-benchmark/reference/audit-facade-mbti.mjs` 在 `src/pkg.generated.mbti` 上返回退出码 `0`（`forbidden: 0, unknown: 0, missing_required: 0`）。
  2. `moon test --target js -v ./src` 与 `moon test --target js --release ./src` 均以退出码 `0` 通过，日志明确显示 `README.mbt.md` 全部 6 个 `mbt check` 块与 `src/facet_test.mbt` 单导入测试实际运行通过且零警告。
  3. `bash scripts/ci.sh` 与全仓 `moon check --deny-warn --target js` 均以退出码 `0` 通过，`M-01` 达到可验收为 `已完成` 的状态且风险 `R-03` 退休。
- **预计投入**：工作者 `~8–11 min`（1 步），验收者 `~3–4 min`（1 圈，含干净克隆复验）。

## 门禁

- **当前应红（完成 `M-01.1` 后应绿）**：
  - `node docs/facet-facade-and-benchmark/reference/audit-facade-mbti.mjs`（基线 `missing_required: 95` -> 完成后退出码 `0`、`missing_required: 0, forbidden: 0, unknown: 0`）
- **完成应绿**：
  - `moon fmt --check ./src`
  - `moon info ./src && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `moon check --deny-warn --target js ./src`
  - `moon test --target js -v ./src`（含 `README.mbt.md` 全部 6 个 `mbt check` 块与 `src/facet_test.mbt`）
  - `moon test --target js --release ./src`
- **不得退化**：
  - `bash scripts/ci.sh`
  - `moon check --deny-warn --target js`
  - `moon test --target js`

## 工作者提案

（待 `cycle 1` 工作者填写）
