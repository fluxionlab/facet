# 验收记录 — `facet-diagnostics-and-fuzz`

## 未闭合缺陷

第 3 圈（`M-02.1`）独立验收结论：**`不接受`**（保留 `M-02` 为 `开放`，`next-step` 仍指向 `M-02.1`）。
本步所有门禁命令（三后端 `./src/dom ./src/core ./src/ssr`、`./src/hydration ./src/fuzz ./src/fuzz_browser_test`、`.mbti` 零漂移、`bash scripts/ci.sh` 4 套件 `2980/2980`、包边界零越界、Chromium 总耗时 `198.2–203.0 ms`）均在 commit `d4bef1f` / 代码提交 `0835cc6` 的干净克隆 `/tmp/facet-accept-c3` 上独立复验通过，但对抗性探针在 `M-02.1` 新改动的 `src/core/rx_list.mbt` 与 `src/core/host.mbt` 中暴露出 **3 项范围内阻塞实现缺陷**：

### 缺陷卡片 `DEF-01`（阻塞）

- **现象**：`dev_diagnostics == false` 时，若 `RxListHost` 中单行多节点 `Fragment` 行（`<!--fragment start-->`、`<span>only</span>`、`<em>!</em>`、`<!--rx list item-->`）的首尾端点被倒置（`<!--rx list item-->` 移至 `<!--fragment start-->` 之前），随后执行 `items.splice(0, 1)`，列表父容器内残留 `<span>only</span>` 与 `<em>!</em>` 两个孤立 DOM 节点（实测 `#pa` `child_count() == 3`，预期 `1` 即仅剩 `<!--rx list-->`）。
- **证据**：干净克隆 `/tmp/facet-accept-c3` 对抗探针 `PROBE_A` 实测失败：`FAIL: PROBE_A: #pa has only <!--rx list--> after splice(0,1) (actual=3, expected=1)`；源码定位 `src/core/rx_list.mbt:764-823`（`RxListHost::destroy_rows_and_dom`）。
- **根因机制与模块**：`生命周期未闭合` · `src/core/rx_list.mbt`。
- **能否在任务基线上复现**：是（基线无 `still_in_dom` 逻辑亦会残留，且本步新增的 `still_in_dom` 启发式在端点已由 `safe_delete_range` 移除时失效）。
- **阻塞判断与依据（概念 8）**：**阻塞（范围内）** — 位于本步修改的 `src/core/rx_list.mbt`，直接违反 `M-02.1` 不变量 #1/#2（`dev_diagnostics == false` 篡改清理与倒置区间销毁均不得残留孤立 DOM 节点）。

### 缺陷卡片 `DEF-02`（阻塞）

- **现象**：`RxListHost` 在 `Splice`（以及初始挂载、`ReplaceAll`）行渲染抛错并派发至 `Root::on_error` 时，若 `on_error` 回调同步调用 `root.destroy()`，仍为已销毁的 `RxListHost` 分配并挂入 `len` 个回退 `EmptyHost`，导致 `Root` 销毁后永久泄漏 `hosts=2`（`is_clean() == false`）。
- **证据**：干净克隆 `/tmp/facet-accept-c3` 对抗探针 `PROBE_B` 实测失败：`FAIL: PROBE_B: dual-layer clean when on_error destroys root (not clean: hosts=2, compact=0, bindings=0, listeners=0, delta_atoms=0, delta_effects=0, delta_scopes=0)`；源码定位 `src/core/rx_list.mbt:709-717, 947-992, 1112-1139, 1330-1344, 1510-1545`。
- **根因机制与模块**：`生命周期未闭合` · `src/core/rx_list.mbt`。
- **能否在任务基线上复现**：否（由本步新增的 `mount_rx_list_rows_guarded` / `build_fallback_empty_rows` 回退路径引入）。
- **阻塞判断与依据（概念 8）**：**阻塞（范围内）** — 由本步改动造成且位于本步新建逻辑中，直接违反 `R-05`、`R-07` 与 `M-02.1` 不变量 #3（异常捕获并销毁后双层存活诊断必须严格归零）。

### 缺陷卡片 `DEF-03`（阻塞）

- **现象**：挂载期间未注册 `Root::on_error` 发生 `abort` 离开构造器时，未释放已创建但尚未返回给 `Root::render` 的 Host、`OwnerScope`、`LightBindingEffect` 与已挂载前序兄弟/子 Host，导致 `root.destroy()` 后双层存活诊断永久泄漏：
  1. `ComponentHost` `use_effect` 无 `on_error` 抛错（`PROBE_C`）：泄漏 `hosts=2, delta_scopes=1`（`ComponentHost` + `inner_host` + `comp_scope`）；
  2. `div()..children([SibOk, SibBoom])` 子组件无 `on_error` 抛错（`PROBE_E`）：泄漏 `hosts=3, delta_atoms=1, delta_scopes=1`（父 `StaticHost` + 前序兄弟 `SibOk` 及其内部 Host、`Atom` 与 `comp_scope`）。
- **证据**：干净克隆 `/tmp/facet-accept-c3` 对抗探针实测失败：
  - `FAIL: PROBE_C: dual-layer clean (not clean: hosts=2, compact=0, bindings=0, listeners=0, delta_atoms=0, delta_effects=0, delta_scopes=1)`；
  - `FAIL: PROBE_E: dual-layer clean (not clean: hosts=3, compact=0, bindings=0, listeners=0, delta_atoms=1, delta_effects=0, delta_scopes=1)`；
  源码定位 `src/core/host.mbt:350-405, 1553-1613, 2036-2067, 2272-2455, 3436-3605` 及 `mount_compact_element_host` / `_hydrate` 同类挂载构造路径。
- **根因机制与模块**：`生命周期未闭合` · `src/core/host.mbt`。
- **能否在任务基线上复现**：是（基线无挂载期未捕获 abort 回滚，本步已修复 `ComponentHost` 根级 render 无 `on_error` 抛错但遗漏 `inner_host`/`use_effect`/`use_layout_effect`、`FunctionHost` 与父容器挂载回滚）。
- **阻塞判断与依据（概念 8）**：**阻塞（范围内）** — 直接违反 `R-05`、`R-07` 与 `M-02.1` 不变量 #3（`ComponentHost` 渲染/effect 抛错不得泄漏 `comp_scope`/Host，全部异常场景销毁后双层存活诊断必须严格归零）。

## 根因与范围

- **第 3 圈（`M-02.1`）干净克隆独立复验事实**：
  - 独立干净克隆 `/tmp/facet-accept-c3`（commit `d4bef1f9d396ab9ab8c1fd52f8d9dbecc6b1e719`，确认 `0835cc6..d4bef1f` 在 `src/` 下无差异）全套既有门禁均通过：
    - `moon fmt --check ./src/dom ./src/core ./src/ssr ./src/hydration ./src/fuzz ./src/fuzz_browser_test`：退出码 `0`；
    - 三后端（`native`、`js`、`wasm-gc`）`moon info` + `.mbti` 零漂移 + `moon check --deny-warn` + `moon test ./src/dom ./src/core ./src/ssr`：各 `48/48` 通过；
    - `--target js` `moon info` + `.mbti` 零漂移 + `moon check --deny-warn` + `moon test ./src/hydration ./src/fuzz ./src/fuzz_browser_test`：`8/8` 通过；
    - `bash scripts/ci.sh`：退出码 `0`，4 套件 `2980/2980`（`browser_smoke=1`、`core_browser_test=1322`、`fuzz_browser_test=936`、`ssr_hydration_browser_test=721`）；
    - 独立 2 轮 Chromium 计时：`fuzz_browser_test` 32 种子 `163.0–166.8 ms`，全套件页面总耗时 `198.2–203.0 ms`，宿主墙钟 `238.2–240.3 ms`，`pageErrors=[]`；
    - 静态与边界审计：`src/core/` 与 `src/ssr/` 零 `extern "js"` 声明、`StaticHost`/`StaticArrayHost` 零新增 `Root` 字段且零字段数增长、`git diff --name-only b8a5fd3a..HEAD` 零越界目录。
- **逃逸证明与逃逸类别**：
  - `DEF-01`：运行工作者全部验收命令（含 `test_diag_off_skips_tamper_scan`）全绿未报错；原因为测试仅覆盖单元素列表行篡改销毁，未覆盖 `dev_diagnostics == false` 下多节点 `Fragment` 行端点倒置后的 `splice`/销毁 → **B 用例不足**。
  - `DEF-02`：运行工作者全部验收命令（含 `test_cb_exc_rx_list_*`）全绿未报错；原因为 `on_error` 用例仅记录消息数组，未覆盖 `on_error` 同步调用 `root.destroy()` 的重入销毁路径 → **B 用例不足**。
  - `DEF-03`：运行工作者全部验收命令（含 `test_cb_exc_component_render_and_effects` 3c）全绿未报错；原因为无 `on_error` 用例仅覆盖单根 `ComponentHost` 的 `render` 抛错，未覆盖 `use_effect`/`use_layout_effect` 无 `on_error` 抛错、容器多兄弟中子挂载抛错及 `FunctionHost` 初始挂载无 `on_error` 抛错 → **B 用例不足**。
- **同类普查**：
  - `DEF-01` 同类：`RxListHost::destroy_rows_and_dom` 批量删除快路径在任意 `first_node..last_node` 不可达/倒置情况下（含 `dev_diagnostics == false` 与 `dev_diagnostics == true`），均不得仅凭首尾节点已离树即假设中间多节点已清除，应确保回落至逐行完整清理（`parent_handle = false`）不留孤立 DOM 节点。
  - `DEF-02` 同类：`RxListHost` 全部 5 处行错误回退路径（`mount_rx_list_rows_guarded` 覆盖的初始挂载、`Splice`、`SetAt`、`ReplaceAll`，以及 `mount_rx_list_typed_hydrate` 两分支）在 `dispatch_error` 返回后若 `host.is_dead()` / `!ctx.gen.alive`，均不得分配或挂载回退 `EmptyHost`。
  - `DEF-03` 同类：所有可能因未捕获 `abort` 中断构造的 Host 挂载入口——`mount_component_host` / `mount_component_host_hydrate`（`inner_host` 挂载、`use_effect`、同步 `use_layout_effect`）、`mount_function_host` / `mount_function_host_hydrate`（`apply_view` / 初始子挂载 / `pending_recompute`）、`mount_static_element_host` / `mount_static_fragment_host` / `mount_compact_element_host` / `mount_static_array_host` 及对应 `_hydrate` 入口——若在返回 `&Host` 前抛出未捕获 `abort`，均须确保已创建的本 Host 计数、已收集的子/兄弟 Host、绑定、监听器、`comp_scope`/`eval_scope` 与 `reusable_handles` 全部释放，且不留孤立 DOM 节点。
- **复现判断**：本圈为 `M-02` 首圈，尚无历史同「机制·模块」卡片跨圈复现；但 `DEF-01`/`DEF-02` 同属 `生命周期未闭合 · src/core/rx_list.mbt`，`DEF-03` 属 `生命周期未闭合 · src/core/host.mbt`，须按同类普查一次闭合全部同类入口。
- **范围外 / 上游边界观察（不阻塞）**：对抗探针 `PROBE_D` 验证了在 `FunctionHost` 的 `dynamic` 求值闭包内直接调用 `rt.on_cleanup(fn() { abort(...) })` 后再次触发 `atom.set(...)` 重算时，该清理在只读上游 `@delta.Runtime::run_tracked_autorun` -> `dispose_scope` 内部执行（早于 `facet` 回调入口），`@delta` 为纯三后端库无 JS `try/catch`，故 `facet` 无法在重算期拦截原始 `@delta` `rt.on_cleanup` 抛错（卸载期 `FunctionHost::dispose_reactive_tracking` 与分支 `ComponentHost::on_cleanup` 均已正常隔离）。此为上游 `@delta` 契约边界，不阻塞 `M-02.1`。

## 下一步要达成的结果

- **归属里程碑与步**：`M-02` / `M-02.1`（续用同一工作者修复 `DEF-01`、`DEF-02`、`DEF-03` 及全部同类位置；保持 `M-02` 为 `开放`，待验收通过后再进入 `M-02.2`）
- **要成立的不变量**：
  1. **`DEF-01` 闭合（`dev_diagnostics == false` 倒置多节点行销毁零孤立节点）**：
     - 在 `set_dev_diagnostics_enabled(false)` 下，对 `RxListHost` 中单行及多行多节点 `Fragment` 行倒置 `first_node`/`last_node` 后执行 `splice`、`clear` 或 `root.destroy()`，列表父容器内零孤立 DOM 节点残留（`splice` 后仅余 `<!--rx list-->` 与未删行，`root.destroy()` 后容器 `child_count() == 0`），不触发诊断误报或 `abort`，且双层存活诊断归零。
  2. **`DEF-02` 闭合（`RxListHost` `on_error` 同步销毁 `Root` 零泄漏）**：
     - 在 `RxListHost` 初始挂载、`Splice`、`SetAt`、`ReplaceAll`（及 Hydrate 路径）行渲染抛错触发 `Root::on_error` 时，若 `on_error` 回调同步调用 `root.destroy()`，销毁后容器 `child_count() == 0` 且双层存活诊断严格归零（零 `EmptyHost` 泄漏），同一 `Runtime` 可恢复。
  3. **`DEF-03` 闭合（挂载期未捕获 `abort` 全同类零泄漏与零残余）**：
     - 未注册 `Root::on_error` 时，以下任意挂载路径抛出未捕获 `abort`，外层捕获并调用 `root.destroy()` 后，必须满足 `Context::stack_depth() == 0`、容器 `child_count() == 0`、双层存活诊断严格归零（零 Host / `LightBindingEffect` / `dom_listeners` / `@delta` Atom / Scope 泄漏）且同一 `Runtime`（非 `@delta::flush` 路径）完全可恢复：
       - `ComponentHost`（CSR 与 Hydrate）：`inner_host` 挂载抛错、`use_effect` 抛错、已附着容器下同步 `use_layout_effect` 抛错；
       - `FunctionHost`（CSR 与 Hydrate）：初始 `apply_view` / 子挂载抛错；
       - `StaticHost`（Element / Fragment）、`CompactElementHost`、`StaticArrayHost`（CSR 与 Hydrate）：容器内存在已挂载前序兄弟（含子 `ComponentHost` / 响应式绑定 / DOM 监听器）时，后续子挂载抛出未捕获 `abort`。
  4. **既有不变量与边界零退化**：
     - 保留 `M-02.1` 全部已通过的 936 条断言、`StaticHost`/`StaticArrayHost` 零新增 `Root` 字段、`src/core/` 与 `src/ssr/` 零 `extern "js"`、所有 `run_catching_abort` 严格位于 `with_scope`/`untrack`/`with_context_env`/`enter_dep_probe` 最内层、以及 `git diff --name-only b8a5fd3a..HEAD` 零越界目录。
- **输入范围与判定标准**：
  - 在 `src/fuzz_browser_test/diagnostics_hardening.mbt` 新增覆盖 `DEF-01`、`DEF-02`、`DEF-03`（含 `PROBE_A`、`PROBE_B`、`PROBE_C`、`PROBE_E` 及 `FunctionHost`/`StaticArrayHost`/Fragment 同类场景）的确定性回归用例；
  - `evidence/cycle-4/` 记录全门禁通过日志与 Chromium 计时；
  - 本步完成后仍保持 `M-02` 为 `开放` 交第 4 圈验收者独立复验。
- **下一圈可二元判定的预期与预计投入**：
  1. 预期 1：`DEF-01`、`DEF-02`、`DEF-03` 及其同类回归用例在真实 Headless Chromium 中全部通过（`fuzz_browser_test: passed>936 failed=0`，总耗时 `< 10000ms`），且所有异常/篡改场景销毁后双层存活诊断严格归零、容器子节点归零；
  2. 预期 2：三后端（`native`/`js`/`wasm-gc`）`./src/dom ./src/core ./src/ssr`（`core`/`ssr` 零 `extern "js"`）、`--target js ./src/hydration ./src/fuzz ./src/fuzz_browser_test`、`.mbti` 零漂移、`bash scripts/ci.sh`（既有 3 套件零退化）全绿，且 `git diff --name-only b8a5fd3a..HEAD` 零越界目录；
  3. 预计投入：续用同一工作者 `1` 轮（`~5–8 min`）+ 验收者 `1` 圈（`~4–5 min`）。

## 门禁

- **当前应红（待 `M-02.1` 修复 `DEF-01..03`）**：
  - `DEF-01`：`dev_diagnostics == false` 单行多节点 `Fragment` 行倒置 `splice(0, 1)` 残留 2 个孤立 DOM 节点；
  - `DEF-02`：`RxListHost` `Splice` 行渲染抛错且 `on_error` 同步调用 `root.destroy()` 泄漏 `hosts=2`；
  - `DEF-03`：`ComponentHost` `use_effect` 无 `on_error` 抛错泄漏 `hosts=2, delta_scopes=1`；`div([SibOk, SibBoom])` 无 `on_error` 抛错泄漏 `hosts=3, delta_atoms=1, delta_scopes=1`。
- **本步完成应绿**：
  - `moon fmt --check ./src/dom ./src/core ./src/ssr ./src/hydration ./src/fuzz ./src/fuzz_browser_test`
  - `moon info ./src/dom ./src/core ./src/ssr ./src/hydration ./src/fuzz ./src/fuzz_browser_test && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  - `for t in native js wasm-gc; do moon check --deny-warn --target $t ./src/dom ./src/core ./src/ssr && moon test --target $t ./src/dom ./src/core ./src/ssr; done`
  - `moon check --deny-warn --target js ./src/hydration ./src/fuzz ./src/fuzz_browser_test && moon test --target js ./src/hydration ./src/fuzz`
  - `bash scripts/ci.sh`（须包含 `[chromium] fuzz_browser_test: passed>936 failed=0`，总耗时 `< 10000ms`）
  - 静态边界检查：`src/core/` 与 `src/ssr/` 零 `extern "js"`，`StaticHost`/`StaticArrayHost` 无新增 `Root` 字段，`git diff --name-only b8a5fd3afa067cfc47f921098bfd41254d983082..HEAD` 零越界目录
- **不得退化**：
  - `bash scripts/ci.sh` 中 `browser_smoke`（≥1）、`core_browser_test`（≥1322）、`ssr_hydration_browser_test`（≥721）、`fuzz_browser_test` 既有 936 条断言全绿；
  - `./src/dom ./src/core ./src/ssr` 三后端（`native`/`js`/`wasm-gc`）全绿。

## 工作者提案

- **本步（`M-02.1` 第 4 圈续做）做了什么**：
  1. **一次性闭合 `DEF-01`（`src/core/rx_list.mbt`）**：在 `RxListHost::destroy_rows_and_dom` 中，非 `is_sole_content` 路径仅在 `is_range_reachable(first_node, last_node)` 为 `true` 时走批量 `@dom.delete_node_range`；若 `[first_node..last_node]` 发生倒置/不可达（即使 `dev_diagnostics == false`），直接回落到逐行 `row.destroy(false)`，使 `StaticHost` 多节点 `Fragment` 行完整移除 `fragment_nodes` 与行锚点，杜绝孤立 DOM 节点残留。
  2. **一次性闭合 `DEF-02`（`src/core/rx_list.mbt`、`src/core/host.mbt`）**：在 `mount_rx_list_rows_guarded`（覆盖初始挂载、`Splice`、`SetAt`、`ReplaceAll`）与 `mount_rx_list_typed_hydrate` 两处错误分支中，调用 `dispatch_error` 后立即检查 `host.is_dead()` / `!ctx.gen.alive`，若 `on_error` 回调同步调用了 `root.destroy()` 则立即返回 `RowBatchResult::Dead` / `break` 而绝不分配回退 `EmptyHost`；同时在 `mount_view_hydrate`（`Element`/`Fragment`/`StaticArrayHost`）同步处理 `!ctx.gen.alive` 时认领紧邻的 SSR `<!--root-->` 锚点，确保 Hydrate 路径同步销毁后容器 `child_count() == 0` 且零孤立注释残留。
  3. **一次性闭合 `DEF-03` 及全同类挂载入口（`src/core/host.mbt`、`src/core/rx_list.mbt`、`src/core/portal.mbt`、`src/core/reusable.mbt`）**：
     - 新增 `StaticResourceCollector::cleanup_on_abort()` 释放已收集的 `bindings`、`listeners`、`child_hosts` 与 `refs`；
     - 在 `mount_static_element_host`、`mount_static_fragment_host`、`mount_compact_element_host`、`mount_static_array_host` 及对应 `_hydrate` 入口全量捕获未处理挂载/附着 `abort`，释放已挂前序兄弟、资源与本 Host 计数后原样传播 `abort`；
     - 在 `mount_component_host` / `mount_component_host_hydrate` 中全量闭合 `inner_host` 挂载、`use_effect` 未处理 `abort` 与已附着容器同步 `use_layout_effect` 未处理 `abort` 的回滚销毁；
     - 在 `mount_function_host` / `mount_function_host_hydrate` 中闭合初始 `apply_view`、Hydrate 子挂载与 `pending_recompute` 未处理 `abort` 的回滚销毁；
     - 同步闭合 `CompactElementHost::destroy`、`mount_rx_list_typed` 同步 `flush_attach_queue`、`mount_rx_list_row_hydrate` 视图挂载、`PortalHost`（CSR/Hydrate）与 `ReusableHost`（CSR/Hydrate）同类未捕获挂载 `abort` 泄漏路径。
  4. **回归验证套件（`src/fuzz_browser_test/diagnostics_hardening.mbt`）**：新增 `184` 条确定性真实 Chromium 断言（`fuzz_browser_test` 由 `936` 增至 `1120`），完整覆盖 `DEF-01`（`PROBE_A` 单行与多行倒置 `Fragment` 行 `splice`/`clear`/`root.destroy()`）、`DEF-02`（`PROBE_B` `Splice`、初始挂载、`SetAt`、`ReplaceAll`、Hydrate 同步销毁 `Root`）、`DEF-03`（`PROBE_C` `ComponentHost` `use_effect`、`inner_host`、同步 `use_layout_effect`、`PROBE_E` `StaticHost` Element/Fragment、`StaticArrayHost`、`FunctionHost`、`CompactElementHost`、`PortalHost`、`ReusableHost` 的 CSR 与 Hydrate 未捕获挂载 `abort`），全部验证 `Context::stack_depth() == 0`、容器 `child_count() == 0`、双层存活诊断归零与同 `Runtime` 恢复。
- **实际投入**：活动墙钟 `~10 min`（代码检查点 commit `1a2830fdeb90761cd896d6e09cd1392c510c9318`）。
- **对照预期的完成情况**：
  1. 预期 1（`DEF-01..03` 及同类回归全绿、`fuzz_browser_test: passed>936 failed=0`、总耗时 `< 10000ms`、双层归零与零容器残留）：**达成**（`fuzz_browser_test: passed=1120 failed=0`，3 轮 Chromium 总页面耗时 `190.2–194.5 ms`、宿主墙钟 `231.2–233.3 ms`、`pageErrors=[]`，见 `evidence/cycle-4/chromium-timing.json`）。
  2. 预期 2（三后端 `./src/dom ./src/core ./src/ssr` 零警告、`core`/`ssr` 零 `extern "js"`、`--target js ./src/hydration ./src/fuzz ./src/fuzz_browser_test`、`.mbti` 零漂移、`bash scripts/ci.sh` 全绿、零越界目录）：**达成**（三后端各 `48/48`、JS `./src/hydration ./src/fuzz` `8/8`、`bash scripts/ci.sh` 4 套件 `3164/3164` 既有 3 套件零退化、`StaticHost`/`StaticArrayHost` 零新增字段、零越界文件，见 `evidence/cycle-4/m02-1-c4-gates.log`）。
- **进度量的本步值及来源**：建议第 4 圈验收者复验通过后将 `m02-checks-open(down)` 由 `4` 更新为 `2`（完成条件 1、2、3 全部达成，剩余条件 4 `fatalBugs` 回归与条件 5 最终收口由 `M-02.2` 完成；本步按计划保持 `M-02` 为 `开放`）。
- **下一步提案及理由**：验收通过后推进至 `M-02.2`（对照 `axii/__tests__/fatalBugs*.spec.tsx` 补齐 `ReusableHost` 在 `Fragment`/`RxList` 行拆卸存活、带前导兄弟 `RxList` `sort_self`/`set(0)`、`<select>`/`<optgroup>`/`checkbox`/`range`/空值表单边界与同步重入变更深水区回归用例，完成全门禁后将 `M-02` 标为 `待审`）。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：无。
- **检查点提交**：代码检查点 `1a2830fdeb90761cd896d6e09cd1392c510c9318`（`src/core/`、`src/fuzz_browser_test/`），紧跟本步文档与证据提交。
