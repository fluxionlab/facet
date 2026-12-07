# 验收记录 — `facet-diagnostics-and-fuzz`

## 未闭合缺陷

第 6 圈（`M-02.2` 续做 / `M-02` 待审全量复验）独立验收结论：**`接受`**（`cycle` 推进至 `6/8`，`M-02` 标为 `已完成`，`milestones` 更新为 `2/3`；退休风险 `R-04`，`risks` 更新为 `4/5`；`progress` 记入 `0` 并按圈计划换量为 `m03-checks-open(down): 5, 3, 0 || 5, 4, 2, 1, 0 || 3`；`current-milestone` 切换至 `M-03`，`next-step` 推进至 `M-03.1`）。

- 当前里程碑（`M-03`）未闭合阻塞缺陷：**`0` 项**。
- 上一里程碑（`M-02`）全部 4 项检出缺陷（`DEF-01`..`DEF-04`）均已闭合：
  - `DEF-01`（已闭合 · `c4`）：`生命周期未闭合 · src/core/rx_list.mbt`（倒置多节点 Fragment 行销毁零残留）。
  - `DEF-02`（已闭合 · `c4`）：`生命周期未闭合 · src/core/rx_list.mbt`（渲染抛错触发 `on_error` 同步 `root.destroy()` 零回退 `EmptyHost` 泄漏）。
  - `DEF-03`（已闭合 · `c4`）：`生命周期未闭合 · src/core/host.mbt`（未注册 `on_error` 挂载 `abort` 全同类回滚零泄漏）。
  - `DEF-04`（已闭合 · `c6`）：`异步竞态 · src/core/rx_list.mbt`（CSR `mount_rx_list_typed` 与 Hydrate `mount_rx_list_typed_hydrate` 初始挂载缓冲回放循环全程保持 `buffering = true`，多级链式同步重入严格 FIFO 串行，零错误、零崩溃、零泄漏）。

## 根因与范围

- **第 6 圈（`M-02` 全量待审复验）干净克隆独立复验事实**：
  - 独立干净克隆 `/tmp/facet-accept-c6`（commit `a455939`，确认 `a7b4245..a455939` 在 `src/` 下零差异，验证后已清理）全套 `C-01` + `C-02` 门禁一次全绿：
    - `moon fmt --check ./src/dom ./src/core ./src/ssr ./src/hydration ./src/fuzz ./src/fuzz_browser_test`：退出码 `0`；
    - `moon info ./src/dom ./src/core ./src/ssr ./src/hydration ./src/fuzz ./src/fuzz_browser_test && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`：退出码 `0`（`.mbti` 零漂移）；
    - 三后端（`native`、`js`、`wasm-gc`）`moon check --deny-warn` + `moon test` + `moon info` + `.mbti` 零漂移于 `./src/dom ./src/core ./src/ssr`：各 `48/48` 通过；另加测 `./src/fuzz` 三后端各 `7/7` 通过；
    - `--target js` `moon check --deny-warn` + `moon test` 于 `./src/hydration ./src/fuzz ./src/fuzz_browser_test`：`8/8` 通过；
    - `bash scripts/ci.sh`：退出码 `0`，4 套件 `3418/3418`（`browser_smoke=1`、`core_browser_test=1322`、`fuzz_browser_test=1374`、`ssr_hydration_browser_test=721`，既有 3 套件零退化）；
    - 独立 2 轮 Headless Chromium 计时：`fuzz_browser_test` 32 种子 `165.10–165.20 ms`（`5.16 ms/seed`），全套件页面总耗时 `220.90–221.30 ms`，宿主墙钟 `267.24–269.51 ms`，`pageErrors=[]`，远低于 `5000ms` 目标与 `15000ms` 硬限；
    - 静态与包边界审计：`src/core/` 与 `src/ssr/` 零 `extern "js"` 声明、`StaticHost`/`StaticArrayHost` 零新增 `Root` 字段、`git diff --name-only b8a5fd3afa067cfc47f921098bfd41254d983082..HEAD` 零越界目录；
    - 证据核验：`evidence/cycle-6/red-repro.log`（修复前精准复现 `DEF-04` CSR+Hydrate 2 项红灯）与 `evidence/cycle-6/self-check-negative.log`（还原 Hydrate 提前置 `buffering = false` 时精准复现 `DEF-04` 并在恢复后全绿 `3418/3418`）真实有效。
- **独立对抗性探针复验汇总（`/tmp/facet-accept-c6`，共新增 `96` 条探针断言，全部通过 `1470/1470 failed=0`，已清理）**：
  - `C6_PROBE_1`：CSR（`div` 内与根级）及 Hydrate 初始挂载 `use_effect` + `use_layout_effect` 混合多级链式重入（含未附着前被 `set` 替换行遵循 BUG 1a 取消 `use_layout_effect`，以及保持存活行 `set(2, "D")` 后双端统一产出 `a,b,D,c,e`），零错误且双层归零；
  - `C6_PROBE_2`：CSR 与 Hydrate `rx_list_indexed` 初始挂载链式 `unshift` + `sort_self`，DOM 顺序与 `index_atom` 同步精确（`a:0,b:1,c:2,z:3`）、后续 `unshift` 对齐、零错误且双层归零；
  - `C6_PROBE_3`：CSR 与 Hydrate 嵌套 `RxList` 初始挂载跨列表互改（内层行同步变更内层与外层列表，外层新增行再链式变更外层），零错误且双层归零；
  - `C6_PROBE_4`：CSR 与 Hydrate 初始挂载二级链抛错且注册 `on_error`（继续回退分支 + `on_error` 同步 `root.destroy()` 阻断后续缓冲分支），均验证零残留、双层归零及**同一 `Runtime`** 新建 `Root` 响应式恢复；
  - `C6_PROBE_5`：CSR 与 Hydrate 带前导与后置兄弟组件的 `RxList` 在二级链自销毁时正确清理前导兄弟并零泄漏；
  - `C6_PROBE_6`：CSR 与 Hydrate 多补丁批次中行 `"b"` 在同批后续补丁 `"c"` 尚未回放前同步 `pop()`（及 `pop()+push("d")`），严格 FIFO 收敛至 `a,b` / `a,b,d`、零错误且双层归零。
- **估算核对与进度评估**：`M-02` 实测 `4` 圈完成（预计 `3` 圈，多 `1` 圈收敛 `DEF-01..04` 全部深水区缺陷），累计已用 `6/8` 圈，剩余 `2` 圈给 `M-03`（`M-03.1` 合入与 PR 合并 + 最终 `origin/main` 干净克隆验收），节奏健康，无需复评。

## 下一步要达成的结果

- **归属里程碑与步**：`M-03` / `M-03.1`（新工作者执行并行边界终审、`origin/main` 合并、全门禁复验、推送分支与 PR 创建/合入 `main`，标 `M-03` 为 `待审` 交第 7 圈验收者在 `origin/main` 干净克隆执行最终独立验收并退休 `R-05`）
- **要成立的不变量**：
  1. **并行 worktree 包边界零越界与 `.mbti` 零漂移（`R-08`、`C-03`）**：
     - 本分支相对基线及合入 `origin/main` 后的本任务净改动严格限定于 `src/fuzz/`、`src/fuzz_browser_test/`、`docs/facet-diagnostics-and-fuzz/` 及附带先红后绿回归的基础包最小根因修复（`src/dom/`、`src/core/`），严禁包含对 `src/style/`、`src/style_dom/`、`src/dom_state/`、根包 `src/moon.pkg`/`src/pkg.generated.mbti` 或 `docs/facet-roadmap/` 的本任务改动（来自 `origin/main` 已合入的其它并行任务变更须原样保留，不得覆盖或回退）；
     - 严禁修改 `/Users/camus/Work/axii/axii` 与 `/Users/camus/Work/fluxionlab/delta`；
     - `src/core/` 与 `src/ssr/` 零 `extern "js"`，`StaticHost`/`StaticArrayHost` 零新增 `Root` 字段，全仓 `.mbti` 零未提交漂移。
  2. **清洁合并最新 `origin/main` 且合入后全门禁全绿（`R-09`、`C-01`、`C-02`、`C-03`）**：
     - 执行 `git fetch origin && git merge origin/main`（严禁使用 `git rebase`；若存在共享台账/文档冲突，按仓库规则取并集保留双方改动）；
     - 在合并最新 `origin/main` 后的工作树上执行全部门禁并留档至 `evidence/cycle-7/`：
       - `moon fmt --check` 与 `moon info` + `.mbti` 零漂移校验（覆盖 `./src/dom ./src/core ./src/ssr ./src/hydration ./src/fuzz ./src/fuzz_browser_test` 及 `origin/main` 既有全部子包）；
       - 三后端（`native`、`js`、`wasm-gc`）`moon check --deny-warn` + `moon test` 于 `./src/dom ./src/core ./src/ssr`（及 `./src/fuzz`）；
       - `--target js` `moon check --deny-warn` + `moon test` 于 `./src/hydration ./src/fuzz ./src/fuzz_browser_test`；
       - `bash scripts/ci.sh` 全部 6 道门禁退出码 `0`（真实 Headless Chromium 全部套件 `failed=0`，包含 `fuzz_browser_test` 32 种子与全部硬化回归且耗时 `< 5000ms`，既有套件及来自 `origin/main` 的并行任务套件零退化）。
  3. **PR 创建、合并至 `main` 与 `M-03` 待审收口（`R-09`、`C-03`）**：
     - 将合入并通过全门禁的分支推送至 `origin facet-diagnostics-and-fuzz`；
     - 执行 `gh pr create --fill` 创建 PR 并执行 `gh pr merge --merge` 合入 `main`（确认合入提交已位于 `origin/main`）；
     - 记录 PR 编号、URL、合入 commit SHA 与完整门禁日志至 `evidence/cycle-7/`，将设计文档中 `M-03` 状态标为 `待审`（并提交记录检查点、推送分支）。
- **输入范围与判定标准**：
  - `origin/main` 最新提交合入分支且本任务 PR 已 `MERGED` 至 `origin/main`；
  - 本任务 PR diff 中零越界目录改动；
  - 合入后全部 `C-01` + `C-02` + `C-03` 门禁命令退出码 `0`；
  - 验收者将在 `origin/main` 的独立 `/tmp` 干净克隆上复验全部门禁与契约。
- **下一圈可二元判定的预期与预计投入**：
  1. 预期 1：新工作者完成包边界审计、`git fetch origin && git merge origin/main`（非 rebase）并运行全套 `C-01` + `C-02` + `C-03` 门禁全部退出码 `0`（`bash scripts/ci.sh` 全绿，所有既有与 `origin/main` 新合入套件零退化，`fuzz_browser_test: passed>=1374 failed=0` 且耗时 `< 5000ms`）；
  2. 预期 2：完成分支推送、`gh pr create --fill` 与 `gh pr merge --merge`，PR 成功合入 `origin/main`，设计文档中 `M-03` 标为 `待审`，且本任务 PR 变更文件严格遵守包边界；
  3. 预计投入：新工作者 `1` 步（`~5–8 min`）+ 验收者 `1` 圈在 `origin/main` 干净克隆执行最终独立验收（`~4–5 min`）。

## 门禁

- **当前应红（待 `M-03.1` 完成）**：
  - `M-03` PR 尚未合并至 `origin/main`（`git fetch origin && git merge-base --is-ancestor <code-commit> origin/main` 当前非 `0`）。
- **本步完成应绿（`M-03` 待审及 `origin/main` 干净克隆终验全量门禁）**：
  - `git diff --name-only <pr-base>..<pr-head>` 严守包边界（零 `src/style/`、`src/style_dom/`、`src/dom_state/`、根 `src/moon.pkg` / `src/pkg.generated.mbti`、`docs/facet-roadmap/` 本任务改动）
  - `moon fmt --check ./src/dom ./src/core ./src/ssr ./src/hydration ./src/fuzz ./src/fuzz_browser_test`
  - `moon info ./src/dom ./src/core ./src/ssr ./src/hydration ./src/fuzz ./src/fuzz_browser_test && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `for t in native js wasm-gc; do moon check --deny-warn --target $t ./src/dom ./src/core ./src/ssr && moon test --target $t ./src/dom ./src/core ./src/ssr; done`
  - `moon check --deny-warn --target js ./src/hydration ./src/fuzz ./src/fuzz_browser_test && moon test --target js ./src/hydration ./src/fuzz`
  - `bash scripts/ci.sh`（全部 6 道门禁退出码 `0`，Chromium 全部套件 `failed=0`，`fuzz_browser_test: passed>=1374 failed=0` 且耗时 `< 10000ms`）
  - `gh pr view` 状态为 `MERGED`，合入提交已在 `origin/main` 上可拉取并在独立 `/tmp` 干净克隆上复验全绿
- **不得退化**：
  - `bash scripts/ci.sh` 中 `browser_smoke`（≥1）、`core_browser_test`（≥1322）、`ssr_hydration_browser_test`（≥721）、`fuzz_browser_test`（≥1374）及 `origin/main` 上任何已合入的并行套件全部零失败；
  - `./src/dom ./src/core ./src/ssr` 三后端（`native`/`js`/`wasm-gc`）及 `./src/fuzz` 全绿；
  - `src/core/` 与 `src/ssr/` 零 `extern "js"`、`StaticHost`/`StaticArrayHost` 零新增 `Root` 字段。

## 工作者提案

- **本步做了什么（`M-03.1`）**：
  1. 提交第 6 圈验收记录与第 7 圈派发文档变更（commit `0b7c31d`），执行 `git fetch origin && git merge --no-edit origin/main`（`ort` 策略，禁 rebase，零冲突合入 `origin/main` `dd8b246`，吸收已先合入的 `Q-03` `facet-content-style` 与 `Q-04` `facet-dom-state` 变更，合并提交 `a4ca227e33dc8885f05bafb23f97e3ffd829abb9`）。
  2. 执行并行 worktree 包边界与静态不变量终审（`evidence/cycle-7/m03-1-boundary-audit.txt`）：
     - `git diff --name-only origin/main..HEAD` 共 33 个文件，全部位于 `docs/facet-diagnostics-and-fuzz/`、`src/core/`、`src/dom/`、`src/fuzz/`、`src/fuzz_browser_test/`，`0` 个越界文件（未触碰 `src/style/`、`src/style_dom/`、`src/style_browser_test/`、`src/dom_state/`、`src/dom_state_browser_test/`、根包 `src/moon.pkg`/`src/pkg.generated.mbti` 或 `docs/facet-roadmap/`）；
     - `src/core/` 与 `src/ssr/` `0` 处 `extern "js"` 声明；`StaticHost` 与 `StaticArrayHost` `0` 个 `Root` 字段；只读上游 `/Users/camus/Work/fluxionlab/delta` 与 `/Users/camus/Work/axii/axii` 零修改。
  3. 在合并 `origin/main` 后的工作树上执行全套 `C-01` + `C-02` + `C-03` 门禁（`evidence/cycle-7/m03-1-gates.txt`、`evidence/cycle-7/chromium-timing.json`）：
     - `moon fmt --check` 与 `moon info` + `git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'` 覆盖全仓 12 个包（`./src`、`./src/dom`、`./src/core`、`./src/ssr`、`./src/hydration`、`./src/fuzz`、`./src/fuzz_browser_test`、`./src/style`、`./src/style_dom`、`./src/style_browser_test`、`./src/dom_state`、`./src/dom_state_browser_test`）全部退出码 `0`、`.mbti` 零漂移；
     - 三后端（`native`、`js`、`wasm-gc`）`moon check --deny-warn` + `moon test` + `moon info` + `.mbti` 零漂移于 `./src/dom ./src/core ./src/ssr ./src/fuzz ./src/style`：各 `66/66` 通过；
     - `--target js` `moon check --deny-warn` 于 `./src/hydration ./src/fuzz ./src/fuzz_browser_test ./src/style_dom ./src/style_browser_test ./src/dom_state ./src/dom_state_browser_test` 零警告通过，`moon test --target js` 于 `./src/hydration ./src/fuzz ./src/style_dom ./src/dom_state` `28/28` 通过；
     - `bash scripts/ci.sh` 全部 6 道门禁退出码 `0`，Headless Chromium **6 套件共 `4094/4094` 全绿 `failed=0`**（`browser_smoke=1`、`core_browser_test=1322`、`dom_state_browser_test=430`、`fuzz_browser_test=1374`、`ssr_hydration_browser_test=721`、`style_browser_test=246`）；
     - 3 轮独立 `fuzz_browser_test` Chromium 计时：32 种子 `162.20–167.00 ms`（`5.07–5.22 ms/seed`），全套件页面总耗时 `217.20–220.60 ms`，宿主墙钟 `265.84–268.69 ms`，`pageErrors=[]`，远低于 `5000ms` 目标与 `15000ms` 硬限。
  4. 推送分支 `origin facet-diagnostics-and-fuzz`，创建 PR #3（`https://github.com/fluxionlab/facet/pull/3`），核验 `gh pr diff 3 --name-only` 零越界文件后执行 `gh pr merge 3 --merge` 合入 `main`（合入提交 `9c7a165fb27aac26c963b5445abd5d5e6fe3c658`，`mergedAt: 2026-12-07T04:05:30Z`），并确认 `git merge-base --is-ancestor a4ca227e33dc8885f05bafb23f97e3ffd829abb9 origin/main` 退出码 `0`（`evidence/cycle-7/m03-1-pr-merge.txt`）。
  5. 已将设计文档中 `M-03` 状态标为 `待审`，提交证据与记录检查点并推送至 `origin facet-diagnostics-and-fuzz`。
- **实际投入**：活动墙钟 `~4 min`（位于预计 `5–8 min` 范围内）。
- **对照预期的完成情况**：
  1. `c6` 验收者预期 1（完成包边界审计、`git fetch origin && git merge origin/main` 禁 rebase、运行全套 `C-01` + `C-02` + `C-03` 门禁全绿、`fuzz_browser_test: passed>=1374 failed=0` 且耗时 `< 5000ms`）：**全部达成**（`bash scripts/ci.sh` 6 套件 `4094/4094`、`fuzz_browser_test=1374` 实测 `217.2–220.6 ms`、三后端 `66/66`、JS `28/28`、`.mbti` 零漂移）。
  2. `c6` 验收者预期 2（完成推送、`gh pr create --fill` 与 `gh pr merge --merge`，PR 合入 `origin/main`，`M-03` 标为 `待审`，PR diff 零越界目录）：**全部达成**（PR #3 已 `MERGED` 至 `origin/main` `9c7a165fb27aac26c963b5445abd5d5e6fe3c658`，PR diff 33 文件零越界，`M-03` 已标 `待审`）。
- **进度量本步值及来源**：`m03-checks-open(down)` 建议验收者复验后记为 `0`（3 项完成条件中：包边界审计与 `.mbti` 零漂移已验证、合并 `origin/main` 与全门禁已验证、PR #3 已合入 `origin/main` 等待验收者在 `origin/main` 干净克隆执行最终独立复验）。
- **下一步提案及理由**：交由第 7 圈独立验收者在 `origin/main`（`9c7a165fb27aac26c963b5445abd5d5e6fe3c658`）的独立 `/tmp` 干净克隆上复验 `C-01` + `C-02` + `C-03` 全部命令、`gh pr view 3` 与包边界审计；若全部通过，将 `M-03` 标为 `已完成`、退休风险 `R-05`（`risks: 5/5`）、推进状态至 `已完成`。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：无。
