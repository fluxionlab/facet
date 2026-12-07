# 验收记录：facet-content-style

> 本文件由 `cycle 3` 独立验收者更新，保留四个常设段落与末尾「工作者提案」。

## 未闭合缺陷

无（`M-02` / `M-02.2` 已于 `cycle 3` 在干净克隆 `/tmp/facet-style-accept-3`（`0779e16` / 代码检查点 `4005878`）完成全量独立复验，0 阻塞实现缺陷，0 验证缺口；`M-02` 已标为 `已完成`，风险 `R-02` 与 `R-03` 已退休，进度切换至 `M-03` / `M-03.1`）。

## 根因与范围

- **上圈预期核对（`cycle 3` / `M-02.2` 与 `M-02` 整体验收）**：
  1. 预期 1（`src/style_browser_test/` 通过 `moon fmt --check`、`moon check --deny-warn --target js`、`moon info` `.mbti` 零漂移，并由 `node scripts/browser-test.mjs` 与 `bash scripts/ci.sh` 自动执行通过 `suites=4`、`style_browser_test` `failed=0` 且既有 3 组 2044 断言无退化）：**命中**（干净克隆 `0779e16` 实测 `moon fmt --check ./src/style ./src/style_dom ./src/style_browser_test` 通过、`moon check --deny-warn --target js ./src/style_dom ./src/style_browser_test` 零警告、`moon info` 零 diff、`bash scripts/ci.sh` 退出码 `0`，Headless Chromium `suites=4 passed=2290 failed=0`，其中 `browser_smoke=1/1`、`core_browser_test=1322/1322`、`ssr_hydration_browser_test=721/721`、`style_browser_test=246/246`；证据：`docs/facet-content-style/evidence/cycle-3/acceptor-c3-verification.txt`）。
  2. 预期 2（`src/style_browser_test/` 完整覆盖 `R-07(a)-(d)` 及 `R-02`/`R-03` 风险消除条件）：**命中**（源码逐项核验 4 组共 246 项真实 Chromium 断言覆盖 `getComputedStyle` 全语法与逃逸门禁、120 行 `RxListHost` 共享去重/切换/重排/清空、多层级联与 `order_sub`、SSR `head`/根容器/Portal 认领与条件 (a)/(b) 及 Case B 晋升/多根共享/漂移回退、6 类宿主生命周期、顶层预构建 SSR→Hydrate→remount 复用、显式 `*_in`、6 项域外拒收负例及 5 层严格归零；此外独立验收者在临时干净克隆中执行 3 项对抗探针：Probe A 变异 `manager.mbt` 条件 (b) 检出 4 项真实失败、Probe B 变异 `release_internal` DOM 移除检出 58 项真实泄漏失败、Probe C 构造未覆盖的部分激活 `<head>` SSR `[t0, t2]` + 动态 `t1` + 延迟分支 `t2` 场景 11/11 通过合计 `257/257`）。
  3. 预期 3（契约 `C-01`、`src/style_dom/` JS 单测与 `R-08` 边界审计零失败/零警告/零越界，`M-02` 标为 `待审` 并推送）：**命中**（`rg -n 'extern "js"' src/style` 零匹配、`src/style/` 三后端 `js`/`native`/`wasm-gc` 均 `11/11` 且 `_build/{js,native,wasm-gc}/debug/check/fluxionlab/facet/style/style.mbti` 各 `1965` 字节零差异、`src/style_dom/` `11/11`、`git diff --name-only d5fdc1e2..HEAD` 共 36 个文件越界数为 `0`，`0779e16` 已推送至 `origin/facet-content-style`）。
  4. 偏离与投入核对：工作者沿用 `.txt` 保存验证输出规避 `.gitignore` 忽略 `*.log`，满足干净克隆可读目的；实测活动墙钟 `~10 min`（低于预计 `15–20 min` 且全部预期命中）。
- **进度与里程碑状态**：独立复算 `m02-checks-open(down)` 由 `4` 归 `0`，`M-02` 标为 `已完成`（`milestones: 2/3`），退休风险 `R-02` 与 `R-03`（`risks: 4/4`）；切换至 `current-milestone: M-03`，实测当前 `origin/main` 为 `1f3d45e`（领先分支 13 个提交，分支尚未合并 `origin/main`、尚未建 PR、尚未在 `origin/main` 干净克隆复验），以实测初值 `3` 换量为 `m03-checks-open(down)`。
- **复现与阻塞判断**：无实现缺陷卡片，无逃逸或复现项。

## 下一步要达成的结果

- **当前里程碑与步**：`M-03` / `M-03.1`（边界审计、合并最新 `origin/main`、全门禁验证并通过 PR 合入 `origin/main`，标 `M-03` 为 `待审`）。
- **要成立的不变量与输入范围**：
  1. **合并最新 `origin/main`（禁止 rebase）**：
     - 先 `git fetch origin`，执行 `git merge origin/main` 将最新 `origin/main` 合并进 `facet-content-style`（严禁 `git rebase`）；若存在共享台账/清单冲突按仓库规则取并集，严禁改写其它并行任务（如 `Q-04` `src/dom_state/` 等）已合入 `main` 的文件。
  2. **严格边界隔离（`R-08`、`C-03`）**：
     - 合并 `origin/main` 后，`git diff --name-only origin/main..HEAD` 产出的全部变更文件必须 100% 落在 `src/style/`、`src/style_dom/`、`src/style_browser_test/` 与 `docs/facet-content-style/` 内，越界文件数严格为 `0`（严禁改动 `src/dom/`、`src/core/`、`src/ssr/`、`src/hydration/`、`src/dom_state/`、`src/moon.pkg`、`src/pkg.generated.mbti`、`scripts/`、队列文档或只读外部仓库）。
  3. **合并后全量门禁与三后端同构全绿（`C-01` + `C-02` + `bash scripts/ci.sh`）**：
     - 在合并 `origin/main` 后的工作树上执行全部显式子包门禁（`! rg -n 'extern "js"' src/style`、`moon fmt --check ./src/style ./src/style_dom ./src/style_browser_test`、`./src/style` 三后端 `moon check --deny-warn`/`moon test`/`moon info` 与三份 `_build/<t>/debug/check/fluxionlab/facet/style/style.mbti` 逐字节 `diff -u` 零差异、`./src/style_dom` 与 `./src/style_browser_test` `moon check --deny-warn --target js`/`moon test`/`moon info` 零漂移）以及全仓 `bash scripts/ci.sh`（全部套件 `failed=0`，包含 `origin/main` 上新增的其它测试套件均零退化）。
  4. **PR 创建与合入 `origin/main`（`R-09`）**：
     - 推送最新 `facet-content-style` 分支到 `origin`，执行 `gh pr create --fill` 创建针对 `main` 的 PR，并通过 `gh pr merge --merge` 合入 `origin/main`（注意不删除本地/远端工作分支或确保 worktree 分支继续可用），合入后执行 `git fetch origin` 并验证代码检查点提交已为 `origin/main` 祖先（`git merge-base --is-ancestor <merged-head> origin/main`），且 `gh pr view` 显示 `MERGED`。
- **判定标准与完成条件**：
  - 上述 4 项全部达成，合并后全量门禁输出、边界审计结果、PR 链接/编号与合入提交 SHA 写入 `docs/facet-content-style/evidence/cycle-4/`；
  - 在设计文档中将 `M-03` 标为 `待审`，在验收记录末尾写好「工作者提案」并追加 `retro.md`，提交文档检查点并推送至 `origin facet-content-style`（随后由 `cycle 4` 独立验收者在 `origin/main` 的干净克隆上执行最终全量复验）。
- **下一圈（`cycle 4`）可二元判定的预期**：
  1. 分支 `facet-content-style` 已以 `git merge origin/main`（非 rebase）合入最新 `origin/main` 且 `R-08` 相对 `origin/main` 越界文件数为 `0`，PR 已通过 `gh pr merge --merge` 合入 `origin/main`（`gh pr view` 为 `MERGED` 且 `git merge-base --is-ancestor` 通过）。
  2. 验收者在 `origin/main` 干净克隆 `/tmp/facet-style-accept-4` 执行契约 `C-01`（零 `extern "js"`、三后端检查/单测/三份 `style.mbti` 逐字节一致）、契约 `C-02`（`src/style_dom` 与 `src/style_browser_test` 检查/单测/零漂移）与 `bash scripts/ci.sh` 全部零警告、零失败通过。
  3. 全部 3 个里程碑达到 `已完成`、全部 4 项风险 `已退休`、`M-03` 标为 `待审` 且证据齐全，满足任务终验 `已完成` 条件。
- **预计投入**：工作者 `M-03.1` 约 `8–12 min`；随后 `cycle 4` 独立验收（含 `origin/main` 干净克隆全量终验）约 `6–8 min`。

## 门禁

- **当前应红（待 `M-03.1` 合入 `origin/main` 后转绿）**：
  - `git merge-base --is-ancestor 400587840abad2f34dc410a5941e38cef523c960 origin/main`（当前 `origin/main` 不含本分支提交）
  - `gh pr list --head facet-content-style --state merged`（当前无已合入 PR）
- **完成应绿（`M-03` 标 `待审` 前及 `origin/main` 干净克隆终验均必须全部通过）**：
  - `export PATH="$HOME/.moon/bin:/Users/camus/.nvm/versions/node/v26.11.1/bin:$PATH"`
  - `git diff --name-only origin/main..HEAD | grep -Ev '^(src/(style|style_dom|style_browser_test)/|docs/facet-content-style/)'`（合并后提交 PR 前，必须无输出）
  - `! rg -n 'extern "js"' src/style`
  - `moon fmt --check ./src/style ./src/style_dom ./src/style_browser_test`
  - `for t in js native wasm-gc; do moon check --deny-warn --target "$t" ./src/style && moon test --target "$t" ./src/style && moon info --target "$t" ./src/style; done`
  - `diff -u _build/js/debug/check/fluxionlab/facet/style/style.mbti _build/native/debug/check/fluxionlab/facet/style/style.mbti && diff -u _build/js/debug/check/fluxionlab/facet/style/style.mbti _build/wasm-gc/debug/check/fluxionlab/facet/style/style.mbti`
  - `moon info ./src/style ./src/style_dom ./src/style_browser_test && git diff --exit-code -- 'src/style/*.mbti' 'src/style_dom/*.mbti' 'src/style_browser_test/*.mbti'`
  - `moon check --deny-warn --target js ./src/style_dom ./src/style_browser_test && moon test --target js ./src/style_dom`
  - `bash scripts/ci.sh`
  - `git fetch origin && git merge-base --is-ancestor <pr-head-sha> origin/main`
- **不得退化**：
  - `src/style/` 三后端 `11/11`、三份 `style.mbti` 逐字节一致、零 `extern "js"`
  - `src/style_dom/` `11/11` 与 `src/style_browser_test/` `246/246` 全部通过
  - `origin/main` 上所有既有套件（含 `browser_smoke`、`core_browser_test`、`ssr_hydration_browser_test` 及已合入的其它子包套件）全部零失败、零警告通过

## 工作者提案

- **本步做了什么（`M-03.1`）**：
  1. 提交 `cycle 3` 验收记录与 `M-03.1` 派发文档（`ee892ae`），执行 `git fetch origin` 与 `git merge origin/main --no-edit`（非 rebase，零冲突，干净合入 `origin/main` `1f3d45e`，形成合并提交 `fcbc35d6e79a2d8e2ffc1d07e6ff8b53d129683b`），完整保留并行任务 `Q-04`（`src/dom_state/` 等 32 个文件）无任何修改。
  2. 执行 `R-08` 严格边界审计与检测器负向自查：`git diff --name-only 1f3d45e..fcbc35d` 共 37 个文件全部落在 `src/style/`、`src/style_dom/`、`src/style_browser_test/` 与 `docs/facet-content-style/`，越界文件数严格为 `0`；负向自查验证过滤正则能捕获 `src/dom/predicates.mbt`、`src/core/host.mbt`。
  3. 在合并后的 `fcbc35d` 上执行全部 `C-01`、`C-02` 显式子包门禁与全仓 `bash scripts/ci.sh`，全部零警告、零失败通过：
     - `! rg -n 'extern "js"' src/style` 零匹配；
     - `moon fmt --check ./src/style ./src/style_dom ./src/style_browser_test` 通过；
     - `./src/style` 三后端（`js`/`native`/`wasm-gc`）`moon check --deny-warn`、`moon test`（`11/11` × 3）与 `moon info` 全绿，三份 `_build/{js,native,wasm-gc}/debug/check/fluxionlab/facet/style/style.mbti` 各 `1965` 字节 `diff -u` 零差异，`src/{style,style_dom,style_browser_test}/*.mbti` 零未提交漂移；
     - `./src/style_dom` 与 `./src/style_browser_test` `moon check --deny-warn --target js` 零警告，`./src/style_dom` `moon test --target js` `11/11` 通过；
     - `bash scripts/ci.sh` 全 6 道门禁通过：`native`/`wasm-gc` 各 `29/29`（`src/ssr` 18 + `src/style` 11），Headless Chromium `suites=5 passed=2720 failed=0`（`browser_smoke=1/1`、`core_browser_test=1322/1322`、`dom_state_browser_test=430/430`、`ssr_hydration_browser_test=721/721`、`style_browser_test=246/246`）。
  4. 推送 `facet-content-style` 至 `origin`，通过 `gh pr create --fill --base main --head facet-content-style` 创建 **PR #2**（`https://github.com/fluxionlab/facet/pull/2`），并通过 `gh pr merge 2 --merge`（保留分支）成功合入 `origin/main`（合并提交 `f198ba9af85e4a2b1ac42afeb6621a8f2003a623`）。
  5. `git fetch origin` 核实：`gh pr view 2` 状态为 `MERGED`（`mergedAt=2026-12-07T03:08:31Z`），`git merge-base --is-ancestor fcbc35d6e79a2d8e2ffc1d07e6ff8b53d129683b origin/main` 与 `git merge-base --is-ancestor 400587840abad2f34dc410a5941e38cef523c960 origin/main` 均退出码 `0`，且 `1f3d45e..f198ba9` 越界文件数为 `0`。
  6. 完整验证输出与 PR 合入证据写入 `docs/facet-content-style/evidence/cycle-4/m03-1-verification.txt`，并在设计文档中将 `M-03` 标为 `待审`。
- **实际投入**：活动墙钟约 `3 min`（预计 `8–12 min`）。
- **对照预期的完成情况**：
  - 预期 1（非 rebase 合并最新 `origin/main`、`R-08` 越界 `0`、PR 经 `gh pr merge --merge` 合入 `origin/main` 且 `MERGED` + `is-ancestor` 通过）：自测全部达成（合并提交 `f198ba9af85e4a2b1ac42afeb6621a8f2003a623`，PR #2）。
  - 预期 2（合并后全量 `C-01`、`C-02` 与 `bash scripts/ci.sh` 全绿）：自测全部达成（`suites=5 passed=2720 failed=0`，三后端 `style.mbti` 逐字节一致），待 `cycle 4` 独立验收者在 `origin/main`（`f198ba9`）干净克隆 `/tmp/facet-style-accept-4` 独立复验。
  - 预期 3（`M-03` 标为 `待审` 且证据齐全）：已达成。
- **进度量的本步值及来源**：`m03-checks-open(down)` 自评由 `3` 降至 `1`（核对点 (1) 合并 `origin/main` + `R-08` 零越界 + 全门禁通过、(2) PR #2 合入 `origin/main` 均已完成；核对点 (3) `origin/main` 干净克隆独立终验待 `cycle 4` 验收者执行并归 `0`；证据：`docs/facet-content-style/evidence/cycle-4/m03-1-verification.txt`）。
- **下一步提案及理由**：派发 `cycle 4` 独立验收者在 `origin/main`（`f198ba9af85e4a2b1ac42afeb6621a8f2003a623`）的干净克隆 `/tmp/facet-style-accept-4` 上执行全量终验（`C-01` + `C-02` + `C-03` + `bash scripts/ci.sh`）；复验通过后将 `M-03` 标为 `已完成`、`status` 置为 `已完成`，进入主 agent 终态文档合入与队列接力流程。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：无。
