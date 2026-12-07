# 验收记录 — `facet-diagnostics-and-fuzz`

## 未闭合缺陷

无（第 2 圈 `M-01.2` / `M-01` 全量待审交付在 commit `81ef158` / 代码提交 `d97cf21` 干净克隆 `/tmp/facet-accept-c2` 上独立复验全部通过，无阻塞实现缺陷或验证缺口；`M-01` 已标为 `已完成`，`R-02` 与 `R-03` 已退休，已切换至 `M-02`）。

## 根因与范围

- **第 2 圈（`M-01.2` 及 `M-01` 全量独立验收）复验事实**：
  - 在独立干净克隆 `/tmp/facet-accept-c2`（commit `81ef158bb788251cac326b6b283c59eed1dea30a`，确认 `d97cf21..81ef158` 在 `src/` 下无差异）上执行全部 `C-01` 门禁及多后端测试：
    - `moon fmt --check ./src/fuzz ./src/fuzz_browser_test`：退出码 `0`；
    - `moon info ./src/fuzz ./src/fuzz_browser_test && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`：退出码 `0`（`.mbti` 零漂移）；
    - `moon check --deny-warn --target js ./src/fuzz ./src/fuzz_browser_test`：退出码 `0`；
    - `moon test ./src/fuzz`：`js`、`native`、`wasm-gc` 三后端均 `7/7` 通过（含 `BatchMulti` 实时长度 OOB 单测与 32 种子全量逐子操作重放校验）；
    - `bash scripts/ci.sh`：退出码 `0`（4 套件 `2619/2619`：`browser_smoke=1`、`core_browser_test=1322`、`fuzz_browser_test=575`、`ssr_hydration_browser_test=721`，既有套件零退化）。
  - 独立 2 轮 Headless Chromium 计时（直接读取 `window.__FACET_FUZZ_TIMING__` 与 `window.__FACET_BROWSER_SUMMARY__`）：32 种子（`28×60 + 4×100 = 2080` 步）页面内耗时 `151.80 ms` / `152.60 ms`（`4.74–4.77 ms/seed`），含浏览器内负向注入总页面耗时 `168.80–169.50 ms`，宿主墙钟 `205.87–206.70 ms`，`pageErrors = []`，与 `evidence/cycle-2/chromium-timing.json`（`148.8–149.4 ms`）吻合，远低于 `5000ms` 目标与 `15000ms` 硬限。
  - 包边界审计：`git diff --name-only b8a5fd3afa067cfc47f921098bfd41254d983082..HEAD` 仅包含 `src/fuzz/`、`src/fuzz_browser_test/` 与 `docs/facet-diagnostics-and-fuzz/`，零越界改动。
  - 独立对抗性审查与负向探针（均在干净克隆 `/tmp/facet-accept-c2` 执行并清理）：
    1. 32 种子外层/内层分项覆盖审计：`OUTER_ALL_12=true`（`879` 次外层列表操作）、`INNER_ALL_12=true`（`455` 次内层列表操作）、真实负索引 `NEG_SPLICE=11` 与超长越界 `OOB_HI_SPLICE=21`（合计 `32`）、空文本边界 `EMPTY_LABELS=10` / `EMPTY_TAGS=12`；
    2. 真实 Chromium Host 活跃创建探针（`seed=32` 销毁前）：证实 `CompactElementHost=90`、`RxListHost=18`、`FunctionHost=288`、`AtomHost=238`、`ReusableHost=2`、`EmptyHost=356`、`StaticHost=92` 全部真实走通；
    3. 100 步种子篡改探针（`seed=32 step=95` 向 CSR 主容器追加 `<em.probe-drift>T(z95)</>`）：差分引擎立即变红并精确报出 `seed=32 step=95 op=outer.reorder(moves=0) diff=csr_vs_oracle` 与销毁后 `main container child_count == 1`；
    4. 泄漏注入探针（`seed=1` 省略 `hyd.scope.dispose()`）：`check_clean` 立即变红并报出 `Hydrate dual-layer retained diagnostics clean (not clean: ... delta_atoms=20, delta_scopes=11)`。
- **里程碑与估算核对**：`M-01` 预计 `3` 圈，实测 `2` 圈零返工完成，`R-02`、`R-03` 均已退休，估算健康（`cycle: 2/8`），无需复评。

## 下一步要达成的结果

- **归属里程碑与步**：`M-02` / `M-02.1`（开发诊断开关硬化、全分支 DOM 篡改捕获与全 6 类回调异常隔离清理及最小同构根因修复；保持 `M-02` 为 `开放`，`M-02.2` 补齐 `fatalBugs` 深水区回归后标 `待审`）
- **要成立的不变量**：
  1. **开发诊断开关关闭零驻留与跳过 `O(N)` 扫描（`R-06`、`D-06`）**：
     - 在 `set_dev_diagnostics_enabled(false)` 且 `disable_retained_diagnostics()` 下运行复合渲染、更新与销毁，断言 `get_retained_diagnostics(rt)` 中全部 `facet` 创建/销毁/活跃计数均为 `0`（零额外追踪状态驻留），且正常操作零误报；
     - 在 `set_dev_diagnostics_enabled(false)` 下构造 `RxListHost` 顺序篡改，断言跳过 `O(N)` 篡改扫描、不触发诊断上报或抛错，销毁后容器清空且双层存活诊断（在开启 `retained_diagnostics` 且关闭 `dev_diagnostics` 对照下）归零。
  2. **开启 `dev_diagnostics` 全分支非法 DOM 篡改精准捕获与恢复（`R-06`、`R-05`、`D-06`）**：
     - 列表 4 类篡改（相邻/跨行乱序、行节点移至 `<!--rx list-->` 锚点之后、多节点行 `last_node` 移至 `first_node` 之前、行节点外部移除）与非列表根区间倒置破坏（覆盖 `StaticHost` Fragment 与 `StaticArrayHost` 根区间 `last_node` 移至 `first_node` 之前）均在 `set_dev_diagnostics_enabled(true)` 下被精准捕获：
       - 注册 `Root::on_error` 时向监听器上报清晰错误（且销毁期间触发的异常能正常触达 `Root::on_error` 与外层 Portal `parent_error_root`），未注册时抛错；
       - `safe_delete_range` 遇区间倒置时完整清理残余节点，不留孤立 DOM 子节点；
       - 热路径 `StaticHost` 与 `StaticArrayHost` 不新增 `Root` 字段开销；
       - 按 `D-06` 严格验证恢复契约：已捕获（注册 `on_error`）路径与非 `@delta::flush` 路径（如 `Root::destroy` 期间未注册 `on_error` 抛错）销毁受损 `Root` 后，在**同一 `@delta.Runtime`** 上新建 `Root` 并执行后续 `Atom`/`RxList` 响应式更新完全可恢复且双层存活诊断归零；未注册 `on_error` 且 `abort` 逃逸 `@delta::flush` 的路径，外层捕获后销毁受损 `Root` 满足双层存活诊断归零且独立新 `@delta.Runtime` + 新 `Root` 完全可恢复。
  3. **全 6 类回调异常隔离清理与后续会话可恢复（`R-07`、`R-05`、`D-07`）**：
     - 覆盖全部 6 类场景：① `Root::on_error` 钩子自身抛错（不掩盖原始错误、不阻断后续监听器与外层 Portal `parent_error_root` 转发）；② `ComponentHost` 卸载中 `use_layout_effect` / `use_effect` / `on_cleanup` 抛错（不阻断其余兄弟清理、`detach_refs`、`comp_scope.dispose()` 与 `inner_host.destroy()`）；③ `ComponentHost` 渲染/effect 抛错（不提交副作用、不泄漏 `comp_scope`/`Context`）；④ `FunctionHost` 重算/清理抛错（通过 `on_error` 隔离不逃逸 `@delta::flush`，不泄漏 `OwnerScope`/`Context`，同一 `Runtime` 后续正常重算与新 `Root` 完全可恢复）；⑤ `RxListHost` 行渲染抛错（覆盖初始挂载、`Splice`、`SetAt`、`ReplaceAll`，释放失败行的 `row_scope`/`idx_atom` 与本批已挂前序行，不破坏 `host.rows` 与 DOM 顺序不变量，通过 `on_error` 隔离不逃逸 `@delta::flush`，同一 `Runtime` 后续列表变更与新 `Root` 完全可恢复）；⑥ 以上全部场景销毁后双层存活诊断严格归零且容器 `child_count == 0`。
     - 同构与栈帧不变量：若为修复上述核心缺口改动 `src/dom/` 与 `src/core/`，必须先记录失败复现证据（先红后绿）写入 `evidence/cycle-3/`，保持 `src/core/` 与 `src/ssr/` 零 `extern "js"`，且异常捕获原语严格位于所有 `with_scope` / `untrack` / `with_context_env` / `enter_dep_probe` 及 `@delta::flush` 回调的最内层。
  4. **包边界、三后端同构与全门禁（`R-08`、`C-01`、`C-02`）**：
     - 严守并行 worktree 包边界（禁触 `src/style/`、`src/style_dom/`、`src/dom_state/`、根包 `src/moon.pkg`/`src/pkg.generated.mbti` 与 `docs/facet-roadmap/`）；
     - 全部受影响基础包在 `native`、`js`、`wasm-gc` 三后端零警告编译且单测全绿（含三后端 `.mbti` 零漂移），`./src/hydration`、`./src/fuzz`、`./src/fuzz_browser_test` 显式门禁与 `bash scripts/ci.sh` 全绿（既有 3 套件零退化，`fuzz_browser_test` 总耗时 `< 10000ms`）。
- **输入范围与判定标准**：
  - `evidence/cycle-3/` 留存先红后绿失败复现日志（针对本步修复的 `src/core/` 诊断与回调异常缺口）及修复后全门禁通过日志；
  - `C-01` + `C-02` 全部命令退出码 `0`（含三后端 `./src/dom ./src/core ./src/ssr`、`--target js ./src/hydration ./src/fuzz ./src/fuzz_browser_test` 与 `bash scripts/ci.sh`）；
  - 本步完成后保持 `M-02` 为 `开放`（`M-02.2` 完成 `fatalBugs` 深水区回归后标 `待审`）。
- **下一圈可二元判定的预期与预计投入**：
  1. 预期 1：`evidence/cycle-3/` 记录 `M-02.1` 先红后绿复现证据（覆盖非列表根区间倒置与 6 类回调异常缺口）及修复后全绿日志；
  2. 预期 2：`src/fuzz_browser_test/` 在真实 Headless Chromium 中全部通过开关关闭零驻留、全分支 DOM 篡改（列表 4 类 + 非列表根区间 `StaticHost` Fragment/`StaticArrayHost`）与全 6 类回调异常（含 `RxListHost` 4 路径）隔离清理与恢复用例，所有用例销毁后双层存活诊断严格归零且 `fuzz_browser_test` 总耗时 `< 10000ms`；
  3. 预期 3：三后端（`native`/`js`/`wasm-gc`）`./src/dom ./src/core ./src/ssr`（且 `src/core/`、`src/ssr/` 零 `extern "js"`）、`--target js` `./src/hydration ./src/fuzz ./src/fuzz_browser_test`、`.mbti` 零漂移、`bash scripts/ci.sh`（既有 3 套件零退化）全绿，且 `git diff --name-only b8a5fd3a..HEAD` 零越界目录；
  4. 预计投入：工作者 `1` 步（`~12–16 min`）+ 验收者 `1` 圈（`~5–6 min`）。

## 门禁

- **当前应红（待 `M-02.1` 完成）**：
  - `src/fuzz_browser_test/` 尚未覆盖诊断开关关闭零驻留、全分支 DOM 篡改捕获（含非列表根区间倒置）与全 6 类回调异常隔离恢复；
  - `src/core/` 尚未对 `Root::destroy` 非列表根区间倒置、`safe_delete_range` 倒置残余清理及 6 类回调异常做最内层捕获隔离。
- **本步完成应绿**：
  - `moon fmt --check ./src/dom ./src/core ./src/ssr ./src/hydration ./src/fuzz ./src/fuzz_browser_test`
  - `moon info ./src/dom ./src/core ./src/ssr ./src/hydration ./src/fuzz ./src/fuzz_browser_test && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `for t in native js wasm-gc; do moon check --deny-warn --target $t ./src/dom ./src/core ./src/ssr && moon test --target $t ./src/dom ./src/core ./src/ssr; done`
  - `moon check --deny-warn --target js ./src/hydration ./src/fuzz ./src/fuzz_browser_test && moon test --target js ./src/hydration ./src/fuzz`
  - `bash scripts/ci.sh`（须包含 `[chromium] fuzz_browser_test: passed>575 failed=0`，总耗时 `< 10000ms`）
  - 静态边界检查：`src/core/` 与 `src/ssr/` 零 `extern "js"`，`StaticHost`/`StaticArrayHost` 无新增 `Root` 字段，`git diff --name-only b8a5fd3afa067cfc47f921098bfd41254d983082..HEAD` 零越界目录
- **不得退化**：
  - `bash scripts/ci.sh` 中 `browser_smoke`（≥1）、`core_browser_test`（≥1322）、`ssr_hydration_browser_test`（≥721）、`fuzz_browser_test` 既有 32 种子 + 负向注入（≥575）全绿；
  - `./src/dom ./src/core ./src/ssr` 三后端（`native`/`js`/`wasm-gc`）全绿。

## 工作者提案

- **本步（`M-02.1`）做了什么**：
  1. **先红后绿复现（`evidence/cycle-3/red-repro.log`）**：在未修改 `src/dom/` 与 `src/core/` 前，于 `src/fuzz_browser_test/diagnostics_hardening.mbt` 建立完整诊断开关、DOM 篡改与 6 类回调异常回归测试并运行真实 Headless Chromium，复现出 **90 项真实红灯失败**（覆盖 `safe_delete_range` 倒置 Fragment 残留 4 节点、`RxListHost::destroy_rows_and_dom` 无 `on_error` 时 `assert_range_ordered_in_parent` 提前 `abort` 致 Host 泄漏、`Root::destroy` 未检测非列表根区间倒置且过早清空 `error_handlers`/`parent_error_root`、`Root::dispatch_error` 钩子抛错阻断后续监听器与 Portal 转发、`ComponentHost` 卸载/渲染/effect 抛错泄漏 `Context`/`comp_scope`/`Host`、`FunctionHost` 重算/清理抛错逃逸 `@delta::flush` 锁死同 `Runtime`、以及 `RxListHost` 初始挂载/`Splice`/`SetAt`/`ReplaceAll` 行渲染抛错未回滚前序行且逃逸 `@delta::flush`）。
  2. **三后端同构最小根因修复（代码检查点 commit `0835cc61a7961c2c200d51fe7acf78738cbf7c54`）**：
     - `src/dom/`（`dom_js.mbt`、`dom_stub.mbt`、`types.mbt`、`pkg.generated.mbti`）：新增跨 `js`/`native`/`wasm-gc` 三后端同构原语 `pub fn run_catching_abort(() -> Unit) -> String?`（JS 下 `try/catch`，非 JS 桩直接执行返回 `None`，三后端 `.mbti` 零差异；`src/core/` 与 `src/ssr/` 保持零 `extern "js"` 声明）。
     - `src/core/root.mbt`：`Root::dispatch_error` 逐监听器隔离抛错不掩盖原错误也不阻断后续监听器与外层 Portal `parent_error_root`；`Root::destroy` 按 `D-06`/`N-04` 在 `h.destroy(false)` 前（`is_dev_diagnostics_enabled()` 开启时）检查 `is_range_reachable(h.first_node(), h.last_node())`，完整执行 `h.destroy(false)` 与 `gen.dispose()` 后再清空 `error_handlers`/`parent_error_root`（且仅在未被重入渲染接管时清空）并按需 `abort`；`Root::render_with_context`/`hydrate_with_context` 与 `RenderGeneration::flush_attach_queue` 在最内层捕获未处理 `abort` 以保障 `with_scope`/`with_context_env`/`gen.dispose()` 零泄漏。
     - `src/core/host.mbt`：新增 `is_range_reachable` 并加固 `safe_delete_range` 处理倒置区间；以 `priv fragment_nodes : Array[@dom.DomNode]?` 替代未使用的 `priv is_fragment : Bool`（`StaticHost` 与 `StaticArrayHost` 零新增字段、零 `Root` 字段、Element 热路径零额外分配），确保 Fragment 区间倒置或 `first` 外部移除时彻底清理全部子节点零残余；`StaticHost::destroy`/`StaticArrayHost::destroy` 逐子隔离；`ComponentHost`（CSR 与 Hydrate）与 `FunctionHost`（CSR 与 Hydrate）全部用户回调将 `@dom.run_catching_abort` 严格置于 `untrack`/`with_scope`/`with_context_env`/`enter_dep_probe` 最内层，杜绝跳过 `defer` 或逃逸 `@delta::flush`；`mount_view`/`mount_view_hydrate`/`materialize_children_into`/`hydrate_children_into` 中 `ContextProvider` 同步保障未处理 `abort` 下 `push_context_frame` 正常弹栈。
     - `src/core/rx_list.mbt`：`RxListHost::assert_range_ordered_in_parent` 改为返回 `String?`，使 `destroy_rows_and_dom` 先完成全部行与 DOM 清理再上报/抛错，并在 `delete_node_range` 批量快路径下对被外部移出区间的行回落单项移除（杜绝 `dev_diagnostics == false` 篡改销毁残留）；`mount_rx_list_row`/`mount_rx_list_rows_guarded`/`mount_rx_list_row_hydrate` 在最内层捕获行渲染与挂载异常，立即释放失败行的 `row_scope`/`idx_atom` 与本批已挂前序行，并填充轻量 `EmptyHost` 占位行维持 `host.rows.length() == list.peek_length()` 与 DOM 顺序不变量，覆盖初始挂载、`Splice`、`SetAt`、`ReplaceAll` 四路径，同一 `Runtime` 后续变更与新 `Root` 完全可恢复。
  3. **完整验证套件（`src/fuzz_browser_test/diagnostics_hardening.mbt`）**：新增 `361` 条真实 Headless Chromium 断言（`fuzz_browser_test` 由 `575` 增至 `936`），覆盖关闭诊断开关零驻留与跳过 `O(N)` 扫描、开启开关全 5 类 DOM 篡改（含 `StaticHost` Fragment/Element、`StaticArrayHost`、`first` 外部移除与 Portal `parent_error_root` 销毁期转发，有/无 `on_error` 双路径按 `D-06` 恢复）以及全 6 类回调异常（含 `RxListHost` 全部 4 路径及无 `on_error` 路径），每组销毁后均断言双层存活诊断归零与容器子节点归零。
- **实际投入**：活动墙钟 `~22 min`（1 步完成先红后绿复现、最小根因修复、负向自查与全门禁验证）。
- **对照预期的完成情况**：
  1. 预期 1（`evidence/cycle-3/` 留存先红后绿复现与修复后全绿日志）：**达成**（`red-repro.log` 90 项红灯 → `m02-1-gates.log` 全绿；另附 `self-check-negative.log` 与 `chromium-timing.json`）。
  2. 预期 2（真实 Chromium 全通过开关关闭零驻留、全分支 DOM 篡改与全 6 类回调异常隔离恢复，双层归零且耗时 `< 10000ms`）：**达成**（`fuzz_browser_test: passed=936 failed=0`，3 轮实测总页面耗时 `198.6–201.0 ms`、宿主墙钟 `237.5–243.1 ms`、`pageErrors=[]`）。
  3. 预期 3（三后端 `./src/dom ./src/core ./src/ssr` 零警告全绿、`src/core/` 与 `src/ssr/` 零 `extern "js"`、`./src/hydration ./src/fuzz ./src/fuzz_browser_test` 与 `.mbti` 零漂移、`bash scripts/ci.sh` 4 套件 `2980/2980` 既有 3 套件零退化、零越界目录）：**达成**（全部命令退出码 `0`）。
- **进度量的本步值及来源**：建议由第 3 圈验收者复验后将 `m02-checks-open(down)` 由 `5` 更新为 `2`（完成条件 1、2、3 已在 `M-02.1` 达成，剩余条件 4 `fatalBugs` 回归与条件 5 最终全门禁收口留待 `M-02.2`；本步按计划保持 `M-02` 为 `开放`）。
- **下一步提案及理由**：验收通过后推进至 `M-02.2`（对照 `axii/__tests__/fatalBugs*.spec.tsx` 补齐 `ReusableHost` 在 `Fragment`/`RxList` 行拆卸存活、带前导兄弟 `RxList` `sort_self`/`set(0)`、`<select>`/`<optgroup>`/`checkbox`/`range`/空值表单边界与同步重入变更深水区回归用例，完成全门禁后将 `M-02` 标为 `待审`）。
- **复评或换量提案**：无（进度与估算均健康，无阻塞问题或决定被证伪）。
- **向主 agent 提过的问题及得到的回答**：无。
- **检查点提交**：代码检查点 `0835cc61a7961c2c200d51fe7acf78738cbf7c54`（`src/dom/`、`src/core/`、`src/fuzz_browser_test/`），后续紧跟本步文档与证据提交。
