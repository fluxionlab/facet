# 验收记录 — `facet-diagnostics-and-fuzz`

## 未闭合缺陷

无（首次立项刚通过评审，尚未进入实现圈）。

## 根因与范围

无（基线 `b8a5fd3afa067cfc47f921098bfd41254d983082` 下 `bash scripts/ci.sh` 全绿，3 套件 `2044` 断言全部通过）。

## 下一步要达成的结果

- **归属里程碑与步**：`M-01` / `M-01.1`（竖切首步）
- **要成立的不变量**：
  1. **纯确定性模型与 Oracle（`R-01`）**：`src/fuzz/` 不依赖时钟或非确定性随机源；同一 `seed` 两次运行产生完全相同的初始状态、操作序列与每步期望快照；在 `moon test --target js ./src/fuzz` 中覆盖全部 12 种 `@delta.RxList` 操作与 5 种行内形态切换，且负向失败格式化器在任一步差异时精确输出 `seed`、`step`、`op` 及三方结构摘要。
  2. **5 类复合结构 × CSR & SSR/Hydrate 双轨一致性（`R-02`、`R-03`、`R-04`）**：`src/fuzz_browser_test/` 在真实 Headless Chromium 中对 5 个不同确定性种子各执行 60 步随机操作，同时驱动独立状态实例的 CSR 轨道（`create_root`）与 SSR/Hydrate 轨道（`render_to_string` + `hydrate_root`）：
     - 视图树同时包含嵌套 `RxListHost`、行内五态 `FunctionHost`（`Empty` / `Text` / `Element` / `Fragment` / 嵌套 `RxList`）、`AtomHost`、跨列表行搬移 `ReusableHost`（断言跨行搬移前后内部元素 `same_element` 引用同一性）与动态 `Portal`（主树 + Portal 槽位容器）；
     - 初始 Hydrate 零 `HydrationMismatch` 且保留初始 DOM 元素引用同一性；
     - 每一步变更后 CSR 真实 DOM 结构化快照、Hydrate 真实 DOM 结构化快照与 `OracleState` 期望快照三方 100% 逐字一致（差异数 `0`）。
  3. **双层存活诊断严格归零与超时预算实测（`R-05`、`R-03`）**：每个种子销毁双轨 `Root` 并释放测试 `OwnerScope` 后，双轨 `@core.get_retained_diagnostics(rt).is_clean() == true` 且所有容器（主容器与 Portal 容器）子节点数为 `0`；实测并记录 5 种子 × 60 步在 Chromium 中的耗时以验证 32 种子可安全低于 `15000ms` 硬限（目标 `≤ 5s`）。
  4. **包边界与根因修复纪律（`R-08`）**：严禁触碰 `src/style/`、`src/style_dom/`、`src/dom_state/`、根包 `src/moon.pkg`/`src/pkg.generated.mbti` 或 `docs/facet-roadmap/`；若 5 种子双轨差分打出 `src/core/`、`src/ssr/` 或 `src/hydration/` 深水区 Bug，须先红后绿附最小回归修复并同步验证三后端 `./src/dom ./src/core ./src/ssr` 零警告零退化（若根因在 `@delta` 立即停止上报）。
- **输入范围与判定标准**：
  - `src/fuzz/` 单测覆盖确定性 PRNG 重放、12 种操作分布、5 种 `FunctionHost` 形态切换、Oracle 自洽与负向 `seed / step / op` 格式化；
  - `src/fuzz_browser_test/` 覆盖 5 个不同确定性种子 × 60 步复合双轨差分（总计 300 步三方断言）+ 每轮销毁双层归零 + 实测耗时记录；
  - 本步完成后不标 `M-01` `待审`（扩至 32 种子、交替开关 `dev_diagnostics` 与负向注入浏览器校验归 `M-01.2`），保持 `M-01` 为 `开放` 并提交检查点。
- **下一圈可二元判定的预期与预计投入**：
  1. 预期 1：`src/fuzz/` 与 `src/fuzz_browser_test/` 均已建立并通过全部显式子包门禁（`moon fmt --check`、`moon info` + `.mbti` 零漂移、`moon check --deny-warn --target js`、`moon test --target js ./src/fuzz`），且 `bash scripts/ci.sh` 在真实 Headless Chromium 下发现并跑通 `fuzz_browser_test`（5 种子 × 60 步 `failed=0`，双层诊断归零，既有 3 套件零退化）；
  2. 预期 2：证据日志（`evidence/cycle-1/`）记录了 5 种子 × 60 步的真实 Chromium 实测墙钟，推算 32 种子总耗时 `< 10s`（或标出明确性能热点）；
  3. 预期 3：`git diff --name-only b8a5fd3afa067cfc47f921098bfd41254d983082..HEAD` 零越界目录；
  4. 预计投入：工作者 `1` 步（`~12–16 min`）+ 验收者 `1` 圈（`~5–6 min`）。

## 门禁

- **当前应红（尚未创建）**：
  - `moon test --target js ./src/fuzz`
  - `moon check --deny-warn --target js ./src/fuzz ./src/fuzz_browser_test`
- **本步完成应绿**：
  - `moon fmt --check ./src/fuzz ./src/fuzz_browser_test`
  - `moon info ./src/fuzz ./src/fuzz_browser_test && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `moon check --deny-warn --target js ./src/fuzz ./src/fuzz_browser_test`
  - `moon test --target js ./src/fuzz`
  - `bash scripts/ci.sh`（须包含 `[chromium] fuzz_browser_test: passed>0 failed=0`）
- **不得退化（若本步触及基础包须额外执行）**：
  - `bash scripts/ci.sh` 中 `browser_smoke`（≥1）、`core_browser_test`（≥1322）、`ssr_hydration_browser_test`（≥721）全绿；
  - 若改动 `src/dom/`、`src/core/`、`src/ssr/` 或 `src/hydration/`：三后端（`native`、`js`、`wasm-gc`）`moon check --deny-warn` 与 `moon test` 于 `./src/dom ./src/core ./src/ssr` 及 `--target js` 于 `./src/hydration` 全绿，且 `src/core/`、`src/ssr/` 零 `extern "js"`。

## 工作者提案

- **检查点提交**：`47816e90708fd241ad1188375d1b328e18132519`（`feat(fuzz): add src/fuzz engine and M-01.1 5-seed dual-track browser suite`，后附本步证据与记录提交）。
- **本步完成内容**：
  1. 新建独立子包 `src/fuzz/`（`moon.pkg`、`prng.mbt`、`model.mbt`、`serialize.mbt`、`fuzz_test.mbt`、`pkg.generated.mbti`）：
     - 纯确定性 32 位 PRNG（Mulberry32 `DetPrng`，零时钟/随机源依赖，含 bijection 排列生成器）；
     - 5 类复合结构模型与纯内存参考模型 `OracleState`：外层 `RxList` + 内层嵌套 `RxList`（混合单元素 `Compact` 与多节点 `Dynamic` Fragment）、行内 5 态 `FunctionHost`（`ModeEmpty` / `ModeText` / `ModeElement` / `ModeFragment` / `ModeNestedList`）、`AtomHost`（顶层 + 行内 `IntAtom`/`StrAtom` + 嵌套项）、跨行搬移 `ReusableHost`、2 个固定唯一键 `Portal` 槽位（`p0` / `p1`）；
     - 确定性操作生成器 `FuzzGenerator` / `generate_scenario`，覆盖全部 12 种 `@delta.RxList` 操作（含负索引与越界索引 `splice`）、行内 `Atom` 翻转、五态切换、`ReusableHost` 跨行/暂存切换、`Portal` 挂载/卸载与文本更新，以及 `BatchMulti` 批量操作；
     - 唯一结构化 DOM 快照序列化器 `serialize_dom_snapshot` 与三方差分检查/格式化器 `check_three_way_diff` / `format_diff_failure`（精确输出 `seed`、`step`、`op`、`diff` 类别与三方结构摘要）；
     - 5 组单元测试在 `--target js`、`--target native`、`--target wasm-gc` 三后端全部零警告通过（`5/5`）。
  2. 新建浏览器端到端套件 `src/fuzz_browser_test/`（`moon.pkg`、`main.mbt`、`pkg.generated.mbti`，`pkgtype(kind: "executable")`）：
     - 对 5 个不同确定性种子（`seed = 1..5`，每种子 `60` 步，总计 `300` 步，偶数种子开启 `dev_diagnostics`、奇数种子关闭）同步构建完全隔离的 CSR 轨道与 SSR/Hydrate 轨道（独立 `@delta.Runtime`、`OwnerScope`、`ReusableHandle`、主容器与 `p0`/`p1` Portal 容器）；
     - 初始验证零 `HydrationMismatch`、100% SSR DOM 元素引用同一性（`same_element`）与零 `<!--facet:*-->` 残留注释；
     - 每步验证三方 DOM 结构化快照 100% 逐字一致（`diff == 0`）、`ReusableHost` `<input>` 跨行搬移与暂存期间 `same_element` / `is_connected` / 输入框值完整保留、零 `dev_errors`；
     - 每轮销毁双轨 `Root` / `ReusableHandle` / `OwnerScope` 后断言主容器与全部 Portal 容器 `child_count() == 0` 且双轨 `@core.get_retained_diagnostics(rt).is_clean() == true`。
  3. 交付前负向自查：临时在 `seed=2 step=15` 向 Hydrate 主容器注入脏 `<span>tampered</span>`，实测 `node scripts/browser-test.mjs` 退出码 `1` 并精确报出 `seed=2 step=15 op=update_reusable_label(ru30) diff=hydrate_vs_oracle` 与容器残留 `child_count == 1`，随后还原并重跑全门禁全绿（详见 `evidence/cycle-1/self-check-negative.log`）。
- **实际投入**：活动墙钟 `~12 min`（落在预计 `12–16 min` 区间内）。
- **对照预期的完成情况**：
  1. 预期 1（`src/fuzz/` 与 `src/fuzz_browser_test/` 全部显式子包门禁与 `bash scripts/ci.sh` 全绿）：已达成（`moon test --target js ./src/fuzz` `5/5`、`bash scripts/ci.sh` 4 套件 `2126/2126`，其中 `fuzz_browser_test: passed=82 failed=0`，既有 3 套件零退化；详见 `evidence/cycle-1/m01-1-gates.log`）。
  2. 预期 2（`evidence/cycle-1/` 记录 5 种子 × 60 步真实 Chromium 耗时，推算 32 种子 `< 10s`）：已达成（实测 5 种子 × 60 步页面内耗时 **`42.70 ms`**，单种子 **`8.54 ms`**，宿主 Playwright 墙钟 `77.57 ms`，线性外推 32 种子 `28×60 + 4×100` 步约 **`~296 ms`**，远低于 `5000ms` 目标与 `15000ms` 硬限；详见 `evidence/cycle-1/chromium-timing.json`）。
  3. 预期 3（`git diff --name-only b8a5fd3a..HEAD` 零越界目录）：已达成（仅新建 `src/fuzz/`、`src/fuzz_browser_test/` 与 `docs/facet-diagnostics-and-fuzz/`，未触碰任何其它子包、根包 `.mbti` 或队列文档，未发现需修复的基础包 Bug）。
- **进度量本步值及来源**：`m01-checks-open` 由 `5` 降至 `3`（已完成 `M-01` 5 项条件中的第 1 项 `src/fuzz/` 单测全绿与第 2 项 5 种子复合双轨竖切跑通；剩余第 3 项扩至 32 种子、第 4 项浏览器内负向 `seed/step/op` 注入断言、第 5 项 `M-01` 全量收口待审，归 `M-01.2`）。本步按约定保持 `M-01` 状态为 `开放`。
- **下一步提案及理由**：按圈计划进入 `M-01.2`，将 `src/fuzz_browser_test/` 扩充至 32 个不同确定性种子（`28 × 60` 步 + `4 × 100` 步，交替开关 `dev_diagnostics`）、加入浏览器内负向 `seed / step / op` 差分注入用例与 `ReusableHost`/Portal 压力验证，核验全部 5 项 `M-01` 完成条件（并退休风险 `R-02`、`R-03`）后标 `M-01` 为 `待审`。
- **复评或换量提案**：无（耗时仅 `~0.3s` 推算、模型与双轨零分歧，估算与进度量准确）。
- **向主 agent 提过的问题及得到的回答**：无。
