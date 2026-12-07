# 验收记录：facet-dom-state

> 本文件由 `cycle 1` 验收者于干净克隆复验后覆盖更新（保留四个常设段落与末尾工作者提案段）。

## 未闭合缺陷

无（`cycle 1` 对 `M-01` 检查点 `f312a9f` / `06072dc` 在干净克隆 `/tmp/facet-dom-state-verify-1` 上独立复跑全部 7 道 `M-01` 门禁及 `C-02` Release Chromium 命令，全部退出码 `0`、`dom_state_browser_test` `209/209`、`0` 失败，对抗审查未发现阻塞性实现缺陷或契约定义缺陷；`M-01` 已标为 `已完成`，风险 `R-04` 已退休）。

## 根因与范围

无（尚无实现缺陷卡片）。

## 下一步要达成的结果

- **归属里程碑与步**：`M-02` / `M-02.1`（完整 6 类几何与交互状态闭环、SSR+Hydrate 联合验证及 `--release` Chromium 校验）。
- **需成立的不变量与输入范围**：
  1. **包边界与非浏览器安全**：全部新增与修改仅限于 `src/dom_state/`、`src/dom_state_browser_test/` 与 `docs/facet-dom-state/`；模块加载期不得访问 `window`/`document`/`ResizeObserver`/`IntersectionObserver`，Node 环境下导入并运行 debug/release 单测零崩溃。
  2. **`RxDOMScroll`、`RxDOMFocus`、`RxDOMHover` 完整行为契约（`R-05`）**：
     - 均复用单源基座 `DomStateBase[T]` 的 `OwnerScope` 自动清理、`rt.without_owner` 隔离所有权、跨元素直切 `ref` 零旧残留与同元素幂等语义，支持外部 `value?` atom（销毁仅置 `None` 不 dispose）与默认内部 owned atom（销毁先置 `None` 再 dispose）；
     - `RxDOMScroll`：挂载同步读取并监听 `scroll` 事件输出 `ScrollPosition`（`scroll_top`、`scroll_left`、`scroll_width`、`scroll_height`，`Eq` 值等去重），支持 `refresh()`，解绑/销毁移除监听器并置 `None`；
     - `RxDOMFocus`：挂载同步检查 `document.activeElement === el || el.contains(document.activeElement)`，监听 `focusin`/`focusout` 实时更新 `Bool?`（包含后代元素获焦与失焦切换场景），支持 `refresh()`，解绑/销毁移除监听器并置 `None`；
     - `RxDOMHover`：挂载同步检查 `el.matches(':hover')`，监听 `mouseenter`/`mouseleave` 实时更新 `Bool?`，支持 `refresh()`，解绑/销毁移除监听器并置 `None`。
  3. **`RxDOMIntersection` 完整行为契约（`R-06`、`R-07`）**：
     - 基于惰性 `IntersectionObserver`，支持配置 `IntersectionOptions`（`root`、`root_margin`、`thresholds`）与显式 `refresh()` 及可选事件/`@delta.Atom` 信号辅助重触发（任何内部 `@delta` 订阅必须置于 `rt.without_owner(...)` 并在 `unlisten()` 显式 `dispose()`）；
     - 输出完整 `IntersectionState`（`is_intersecting`、`intersection_ratio`、`bounding_client_rect`、`intersection_rect`、`root_bounds`，`Eq` 值等去重），在真实滚动容器与视口内元素进出可视区时准确翻转；
     - 观察器生命周期纳入 `DomStateDiagnostics::active_intersection_observers` 追踪，并在真实浏览器套件中具备正/负向资格化验证（挂载活跃时 `> 0` 且 `is_clean() == false`，直切 `ref`/解绑/销毁后 `unobserve` + `disconnect` 归零）。
  4. **全 6 类跨元素直切 `ref`、`FunctionHost`/`RxListHost` 与 SSR+`hydrate_root` 联合零泄漏（`R-01`、`R-02`、`R-07`、`R-08`）**：
     - 全部 6 类状态（`RxDOMRect`、`RxDOMSize`、`RxDOMScroll`、`RxDOMFocus`、`RxDOMHover`、`RxDOMIntersection`）均通过真实 Headless Chromium 验证：从非空元素 A 直接切换到非空元素 B（不经 `None`）时先完整解绑 A 再绑定 B，切换后对 A 触发滚动/焦点/悬停/相交/尺寸/事件变更零脏写、零旧监听或观察器残留；
     - 在真实 Headless Chromium 中验证 `FunctionHost` / `RxListHost` 动态挂载卸载与 `@ssr.render_to_string` + `@hydration.hydrate_root` 认领激活已有 DOM 后挂载 `dom_state` 正常工作（且保留原 DOM 节点引用同一性），销毁后 `DomStateDiagnostics::is_clean() == true` 且 `@core.get_retained_diagnostics(rt).is_clean() == true`。
  5. **Release 编译与全量门禁**：`moon test --target js --release ./src/dom_state` 与 `C-02` Release Headless Chromium 验收命令 100% 通过（`passed > 0`、`failed = 0`、`pageErrors = []`）。
- **完成条件**：
  - 上述 5 项在 `src/dom_state/` Node 单测（debug + release）与 `src/dom_state_browser_test/` 真实 Chromium 套件（debug + release）中全部通过（`failed = 0`）；
  - 下方 `M-02` 全部门禁命令退出码 `0`（含子包格式化、`.mbti` 零漂移、`--deny-warn`、`bash scripts/ci.sh`、`C-02` Release Chromium 命令与强隔离路径门禁）；
  - 提交检查点并推送至 `origin facet-dom-state`，在 `docs/facet-dom-state/evidence/cycle-2/` 留存验收输出，并将设计文档 `M-02` 状态标为 `待审`。
- **下一圈可二元判定的预期（供 `cycle 2` 验收者核对）**：
  1. `src/dom_state/` 已公开导出 `RxDOMScroll`、`RxDOMFocus`、`RxDOMHover`、`RxDOMIntersection` 及全部配套类型并提交零漂移 `pkg.generated.mbti`，`moon test --target js ./src/dom_state` 与 `moon test --target js --release ./src/dom_state` 全部退出码 `0`。
  2. `bash scripts/ci.sh` 与 `C-02` Release Headless Chromium 执行命令均退出码 `0`、`failed = 0`、`pageErrors = []`，覆盖全部 6 类状态的真实布局/滚动/焦点/悬停/相交翻转、全 6 类直切 `ref` 零脏写、`active_intersection_observers` 实时正负向资格化及 SSR+`hydrate_root` 联合挂载卸载双层诊断严格归零。
  3. 相对基线 `ef73bd8bd91ab757f9316477c686aed642779763` 的改动路径 100% 属于 `{src/dom_state/**, src/dom_state_browser_test/**, docs/facet-dom-state/**}`，越界文件数为 `0`。
- **预计投入**：工作者步 `M-02.1` `~15–20 min`，随后 `cycle 2` 验收者 `~6–8 min`；付费验证 `0 美元`。

## 门禁

- **当前应红（M-02 尚未实现）**：
  - `src/dom_state/` 尚未导出 `RxDOMScroll`、`RxDOMFocus`、`RxDOMHover`、`RxDOMIntersection` 及对应浏览器测试断言（`m02-checks-open(down) = 5`）。
- **完成 `M-02` 应绿**：
  1. `moon fmt --check ./src ./src/dom_state ./src/dom_state_browser_test`
  2. `moon info --target js ./src ./src/dom_state ./src/dom_state_browser_test && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  3. `moon check --deny-warn --target js ./src/dom_state ./src/dom_state_browser_test`
  4. `moon test --target js ./src/dom_state`
  5. `moon test --target js --release ./src/dom_state`
  6. `bash scripts/ci.sh`（`dom_state_browser_test` 自动发现、`passed > 0`、`failed = 0`）
  7. `moon build --target js --release ./src/dom_state_browser_test` + `C-02` Release Headless Chromium 命令（`release_summary.passed > 0`、`release_summary.failed === 0`、`pageErrors.length === 0`）
  8. 强隔离路径门禁：
     ```bash
     node -e "const fs = require('node:child_process'); const out = fs.execFileSync('git', ['diff', '--name-only', 'ef73bd8bd91ab757f9316477c686aed642779763..HEAD'], { encoding: 'utf8' }).split('\n').filter(Boolean); const bad = out.filter((p) => !/^(src\/dom_state\/|src\/dom_state_browser_test\/|docs\/facet-dom-state\/)/.test(p)); if (bad.length) { console.error('OUT_OF_SCOPE:', bad); process.exit(1); } console.log('ISOLATION_OK:', out.length);"
     ```
- **不得退化**：
  - 既有 `browser_smoke`（`1`）、`core_browser_test`（`1,322`）、`ssr_hydration_browser_test`（`721`）与 `M-01` `dom_state_browser_test`（`209`）断言全绿；
  - `src/ssr`、`src/style` 三后端（`js`/`native`/`wasm-gc`）检查与单测全绿。

## 工作者提案

- **本步做了什么**（代码检查点提交 `518c77e8a61a01fa5937277acfdafac8b282ad40`，分支 `facet-dom-state`）：
  1. 在 `src/dom_state/` 补齐全部剩余 4 类响应式 DOM 状态实现（全部复用 `DomStateBase[T]` 单源状态机、`rt.without_owner` 隔离所有权、值等去重、同元素幂等与跨元素直切先解绑旧元素语义，且零模块顶层浏览器 API 访问）：
     - `src/dom_state/scroll.mbt`：`ScrollPosition`（`#derive(Eq, Debug)`）与 `RxDOMScroll`（挂载同步测量 + `scroll` 监听 + `refresh()` + 外部/内部 atom 生命周期）；
     - `src/dom_state/focus.mbt`：`RxDOMFocus`（挂载同步 `document.activeElement === el || el.contains(document.activeElement)` 检查 + `focusin`/`focusout` 监听，内部后代间焦点移动自动防闪烁 + `refresh()`）；
     - `src/dom_state/hover.mbt`：`RxDOMHover`（挂载同步 `el.matches(':hover')` + `mouseenter`/`mouseleave` 监听 + `refresh()`）；
     - `src/dom_state/intersection.mbt`：`IntersectionOptions`（`root`/`root_margin`/`thresholds`，空 margin 与空阈值数组安全归一化）、`IntersectionState`（`#derive(Eq, Debug)`）、`IntersectionTrigger`（`ObserverOnly | Events | Signal | SignalFn`）与 `RxDOMIntersection`（惰性 `IntersectionObserver`、`takeRecords()` + `unobserve/observe` `refresh()`、复用 `rect.mbt` 提取的单一事实源 `attach_event_triggers` 与 `create_tracked_signal_effect`，卸载/直切时 `unobserve` + `disconnect`）；
     - `src/dom_state/diagnostics.mbt` 与 `src/dom_state/js_interop.mbt`：补齐 `diag_inc_intersection_observer()`/`diag_dec_intersection_observer()` 与单源追踪包装函数 `add_element_focusout_outside_listener`、`observe_element_intersection`；重新生成零漂移 `src/dom_state/pkg.generated.mbti`。
  2. 扩展 Node 单元测试（`src/dom_state/dom_state_test.mbt`、`src/dom_state/dom_state_wbtest.mbt`）：覆盖全部 6 类状态非浏览器安全构造/OwnerScope 清理/外部 atom 保留、`ScrollPosition`/`IntersectionState` `Eq` 去重，以及全 9 项分项诊断计数器独立白盒资格化（debug 与 `--release` 均 `9/9` 通过）。
  3. 扩展真实 Headless Chromium 套件（`src/dom_state_browser_test/main.mbt`、`m02_tests.mbt`、`runner.mbt`、`moon.pkg`）：补齐 `T01` 全部 9 项浏览器实时负向/正向资格化（含 `active_intersection_observers`），并新增 `T15`..`T22` 覆盖 `RxDOMScroll`、`RxDOMFocus`（含预聚焦与后代间无闪烁切换）、`RxDOMHover`、`RxDOMIntersection`（真实滚动容器 `root`、`root_margin`、多阈值 `thresholds`、视口 `root=None`、空选项归一化、`refresh()`/`Events`/`Signal`/`SignalFn`、`Events` 延迟微任务取消竞态与 `FunctionHost` `true->false->true->destroy` 往返）、全部 6 类统一跨元素直切 `A->B` 零脏写矩阵、`FunctionHost`/`RxListHost` 动态挂载清理以及 `@ssr.render_to_string` + `@hydration.hydrate_root` 全 6 类联合认领激活（0 mismatch、100% DOM 节点引用同一性、活交互与卸载双层诊断严格归零），debug 与 `--release` Chromium 均 `430/430` 通过、`0` 失败、`pageErrors=[]`。
  4. 完整执行 `M-02` 全部 8 道门禁命令并保存证据于 `docs/facet-dom-state/evidence/cycle-2/m02-gates.txt`，已将设计文档 `M-02` 状态标为 `待审`。
- **实际投入**：活动墙钟 `~10 min`（付费验证 `0 美元`）。
- **对照预期的完成情况**（自测结果，待 `cycle 2` 验收者独立裁定）：
  - 预期 1（导出 4 类新状态与零漂移 `.mbti`，Node 单测 debug/release 退出码 `0`）：自测通过（`moon fmt --check`、`moon info` 零漂移、`moon check --deny-warn`、`moon test` debug `9/9` / release `9/9` 全绿）。
  - 预期 2（`bash scripts/ci.sh` 与 `C-02` Release Chromium 全绿，覆盖全 6 类真实交互、直切 `ref` 零脏写、`active_intersection_observers` 资格化与 SSR+`hydrate_root` 双层归零）：自测通过（`ci.sh` 4 套件 `2,474/2,474`，`dom_state_browser_test` debug/release 均 `430/430`、`failed=0`、`pageErrors=[]`）。
  - 预期 3（强隔离路径门禁越界 `0`）：自测通过（`ISOLATION_OK: 26`，全部变更位于 `{src/dom_state/**, src/dom_state_browser_test/**, docs/facet-dom-state/**}`）。
- **进度量的本步值及来源**：自测 `m02-checks-open(down) = 0`（5/5 项检查在 `docs/facet-dom-state/evidence/cycle-2/m02-gates.txt` 全部退出码 `0`；最终数值由 `cycle 2` 验收者在干净克隆上独立核验后登记）。
- **下一步提案及理由**：交 `cycle 2` 验收者在干净克隆上独立复验 `M-02`；若验收通过，推进至 `M-03.1`（强隔离审计、合并最新 `origin/main`、全量门禁与 Release Chromium 复跑、经 `gh pr create --fill` 与 `gh pr merge --merge` 合入 `main` 并交终验）。
- **复评或换量提案**：无（当前方案 `D-01`..`D-07` 与进度量 `m02-checks-open(down)` 准确反映剩余工作，按原计划推进至 `M-03` 时由验收者切换至 `m03-checks-open(down)`）。
- **向主 agent 提过的问题及得到的回答**：无（本步所有接口、所有权与边界均由设计与 Task 完整定义）。
