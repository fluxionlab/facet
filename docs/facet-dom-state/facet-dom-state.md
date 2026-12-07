```text
status: 已完成
design-round: 1/3
cycle: 3/5
current-milestone: M-03
milestones: 3/3
risks: 5/5
progress: m03-checks-open(down): 5, 0 || 5, 0 || 3, 0
reentries: 0
next-step: 已完成（M-01..M-03 全部已完成，R-01..R-05 全部已退休，PR #1 已合入 origin/main 并在干净克隆终验全绿）
```

# 设计文档：facet-dom-state（响应式 DOM 几何与交互状态工具集）

## 1. 背景与基线

- **任务来源**：队列项 Q-04（`facet-dom-state`），基于已合入的 Q-01（`src/dom/`、`src/core/`）与 Q-02（`src/ssr/`、`src/hydration/`），与 Q-03、Q-05 在隔离 worktree 并行实施。
- **基线状态**：
  - 工作目录：`/Users/camus/Work/fluxionlab/facet-dom-state`，分支：`facet-dom-state`，基线 commit：`ef73bd8bd91ab757f9316477c686aed642779763`（`queue: dispatch Q-04 facet-dom-state`）；
  - 工作树基线干净（仅新增未跟踪的任务文档 `docs/facet-dom-state/`）；
  - 既有门禁基线实测（`docs/facet-dom-state/evidence/d0/exp04-baseline-contracts.log`）：
    - `bash scripts/ci.sh` 全 6 道门禁通过（`1,073 ms` 热运行 / `~6 s` 冷编译），3 个 Headless Chromium 套件共 `2,044` 断言通过、`0` 失败；
    - `moon test --target js --release ./src` 通过（`327 ms`）；
    - `moon test --target js ./src/dom ./src/core` 通过（`30/30`）；注：`moon test --target js ./src` 仅运行根包单测，因此契约中额外显式要求运行 `moon test --target js ./src/dom_state` 与 `moon test --target js --release ./src/dom_state`；
    - `gh auth status` 已登录可用（可正常执行 `gh pr create` / `gh pr merge`）。
- **语义参考与外部依赖核实**：
  - 原版参考 `/Users/camus/Work/axii/axii/src/reactiveDOMState.ts` 与 `__tests__/reactiveState.spec.tsx` 严格只读；
  - 上游 `@delta`（`/Users/camus/Work/fluxionlab/delta` 严格只读）已具备完整的 `OwnerScope`、`on_cleanup`、`on_change`、`autorun`、`Atom::new_with_eq` 及 `Runtime::diagnostics()`，**无任何对 `@delta` 框架的新增需求**（`evidence/d0/exp02-scope-lifecycle.log`）。

## 2. 目标与完成定义

| Task 目标/要求 | 确立方式 | 覆盖里程碑 |
|---|---|---|
| 核心目标 1 / `R-01`, `R-02`, `R-07` | 契约 C-01：`DomStateBase[T]` 单源状态机 + Node 单测 + Headless Chromium 组件/分支/跨元素直切 `ref`/卸载零泄漏断言（`DomStateDiagnostics::is_clean()` + `@core.get_retained_diagnostics(rt).is_clean()`） | M-01, M-02 |
| 核心目标 2 / `R-03`, `R-04`, `R-05`, `R-06`, `R-07` | 契约 C-02：`src/dom_state/` 全部 6 类状态 + `src/dom_state_browser_test/` 真实 Chromium 布局尺寸、滚动、焦点、悬停、视口/容器相交、全触发策略与多实例共享断言 | M-01, M-02 |
| 核心目标 3 / `R-08`, `R-09` | 契约 C-03：`bash scripts/ci.sh` + `--release` 编译与单测 + `git diff --name-only` 路径隔离零越界 + PR 合入 `origin/main` 后在干净克隆全量复验 | M-01, M-02, M-03 |

- **完成定义**：契约 `C-01`、`C-02`、`C-03` 全部通过（残余全为 `0`），全部 5 条风险（`R-01`..`R-05`）均标为 `已退休`，全部 3 个里程碑（`M-01`..`M-03`）标为 `已完成`。
- **对编号要求的取舍**：核心目标与 `R-01`..`R-09` 残余容忍均为 `0`，零放宽；按 Task 降级分支将 TS 联合类型参数具名枚举化（登记于 `D-03`）。

## 3. 决定登记

### D-01：独立包边界与 `@dom.DomElement` JS 健壮解包
- **结论**：全部产品代码与测试仅落在 `src/dom_state/`（`fluxionlab/facet/dom_state`）与 `src/dom_state_browser_test/`（`pkgtype(kind: "executable")`），不修改 `src/dom/`、`src/core/` 或其它任何包。`src/dom_state/` 通过包内 `extern "js"` 绑定所需浏览器 API，并通过统一解包辅助 `unwrap_dom_element(el)` 将 `@dom.DomElement` 转为原生 JS `Element`（顺序：先检 `typeof el.getBoundingClientRect === 'function'` 兼容未来拆箱，再走 O(1) 快速路径 `el.raw`，最后兜底扫描 `Object.keys(el)`）。
- **理由**：严守 Q-04 并行 worktree 零冲突边界，同时对 MoonBit debug/release 代码生成保持 100% 稳健。
- **证据位置**：`docs/facet-dom-state/evidence/d0/exp01-dom-element-layout.log`（debug 与 release 构建均生成 `function _M0TP310fluxionlab5facet3dom10DomElement(param0) { this.raw = param0; }`）。
- **被否替代方案**：修改 `src/dom/` 暴露 `ResizeObserver`/`getBoundingClientRect`（违反并行隔离边界，会与其它并行分支或后续 `src/dom/pkg.generated.mbti` 冲突）。
- **返工后果**：若解包在 release 失效会导致浏览器测试崩溃；已通过 `EXP-01` 提前验证，并在 `M-02`/`M-03` 强制构建并运行 `--release` 产物兜底。

### D-02：单源通用状态基座 `DomStateBase[T]`、自动 `@delta.OwnerScope` 生命周期与跨元素直切零泄漏状态机
- **结论**：6 类状态共享单一内部状态基座 `DomStateBase[T]`：
  - 目标状态：`DomTarget`（`NoTarget | Element(@dom.DomElement) | Window`）；
  - 绑定入口：同时提供① 声明式 `rx_ref() -> @core.RxRef[@dom.DomElement]` 与 `bind_el() -> (@core.ElementBuilder) -> Unit`（内部惰性创建 `@core.RxRef` 与 `@delta.on_change` 同步调用 `set_element`），② 命令式 `set_element(@dom.DomElement?)` / `ref_cb() -> (@dom.DomElement?) -> Unit`，③ `attach_window()`（限 `RxDOMRect` 与 `RxDOMSize`）；
  - **`rt.without_owner(...)` 隔离所有权纪律（防临时子作用域提前杀死）**：
    - `DomStateBase` 内部创建的全部 `@delta` 节点——包括默认内部 `value` `Atom[T?]`、惰性创建的 `@core.RxRef` 及其 `@delta.on_change` 订阅——**必须在 `rt.without_owner(fn() { ... })` 中隔离创建**，不挂靠到调用点（如 `FunctionHost::eval_scope`）的临时 `OwnerScope`，由 `DomStateBase` 独占持有并在 `DomStateBase::destroy()` 中显式 `dispose()`；
    - 全部子类在 `listen()` 中创建的任意 `@delta` 订阅（包括 `RxDOMRect` 的 `Signal`/`SignalFn` `autorun` 与 `RxDOMIntersection` 的辅助信号订阅）**同样必须在 `rt.without_owner(fn() { ... })` 中隔离创建**，由当前绑定的 `abort_fn` 独占持有并在 `unlisten()` / `destroy()` 中显式 `dispose()`；
    - 仅在构造时检测 `rt.current_scope()`：若存在活跃 `OwnerScope`（如组件 `comp_scope`、分支 `eval_scope`、列表行 scope 或用户手动 scope），仅向该构造期 scope 注册一条 `rt.on_cleanup(fn() { self.destroy() })`；外部传入的自定义 `value? : @delta.Atom[T?]` 不归 `DomStateBase` 拥有（`owns_value = false`），`destroy()` 时仅写 `None` 不 `dispose`；内部默认创建的 `value` atom（`owns_value = true`）在 `destroy()` 时先 `set(None)` 再 `dispose()`；`destroy()` 幂等。
  - **跨元素直切与同元素幂等状态机**：`set_target(next)` 中若已 `destroyed` 则忽略；若 `next` 与当前 `active_target` 相等（`Element(a)` 与 `Element(b)` 满足 `a.same_element(b)`，或同为 `Window`/`NoTarget`）则幂等返回；否则若旧目标非 `NoTarget`，**先完整调用旧 `unlisten` 并清空清理句柄**，再按新目标执行 `listen`（若为 `NoTarget` 则置 `value` 为 `None`）。
- **理由**：所有 6 类状态共用唯一切换与清理状态机，并彻底阻断 `FunctionHost::recompute` 先销毁 `eval_scope` 再调 `detach_element_ref -> rx_ref.set(None)` 时把外层组件状态的 `rx_ref` / `on_change` / `Signal` 订阅提前杀死的隐患，保证 `FunctionHost` `true -> false -> true -> root.destroy()` 完整往返与跨元素直切 `ref` 均零泄漏、零脏写。
- **证据位置**：`docs/facet-dom-state/evidence/d0/exp02-scope-lifecycle.log`、`docs/facet-dom-state/evidence/d1/exp05-without-owner-lifecycle.log`（核实 `delta/src/core/runtime.mbt` `without_owner`、`run_tracked_autorun` 与 `src/core/host.mbt` `FunctionHost::recompute`/`ComponentHost::destroy` 全路径顺序）。
- **被否替代方案**：① 在 6 个类里各自复制 `ref` / `abort` / `destroy` 逻辑（多副本漂移）；② 让惰性 `rx_ref()`/`on_change` 或 `listen()` 内的 `autorun` 隐式挂靠当前活跃 scope（已被证明在 `FunctionHost` 条件分支卸载时提前死亡导致永久泄漏）。
- **返工后果**：若基座抽象遗漏隔离所有权或目标状态机语义，会引发 6 类状态联动返工；因此已在 `d1` 通过源码实验定型，并在 `M-01` 首步即以 `FunctionHost` `true -> false -> true -> destroy` 往返用例实测锁定。

### D-03：6 类状态强类型具名 API 与触发策略设计
- **结论**：按 Task 降级分支将原版 TS 联合类型具名化，全部值类型实现 `#derive(Eq, Debug)` 以借助 `@delta.Atom::new` 自动值等短路；所有 `listen()` 内创建的 `@delta` 订阅一律包裹于 `rt.without_owner(...)` 并在 `unlisten()` 显式 `dispose()`：
  1. `RxDOMRect`：`RectObject { top, left, right, bottom, width, height, x, y : Double }`；`RectEventTarget`（`PlainRef(@core.Ref[@dom.DomElement]) | ReactiveRef(@core.RxRef[@dom.DomElement]) | Element(@dom.DomElement) | Window`）；`RectEventTrigger { target : RectEventTarget, event : String }`；`RectTrigger`（`Manual | AnimationFrame | Interval(Int32) | Events(Array[RectEventTrigger]) | Signal(@delta.Atom[Bool]) | SignalFn(() -> Bool)`）；支持 `refresh()` 强制重算与 `attach_window()`；`Events` 策略若同步挂载瞬间目标 ref 为 `None`，登记代际取消令牌并经 `queueMicrotask` 补挂，若微任务触发前已 `unlisten`/`destroy` 则跳过且归零待挂接计数；`Signal`/`SignalFn` 在 `rt.without_owner(...)` 内建 `autorun` 并在 `unlisten` 显式 `dispose()`；
  2. `RxDOMSize`：`SizeObject { width, height, border_box_width, border_box_height, content_box_width, content_box_height : Double }`；惰性初始化全局共享 `ResizeObserver` + `WeakMap<Element, Set<Entry>>`，同一元素支持多实例并发观察、各自独立解绑、最后一个移除时 `unobserve` 并清理映射；挂载瞬间同步基于 `getBoundingClientRect` 与 `getComputedStyle`（扣除 border + padding，下限 `0.0`）写入完整初值；支持 `attach_window()` 与 `refresh()`；
  3. `RxDOMScroll`：`ScrollPosition { scroll_top, scroll_left, scroll_width, scroll_height : Double }`；挂载初测 + `scroll` 监听 + `refresh()`；
  4. `RxDOMFocus`：`Atom[Bool?]`；挂载初测 `document.activeElement === el || el.contains(document.activeElement)`，监听 `focusin`/`focusout`（支持后代元素聚焦冒泡），支持 `refresh()`；
  5. `RxDOMHover`：`Atom[Bool?]`；挂载初测 `el.matches(':hover')`，监听 `mouseenter`/`mouseleave`，支持 `refresh()`；
  6. `RxDOMIntersection`：`IntersectionOptions { root : @dom.DomElement?, root_margin : String, thresholds : Array[Double] }` 与 `IntersectionState { is_intersecting : Bool, intersection_ratio : Double, bounding_client_rect : RectObject, intersection_rect : RectObject, root_bounds : RectObject? }`；基于惰性 `IntersectionObserver`，支持 `refresh()`（主动 `takeRecords` 或基于最新布局/重新观察同步）以及可选辅助刷新触发（`Events`/`Signal`，信号订阅同样置于 `rt.without_owner(...)` 并在 `unlisten` 显式 `dispose()`）；解绑/销毁时 `unobserve` + `disconnect`。
- **理由**：完整覆盖 Q-04 正文与原版 `reactiveDOMState.ts` 语义，编译期类型安全且直接可见于 `src/dom_state/pkg.generated.mbti`。
- **证据位置**：`docs/facet-dom-state/evidence/d0/exp03-chromium-api-probe.log`（已实测 Headless Chromium 下 `ResizeObserver` `borderBoxSize`/`contentBoxSize`、`IntersectionObserver`、`focusin`/`focusout`、`matches(':hover')`、`AbortController`、`rAF` 全部可用）。
- **被否替代方案**：暴露弱类型 JS 对象或只支持单一 `Manual` 触发（不符合 Q-04 要求与 MoonBit 强类型定位）。
- **返工后果**：公开结构体字段名或枚举名变更会影响浏览器测试与 Q-06 门面引用，因此先在 `M-01` 冻结核心数据类型与基座约定。

### D-04：非浏览器安全惰性初始化
- **结论**：`src/dom_state/` 包顶层不做任何对 `window`/`document`/`ResizeObserver`/`IntersectionObserver` 的立即访问，全部在 `listen()` 实际绑定浏览器对象时惰性初始化；纯状态机/值等/诊断与无 DOM 逻辑可在 Node 环境下直接通过 `moon test --target js ./src/dom_state` 运行。
- **理由**：防止 SSR/Node 单测导入模块即崩溃（原版 `axii` 注释特别强调的坑）。
- **证据位置**：`scripts/ci.sh` 步骤 5 在 Node 环境下执行 `moon test --target js`。
- **被否替代方案**：模块加载期 `new ResizeObserver(...)`（Node 必崩）。
- **返工后果**：一旦顶层求值导致 Node 导入崩溃，会直接打挂单测门禁。

### D-05：`DomStateDiagnostics` 单源存活诊断计数
- **结论**：在 `src/dom_state/` 提供轻量 `DomStateDiagnostics` 快照结构体（`active_instances`、`active_listeners`、`active_resize_targets`、`active_resize_observers`、`active_intersection_observers`、`active_raf_loops`、`active_intervals`、`active_pending_microtasks`、`active_signal_effects`）与 `get_dom_state_diagnostics()` / `reset_dom_state_diagnostics()` / `DomStateDiagnostics::is_clean()`；所有资源注册/销毁必须经唯一内部资源包装函数配对增减（且在幂等取消守卫内防止双减）。
- **理由**：在不修改 `src/core/diagnostics.mbt` 的前提下，为全部 DOM Observer/监听器/定时器/rAF/微任务提供精确到 `0` 的可执行零泄漏判定器，与 `@core.get_retained_diagnostics(rt)` 形成双层零泄漏闭环。
- **证据位置**：`src/core/diagnostics.mbt`（`core` 已追踪 host/light_binding/core_listener，但未开放外部包写入端口，且 Q-04 严禁修改 `src/core/`）。
- **被否替代方案**：仅依赖 `@delta.Runtime::diagnostics()`（无法观测原生 `ResizeObserver`/`IntersectionObserver`/`rAF`/`setInterval`/DOM `addEventListener` 泄漏）。
- **返工后果**：计数若未经单源包装易产生双减或漏记，因此由内部包装器集中维护。

### D-06：异步 Headless Chromium 套件执行框架
- **结论**：`src/dom_state_browser_test/` 采用轻量异步步骤队列（Promise 链 + `setTimeout` + 双帧 `requestAnimationFrame` 工具）顺序运行所有真实浏览器场景，捕获异常并记录失败，待所有异步场景执行并验证双层诊断归零后统一写入 `window.__FACET_BROWSER_SUMMARY__`。
- **理由**：`ResizeObserver`、`IntersectionObserver`、`rAF`、`setInterval`、`scroll` 与 `queueMicrotask` 均需跨越微任务/帧边界观测真实浏览器渲染管线，而 `scripts/browser-test.mjs` 原生通过 `page.waitForFunction(() => Boolean(window.__FACET_BROWSER_SUMMARY__), null, { timeout: 15000 })` 支持异步套件。
- **证据位置**：`scripts/browser-test.mjs` L97-101。
- **被否替代方案**：用同步 Mock 替换 `ResizeObserver`/`IntersectionObserver`（违反真实浏览器验收与防逃逸纪律）。
- **返工后果**：若单个异步测试未捕获异常会触发 `pageerror` 或 15s 超时；因此在测试框架内为每步包 `try/catch` 并在 `finally` 汇总报告。

### D-07：隔离 worktree 提交、合并 `origin/main` 与 PR 合入流程
- **结论**：常规检查点推送到 `origin facet-dom-state`；`M-03` 完成前合并最新 `origin/main`（`git fetch origin && git merge origin/main`，不用 rebase），跑通全量门禁与 release 测试后 `gh pr create --fill` 并 `gh pr merge --merge` 合入 `main`，验收者在 `origin/main` 干净克隆上复验。
- **理由**：严格遵循任务特定说明第 2 条的并行 worktree 合入规范。
- **证据位置**：`docs/facet-dom-state/evidence/d0/exp04-baseline-contracts.log`（确认 `gh auth status` 就绪）。
- **被否替代方案**：直接推送 `main` 或使用 `rebase`（违反任务规范）。
- **返工后果**：不合入 `main` 则队列下游收尾 `git merge-base --is-ancestor facet-dom-state origin/main` 失败。

## 4. 风险清单

| 编号 | 状态 | 不确定的量 | 依赖它的决定 | 消除方式与分支 |
|---|---|---|---|---|
| R-01 | **已退休** | 不修改 `src/dom/` 时 `@dom.DomElement` 在 JS debug/release 下的运行时结构是否可稳定解包 | D-01 | 立项期 `EXP-01` 已在 debug 与 release 编译产物中实证结构均为 `{ raw: <Element> }`，配合三层健壮解包函数已退休（证据：`evidence/d0/exp01-dom-element-layout.log`）。 |
| R-02 | **已退休** | `@delta.OwnerScope::dispose`、`ComponentHost::destroy` 与 `FunctionHost::recompute`（`eval_scope` 销毁）顺序下，自动清理与内部 `rx_ref`/`on_change`/`Signal` 订阅是否无提前死亡且双层诊断归零 | D-02, D-03 | 立项期 `EXP-02` + `EXP-05` 已核实 `delta/src/core/runtime.mbt`（`dispose_scope` 步骤 4→5、`without_owner`、`run_tracked_autorun` 先销毁旧 `eval_scope`）与 `src/core/host.mbt`（`ComponentHost::destroy` 与 `FunctionHost::recompute`）；确立 `D-02`/`D-03` 全部内部节点经 `rt.without_owner(...)` 隔离创建并由 `DomStateBase`/`unlisten` 独占销毁后已退休（证据：`evidence/d0/exp02-scope-lifecycle.log`、`evidence/d1/exp05-without-owner-lifecycle.log`）。 |
| R-03 | **已退休** | Headless Chromium（Playwright）对 `ResizeObserver`（`borderBoxSize`/`contentBoxSize`）、`IntersectionObserver`、`focusin`/`focusout`、`matches(':hover')`、`rAF`、`AbortController` 的真实行为 | D-03, D-06 | 立项期 `EXP-03` 已在本地 Playwright Headless Chromium 实测全部 API 正常触发并产出预期值（`209 ms`），已退休（证据：`evidence/d0/exp03-chromium-api-probe.log`）。 |
| R-04 | **已退休** | `RxDOMRect` `Events` 策略延迟微任务补挂与同步卸载/跨元素直切 `ref` 交错时是否会产生悬空监听器或计数错乱 | D-02, D-03, D-05 | `M-01`（`cycle 1` 干净克隆验收）已退休：`schedule_microtask` 配合取消令牌与同步归零计数已通过 Node 单测（`dom_state_wbtest.mbt`）及 Headless Chromium `T06`（3 类竞态：微任务前 `destroy`、微任务前 `A->B` 直切、永不挂载 ref）与 `T14`（延迟 `ReactiveRef` 补挂与微任务前销毁竞态），`active_pending_microtasks` 与 `active_listeners` 同步与异步均严格归零且零脏写（证据：`evidence/cycle-1/c1-acceptance-verify.txt`）。 |
| R-05 | **已退休** | 并行 worktree 合并 `origin/main`（可能包含 Q-03/Q-05 已合入改动）后是否出现合并冲突或全仓门禁退化 | D-01, D-07 | `M-03`（`cycle 3` `origin/main` 干净克隆终验）已退休：`facet-dom-state` 无 rebase 零冲突合并 `origin/main`（`660cc6f`），PR #1（`https://github.com/fluxionlab/facet/pull/1`，`29` 文件越界 `0`）已合入 `origin/main`（`293b386`），并在 `origin/main` 干净克隆 `/tmp/facet-dom-state-verify-3` 独立复跑全部 8 道门禁及 Release Headless Chromium（`430/430`，全仓 4 套件 `2,474/2,474`、`0` 失败、`pageErrors=[]`）全绿（证据：`evidence/cycle-3/c3-acceptance-verify.txt`）。 |

## 5. 验收契约（A 类）

### 契约 C-01：通用基座、自动生命周期与零泄漏（对应核心目标 1，`R-01`、`R-02`、`R-07`）
- **人口的权威来源**：`src/dom_state/` 全部公开状态类型（6 类）及全部绑定/卸载路径（`OwnerScope` 自动卸载、手动 `destroy()`、`FunctionHost` `true -> false -> true -> root.destroy()` 往返、跨元素直切 `ref`、同元素重复绑定、微任务竞态）。
- **信任基**：MoonBit 1.0 编译器、Node v26、Playwright Headless Chromium、`@delta.Runtime::diagnostics()`、`@core.get_retained_diagnostics(rt)`、`scripts/ci.sh`。
- **未知即失败**：任一计数非 `0`、任一异常/未断言场景或跳过均判失败。
- **残余容忍**：`0`（监听器/Observer/rAF/定时器/微任务/信号订阅/`facet`/`@delta` 存活残留均为 `0`，旧元素脏写为 `0`）。
- **资格化方式**：
  - 既有门禁（`moon check --deny-warn`、`moon test`、`scripts/ci.sh`）依托信任基；
  - 对新引入判定器 `DomStateDiagnostics` 与双层泄漏检查在 `M-01` 首建即执行正向与负向对照：正向路径下完整挂载→卸载后断言 `DomStateDiagnostics::is_clean() == true` 且 `@core.get_retained_diagnostics(rt).is_clean() == true`；负向路径下在隔离测试内故意保持一个未销毁状态/未解绑监听/未清理 Observer，断言 `DomStateDiagnostics::is_clean() == false` 且对应分项计数 `> 0`，随后显式 `destroy()` 恢复归零（证明判定器能拒绝要拒绝的泄漏失败）。
- **命令清单与预期**：
  1. `moon fmt --check ./src ./src/dom_state ./src/dom_state_browser_test` → 退出码 `0`；
  2. `moon info --target js ./src ./src/dom_state ./src/dom_state_browser_test && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'` → 退出码 `0`；
  3. `moon check --deny-warn --target js ./src/dom_state ./src/dom_state_browser_test` → 退出码 `0`，零警告；
  4. `moon test --target js ./src/dom_state` → 退出码 `0`，全部单测（含 `DomStateDiagnostics` 正/负向资格化测试）通过；
  5. `node scripts/browser-test.mjs` → `dom_state_browser_test` 套件自动发现、全部断言通过、`failed=0`，每项场景（含 `FunctionHost` `true -> false -> true -> destroy` 往返与跨元素直切 `ref`）卸载后双层诊断严格归零。
- **立项真实切片运行**（`evidence/d1/exp06-contract-slices-and-qualification.log` `c01_pkg_slice`）：
  - 实际处理的成员数：`5`（既有 5 个包：`./src`、`./src/dom`、`./src/core`、`./src/ssr`、`./src/hydration`）；
  - 三路计数：`通过 = 5`，`失败 = 0`，`未知 = 0`；
  - 实测单位成本（5 样本中位数）：`287 ms / 包`（`check --deny-warn + test`）。

### 契约 C-02：6 类几何与交互状态行为契约（对应核心目标 2，`R-03`..`R-07`）
- **人口的权威来源**：Q-04 规定的 6 类状态（`RxDOMRect`、`RxDOMSize`、`RxDOMScroll`、`RxDOMFocus`、`RxDOMHover`、`RxDOMIntersection`）及其全部触发策略（`Manual`、`AnimationFrame`、`Interval`、`Events`、`Signal`/`SignalFn`、`window` 目标、多观察者共享 `ResizeObserver`、滚动容器/视口 `IntersectionObserver`）。
- **信任基**：Playwright Headless Chromium 真实布局引擎、事件派发与 `scripts/browser-test.mjs`。
- **未知即失败**：任一状态类或触发策略缺失真实浏览器端到端断言、断言失败或触发 `pageerror`/超时均判失败。
- **残余容忍**：`0`（断言失败 `0`，泄漏 `0`）。
- **资格化方式**：
  - 对 `--release` Chromium 独立执行命令在立项期执行正向（加载 `browser_smoke` `--release` bundle，5/5 退出码 `0`）与负向（注入 `failed: 1` 的 `__FACET_BROWSER_SUMMARY__`，判定器拒绝并判失败）对照（`evidence/d1/exp06-contract-slices-and-qualification.log` `c02_release_runner_slice.negative_probe_rejected = true`）；
  - 在 `dom_state_browser_test` 中对每个状态类的更新路径同时验证“变更前初值 → 真实浏览器动作触发 → 变更后新值 → 解绑/切 `ref` 后旧元素再触发动作零脏写”。
- **命令清单与预期**：
  1. `node scripts/browser-test.mjs` → `dom_state_browser_test`（debug 构建）覆盖全部 6 类状态与策略、`passed > 0`、`failed = 0`；
  2. `moon test --target js --release ./src/dom_state` → 退出码 `0`；
  3. `moon build --target js --release ./src/dom_state_browser_test` + 零改脚本 Release Headless Chromium 执行命令（验证 `--release` 编译产物在真实浏览器中 100% 通过）：
     ```bash
     node --input-type=module -e "import { pathToFileURL } from 'node:url'; import path from 'node:path'; const { chromium } = await import(pathToFileURL(path.resolve('.deps/playwright/index.mjs')).href); const b = await chromium.launch({ headless: true }); try { const p = await b.newPage({ viewport: { width: 1024, height: 768 } }); const errs = []; p.on('pageerror', (e) => errs.push(String(e?.stack || e))); await p.setContent('<!doctype html><html><head><meta charset=\"utf-8\"></head><body><div id=\"app\"></div><div id=\"portal-root\"></div></body></html>'); await p.addScriptTag({ path: path.resolve('_build/js/release/build/fluxionlab/facet/dom_state_browser_test/dom_state_browser_test.js') }); await p.waitForFunction(() => Boolean(window.__FACET_BROWSER_SUMMARY__), null, { timeout: 15000 }); const s = await p.evaluate(() => window.__FACET_BROWSER_SUMMARY__); console.log(JSON.stringify({ release_summary: s, pageErrors: errs })); if (!s || !(s.passed > 0) || s.failed !== 0 || errs.length > 0) process.exit(1); } finally { await b.close(); }"
     ```
     → 退出码 `0`，`release_summary.passed > 0`、`release_summary.failed === 0`、`pageErrors.length === 0`。
- **立项真实切片运行**（`evidence/d1/exp06-contract-slices-and-qualification.log` `c02_api_slice` 与 `c02_release_runner_slice`）：
  - Web API 切片：实际处理成员数 `6`（`ResizeObserver`、`RectAndRAF`、`Scroll`、`FocusInOut`、`HoverAndMouse`、`IntersectionObserver`），三路计数 `通过 = 6, 失败 = 0, 未知 = 0`，中位单位成本 `15 ms / 成员`；
  - Release Chromium 运行器切片：实际处理样本数 `5`（`browser_smoke` `--release` bundle），三路计数 `通过 = 5, 失败 = 0, 未知 = 0`，中位单位成本 `37 ms / 次`，负向注入失败被准确拒绝（`negative_probe_rejected = true`）。

### 契约 C-03：并行强隔离、全量 CI 门禁与合入 `main`（对应核心目标 3，`R-08`、`R-09`）
- **人口的权威来源**：本分支相对分叉基线 `ef73bd8bd91ab757f9316477c686aed642779763`（PR 合并阶段为 `gh pr view --json files` / 相对 `origin/main` 的本 PR 改动集）的全部变更路径、本任务归属子包的格式化与 `.mbti` 接口文件全集，以及 `origin/main` 干净克隆的全量 `bash scripts/ci.sh`。
- **信任基**：Git、`gh` CLI、`scripts/ci.sh` 全 6 道门禁、`moon fmt --check`、`moon info`。
- **未知即失败**：出现任何不在 `{src/dom_state/**, src/dom_state_browser_test/**, docs/facet-dom-state/**}` 内的文件改动即判失败；`scripts/ci.sh` 或子包 `moon fmt --check`/`moon info` 任一失败或 `.mbti` 漂移即判失败。
- **残余容忍**：`0`（越界文件 `0`，格式化偏差 `0`，`.mbti` 漂移 `0`，编译警告 `0`，失败断言 `0`）。
- **资格化方式**：
  - 对路径隔离判定器在立项期完成正向与负向对照（`evidence/d1/exp06-contract-slices-and-qualification.log` `c03_fmt_info_slice`）：正向对实际 diff 集合返回 `ok: true, violations: []`；负向向路径集合注入越界路径 `src/core/ref.mbt` 时准确拒绝并返回 `ok: false, violations: ["src/core/ref.mbt"]`；
  - 显式在 `./src/dom_state` 与 `./src/dom_state_browser_test` 上执行 `moon fmt --check` 与 `moon info --target js && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`，补齐 `scripts/ci.sh` 仅检查根包 `./src` 的覆盖范围。
- **命令清单与预期**：
  1. 强隔离路径门禁：
     ```bash
     node -e "const fs = require('node:child_process'); const out = fs.execFileSync('git', ['diff', '--name-only', 'ef73bd8bd91ab757f9316477c686aed642779763..HEAD'], { encoding: 'utf8' }).split('\n').filter(Boolean); const bad = out.filter((p) => !/^(src\/dom_state\/|src\/dom_state_browser_test\/|docs\/facet-dom-state\/)/.test(p)); if (bad.length) { console.error('OUT_OF_SCOPE:', bad); process.exit(1); } console.log('ISOLATION_OK:', out.length);"
     ```
     （`M-03` 合并 `origin/main` 后改以 `gh pr view --json files` 与相对 `merge-base` 的本分支独占提交路径核验）→ 退出码 `0`；
  2. `moon fmt --check ./src ./src/dom_state ./src/dom_state_browser_test` → 退出码 `0`；
  3. `moon info --target js ./src ./src/dom_state ./src/dom_state_browser_test && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'` → 退出码 `0`；
  4. `bash scripts/ci.sh` → 全 6 道门禁退出码 `0`；
  5. `moon test --target js --release ./src ./src/dom_state` → 退出码 `0`；
  6. 在 `origin/main` 干净克隆上确认 `git merge-base --is-ancestor <pr-head> origin/main`、`bash scripts/ci.sh`、子包 `moon fmt --check`/`moon info`/`moon test --release` 与 Release Chromium 命令均退出码 `0`。
- **立项真实切片运行**（`evidence/d1/exp06-contract-slices-and-qualification.log` `c03_fmt_info_slice`）：
  - 实际处理成员数：`5`（既有 5 个包执行 `moon fmt --check` + `moon info --target js`）；
  - 三路计数：`通过 = 5, 失败 = 0, 未知 = 0`；
  - 实测单位成本（5 样本中位数）：`232 ms / 包`；全量 `bash scripts/ci.sh` 耗时 `903 ms`；隔离判定器正向通过、负向拒绝 `src/core/ref.mbt`。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 可观察结果与覆盖要求 | 退休风险 | 进度量与初值 | 预计圈数与依据 |
|---|---|---|---|---|---|---|
| **M-01** | `已完成` | 无 | **竖切主干**：建立 `src/dom_state/`（`DomStateBase[T]` 含 `rt.without_owner(...)` 隔离所有权、JS 健壮解包、`DomStateDiagnostics` 含正/负向资格化测试、`RxDOMRect` 全 5 种策略 + `window`、`RxDOMSize` 惰性共享 `ResizeObserver` 多实例 + `window`）、`src/dom_state/` Node 单测与 `src/dom_state_browser_test/` 真实 Chromium 异步框架，端到端跑通 `RxDOMRect` / `RxDOMSize`、`FunctionHost` `true -> false -> true -> root.destroy()` 往返、直接切 `ref` 零旧残留、微任务竞态及双层诊断归零（覆盖 `R-01`、`R-02`、`R-03`、`R-04`、`R-07`、部分 `R-08`/`R-09`）。 | `R-04` | `m01-checks-open(down): 5`（1.基座/`without_owner`/诊断正负向资格化 Node 单测；2.`RxDOMRect` 5 策略+window 浏览器验收；3.`RxDOMSize` 多实例+window 浏览器验收；4.`FunctionHost` 往返+跨元素直切 `ref`+微任务竞态零泄漏；5.全量门禁+子包 fmt/info+路径隔离） | 2 圈（1 步首做 + 预留 1 圈对抗收敛） |
| **M-02** | `已完成` | M-01 | **完整 6 类闭环与 Release 校验**：在 `src/dom_state/` 补齐 `RxDOMScroll`、`RxDOMFocus`、`RxDOMHover`、`RxDOMIntersection`（含 `root`/`root_margin`/`thresholds` 与 `refresh()`/`without_owner` 信号触发）；扩充 `src/dom_state/` 单测与 `src/dom_state_browser_test/` 覆盖全部 6 类状态、真实滚动/焦点/悬停/相交翻转、全 6 类直切 `ref` 零旧残留、`FunctionHost`/`RxListHost` 与 SSR+`hydrate_root` 联合挂载卸载双层诊断归零，并用 `C-02` Release Chromium 命令验证 `--target js --release` 产物全绿（覆盖 `R-05`、`R-06`、`R-07`、`R-08`、`R-09`）。 | 无 | `m02-checks-open(down): 5`（1.`RxDOMScroll`/`Focus`/`Hover` 浏览器验收；2.`RxDOMIntersection` 进出视口与滚动容器验收；3.全 6 类跨元素直切 `ref` 与 `FunctionHost`/SSR+Hydrate 零泄漏；4.`--release` 单测与 Release Chromium 命令全绿；5.`ci.sh`+子包 fmt/info+路径隔离） | 2 圈（1 步首做 + 预留 1 圈对抗收敛） |
| **M-03** | `已完成` | M-02 | **隔离审计与合入 `main`**：执行强隔离路径审计，合并最新 `origin/main`（`git merge origin/main`），全量通过 `bash scripts/ci.sh`、子包 fmt/info、`--release` 单测与 Release Chromium 命令，经 `gh pr create --fill` 与 `gh pr merge --merge` 合入 `main`，验收者在 `origin/main` 干净克隆上完成终验（覆盖 `R-09` 与核心目标 3）。 | `R-05` | `m03-checks-open(down): 3`（1.强隔离审计+合并 `origin/main` 后全量门禁与 Release Chromium 全绿；2.PR 创建并合入 `origin/main`；3.`origin/main` 干净克隆终验全绿） | 1 圈（合入与干净克隆终验） |

- **初始步划分**：
  - `M-01.1`：实现 `src/dom_state/` 基座（`rt.without_owner` 隔离所有权）+ `DomStateDiagnostics`（含正/负向资格化测试）+ `RxDOMRect` + `RxDOMSize` + Node 单测 + `src/dom_state_browser_test/` 异步框架与 M-01 全场景浏览器测试（含 `FunctionHost` `true -> false -> true -> destroy` 往返与微任务竞态），运行 `moon info --target js ./src ./src/dom_state ./src/dom_state_browser_test && moon fmt ./src ./src/dom_state ./src/dom_state_browser_test`、`moon test --target js ./src/dom_state` 与 `bash scripts/ci.sh`，提交推送检查点到 `origin facet-dom-state` 并将 `M-01` 标为 `待审`。
  - `M-02.1`：实现 `RxDOMScroll`、`RxDOMFocus`、`RxDOMHover`、`RxDOMIntersection`，补齐单测与全 6 类真实 Chromium 场景（含全员直切 `ref`、SSR+Hydrate），运行全量门禁（含子包 `moon fmt --check`、`moon info` 零漂移、`--release` 单测与 `C-02` Release Chromium 命令），提交推送检查点并将 `M-02` 标为 `待审`。
  - `M-03.1`：合并最新 `origin/main`，核验强隔离边界、全量门禁与 Release Chromium 全绿，通过 `gh pr create --fill` 与 `gh pr merge --merge` 合入 `main`，将 `M-03` 标为 `待审`。
- **各里程碑验收命令**：
  - `M-01`：`moon fmt --check ./src ./src/dom_state ./src/dom_state_browser_test`、`moon info --target js ./src ./src/dom_state ./src/dom_state_browser_test && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`、`moon check --deny-warn --target js ./src/dom_state ./src/dom_state_browser_test`、`moon test --target js ./src/dom_state`、`moon test --target js --release ./src/dom_state`、`bash scripts/ci.sh` 与 `C-03` 强隔离路径门禁。
  - `M-02`：`M-01` 全部命令 + `moon build --target js --release ./src/dom_state_browser_test` + `C-02` Release Headless Chromium 执行命令。
  - `M-03`：`M-02` 全部命令 + `gh pr view` 确认 `MERGED`（且 `gh pr view --json files` 100% 在归属路径内）+ 在 `origin/main` 干净克隆上复跑 `M-02` 全部命令。

## 7. 估算与硬预算

- **单位成本参照（本分支实测切片 + 同仓库 `docs/facet-ssr-hydration/retro.md` 终止总结）**：
  - 本分支立项期 5+ 样本中位实测（`evidence/d1/exp06-contract-slices-and-qualification.log`）：
    - `C-01` 单包 `check --deny-warn + test` 中位：`287 ms / 包`（5 样本）；
    - `C-02` 单 Web API 成员 Chromium 探针中位：`15 ms / 成员`（6 样本）；Release Chromium 运行器中位：`37 ms / 次`（5 样本）；
    - `C-03` 单包 `fmt --check + info` 中位：`232 ms / 包`（5 样本）；全量 `bash scripts/ci.sh`：`903 ms`（热）/ `~6 s`（冷）。
  - 角色墙钟参照（同仓库 `Q-02` 终态实测值）：主 agent `~2.7 min/轮`、独立评审 `~4.5 min/轮`（复评频率 `~9%`）、工作者首做步 `~15.8 min/步` / 修复续做 `~6.2 min/轮`、验收者 `~6.4 min/圈`。
- **总圈数估算**：`C = 5`（`M-01` 2 圈 + `M-02` 2 圈 + `M-03` 1 圈，含 2 圈对抗修复缓冲；下一次核对点：`M-01` 首圈验收后；假设：单步工作者耗时控制在 15–20 min 内，门禁耗时 < 15 s/次）。
- **硬预算**：
  - 付费验证上限：`0 美元`（来源：Task「价值判断」；当前已用量：`0 美元`）。
  - 圈数与时间无人工硬上限（受用户硬预算与停止条款约束）。
