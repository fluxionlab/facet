# 验收记录 — `facet-diagnostics-and-fuzz`

## 未闭合缺陷

第 5 圈（`M-02.2` / `M-02` 待审复验）独立验收结论：**`不接受`**（`cycle` 推进至 `5/8`，`progress` 更新为 `m02-checks-open(down): 5, 3, 0 || 5, 4, 2, 1`，`M-02` 恢复为 `开放`，`next-step` 仍指向 `M-02.2` 以闭合 1 项阻塞实现缺陷 `DEF-04`）。

- 当前未闭合阻塞缺陷：**`1` 项**（`DEF-04`）：

### 缺陷卡片 `DEF-04`（未闭合 · 阻塞）

- **现象**：`RxListHost` 在初始挂载期间（CSR 与 Hydrate 双端）触发二级及以上同步链式重入列表变更时发生错序、更新丢失、误报不变量错误或未捕获崩溃。具体表现为：初始列表 `["a"]`，行 `"a"` 的 `use_effect` 同步 `list.push("b")`（或依次 `push("b"); push("c")`），随后被缓冲回放的行 `"b"` 的 `use_effect` 再同步调用 `list.push("c")`（或 `list.push("d"); list.set(2, "C")`）时：
  - CSR 在开启 `dev_diagnostics` 下误报 `RxListHost invariant broken: row count (2) != list.peek_length() (3)`，多补丁交错下进一步报错 `SetAt index out of range` 且最终 DOM 永久损坏为 `a,b,c,d`（丢失 `SetAt(2, "C")` 更新，预期 `a,b,C,d`）；
  - Hydrate 在 `hydrate_root` 期间直接抛出未捕获 `abort` 崩溃（`RxListHost row render error: ComponentHost(...) use_effect error: RxListHost invariant broken: row count (2) != list.peek_length() (3)` / `(4)`）。
- **证据**：在 commit `b95f370`（代码提交 `dfe07bd`）独立干净克隆 `/tmp/facet-accept-c5` 的真实 Headless Chromium 中运行对抗探针 `C5_PROBE_1_simple`、`C5_PROBE_1a`、`C5_PROBE_1b` 实证复现：
  - `FAIL: C5_PROBE_1_simple CSR: zero errors (actual=RxListHost invariant broken: row count (2) != list.peek_length() (3), expected=)`
  - `FAIL: test_c5_probe_1_nested: uncaught abort (RxListHost row render error: ComponentHost(P1sh-b) use_effect error: RxListHost invariant broken: row count (2) != list.peek_length() (3))`
  - `FAIL: C5_PROBE_1a: nested reentrant queued_patches CSR DOM order (actual=a,b,c,d, expected=a,b,C,d)`、`zero errors (actual=3, expected=0)`、`follow-up push DOM order (actual=a,b,c,d,e, expected=a,b,C,d,e)`
  - `FAIL: test_c5_adversarial_probes: uncaught abort (RxListHost row render error: ComponentHost(P1bRow-b) use_effect error: RxListHost invariant broken: row count (2) != list.peek_length() (4))`
  - 对照验证：挂载完成后相同链式重入（`test_c5_post_mount_chain` 经 `@delta.PatchChannel` 在 `Runtime::flush` 内交付）以 `0` 错误产出精确 DOM `a,b,c,D,e`。
- **根因机制与模块**：`异步竞态 · src/core/rx_list.mbt`（`mount_rx_list_typed` L1436–1465 与 `mount_rx_list_typed_hydrate` L1768–1797 在进入回放 `queued_patches` 循环前提前解除串行缓冲标记，导致在 `@delta.Runtime::flush()` 之外直接调用 `handle_rx_list_patches` 时，回放过程中触发的新变更未经排队而同步重入 `handle_rx_list_patches`，抢跑于当前未提交的 `host.rows` 与后续待回放补丁之前）。
- **能否在任务基线上复现**：在基线 `b8a5fd3a` 上初始挂载期连单级 `use_effect` 变更均未订阅而直接丢失（已见 `evidence/cycle-5/red-repro.log`）；本缺陷位于 `M-02.2`（`dfe07bd`）新增的初始挂载缓冲回放路径中。
- **阻塞判断与依据**：**阻塞（范围内）**。依据概念 8：① 位于本任务为当前里程碑（`M-02.2`）直接修改的产品代码（`src/core/rx_list.mbt`）中；② 直接违反 `M-02.2` 不变量 #1（`RxListHost` 回调同步重入变更不崩溃、不出现陈旧/错序节点）及核心目标 2（`R-07`）。

- 当前里程碑（`M-02`）已闭合缺陷卡片存档（第 3 圈检出，第 4 圈已全部闭合）：
  - **`DEF-01`（已闭合 · `c4`）**：`生命周期未闭合 · src/core/rx_list.mbt`。`dev_diagnostics == false` 倒置多节点 `Fragment` 行清理零孤立 DOM 节点、双层归零。
  - **`DEF-02`（已闭合 · `c4`）**：`生命周期未闭合 · src/core/rx_list.mbt`。`RxListHost` 渲染抛错触发 `on_error` 同步 `root.destroy()` 零回退 `EmptyHost` 泄漏、双层归零。
  - **`DEF-03`（已闭合 · `c4`）**：`生命周期未闭合 · src/core/host.mbt`。未注册 `on_error` 挂载/附着 `abort` 回滚释放全部已分配 Host、绑定、监听器、Scope 与前序兄弟。

## 根因与范围

- **第 5 圈（`M-02.2` / `M-02` 待审）干净克隆独立复验事实**：
  - 独立干净克隆 `/tmp/facet-accept-c5`（commit `b95f370`，确认 `dfe07bd..b95f370` 在 `src/` 下零差异，验证后已清理）全套既定门禁一次全过：
    - `moon fmt --check ./src/dom ./src/core ./src/ssr ./src/hydration ./src/fuzz ./src/fuzz_browser_test`：退出码 `0`；
    - 三后端（`native`、`js`、`wasm-gc`）`moon check --deny-warn` + `moon test` + `moon info` + `.mbti` 零漂移于 `./src/dom ./src/core ./src/ssr`：各 `48/48` 通过；
    - `--target js` `moon info` + `.mbti` 零漂移 + `moon check --deny-warn` + `moon test` 于 `./src/hydration ./src/fuzz ./src/fuzz_browser_test`：`8/8` 通过；
    - `bash scripts/ci.sh`：退出码 `0`，4 套件 `3374/3374`（`browser_smoke=1`、`core_browser_test=1322`、`fuzz_browser_test=1330`、`ssr_hydration_browser_test=721`，既有 3 套件零退化）；
    - 独立 2 轮 Headless Chromium 计时：`fuzz_browser_test` 32 种子 `161.00–162.60 ms`（`5.03–5.08 ms/seed`），全套件页面总耗时 `213.10–215.00 ms`，宿主墙钟 `259.64–264.25 ms`，`pageErrors=[]`，远低于 `5000ms` 目标与 `15000ms` 硬限；
    - 静态与边界审计：`src/core/` 与 `src/ssr/` 零 `extern "js"` 声明、`StaticHost`/`StaticArrayHost` 零新增 `Root` 字段、`git diff --name-only b8a5fd3a..HEAD` 零越界目录；
    - 证据核验：`evidence/cycle-5/red-repro.log`（7 项红灯先红后绿复现）与 `evidence/cycle-5/self-check-negative.log`（屏蔽 `OPTGROUP` owner 回放后 `F33a`/`F33c` 精确变红）真实有效。
- **独立对抗性探针复验汇总（`/tmp/facet-accept-c5`，已清理）**：
  - **通过的探针**：`C5_PROBE_2a`（CSR 初始行 `use_effect` 自销毁，含 `div` 内与根级）、`C5_PROBE_2b`（初始行 `use_effect` 先 `push` 再 `root.destroy()`）、`C5_PROBE_3a/3b/3c`（`<input type="range">` 响应式移除 `max`/`min`/`step` 回放声明值且保护用户手选值 `150`）、`C5_PROBE_5a/5b`（初始行 0 `use_effect` 变更列表且行 1 抛错的有/无 `on_error` 路径，符合 `D-07` 整批回滚语义并双层归零）、`C5_PROBE_6`（Hydrate 缓冲回放未捕获 `abort` 零泄漏）、`test_c5_post_mount_chain`（挂载后链式重入 `b -> push(c,d); c -> set(3,"D")+push(e)` 零错误产出 `a,b,c,D,e`）。
  - **失败的探针（立项为 `DEF-04`）**：`C5_PROBE_1_simple`（CSR + Hydrate 初始挂载 `a -> b -> c`）与 `C5_PROBE_1a/1b`（CSR + Hydrate 初始挂载 `a -> push(b,c); b -> push(d)+set(2,"C")`）。
- **`DEF-04` 逃逸分析、同类普查与复现判断**：
  - **逃逸证明**：在修复前代码（commit `b95f370`）运行工作者声明通过的全部门禁（`bash scripts/ci.sh` `3374/3374` 及全部显式子包门禁）全部通过；原因：**没有相关测试**（`fatal_bugs.mbt` 4.4/4.4b/4.4c 仅覆盖单级初始行 `use_effect` 变更，未覆盖被回放行自身再触发同步重入变更的链式场景）。
  - **逃逸类别**：**B 用例不足**（机制有效，缺少初始挂载多级链式重入维度用例）。
  - **同类普查**：检索全仓使用初始挂载 `queued_patches` 缓冲回放的入口共 2 处：`src/core/rx_list.mbt` 的 `mount_rx_list_typed`（CSR）与 `mount_rx_list_typed_hydrate`（Hydrate），两处存在完全对称的同一缺陷；另核实 `FunctionHost`（`src/core/host.mbt`）已通过 `in_recompute` + `pending_recompute` 守卫覆盖重入、挂载后 `RxListHost` 经 `@delta.PatchChannel` 在 `Runtime::flush` 内天然串行，无其它同类漏口。
  - **复现判断**：当前里程碑既有缺陷卡片 `DEF-01`/`DEF-02`（`生命周期未闭合 · src/core/rx_list.mbt`）与 `DEF-03`（`生命周期未闭合 · src/core/host.mbt`）均与 `DEF-04`（`异步竞态 · src/core/rx_list.mbt`）的「机制·模块」不同，**不构成同机制复现，无需结构性修改**。
  - **阻塞判断依据**：`DEF-04` 位于本步新建/修改的 `src/core/rx_list.mbt` 缓冲回放路径，且直接破坏 `M-02.2` 同步重入不变量与 `R-07`；按概念 8 判阻塞，使 `M-02` 恢复为 `开放`。

## 下一步要达成的结果

- **归属里程碑与步**：`M-02` / `M-02.2`（续用同一工作者闭合阻塞缺陷 `DEF-04`，完成后重新将 `M-02` 标为 `待审` 交第 6 圈验收者复验并退休 `R-04`）
- **要成立的不变量**：
  1. **初始挂载链式同步重入严格 FIFO 串行（CSR 与 Hydrate 双端闭合 `DEF-04`）**：
     - 在 `RxListHost` 初始挂载期间（CSR 与 Hydrate 两处入口），无论初始行触发单级还是多级链式同步列表变更（包括但不限于：① 单链 `a -> push("b") -> push("c")`；② 多补丁交错 `a -> push("b"), push("c")` 且 `b -> push("d"), set(2, "C")`；③ 交错混合 `clear`/`replace_data`/`splice`），所有变更必须严格按发射顺序（FIFO）依次提交至 `host.rows` 与真实 DOM，禁止在当前批次未提交前重入执行后续补丁；
     - 在 `dev_diagnostics == true` 下上述全部链式重入场景产生 `0` 条错误、零未捕获 `abort`、DOM 与列表最终内容 100% 一致，且随后继续施加列表操作（如 `push("e")`）保持完全对齐；
     - 链式回放期间若发生自销毁（`root.destroy()`）或未捕获 `abort`，所有缓冲补丁与订阅均被彻底释放，销毁后容器 `child_count() == 0` 且双层存活诊断 `get_retained_diagnostics(rt).is_clean() == true`。
  2. **回归覆盖与零退化**：
     - 在 `src/fuzz_browser_test/fatal_bugs.mbt` 补齐 CSR 与 Hydrate 双端初始挂载链式重入回归用例（覆盖单链 `a -> b -> c` 与多补丁交错 `a -> push(b,c); b -> push(d)+set(2,"C")`，均验证 `dev_diagnostics == true` 零错误、后续操作对齐、容器清空与双层归零）；
     - 保持 `src/core/` 与 `src/ssr/` 零 `extern "js"`、`StaticHost`/`StaticArrayHost` 零新增 `Root` 字段、零 `.mbti` 未提交漂移、零越界目录改动，既有 4 套件全部断言与三后端测试零退化。
  3. **`M-02` 待审收口**：
     - 运行全部 `C-01` + `C-02` 验收命令并留档至 `evidence/cycle-6/`（含 Chromium 计时与自查负向验证），确认全绿后将设计文档中 `M-02` 状态重新标为 `待审`。
- **输入范围与判定标准**：
  - CSR 与 Hydrate 双端 `RxListHost` 初始挂载链式重入（单链与多补丁交错、`dev_diagnostics == true`、带/不带 `on_error`）；
  - `fuzz_browser_test: passed > 1330, failed = 0`，总耗时 `< 5000ms`（硬限 `< 10000ms`），`pageErrors = []`；
  - 全部 `C-01` + `C-02` 门禁退出码 `0`。
- **下一圈可二元判定的预期与预计投入**：
  1. 预期 1：续用同一工作者一次性闭合 `DEF-04`（CSR 与 Hydrate 两处初始挂载缓冲回放入口）并在 `src/fuzz_browser_test/fatal_bugs.mbt` 补齐双端链式重入回归，`fuzz_browser_test: passed>1330 failed=0`、总耗时 `< 5000ms`、所有场景双层归零且容器清空；
  2. 预期 2：全套 `C-01` + `C-02` 门禁（三后端 `./src/dom ./src/core ./src/ssr`、`--target js ./src/hydration ./src/fuzz ./src/fuzz_browser_test`、`.mbti` 零漂移、`bash scripts/ci.sh` 既有 3 套件零退化、`git diff --name-only b8a5fd3a..HEAD` 零越界目录）全部退出码 `0`，设计文档中 `M-02` 重新标为 `待审`；
  3. 预计投入：续用同一工作者 `1` 轮（`~4–6 min`）+ 验收者 `1` 圈（`~4–5 min`）。

## 门禁

- **当前应红（待 `M-02.2` 续做闭合）**：
  - `DEF-04`：CSR 与 Hydrate 双端 `RxListHost` 初始挂载多级链式同步重入变更（单链 `a -> b -> c` 与多补丁交错 `a -> push(b,c); b -> push(d)+set(2,"C")` 在 `dev_diagnostics == true` 下零错误、DOM 精确一致与双层归零）。
- **本步完成应绿（`M-02` 待审全量门禁）**：
  - `moon fmt --check ./src/dom ./src/core ./src/ssr ./src/hydration ./src/fuzz ./src/fuzz_browser_test`
  - `moon info ./src/dom ./src/core ./src/ssr ./src/hydration ./src/fuzz ./src/fuzz_browser_test && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `for t in native js wasm-gc; do moon check --deny-warn --target $t ./src/dom ./src/core ./src/ssr && moon test --target $t ./src/dom ./src/core ./src/ssr; done`
  - `moon check --deny-warn --target js ./src/hydration ./src/fuzz ./src/fuzz_browser_test && moon test --target js ./src/hydration ./src/fuzz`
  - `bash scripts/ci.sh`（须包含 `[chromium] fuzz_browser_test: passed>1330 failed=0`，总耗时 `< 10000ms`）
  - 静态边界检查：`src/core/` 与 `src/ssr/` 零 `extern "js"`，`StaticHost`/`StaticArrayHost` 无新增 `Root` 字段，`git diff --name-only b8a5fd3afa067cfc47f921098bfd41254d983082..HEAD` 零越界目录
- **不得退化**：
  - `bash scripts/ci.sh` 中 `browser_smoke`（≥1）、`core_browser_test`（≥1322）、`ssr_hydration_browser_test`（≥721）、`fuzz_browser_test` 既有 1330 条断言全绿；
  - `./src/dom ./src/core ./src/ssr` 三后端（`native`/`js`/`wasm-gc`）全绿。

## 工作者提案

- **本步做了什么（`M-02.2` 续做 · 闭合 `DEF-04`）**：
  1. **一次性闭合 `DEF-04`（CSR 与 Hydrate 两处初始挂载缓冲回放入口）**：修改 `src/core/rx_list.mbt` 中 `mount_rx_list_typed`（CSR）与 `mount_rx_list_typed_hydrate`（Hydrate），将串行缓冲标志（`buffering = true`）保持至整个 `while !host.is_dead()` 回放 `queued_patches` 循环全部排空后才置 `false`，并在全部早退、自销毁与未捕获 `abort` 路径彻底清空 `queued_patches = None` 并释放订阅，确保多级链式同步重入（无论由 `use_effect` 还是 `use_layout_effect` 触发）均在 `@delta.Runtime::flush()` 之外按严格 FIFO 顺序依次提交至 `host.rows` 与真实 DOM，同时保持正常路径零额外分配。
  2. **先红后绿回归覆盖**：先在 `src/fuzz_browser_test/fatal_bugs.mbt` 新增 `test_def04_initial_mount_chained_reentrant_rx_list`（`+44` 条断言）并在修复前于真实 Chromium 精准复现 `DEF-04` 红灯（`evidence/cycle-6/red-repro.log`），随后修复验证全绿；新用例同时覆盖 CSR 与 Hydrate 双端：① 单链 `a -> push("b") -> push("c")`；② 多补丁交错 `a -> push("b"), push("c"); b -> push("d"), set(2, "C")`（断言精确 DOM `a,b,C,d` 与后续 `push("e") -> a,b,C,d,e`）；③ 混合 `splice + clear + replace_data` 三级链式重入；④ 链式回放期间自销毁（CSR `root.destroy()` 与 Hydrate `hydrate_into_root` 同步 `root.destroy()`）与未捕获 `abort` 零残留清理；全组在 `dev_diagnostics == true` 下零错误、容器清空且双层存活诊断严格归零。
  3. **代码检查点提交**：`a7b42456bd4b7099f9900d9c024f24987ea71cf7`（`.mbti` 零漂移、`src/core/` 与 `src/ssr/` 零 `extern "js"`、`StaticHost`/`StaticArrayHost` 零新增 `Root` 字段、`git diff --name-only b8a5fd3a..HEAD` 零越界目录）。
- **实际投入**：活动墙钟 `~5 min`（命中预计投入 `~4–6 min`），付费验证费用 `0 美元`。
- **对照预期的完成情况**：
  1. 预期 1（一次性闭合 `DEF-04` CSR 与 Hydrate 两处入口并在 `fatal_bugs.mbt` 补齐双端链式重入回归、`fuzz_browser_test: passed>1330 failed=0`、总耗时 `< 5000ms`、所有场景双层归零且容器清空）：**已达成** — `fuzz_browser_test: passed=1374 failed=0`（`+44` 断言），3 轮独立 Headless Chromium 计时页面总耗时 `221.2–226.3 ms`（32 种子 `164.8–170.2 ms`，宿主墙钟 `270.0–275.9 ms`，`pageErrors=[]`，见 `evidence/cycle-6/chromium-timing.json`），全部场景容器清空且双层存活诊断严格归零；
  2. 预期 2（全套 `C-01` + `C-02` 门禁退出码 `0`、设计文档中 `M-02` 重新标为 `待审`）：**已达成** — 三后端 `./src/dom ./src/core ./src/ssr` 均 `48/48` 通过、`--target js ./src/hydration ./src/fuzz ./src/fuzz_browser_test` 零警告且 `8/8` 通过、`.mbti` 零漂移、`bash scripts/ci.sh` 全绿（4 套件 `3418/3418`，既有 3 套件 `1 / 1322 / 721` 零退化，见 `evidence/cycle-6/m02-2-c6-gates.log`）、负向自查日志 `evidence/cycle-6/self-check-negative.log` 实证还原 Hydrate 提前置 `buffering = false` 时立即变红复现 `DEF-04` 并在恢复后全绿，已将设计文档中 `M-02` 重新标为 `待审`。
- **进度量的本步值及来源**：建议 `m02-checks-open(down)` 降至 **`0`**（`DEF-04` 已闭合，`M-02` 全部 5 项完成条件全达标；来源：`evidence/cycle-6/m02-2-c6-gates.log`、`red-repro.log`、`chromium-timing.json`、`self-check-negative.log`；由第 6 圈验收者独立复验裁定）。
- **下一步提案及理由**：交第 6 圈验收者在干净克隆上复验 `DEF-04` 闭合与 `M-02` 全套 `C-01` + `C-02` 门禁；通过后将 `M-02` 标为 `已完成`、退休风险 `R-04`（`risks: 4/5`），并将 `next-step` 推进至 `M-03.1`（并行边界终审、`git merge origin/main`、全门禁复验及 PR 合入 `main`）。
- **复评或换量提案**：无需复评；`M-02` 验收通过后按圈计划将进度量切换为 `m03-checks-open(down): 3`。
- **向主 agent 提过的问题及得到的回答**：无。
