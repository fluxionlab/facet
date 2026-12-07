```text
status: 立项中
design-round: 1/3
cycle: 0/5
current-milestone: M-01
milestones: 0/3
risks: 3/5
progress: m01-checks-open(down): 5
reentries: 0
next-step: 待评审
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
  - **跨元素直切与同元素幂等状态机**：`set_target(next)` 中若已 `destroyed` 则忽略；若 `next` 与当前 `active_target` 相等（`Element(a)` 与 `Element(b)` 满足 `a.same_element(b)`，或同为 `Window`/`NoTarget`）则幂等返回；否则若旧目标非 `NoTarget`，**先完整调用旧 `unlisten` 并清空清理句柄**，再按新目标执行 `listen`（若为 `NoTarget` 则置 `value` 为 `None`）；
  - **`@delta.OwnerScope` 自动清理与所有权**：支持可选外部传入 `value? : @delta.Atom[T?]`（`owns_value = false`，`destroy()` 仅置 `None` 不 dispose）或默认内部新建 `@delta.Atom::new(rt, None)`（`owns_value = true`，`destroy()` 先置 `None` 再 `dispose()`）；构造时若 `rt.current_scope()` 非 `None`，立即调用 `rt.on_cleanup(fn() { self.destroy() })`；`destroy()` 幂等，保证无论由 `OwnerScope` 自动卸载还是无 scope 下手动调用，均释放全部监听器/Observer/定时器/rAF/信号订阅与内部 `@delta` 节点。
- **理由**：所有 6 类状态共用唯一切换与清理状态机，根除“某子类忘记先解绑旧元素”或“重复传入同一元素覆盖 abort 句柄”（原版 `axii` 第 31 行同类隐患）的结构性缺陷。
- **证据位置**：`docs/facet-dom-state/evidence/d0/exp02-scope-lifecycle.log`（实证 `@delta` `dispose_scope` 步骤 4 先执行 `on_cleanup` 此时 `Atom` 仍可写 `None`，步骤 5 再销毁 owned signals；`ComponentHost::destroy` 顺序为 cleanups → `detach_own_refs` → `comp_scope.dispose()`）。
- **被否替代方案**：在 6 个类里各自复制 `ref` / `abort` / `destroy` 逻辑（违反“单一事实源”，极易多副本漂移）。
- **返工后果**：若基座抽象遗漏目标类型或所有权语义，会引发 6 类状态联动修改；因此在 `M-01` 首步竖切即通过 `RxDOMRect` + `RxDOMSize` 共同验证基座接口。

### D-03：6 类状态强类型具名 API 与触发策略设计
- **结论**：按 Task 降级分支将原版 TS 联合类型具名化，全部值类型实现 `#derive(Eq, Debug)` 以借助 `@delta.Atom::new` 自动值等短路：
  1. `RxDOMRect`：`RectObject { top, left, right, bottom, width, height, x, y : Double }`；`RectEventTarget`（`PlainRef(@core.Ref[@dom.DomElement]) | ReactiveRef(@core.RxRef[@dom.DomElement]) | Element(@dom.DomElement) | Window`）；`RectEventTrigger { target : RectEventTarget, event : String }`；`RectTrigger`（`Manual | AnimationFrame | Interval(Int32) | Events(Array[RectEventTrigger]) | Signal(@delta.Atom[Bool]) | SignalFn(() -> Bool)`）；支持 `refresh()` 强制重算与 `attach_window()`；`Events` 策略若同步挂载瞬间目标 ref 为 `None`，登记代际取消令牌并经 `queueMicrotask` 补挂，若微任务触发前已 `unlisten`/`destroy` 则跳过且归零待挂接计数；
  2. `RxDOMSize`：`SizeObject { width, height, border_box_width, border_box_height, content_box_width, content_box_height : Double }`；惰性初始化全局共享 `ResizeObserver` + `WeakMap<Element, Set<Entry>>`，同一元素支持多实例并发观察、各自独立解绑、最后一个移除时 `unobserve` 并清理映射；挂载瞬间同步基于 `getBoundingClientRect` 与 `getComputedStyle`（扣除 border + padding，下限 `0.0`）写入完整初值；支持 `attach_window()` 与 `refresh()`；
  3. `RxDOMScroll`：`ScrollPosition { scroll_top, scroll_left, scroll_width, scroll_height : Double }`；挂载初测 + `scroll` 监听 + `refresh()`；
  4. `RxDOMFocus`：`Atom[Bool?]`；挂载初测 `document.activeElement === el || el.contains(document.activeElement)`，监听 `focusin`/`focusout`（支持后代元素聚焦冒泡），支持 `refresh()`；
  5. `RxDOMHover`：`Atom[Bool?]`；挂载初测 `el.matches(':hover')`，监听 `mouseenter`/`mouseleave`，支持 `refresh()`；
  6. `RxDOMIntersection`：`IntersectionOptions { root : @dom.DomElement?, root_margin : String, thresholds : Array[Double] }` 与 `IntersectionState { is_intersecting : Bool, intersection_ratio : Double, bounding_client_rect : RectObject, intersection_rect : RectObject, root_bounds : RectObject? }`；基于惰性 `IntersectionObserver`，支持 `refresh()`（主动 `takeRecords` 或基于最新布局/重新观察同步）以及可选辅助刷新触发（`Events`/`Signal`）；解绑/销毁时 `unobserve` + `disconnect`。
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
| R-02 | **已退休** | `@delta.OwnerScope::dispose` 与 `ComponentHost::destroy` 顺序是否兼容清理期写回 `value.set(None)` 且双层诊断归零 | D-02 | 立项期 `EXP-02` 已核实 `delta/src/core/runtime.mbt`（步骤 4 `on_cleanup` 先于步骤 5 owned atoms 释放）与 `src/core/host.mbt`（cleanups → `detach_own_refs` → `comp_scope.dispose`），已退休（证据：`evidence/d0/exp02-scope-lifecycle.log`）。 |
| R-03 | **已退休** | Headless Chromium（Playwright）对 `ResizeObserver`（`borderBoxSize`/`contentBoxSize`）、`IntersectionObserver`、`focusin`/`focusout`、`matches(':hover')`、`rAF`、`AbortController` 的真实行为 | D-03, D-06 | 立项期 `EXP-03` 已在本地 Playwright Headless Chromium 实测全部 API 正常触发并产出预期值（`209 ms`），已退休（证据：`evidence/d0/exp03-chromium-api-probe.log`）。 |
| R-04 | **开放** | `RxDOMRect` `Events` 策略延迟微任务补挂与同步卸载/跨元素直切 `ref` 交错时是否会产生悬空监听器或计数错乱 | D-02, D-03, D-05 | 在 `M-01` 消除：为每次 `listen` 分配独立取消令牌，微任务执行前校验未取消；若在 `M-01` 真实 Chromium 竞态测试中发现失败，直接修复代际令牌/计数逻辑后重验。 |
| R-05 | **开放** | 并行 worktree 合并 `origin/main`（可能包含 Q-03/Q-05 已合入改动）后是否出现合并冲突或全仓门禁退化 | D-01, D-07 | 在 `M-03` 消除：执行 `git diff --name-only` 强隔离审计确认零越界，合并 `origin/main` 跑通 `bash scripts/ci.sh` 与 release 测试，PR 合入 `main` 后在 `origin/main` 干净克隆复验；若出现共享清单冲突按仓库规则取并集。 |

## 5. 验收契约（A 类）

### 契约 C-01：通用基座、自动生命周期与零泄漏（对应核心目标 1，`R-01`、`R-02`、`R-07`）
- **人口的权威来源**：`src/dom_state/` 全部公开状态类型（6 类）及全部绑定/卸载路径（`OwnerScope` 自动卸载、手动 `destroy()`、`FunctionHost` 条件卸载、跨元素直切 `ref`、同元素重复绑定、微任务竞态）。
- **信任基**：MoonBit 1.0 编译器、Node v26、Playwright Headless Chromium、`@delta.Runtime::diagnostics()`、`@core.get_retained_diagnostics(rt)`、`scripts/ci.sh`。
- **未知即失败**：任一计数非 `0`、任一异常/未断言场景或跳过均判失败。
- **残余容忍**：`0`（监听器/Observer/rAF/定时器/信号订阅/`facet`/`@delta` 存活残留均为 `0`，旧元素脏写为 `0`）。
- **命令清单与预期**：
  1. `moon check --deny-warn --target js ./src/dom_state ./src/dom_state_browser_test` → 退出码 `0`，零警告；
  2. `moon test --target js ./src/dom_state` → 退出码 `0`，全部单测通过；
  3. `node scripts/browser-test.mjs` → `dom_state_browser_test` 套件自动发现、全部断言通过、`failed=0`，每项场景与卸载后 `DomStateDiagnostics::is_clean() == true` 且 `@core.get_retained_diagnostics(rt).is_clean() == true`。
- **立项真实切片运行**：`evidence/d0/exp04-baseline-contracts.log`：基线 `bash scripts/ci.sh` 通过（3 套件 `2,044/2,044`，耗时 `1,073 ms`），`src/dom_state` 待 `M-01` 建立（初始待完成项 `5`）。

### 契约 C-02：6 类几何与交互状态行为契约（对应核心目标 2，`R-03`..`R-07`）
- **人口的权威来源**：Q-04 规定的 6 类状态（`RxDOMRect`、`RxDOMSize`、`RxDOMScroll`、`RxDOMFocus`、`RxDOMHover`、`RxDOMIntersection`）及其全部触发策略（`Manual`、`AnimationFrame`、`Interval`、`Events`、`Signal`、`window` 目标、多观察者共享 `ResizeObserver`、滚动容器/视口 `IntersectionObserver`）。
- **信任基**：Playwright Headless Chromium 真实布局引擎、事件派发与 `scripts/browser-test.mjs`。
- **未知即失败**：任一状态类或触发策略缺失真实浏览器端到端断言、断言失败或触发 `pageerror`/超时均判失败。
- **残余容忍**：`0`（断言失败 `0`，泄漏 `0`）。
- **命令清单与预期**：
  1. `node scripts/browser-test.mjs` → `dom_state_browser_test` 覆盖全部 6 类状态与策略、`passed > 0`、`failed = 0`；
  2. `moon build --target js --release ./src/dom_state_browser_test` 与 `moon test --target js --release ./src/dom_state` → 退出码 `0`，且在 release 构建下同样通过真实 Chromium 套件。
- **立项真实切片运行**：`evidence/d0/exp03-chromium-api-probe.log`：Playwright Headless Chromium 原生 6 类底层 API 探针全部通过（`209 ms`）；`moon test --target js --release ./src` 通过（`327 ms`）。

### 契约 C-03：并行强隔离、全量 CI 门禁与合入 `main`（对应核心目标 3，`R-08`、`R-09`）
- **人口的权威来源**：本分支相对分叉基线 `ef73bd8bd91ab757f9316477c686aed642779763`（合并 `origin/main` 后为相对 `origin/main` 的本 PR 改动集）的 `git diff --name-only` 全部变更路径，以及 `origin/main` 干净克隆的全量 `bash scripts/ci.sh`。
- **信任基**：Git、`gh` CLI、`scripts/ci.sh` 全 6 道门禁。
- **未知即失败**：出现任何不在 `{src/dom_state/**, src/dom_state_browser_test/**, docs/facet-dom-state/**}` 内的文件改动即判失败；`scripts/ci.sh` 任一门禁失败或 `.mbti` 漂移即判失败。
- **残余容忍**：`0`（越界文件 `0`，编译警告 `0`，失败断言 `0`）。
- **命令清单与预期**：
  1. `git diff --name-only <fork-base>..HEAD`（PR 阶段校验 `gh pr view --json files`）→ 100% 落在 `src/dom_state/`、`src/dom_state_browser_test/`、`docs/facet-dom-state/`；
  2. `bash scripts/ci.sh` → 全 6 道门禁退出码 `0`；
  3. `moon test --target js --release ./src ./src/dom_state` → 退出码 `0`；
  4. 在 `origin/main` 干净克隆上确认 `git merge-base --is-ancestor <pr-head> origin/main` 且 `bash scripts/ci.sh` 退出码 `0`。
- **立项真实切片运行**：`evidence/d0/exp04-baseline-contracts.log`：基线 `bash scripts/ci.sh` 全绿（`1,073 ms`）、`moon test --target js --release ./src` 全绿（`327 ms`）、`gh auth status` 正常。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 可观察结果与覆盖要求 | 退休风险 | 进度量与初值 | 预计圈数与依据 |
|---|---|---|---|---|---|---|
| **M-01** | `开放` | 无 | **竖切主干**：建立 `src/dom_state/`（`DomStateBase[T]`、JS 健壮解包、`DomStateDiagnostics`、`RxDOMRect` 全 5 种策略 + `window`、`RxDOMSize` 惰性共享 `ResizeObserver` 多实例 + `window`）、`src/dom_state/` Node 单测与 `src/dom_state_browser_test/` 真实 Chromium 异步框架，端到端跑通 `RxDOMRect` / `RxDOMSize`、直接切 `ref` 零旧残留、微任务竞态及双层诊断归零（覆盖 `R-01`、`R-02`、`R-03`、`R-04`、`R-07`、部分 `R-08`/`R-09`）。 | `R-04` | `m01-checks-open(down): 5`（1.基座与 Node 单测；2.`RxDOMRect` 5 策略+window 浏览器验收；3.`RxDOMSize` 多实例+window 浏览器验收；4.跨元素直切 `ref`+微任务竞态零泄漏；5.`ci.sh`+路径隔离） | 2 圈（1 步首做 + 预留 1 圈对抗收敛） |
| **M-02** | `开放` | M-01 | **完整 6 类闭环与 Release 校验**：在 `src/dom_state/` 补齐 `RxDOMScroll`、`RxDOMFocus`、`RxDOMHover`、`RxDOMIntersection`（含 `root`/`root_margin`/`thresholds` 与 `refresh()`/信号触发）；扩充 `src/dom_state/` 单测与 `src/dom_state_browser_test/` 覆盖全部 6 类状态、真实滚动/焦点/悬停/相交翻转、全 6 类直切 `ref` 零旧残留、`FunctionHost`/`RxListHost` 与 SSR+`hydrate_root` 联合挂载卸载双层诊断归零，并验证 `--target js --release` 构建运行（覆盖 `R-05`、`R-06`、`R-07`、`R-08`、`R-09`）。 | 无 | `m02-checks-open(down): 5`（1.`RxDOMScroll`/`Focus`/`Hover` 浏览器验收；2.`RxDOMIntersection` 进出视口与滚动容器验收；3.全 6 类跨元素直切 `ref` 与 `FunctionHost`/SSR+Hydrate 零泄漏；4.`--release` 构建与 Chromium 复验；5.`ci.sh`+路径隔离） | 2 圈（1 步首做 + 预留 1 圈对抗收敛） |
| **M-03** | `开放` | M-02 | **隔离审计与合入 `main`**：执行强隔离路径审计，合并最新 `origin/main`（`git merge origin/main`），全量通过 `bash scripts/ci.sh` 与 release 验证，经 `gh pr create --fill` 与 `gh pr merge --merge` 合入 `main`，验收者在 `origin/main` 干净克隆上完成终验（覆盖 `R-09` 与核心目标 3）。 | `R-05` | `m03-checks-open(down): 3`（1.强隔离审计+合并 `origin/main` 后 `ci.sh` 全绿；2.PR 创建并合入 `origin/main`；3.`origin/main` 干净克隆终验全绿） | 1 圈（合入与干净克隆终验） |

- **初始步划分**：
  - `M-01.1`：实现 `src/dom_state/` 基座 + `DomStateDiagnostics` + `RxDOMRect` + `RxDOMSize` + Node 单测 + `src/dom_state_browser_test/` 异步框架与 M-01 全场景浏览器测试，跑通 `moon info ./src && moon fmt ./src`、`moon test --target js ./src/dom_state` 与 `bash scripts/ci.sh`，提交推送检查点到 `origin facet-dom-state` 并将 `M-01` 标为 `待审`。
  - `M-02.1`：实现 `RxDOMScroll`、`RxDOMFocus`、`RxDOMHover`、`RxDOMIntersection`，补齐单测与全 6 类真实 Chromium 场景（含全员直切 `ref`、SSR+Hydrate、release 构建运行），跑通全量门禁，提交推送检查点并将 `M-02` 标为 `待审`。
  - `M-03.1`：合并最新 `origin/main`，核验强隔离边界与全量门禁，通过 `gh pr create --fill` 与 `gh pr merge --merge` 合入 `main`，将 `M-03` 标为 `待审`。
- **各里程碑验收命令**：
  - `M-01` / `M-02`：`bash scripts/ci.sh`、`moon test --target js ./src/dom_state`、`moon check --deny-warn --target js ./src/dom_state ./src/dom_state_browser_test`、`moon test --target js --release ./src/dom_state`、`moon build --target js --release ./src/dom_state_browser_test` 及 `git diff --name-only ef73bd8bd91ab757f9316477c686aed642779763..HEAD` 隔离检查（并在 `M-02` 追加用 release 产物运行一次 Chromium 校验）。
  - `M-03`：上述全部命令 + `gh pr view` 确认 `MERGED` + 在 `origin/main` 干净克隆上执行 `bash scripts/ci.sh` 与 `moon test --target js --release ./src/dom_state`。

## 7. 估算与硬预算

- **单位成本参照（取自同仓库 `docs/facet-ssr-hydration/retro.md` 终止总结实测值）**：
  - 主 agent 立项/再设计：`~2.7 min/轮`；
  - 独立评审：`~4.5 min/轮`（复评频率约 `9%`）；
  - 工作者：首做步 `~15.8 min/步`，修复续做 `~6.2 min/轮`；
  - 验收者：`~6.4 min/圈`（含干净克隆 + `bash scripts/ci.sh`）；
  - 本分支实测单次门禁耗时：`bash scripts/ci.sh` 约 `1.1–6 s`、`moon test --target js --release ./src` 约 `0.33 s`、Chromium 探针约 `0.21 s`。
- **总圈数估算**：`C = 5`（`M-01` 2 圈 + `M-02` 2 圈 + `M-03` 1 圈，含 2 圈对抗修复缓冲；下一次核对点：`M-01` 首圈验收后）。
- **硬预算**：
  - 付费验证上限：`0 美元`（来源：Task「价值判断」；当前已用量：`0 美元`）。
  - 圈数与时间无人工硬上限（受用户硬预算与停止条款约束）。
