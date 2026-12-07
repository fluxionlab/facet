# 验收记录 — `facet-diagnostics-and-fuzz`

## 未闭合缺陷

无（第 1 圈 `M-01.1` 在 commit `a1fe32e` / 代码提交 `47816e9` 干净克隆上复验通过，无阻塞实现缺陷或验证缺口）。

## 根因与范围

- **第 1 圈（`M-01.1`）独立复验事实**：
  - 在独立干净克隆 `/tmp/facet-accept-c1` 上复跑全部显式子包门禁与全量 CI：`moon fmt --check ./src/fuzz ./src/fuzz_browser_test`、`moon info ./src/fuzz ./src/fuzz_browser_test`（`.mbti` 零漂移）、`moon check --deny-warn --target js ./src/fuzz ./src/fuzz_browser_test`、`moon test --target js ./src/fuzz`（`5/5`，加测 `native`/`wasm-gc` 各 `5/5`）及 `bash scripts/ci.sh`（4 套件 `2126/2126`，其中 `fuzz_browser_test: passed=82 failed=0`，既有 `browser_smoke=1`、`core_browser_test=1322`、`ssr_hydration_browser_test=721` 零退化）全部退出码 `0`。
  - 独立两次在 Headless Chromium 实测 `fuzz_browser_test`（5 种子 × 60 步）页面内耗时 `43.30 ms` / `42.70 ms`（`8.54–8.66 ms/seed`），宿主墙钟 `74.63–77.11 ms`，与 `evidence/cycle-1/chromium-timing.json` 吻合，线性外推 32 种子（`28×60 + 4×100` 步）约 `~300 ms`，远低于 `5000ms` 目标与 `15000ms` 硬限。
  - 包边界审计：`git diff --name-only b8a5fd3afa067cfc47f921098bfd41254d983082..HEAD` 仅含 `src/fuzz/`、`src/fuzz_browser_test/` 与 `docs/facet-diagnostics-and-fuzz/`，零越界改动，未修改基础包。
  - 对抗性负向探针（在干净克隆临时注入）：① 向 `seed=3 step=10` Hydrate `portal_containers[0]` 插入脏节点，差分校验器精确捕获并报出 `seed=3 step=10 op=move_reusable(owner=9) diff=hydrate_vs_oracle` 与 `portal[p0] child_count == 1`；② 篡改 `seed=4` CSR `ReusableHost` `<input>` 值，`check_reusable_identity` 精确捕获 `reusable <input> value lost`；③ 销毁前实测 `total_active_hosts > 0` 且销毁后双层存活诊断严格归零。
- **非阻塞结构观察（供 `M-01.2` 顺带收紧，不阻塞 `M-01.1`）**：
  - `src/fuzz/model.mbt` 中 `generate_scenario` 对 `BatchMulti` 调用 `coverage.record_op` 时使用批前 `outer_len` 且 `inner_len=0`，在当前 5 种子下 `splice_reported_oob=3 == splice_real_oob=3` 未掩盖成员，但扩至 32 种子时可能将批内合法 `InnerList(Splice(start=1, ...))` 误计为 OOB；`M-01.2` 应在按步/批内子操作实时长度记录覆盖度以消除口径失真风险。
  - 独立预审计 32 种子（`28×60 + 4×100` 步）序列证实真实迁移覆盖充足（`reuse_cross=29`、`reuse_park=9`、`reuse_row_del=72`、`reuse_remount=66`、`portal_cross=32`、`portal_unmount=16`、`move_reuse_ops=140`、`move_portal_ops=205`）。

## 下一步要达成的结果

- **归属里程碑与步**：`M-01` / `M-01.2`（扩至全量 32 种子、浏览器负向注入与 `M-01` 收口待审）
- **要成立的不变量**：
  1. **32 种子 × 60–100 步全量双轨差分零分歧（`R-02`、`R-03`、`R-04`）**：`src/fuzz_browser_test/` 默认运行 **32 个不同确定性种子**（`seed = 1..32`：前 28 种子各 60 步、后 4 种子各 100 步，共 `2080` 步），偶数种子开启 `dev_diagnostics`、奇数种子关闭；每种子同步执行独立状态实例的 CSR 与 SSR/Hydrate 双轨（含初始零 `HydrationMismatch`、100% 初始 DOM 元素引用同一性、零 `<!--facet:*-->` 残留注释），每步三方 DOM 快照（主树 + Portal 槽位容器）差异数为 `0`，`ReusableHost` 跨行搬移/暂存/重挂期间元素引用同一性与输入值 100% 保持，且 32 种子覆盖全部 12 种 `RxList` 操作（含真实负/越界索引 `splice`）、5 种 `FunctionHost` 形态、跨行 `ReusableHost` 与动态 `Portal` 迁移。
  2. **浏览器内负向 `seed / step / op` 差分注入验收（`R-01`、`R-04`、`C-01` 资格化）**：`src/fuzz_browser_test/` 新增确定性浏览器内负向用例（主树或 Portal 容器人为注入 DOM 篡改），断言 `check_three_way_diff` 返回 `Some(df)` 且 `format_diff_failure(df)` 精确包含对应 `seed=<seed>`、`step=<step>`、`op=<op>` 及正确 `diff=` 分类（不污染后续正常用例且清理后双层存活诊断归零）。
  3. **覆盖统计实时口径准确（消除 `BatchMulti` `inner_len=0` 偏差）**：`src/fuzz/` 在记录 `BatchMulti` 子操作覆盖统计时基于每条子操作执行前的实时 `outer_len` 与对应行 `inner_len` 判定 `list_splice_neg_or_oob`，并由 `moon test --target js ./src/fuzz` 覆盖验证。
  4. **每轮双层存活诊断严格归零与超时预算余量（`R-05`、`R-03`）**：全部 32 种子及负向注入用例销毁后双轨 `@core.get_retained_diagnostics(rt).is_clean() == true` 且所有主容器/Portal 容器 `child_count() == 0`；真实 Headless Chromium 下 `fuzz_browser_test` 总耗时 `< 10000ms`（目标 `≤ 5000ms`，安全低于 `15000ms` 硬限），实测耗时写入 `evidence/cycle-2/`。
  5. **包边界与全门禁收口（`R-08`、`C-01`）**：严守并行 worktree 包边界（不触碰 `src/style/`、`src/style_dom/`、`src/dom_state/`、根包 `src/moon.pkg`/`src/pkg.generated.mbti` 或 `docs/facet-roadmap/`）；若 32 种子打出 `src/core/`、`src/ssr/` 或 `src/hydration/` 深水区 Bug，必须先红后绿附最小回归修复并同步通过三后端 `./src/dom ./src/core ./src/ssr` 与既有浏览器全套（若根因在 `@delta` 立即停止上报）；全部 5 项 `M-01` 完成条件满足且自查通过后将设计文档中 `M-01` 标为 `待审`。
- **输入范围与判定标准**：
  - 全部 `C-01` 5 条门禁命令退出码 `0`（若触及基础包，追加 `C-02` 三后端门禁）；
  - `fuzz_browser_test` 在真实 Headless Chromium 中报告 32 种子 + 浏览器负向 `seed/step/op` 注入断言全通过（`failed=0`）、总耗时 `< 10s`、每轮双层归零。
- **下一圈可二元判定的预期与预计投入**：
  1. 预期 1：`src/fuzz/`（含 `BatchMulti` 实时覆盖口径修正与单测）与 `src/fuzz_browser_test/`（32 种子 `28×60 + 4×100` 步 + 浏览器内负向 `seed/step/op` 注入断言）通过 `C-01` 全部 5 条命令且 `bash scripts/ci.sh` 全绿（`failed=0`，既有 3 套件零退化）；
  2. 预期 2：`evidence/cycle-2/` 记录 32 种子真实 Chromium 耗时 `< 5000ms`（硬线 `< 10000ms`），每轮双层诊断归零，且 `M-01` 标为 `待审`；
  3. 预期 3：`git diff --name-only b8a5fd3afa067cfc47f921098bfd41254d983082..HEAD` 零越界改动（若 32 种子发现基础包 Bug 已附先红后绿证据并通过三后端门禁）；
  4. 预计投入：工作者 `1` 步（`~8–12 min`）+ 验收者 `1` 圈（`~5–6 min`）。

## 门禁

- **当前应红（待 `M-01.2` 完成）**：
  - `src/fuzz_browser_test/` 尚未覆盖 32 种子（当前仅 5 种子 × 60 步）且尚未包含浏览器内负向 `seed/step/op` 差分注入测试组。
- **本步完成应绿（`M-01` 全量待审门禁）**：
  - `moon fmt --check ./src/fuzz ./src/fuzz_browser_test`
  - `moon info ./src/fuzz ./src/fuzz_browser_test && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `moon check --deny-warn --target js ./src/fuzz ./src/fuzz_browser_test`
  - `moon test --target js ./src/fuzz`
  - `bash scripts/ci.sh`（须包含 `[chromium] fuzz_browser_test: passed>0 failed=0`，覆盖 32 种子 × 60–100 步 + 浏览器内负向 `seed/step/op` 注入）
- **不得退化**：
  - `bash scripts/ci.sh` 中 `browser_smoke`（≥1）、`core_browser_test`（≥1322）、`ssr_hydration_browser_test`（≥721）全绿；
  - 若改动 `src/dom/`、`src/core/`、`src/ssr/` 或 `src/hydration/`：三后端（`native`、`js`、`wasm-gc`）`moon check --deny-warn` 与 `moon test` 于 `./src/dom ./src/core ./src/ssr` 及 `--target js` 于 `./src/hydration` 全绿，且 `src/core/`、`src/ssr/` 零 `extern "js"`。

## 工作者提案

- **本步做了什么（`M-01.2`，代码提交 `d97cf21c2d9dc1a29bf3029b7eac4d555e88695c`）**：
  1. **修复 `BatchMulti` 覆盖统计实时长度口径（`src/fuzz/model.mbt`、`src/fuzz/fuzz_test.mbt`、`src/fuzz/pkg.generated.mbti`）**：新增 `OpCoverageStats::record_and_apply(oracle, op)` 并在 `generate_scenario` 中使用，对 `BatchMulti` 逐条子操作基于执行前实时 `oracle.rows.length()` 与目标行实时 `oracle.rows[row_idx].inner.length()` 判定 `list_splice_neg_or_oob` 后再应用；新增 2 组单测验证批内合法内层 `splice` 不再误计 OOB、批内先 `Pop` 后外层 `splice` 准确计为 OOB，并独立逐子操作重放全部 32 种子（`2080` 步）证实 `total_cov.list_splice_neg_or_oob == real_oob` 且覆盖初始挂载/暂存、`ReusableHost` 跨行搬移与暂存、`Portal` 跨行搬移与卸载及全部 12 种 `RxList` 操作 + 5 种 `RowMode`。`moon test ./src/fuzz` 在 `js`、`native`、`wasm-gc` 三后端均 `7/7` 通过。
  2. **扩充浏览器双轨差分 Fuzz 至 32 种子 × 60–100 步 + 浏览器内负向 `seed / step / op` 差分注入（`src/fuzz_browser_test/main.mbt`）**：
     - 新增 `run_negative_diff_injection_suite`（运行于 32 种子之前以同时验证零跨用例污染），在真实 Chromium 下覆盖 3 类人为 DOM 篡改（`seed=101 step=7` 主树 CSR 篡改 → `diff=csr_vs_oracle`、`seed=102 step=5` Portal 容器 Hydrate 篡改 → `diff=hydrate_vs_oracle`、`seed=103 step=3` 双轨异向篡改 → `diff=csr_and_hydrate_diverged`），断言篡改前匹配、篡改后 `check_three_way_diff` 返回 `Some(df)` 且 `format_diff_failure(df)` 精确包含 `seed=<seed>`、`step=<step>`、`op=<op>`、`diff=<kind>` 及篡改节点标记，移除篡改后恢复匹配，销毁后双轨容器 `child_count == 0`、零 `dev_errors` 且双层存活诊断归零；
     - 扩充主循环至 **32 个确定性种子**（`seed = 1..28` 各 60 步 + `seed = 29..32` 各 100 步，共 `2080` 步），偶数种子开启 `dev_diagnostics`、奇数种子关闭；每种子同步校验 CSR 与 SSR/Hydrate（含初始零 `HydrationMismatch`、100% 初始元素引用同一性、零 `<!--facet:*-->` 残留、每步三方主树 + Portal 快照一致、`ReusableHost` DOM 引用同一性与 `<input>` 值保留、零 `dev_errors`、每轮双轨双层存活诊断归零与零容器残留）；
     - 全部 32 种子均未触发基础包深水区 Bug（零越界目录改动）。
  3. **提交前独立负向自查**：临时在 100 步压力种子 `seed=29 step=85` 的 Hydrate 主树行篡改 `data-lbl="PROBE_MUTATED"`，验证 `node scripts/browser-test.mjs` 立即变红并精确报出 `seed=29 step=85 op=inner[2].set(0) diff=hydrate_vs_oracle`（`evidence/cycle-2/self-check-negative.log`），还原后全门禁全绿。
  4. **全量 `C-01` 门禁与 3 轮真实 Chromium 计时**：`moon fmt --check`、`moon info` `.mbti` 零漂移、`moon check --deny-warn --target js`、`moon test ./src/fuzz`（`js`/`native`/`wasm-gc` 各 `7/7`）与 `bash scripts/ci.sh` 全绿（4 套件 `2619/2619`，其中 `fuzz_browser_test: passed=575 failed=0`，既有 `browser_smoke=1`、`core_browser_test=1322`、`ssr_hydration_browser_test=721` 零退化；见 `evidence/cycle-2/m01-2-gates.log`）。3 轮真实 Headless Chromium 实测 32 种子页面内耗时 `148.8–149.4 ms`（`4.65–4.67 ms/seed`），含负向注入总耗时 `165.8–166.9 ms`，宿主墙钟 `200.2–201.8 ms`（远低于 `5000ms` 目标与 `15000ms` 硬限；见 `evidence/cycle-2/chromium-timing.json`）。已在设计文档将 `M-01` 标为 `待审`。
- **实际投入**：活动墙钟 `~5 min`，工具链与 Chromium 付费成本 `0 美元`。
- **对照预期的完成情况**：
  1. 预期 1（`src/fuzz/` `BatchMulti` 实时覆盖修正 + 单测，与 `src/fuzz_browser_test/` 32 种子 `28×60 + 4×100` 步 + 浏览器内负向 `seed/step/op` 注入通过 `C-01` 全部 5 条命令与 `bash scripts/ci.sh` 全绿）：**已满足**（`evidence/cycle-2/m01-2-gates.log`）；
  2. 预期 2（`evidence/cycle-2/` 记录 32 种子 Chromium 耗时 `< 5000ms`、每轮双层归零、标 `M-01` 为 `待审`）：**已满足**（实测 `148.8–149.4 ms` / 总 `165.8–166.9 ms`，`evidence/cycle-2/chromium-timing.json`）；
  3. 预期 3（`git diff --name-only b8a5fd3a..HEAD` 零越界改动）：**已满足**（仅含 `src/fuzz/`、`src/fuzz_browser_test/` 与 `docs/facet-diagnostics-and-fuzz/`）。
- **进度量的本步值及来源**：建议由验收者在干净克隆复验后将 `m01-checks-open(down)` 记为 `0`（全部 5 项 `M-01` 完成条件均已取得通过证据，见 `evidence/cycle-2/m01-2-gates.log`、`chromium-timing.json`、`self-check-negative.log`），退休风险 `R-02` 与 `R-03`，并将 `M-01` 推进为 `已完成`、切换到 `M-02`（初值 `m02-checks-open(down): 5`）。
- **下一步提案及理由**：验收通过后进入 `M-02.1`（开发诊断开关关闭零驻留与跳过 `O(N)` 扫描、开启全分支 DOM 篡改捕获含 `Root::destroy` 非列表根区间倒置与 `safe_delete_range` 残余清理、全 6 类回调异常隔离清理与恢复用例，先红后绿并按 `D-06`/`D-07` 完成最小同构根因修复与三后端验证）。理由：`M-01` 全部目标与风险均已收口，`M-02.1` 为计划中消除高风险 `R-04` 的下一步。
- **复评或换量提案**：无需复评；`M-01` 验收通过并切换至 `M-02` 时按设计计划用 `progress redefine "m02-checks-open(down)" 5` 换量。
- **向主 agent 提过的问题及得到的回答**：无（本步所有不变量与边界在设计文档与验收记录中均已明确）。
