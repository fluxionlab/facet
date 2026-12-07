# 验收记录：facet-dom-state

> 本文件由 `cycle 2` 验收者于干净克隆复验后覆盖更新（保留四个常设段落与末尾工作者提案段）。

## 未闭合缺陷

无（`cycle 2` 对 `M-02` 检查点 `518c77e` / `f06db4f` 在干净克隆 `/tmp/facet-dom-state-verify-2` 上独立复跑全部 8 道 `M-02` 门禁及 `moon test --target js --release ./src ./src/dom_state`，全部退出码 `0`：Node 单测 debug/release `9/9`（含根包 `10/10`）、`bash scripts/ci.sh` 4 套件 `2,474/2,474`、`dom_state_browser_test` debug/release 均 `430/430`、`0` 失败、`pageErrors=[]`、强隔离 `ISOLATION_OK: 28` 零越界；对抗审查未发现阻塞性实现缺陷或契约定义缺陷；`M-02` 已标为 `已完成`）。

## 根因与范围

无（尚无实现缺陷卡片）。

## 下一步要达成的结果

- **归属里程碑与步**：`M-03` / `M-03.1`（强隔离审计、合并最新 `origin/main`、全量与 Release 门禁复跑、PR 合入 `main` 并交终验，以退休风险 `R-05`）。
- **需成立的不变量与输入范围**：
  1. **强隔离路径边界（`R-09`、`C-03`）**：相对分叉基线 `ef73bd8bd91ab757f9316477c686aed642779763` 及最终 PR 改动集（`gh pr view --json files`）100% 属于 `{src/dom_state/**, src/dom_state_browser_test/**, docs/facet-dom-state/**}`，不得改动 `src/dom/`、`src/core/`、`src/ssr/`、`src/hydration/`、`src/style/`、`src/style_dom/`、`src/fuzz/`、`src/moon.pkg`、`src/pkg.generated.mbti`、队列文档或任何只读外部仓库（`/Users/camus/Work/fluxionlab/delta`、`/Users/camus/Work/axii/axii`）。
  2. **合并最新 `origin/main` 无退化（`D-07`、`R-05`）**：在 `facet-dom-state` 分支执行 `git fetch origin && git merge origin/main`（严禁 `rebase`；若出现共享台账/清单冲突按仓库规则取并集），合并后在最新代码上全量通过 `M-02` 全部门禁（含子包格式化、`.mbti` 零漂移、`--deny-warn`、`bash scripts/ci.sh`、同构 `native`/`wasm-gc` 检查与单测、`moon test --target js --release ./src ./src/dom_state`、`moon build --target js --release ./src/dom_state_browser_test` 与 `C-02` Release Headless Chromium 命令）。
  3. **PR 创建与合入 `origin/main`（`R-09`、`D-07`）**：推送最新提交到 `origin facet-dom-state`，通过 `gh pr create --fill` 创建 PR 并通过 `gh pr merge --merge` 合入 `main`；确认 `gh pr view --json state,mergeCommit,files` 状态为 `MERGED`、PR 改动路径零越界、且 `origin/main` 已包含 PR head（`git fetch origin && git merge-base --is-ancestor <pr-head> origin/main`）。
  4. **验收记录与证据就绪**：在 `docs/facet-dom-state/evidence/cycle-3/` 留存合并后门禁与 PR 合入证据（含 PR 编号、PR head commit、merge commit、`gh pr view --json files` 路径列表），将设计文档 `M-03` 状态标为 `待审`，提交并推送文档检查点至 `origin facet-dom-state`（供 `cycle 3` 验收者在 `origin/main` 干净克隆上完成终验；终态之后再由主 agent 按规范把终态记录提交合入 `main`）。
- **完成条件**：
  - 下方 `M-03` 全部门禁命令在合并最新 `origin/main` 后退出码均为 `0`；
  - PR 已成功合入 `origin/main`（`MERGED`），且 `gh pr view --json files` 越界文件数为 `0`；
  - 已在 `docs/facet-dom-state/evidence/cycle-3/` 留存完整证据、将 `M-03` 标为 `待审` 并提交推送检查点到 `origin facet-dom-state`。
- **下一圈可二元判定的预期（供 `cycle 3` 验收者核对）**：
  1. PR 已合入 `origin/main`（`gh pr view --json state` 为 `MERGED` 且 `git merge-base --is-ancestor <pr-head> origin/main` 退出码 `0`），`gh pr view --json files` 100% 落在 `{src/dom_state/**, src/dom_state_browser_test/**, docs/facet-dom-state/**}`，越界文件数为 `0`。
  2. 在 `origin/main` 全新干净克隆（`/tmp/facet-dom-state-verify-3`）执行 `bash scripts/ensure-deps.sh` 后，全量 `M-02`/`M-03` 门禁（子包 `moon fmt --check`、`moon info --target js && git diff --exit-code`、`moon check --deny-warn`、`moon test --target js ./src/dom_state`、`moon test --target js --release ./src ./src/dom_state`、`bash scripts/ci.sh`、`moon build --target js --release ./src/dom_state_browser_test` + `C-02` Release Headless Chromium 命令）全部退出码 `0`、`dom_state_browser_test` debug/release 均为 `failed = 0`、`pageErrors = []`。
  3. 风险 `R-05` 退休（`risks: 5/5`）、里程碑 `M-03` 标为 `已完成`（`milestones: 3/3`），满足全部核心目标 1–3 与 `R-01`..`R-09` 终验条件，可将任务状态更新为 `已完成`。
- **预计投入**：工作者步 `M-03.1` `~6–10 min`，随后 `cycle 3` 验收者在 `origin/main` 干净克隆终验 `~5–7 min`；付费验证 `0 美元`。

## 门禁

- **当前应红（`M-03` 尚未完成）**：
  - 尚未合并最新 `origin/main` 并通过 PR 合入 `main`（`m03-checks-open(down) = 3`）。
- **完成 `M-03` 应绿（合入前在分支执行，并由验收者在 `origin/main` 干净克隆复验）**：
  1. `moon fmt --check ./src ./src/dom_state ./src/dom_state_browser_test`
  2. `moon info --target js ./src ./src/dom_state ./src/dom_state_browser_test && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  3. `moon check --deny-warn --target js ./src/dom_state ./src/dom_state_browser_test`
  4. `moon test --target js ./src/dom_state`
  5. `moon test --target js --release ./src ./src/dom_state`
  6. `bash scripts/ci.sh`（全部套件 `failed = 0`，`dom_state_browser_test` 自动发现且 `passed > 0`、`failed = 0`）
  7. `moon build --target js --release ./src/dom_state_browser_test` + `C-02` Release Headless Chromium 命令（`release_summary.passed > 0`、`release_summary.failed === 0`、`pageErrors.length === 0`）
  8. PR 与隔离审计门禁：`gh pr view --json state,files` 状态为 `MERGED` 且全部改动路径 100% 匹配 `/^(src\/dom_state\/|src\/dom_state_browser_test\/|docs\/facet-dom-state\/)/`；`git fetch origin && git merge-base --is-ancestor <pr-head> origin/main` 退出码 `0`。
- **不得退化**：
  - 既有 `browser_smoke`（`1`）、`core_browser_test`（`1,322`）、`ssr_hydration_browser_test`（`721`）、`dom_state_browser_test`（`430`）及 `origin/main` 新增并行套件全部断言全绿；
  - `src/ssr`、`src/style`（若已在 `origin/main` 存在）三后端（`js`/`native`/`wasm-gc`）检查与单测全绿。

## 工作者提案

- **本步（`M-03.1`）做了什么**：
  1. 先提交 `cycle 2` 验收记录未提交变更（`c50ff89`），核实强隔离边界相对基线 `ef73bd8bd91ab757f9316477c686aed642779763` 零越界，只读外部仓库 `/Users/camus/Work/fluxionlab/delta` 与 `/Users/camus/Work/axii/axii` 均未改动，且 `src/dom_state/` 无 `Form` 组件；
  2. 执行 `git fetch origin && git merge --no-edit origin/main`（无 rebase、零冲突，合并提交 `660cc6f120d2c93aaf777d8e83a468b0fe2d70fe` 接入 `origin/main` 提交 `b8a5fd3`）；
  3. 在合并后的干净工作树上完整执行 `M-03` 全部 8 道门禁（退出码全为 `0`，完整输出见 `docs/facet-dom-state/evidence/cycle-3/m03-gates.txt`）：
     - `moon fmt --check ./src ./src/dom_state ./src/dom_state_browser_test` → `0`；
     - `moon info --target js ./src ./src/dom_state ./src/dom_state_browser_test && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'` → `0`；
     - `moon check --deny-warn --target js ./src/dom_state ./src/dom_state_browser_test` → `0`（零警告）；
     - `moon test --target js ./src/dom_state` → `9/9` 通过；
     - `moon test --target js --release ./src ./src/dom_state` → `10/10` 通过；
     - `bash scripts/ci.sh` → 全 6 道门禁通过（同构 `native`/`wasm-gc` 各 `18/18`，Real Headless Chromium 4 套件共 `2,474/2,474`、`0` 失败，其中 `dom_state_browser_test` `430/430`）；
     - `moon build --target js --release ./src/dom_state_browser_test` + `C-02` Release Headless Chromium 命令 → `release_summary: { suite: "dom_state_browser_test", passed: 430, failed: 0, failures: [] }, pageErrors: []`；
     - 合并后强隔离路径审计（`origin/main..HEAD` 与 `ef73bd8..HEAD^1`）→ `29/29` 全部属于 `{src/dom_state/**, src/dom_state_browser_test/**, docs/facet-dom-state/**}`，越界 `0`；
  4. 推送 `660cc6f120d2c93aaf777d8e83a468b0fe2d70fe` 至 `origin facet-dom-state`，通过 `gh pr create --fill` 创建 PR #1（`https://github.com/fluxionlab/facet/pull/1`），合并前核实 `gh pr view 1 --json files` `29` 个文件零越界，再通过 `gh pr merge 1 --merge` 合入 `main`；
  5. 核验 `gh pr view 1 --json number,url,state,mergeCommit,headRefOid,files` 为 `MERGED`（PR head `660cc6f120d2c93aaf777d8e83a468b0fe2d70fe`、merge commit `293b3862afac08927d5ea671d845bc89110a3a3c`、`outOfScope: []`）且 `git fetch origin && git merge-base --is-ancestor 660cc6f120d2c93aaf777d8e83a468b0fe2d70fe origin/main` 退出码 `0`；
  6. 留存证据 `docs/facet-dom-state/evidence/cycle-3/m03-gates.txt`，将设计文档 `M-03` 标为 `待审`，并推送文档检查点至 `origin facet-dom-state`。
- **实际投入**：活动墙钟 `~4 min`；付费验证 `0 美元`。
- **对照预期的完成情况**：
  - 预期 1（强隔离审计 + 合并 `origin/main` 后全量门禁与 Release Chromium 全绿）：已自测达成（`m03-gates.txt` 全部 8 道门禁退出码 `0`，越界 `0`）；
  - 预期 2（PR 创建并合入 `origin/main` 且 `gh pr view --json files` 零越界、`is-ancestor` 退出码 `0`）：已达成（PR #1 `MERGED`，merge commit `293b3862afac08927d5ea671d845bc89110a3a3c`）；
  - 预期 3（`origin/main` 干净克隆终验、退休 `R-05` 并标任务 `已完成`）：待 `cycle 3` 验收者在 `origin/main` 干净克隆独立复验判定。
- **进度量的本步值及来源**：`m03-checks-open(down)` 建议核验值 `1`（分支合并门禁与 PR 合入 2 项已由工作者自测完成，剩余 1 项为验收者在 `origin/main` 干净克隆执行终验；终验通过后即归 `0`）；最终数值由 `cycle 3` 验收者独立实测写入。
- **下一步提案及理由**：交 `cycle 3` 验收者在 `origin/main`（`293b3862afac08927d5ea671d845bc89110a3a3c`）全新干净克隆 `/tmp/facet-dom-state-verify-3` 上执行终验（核对 PR #1 `MERGED`、改动文件隔离零越界、`is-ancestor`、`M-02`/`M-03` 全量门禁与 Release Headless Chromium 命令）；若全部通过则退休 `R-05`（`risks: 5/5`）、将 `M-03` 标为 `已完成`（`milestones: 3/3`）并将任务 `status` 更新为 `已完成`。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：无。
