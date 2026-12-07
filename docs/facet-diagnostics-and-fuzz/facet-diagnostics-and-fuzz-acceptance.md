# 验收记录 — `facet-diagnostics-and-fuzz`

## 未闭合缺陷

第 7 圈（`M-03.1` / `M-03` 待审及全任务最终独立验收）结论：**`已完成`**（`cycle` 推进至 `7/8`，`M-03` 标为 `已完成`，`milestones` 更新为 `3/3`；退休风险 `R-05`，`risks` 更新为 `5/5`；`progress` 记入 `0`，完整序列为 `m03-checks-open(down): 5, 3, 0 || 5, 4, 2, 1, 0 || 3, 0`；`status` 更新为 `已完成`）。

- 当前未闭合阻塞缺陷：**`0` 项**。
- 全任务历史缺陷（均已于 `M-02` 闭合，最终核验零退化）：
  - `DEF-01`（已闭合 · `c4`）：`生命周期未闭合 · src/core/rx_list.mbt`（倒置多节点 Fragment 行销毁零残留）。
  - `DEF-02`（已闭合 · `c4`）：`生命周期未闭合 · src/core/rx_list.mbt`（渲染抛错触发 `on_error` 同步 `root.destroy()` 零回退 `EmptyHost` 泄漏）。
  - `DEF-03`（已闭合 · `c4`）：`生命周期未闭合 · src/core/host.mbt`（未注册 `on_error` 挂载 `abort` 全同类回滚零泄漏）。
  - `DEF-04`（已闭合 · `c6`）：`异步竞态 · src/core/rx_list.mbt`（CSR 与 Hydrate 初始挂载缓冲回放循环全程保持 `buffering = true` 串行 FIFO，零错误、零崩溃、零泄漏）。

## 根因与范围

- **第 7 圈（`M-03` 与全任务最终核验）`origin/main` 独立远程干净克隆复验事实**：
  - **PR #3 与合并拓扑核验**：
    - `git ls-remote origin refs/heads/main` 实证 `origin/main` 指向 `9c7a165fb27aac26c963b5445abd5d5e6fe3c658`；
    - `gh pr view 3` 确认 PR #3（`https://github.com/fluxionlab/facet/pull/3`）状态为 `MERGED`（`mergedAt: 2026-12-07T04:05:30Z`，`mergeCommit: 9c7a165fb27aac26c963b5445abd5d5e6fe3c658`，`headRefOid: a4ca227e33dc8885f05bafb23f97e3ffd829abb9`）；
    - 父提交拓扑实证：`a4ca227` 具双父提交（`0b7c31d` 与 `dd8b246`），确认采用 `git merge origin/main`（未 rebase）；`9c7a165` 具双父提交（`dd8b246` 与 `a4ca227`），确认采用 `--merge` 合并入 `main`；
    - `git diff --name-only origin/main..HEAD -- src/` 为空（分支领先 `origin/main` 仅含 `docs/facet-diagnostics-and-fuzz/` 记录提交）。
  - **并行包边界与静态不变量终审**：
    - `git diff --name-only 9c7a165^1..9c7a165` 与 `gh pr diff 3 --name-only` 一致，净合入 `main` 共 33 个文件，全部位于 `docs/facet-diagnostics-and-fuzz/`、`src/core/`、`src/dom/`、`src/fuzz/`、`src/fuzz_browser_test/`，`0` 个越界文件（未触碰 `src/style/`、`src/style_dom/`、`src/style_browser_test/`、`src/dom_state/`、`src/dom_state_browser_test/`、根 `src/moon.pkg` / `src/pkg.generated.mbti` 或 `docs/facet-roadmap/`）；
    - `src/core/` 与 `src/ssr/` `0` 处 `extern "js"` 声明（仅 `src/core/context.mbt:5` 文档注释提及）；`StaticHost` 与 `StaticArrayHost` `0` 个 `Root` 字段；
    - 只读外部仓库核验：`/Users/camus/Work/fluxionlab/delta` 零改动；`/Users/camus/Work/axii/axii` 仅含既有的未跟踪无关文档，零已跟踪文件修改。
  - **独立远程干净克隆 `/tmp/facet-accept-c7`（`git clone --branch main --single-branch https://github.com/fluxionlab/facet.git`，`HEAD = 9c7a165fb27aac26c963b5445abd5d5e6fe3c658`，验证后已清理）全套 `C-01` + `C-02` + `C-03` 门禁一次全绿**：
    - `bash scripts/ensure-deps.sh`：退出码 `0`；
    - `moon fmt --check ./src ./src/dom ./src/core ./src/ssr ./src/hydration ./src/fuzz ./src/fuzz_browser_test ./src/style ./src/style_dom ./src/style_browser_test ./src/dom_state ./src/dom_state_browser_test`：退出码 `0`（注：单独检查 `src/browser_smoke/main.mbt` 时可见 Q-00 既有未格式化历史签名，属范围外基线现状且不在 `scripts/ci.sh` 范围与本任务 diff 内）；
    - `moon info` + `git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'` 覆盖全部 15 个包：退出码 `0`（全仓已跟踪 `.mbti` 零漂移）；
    - 三后端（`native`、`js`、`wasm-gc`）`moon check --deny-warn` + `moon test` + `moon info` + `.mbti` 零漂移于 `./src/dom ./src/core ./src/ssr ./src/fuzz ./src/style`：全部退出码 `0`，三后端各 `66/66` 通过；
    - 显式 `--target js` `moon check --deny-warn` 于全部其余 10 个包（`./src`、`./src/hydration`、`./src/fuzz_browser_test`、`./src/core_browser_test`、`./src/ssr_hydration_browser_test`、`./src/browser_smoke`、`./src/style_dom`、`./src/style_browser_test`、`./src/dom_state`、`./src/dom_state_browser_test`）零警告通过，`moon test --target js` 于 `./src ./src/hydration ./src/fuzz ./src/style_dom ./src/dom_state` `29/29` 通过；
    - `bash scripts/ci.sh` 全部 6 道门禁退出码 `0`，真实 Headless Chromium **6 套件共 `4094/4094` 全绿 `failed=0`**（`browser_smoke=1`、`core_browser_test=1322`、`dom_state_browser_test=430`、`fuzz_browser_test=1374`、`ssr_hydration_browser_test=721`、`style_browser_test=246`，既有套件及并行 `Q-03`/`Q-04` 套件零退化）；
    - 独立 2 轮 Headless Chromium 计时（`fuzz_browser_test`）：`seeds=32`、`totalSteps=2080`、32 种子耗时 `163.00–171.10 ms`（`5.09–5.35 ms/seed`）、全套件页面总耗时 `220.70–227.30 ms`、宿主墙钟 `265.28–272.36 ms`、`passed=1374`、`failed=0`、`pageErrors=[]`，远低于 `5000ms` 设计目标与 `15000ms` 硬限。
- **核心目标、契约与编号要求最终核验**：
  - 核心目标 1（`C-01`、`R-01..R-05`）：通过（`src/fuzz/` 三后端 `7/7`、`fuzz_browser_test` 32 种子 × 60–100 步 5 类复合结构 × 12 操作双轨零分歧、零漂移、负向 `seed/step/op` 校验、双层存活诊断严格归零）。
  - 核心目标 2（`C-02`、`R-05..R-07`）：通过（开发诊断开关关闭零驻留且跳过 `O(N)` 扫描、开启捕获全类 DOM 篡改含 `Root::destroy` 非列表根区间倒置、全 6 类回调异常隔离清理与后续会话可恢复、`fatalBugs` 全部适用深水区边界回归与 `DEF-01..04` 闭合）。
  - 核心目标 3（`C-03`、`R-08..R-09`）：通过（PR #3 零越界包边界、非 rebase 合并 `origin/main` 并 `--merge` 合入、`origin/main` 远程干净克隆全门禁全绿）。
  - 硬预算核对：付费验证费用 `0 美元 / 0 美元`；单浏览器套件实测 `~224 ms / 15000 ms`；累计 `7/8` 圈在估算内完成。

## 下一步要达成的结果

- **任务状态**：`已完成`（无后续开发或验收步）。
- **交接主 agent 终态收尾动作**（依 Task 终态条款执行）：
  1. 补充 `retro.md` 终态总结并向用户报告；
  2. 将终态文档记录提交合入 `main`（`git fetch origin && git merge --no-edit origin/main && git push origin HEAD:main`，仅含 `docs/facet-diagnostics-and-fuzz/` 记录提交）；
  3. 按队列接力条款启动新会话执行 `/Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`（`-w /Users/camus/Work/fluxionlab/facet`）。

## 门禁

- **当前应红**：无（全部里程碑与契约均已达成）。
- **最终验收已全绿（`origin/main` 干净克隆 `9c7a165fb27aac26c963b5445abd5d5e6fe3c658`）**：
  - `git diff --name-only 9c7a165^1..9c7a165` 与 `gh pr diff 3 --name-only`：33 文件零越界目录
  - `moon fmt --check`（全任务及并行 12 包）：退出码 `0`
  - `moon info` + `git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`（全部 15 包）：退出码 `0`
  - 三后端（`native`、`js`、`wasm-gc`）`moon check --deny-warn` + `moon test` + `moon info` 于 `./src/dom ./src/core ./src/ssr ./src/fuzz ./src/style`：各 `66/66` 通过、`.mbti` 零漂移
  - `--target js` `moon check --deny-warn`（其余 10 包）与 `moon test`（`./src ./src/hydration ./src/fuzz ./src/style_dom ./src/dom_state`）：`29/29` 通过
  - `bash scripts/ci.sh`：全部 6 道门禁退出码 `0`，Headless Chromium 6 套件 `4094/4094` 全绿（`browser_smoke=1`、`core_browser_test=1322`、`dom_state_browser_test=430`、`fuzz_browser_test=1374`、`ssr_hydration_browser_test=721`、`style_browser_test=246`）
  - 独立 2 轮 `fuzz_browser_test` 计时：`220.70–227.30 ms`（32 种子 `163.00–171.10 ms`、`pageErrors=[]`）
- **不得退化**：
  - 以上全部 6 个 Chromium 套件（`4094` 断言）、三后端同构包检查单测、`src/core/` 与 `src/ssr/` 零 `extern "js"`、`StaticHost`/`StaticArrayHost` 零新增 `Root` 字段。

## 工作者提案

（任务已于第 7 圈完成最终独立验收，无需后续工作者提案。）
