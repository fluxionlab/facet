# 验收记录：facet-dom-state

> 本文件由独立评审于立项通过时初始化，此后每圈由验收者覆盖更新（保留四个常设段落与末尾工作者提案段）。

## 未闭合缺陷

无（立项刚通过，尚未开始实现）。

## 根因与范围

无（尚无实现缺陷卡片）。

## 下一步要达成的结果

- **归属里程碑与步**：`M-01` / `M-01.1`（竖切主干，并退休风险 `R-04`）。
- **需成立的不变量与输入范围**：
  1. **包边界与非浏览器安全**：全部新增与修改仅限于 `src/dom_state/`、`src/dom_state_browser_test/`（`pkgtype(kind: "executable")`）及 `docs/facet-dom-state/`；模块加载期不立即访问 `window`/`document`/`ResizeObserver`/`IntersectionObserver`，在 Node 环境下导入并运行单测不崩溃。
  2. **通用基座、隔离所有权与跨元素直切零泄漏**：
     - 在活跃 `OwnerScope`（组件、`FunctionHost` 分支、`RxListHost` 行或手动 `scope.with_scope`）内构造的状态自动注册清理，销毁时先执行 `unlisten`、将状态原子置 `None`（外部传入 `Atom[T?]` 仅置 `None` 不 dispose，内部默认创建 `Atom[T?]` 先置 `None` 再 dispose）并释放全部内部 `@delta` 节点；无活跃 `OwnerScope` 时显式 `destroy()` 完成同等清理且幂等；
     - 所有内部 `@delta` 节点（默认内部 `value` atom、惰性 `rx_ref`、`on_change`）与 `listen()` 中创建的信号订阅均不挂靠调用点临时 `OwnerScope`（如 `FunctionHost::eval_scope`），在 `FunctionHost` 条件分支 `true -> false -> true -> root.destroy()` 完整往返后无提前死亡、无悬空监听、无脏写、双层诊断归零；
     - 从非空元素 A 直接切换到非空元素 B（不经 `None`）时严格先完整解绑 A 再绑定 B，切换后对 A 触发变更不得产生任何脏写；同元素重复绑定保持幂等不重复挂接监听也不覆盖清理句柄。
  3. **`DomStateDiagnostics` 诊断与正/负向资格化**：提供 `DomStateDiagnostics` 快照与 `is_clean() -> Bool`，覆盖活跃实例、事件监听器、`ResizeObserver` 目标/观察者、`IntersectionObserver`、`rAF`、`interval`、待挂接微任务与信号订阅；具备正向（完整卸载归零）与负向（故意保留未销毁/未解绑资源时 `is_clean() == false` 且对应计数 `> 0`，销毁后归零）资格化测试。
  4. **`RxDOMRect` 全能力**：支持元素与 `window` 目标，输出完整 `RectObject` 并按值等去重；元素目标覆盖全部 5 种策略（`Manual` + `refresh()`、`AnimationFrame`、`Interval(Int32)`、`Events(Array[RectEventTrigger])` 含 `PlainRef`/`ReactiveRef`/`Element`/`Window` 及微任务延迟补挂取消保护、`Signal`/`SignalFn`）；`window` 目标返回视口完整矩形并响应 `resize`；微任务补挂与同步卸载/直切 `ref` 竞态交错时无悬空监听、待挂接计数严格归零（退休 `R-04`）。
  5. **`RxDOMSize` 全能力**：基于惰性共享 `ResizeObserver`，支持同一元素并发绑定多个 `RxDOMSize` 实例且互不覆盖、单实例解绑不影响其余实例、最后一个移除时 `unobserve` 并清理映射；挂载瞬间同步写入完整 `SizeObject`（含 content box 与 border box 尺寸）；支持 `window` 目标与 `refresh()`；按值等去重。
  6. **真实 Headless Chromium 端到端套件（`src/dom_state_browser_test/`）**：接入 `scripts/browser-test.mjs` 的 `window.__FACET_BROWSER_SUMMARY__` 协议，在真实浏览器布局与事件下覆盖上述 `RxDOMRect`、`RxDOMSize`、`FunctionHost` 往返、跨元素直切 `ref`、微任务竞态及每场景卸载后双层诊断归零（`DomStateDiagnostics::is_clean() == true` 且 `@core.get_retained_diagnostics(rt).is_clean() == true`）。
- **完成条件**：
  - 上述全部 6 项在 `src/dom_state/` Node 单测与 `src/dom_state_browser_test/` 真实 Chromium 套件中全部通过（`failed = 0`）；
  - 下方 `M-01` 全部门禁命令退出码 `0`（格式、`.mbti` 零漂移、`--deny-warn`、debug/release 单测、`bash scripts/ci.sh`、路径隔离零越界）；
  - 提交检查点并推送至 `origin facet-dom-state`，在 `docs/facet-dom-state/evidence/cycle-1/` 留存验收输出，并将设计文档 `M-01` 状态标为 `待审`。
- **下一圈可二元判定的预期（供 `cycle 1` 验收者核对）**：
  1. `src/dom_state/` 与 `src/dom_state_browser_test/` 已建立并生成提交齐备的 `pkg.generated.mbti`，`moon test --target js ./src/dom_state`、`moon test --target js --release ./src/dom_state` 与 `bash scripts/ci.sh`（自动发现并执行 `dom_state_browser_test`）全部退出码 `0`、`failed = 0`。
  2. `DomStateDiagnostics` 正/负向资格化测试、`FunctionHost` `true -> false -> true -> root.destroy()` 往返用例、跨元素直切 `ref` 零脏写用例、多观察者共享 `RxDOMSize` 用例及 `Events` 延迟微任务取消竞态用例均在真实路径运行通过且双层存活诊断严格归零（`R-04` 具备退休证据）。
  3. 相对基线 `ef73bd8bd91ab757f9316477c686aed642779763` 的改动路径 100% 属于 `{src/dom_state/**, src/dom_state_browser_test/**, docs/facet-dom-state/**}`，越界文件数为 `0`。
- **预计投入**：工作者首做步 `~15–20 min`，随后 `cycle 1` 验收者 `~6–8 min`；付费验证 `0 美元`。

## 门禁

- **当前应红（尚未创建包）**：
  - `moon check --deny-warn --target js ./src/dom_state ./src/dom_state_browser_test`
  - `moon test --target js ./src/dom_state`
  - `moon test --target js --release ./src/dom_state`
- **完成 `M-01` 应绿**：
  1. `moon fmt --check ./src ./src/dom_state ./src/dom_state_browser_test`
  2. `moon info --target js ./src ./src/dom_state ./src/dom_state_browser_test && git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`
  3. `moon check --deny-warn --target js ./src/dom_state ./src/dom_state_browser_test`
  4. `moon test --target js ./src/dom_state`
  5. `moon test --target js --release ./src/dom_state`
  6. `bash scripts/ci.sh`（`dom_state_browser_test` 自动发现、`passed > 0`、`failed = 0`）
  7. 强隔离路径门禁：
     ```bash
     node -e "const fs = require('node:child_process'); const out = fs.execFileSync('git', ['diff', '--name-only', 'ef73bd8bd91ab757f9316477c686aed642779763..HEAD'], { encoding: 'utf8' }).split('\n').filter(Boolean); const bad = out.filter((p) => !/^(src\/dom_state\/|src\/dom_state_browser_test\/|docs\/facet-dom-state\/)/.test(p)); if (bad.length) { console.error('OUT_OF_SCOPE:', bad); process.exit(1); } console.log('ISOLATION_OK:', out.length);"
     ```
- **不得退化**：
  - 既有 `browser_smoke`、`core_browser_test`、`ssr_hydration_browser_test` 套件（2,044 断言）与 `src/ssr`、`src/style` 三后端检查继续全绿。

## 工作者提案

- **步编号与代码检查点**：`M-01.1`（`cycle 1`）；代码检查点提交 `f312a9f5aaaa68261854e64cf3aaf28241db8ef1`（另附本轮文档/证据提交，推送至 `origin facet-dom-state`）；已将设计文档 `M-01` 标为 `待审`。
- **本步完成了什么**：
  1. 新建 `src/dom_state/`（`fluxionlab/facet/dom_state`）：
     - `diagnostics.mbt`：`DomStateDiagnostics` 9 项存活计数快照、`is_clean() -> Bool`、`get_dom_state_diagnostics()`、`reset_dom_state_diagnostics()` 及单源增减助手；
     - `js_interop.mbt`：三层健壮 `@dom.DomElement` 解包（`unwrap_dom_element`）、非浏览器安全惰性初始化（模块加载期零访问 `window`/`document`/`ResizeObserver`/`IntersectionObserver`）、全局共享惰性 `ResizeObserver`（`WeakMap<Element, Set<{cb}>>`，独立解绑并在最后一个移除时 `unobserve`）、带幂等清理守卫的 `window`/元素监听器、`rAF` 循环、`setInterval`、同步可取消微任务（`schedule_microtask`，取消瞬间立即归零待挂接计数并屏蔽后续微任务回调，防 `R-04` 竞态）与 `rt.without_owner` 信号订阅包装器；
     - `base.mbt`：`DomTarget`、`same_dom_target` 与通用状态基座 `DomStateBase[T]`（内部 `value` atom、惰性 `rx_ref`、`on_change` 与 `listen_fn` 均隔离在 `rt.without_owner(...)` 中创建；构造期存在活跃 `OwnerScope` 时自动挂一条 `rt.on_cleanup`；外部 `value` atom 销毁时仅置 `None` 不 dispose；跨元素直切 A → B 严格先 `unlisten` 再 `listen` 且置于 `rt.batch` 消除中间 `None` 毛刺；同目标幂等；重入销毁安全）；
     - `rect.mbt`：`RectObject`、`RectEventTarget`、`RectEventTrigger`、`RectTrigger`（`Manual`、`AnimationFrame`、`Interval(Int32)`、`Events(Array[RectEventTrigger])`、`Signal(@delta.Atom[Bool])`、`SignalFn(() -> Bool)`）及 `RxDOMRect`（含 `attach_window()`、`refresh()`、延迟微任务取消保护、值等短路）；
     - `size.mbt`：`SizeObject` 与 `RxDOMSize`（挂载同步基于 `getBoundingClientRect` + `getComputedStyle` 计算完整 content box / border box 初值并下限夹零、惰性共享 `ResizeObserver` 多实例并发观察与独立卸载、`attach_window()`、`refresh()`、值等短路）；
     - `dom_state_wbtest.mbt` 与 `dom_state_test.mbt`：Node 环境下 7 组单测，覆盖非浏览器安全导入、`DomStateDiagnostics::is_clean()` 对全部 9 项分项计数的逐项正/负向资格化、同步微任务取消幂等、`without_owner` 临时 scope 隔离、`OwnerScope` 自动清理与外部 atom 保护、`Eq` 值等语义；
     - `pkg.generated.mbti`：经 `moon info --target js` 生成并零漂移提交。
  2. 新建 `src/dom_state_browser_test/`（`pkgtype(kind: "executable")`）：
     - `runner.mbt`：基于顺序异步步进、`try/catch` 异常防护、`window.__FACET_BROWSER_SUMMARY__` 协议与每场景双层归零检查（`DomStateDiagnostics::is_clean()` + `@core.get_retained_diagnostics(rt).is_clean()`）的真实 Chromium 异步框架；
     - `main.mbt`：14 组端到端真实 Headless Chromium 测试（`T01`..`T14`，共 209 条断言），完整覆盖正/负向实时诊断资格化、`RxDOMRect` 全 5 策略 + `window` + 延迟 sibling `PlainRef`/`ReactiveRef` 微任务补挂与 3 类取消竞态（`R-04`）、`RxDOMSize` content-box/border-box/零宽夹紧同步初值 + 真实 `ResizeObserver` + 多观察者共享独立卸载 + `window`、跨元素直切 `ref` 与 `Window <-> Element` 直切零旧残留零脏写、`FunctionHost` `true -> false -> true -> root.destroy()` 完整往返、分支内与 `RxListHost` 行内自动销毁、以及 `Signal(true)` 挂载期重入销毁等对抗边界。
- **实际投入**：活动墙钟 `~12 min`；付费验证 `0 美元`；全量 8 道验证命令单次运行耗时 `~3 s`。
- **对照预期的完成情况**：
  - 预期 1（包建立、`.mbti` 齐备、`moon test` debug/release 与 `bash scripts/ci.sh` 全绿）：全部实测通过（Node 单测 debug `7/7`、release `7/7`；`bash scripts/ci.sh` 全 6 道门禁通过，4 个 Chromium 套件共 `2,253` 断言通过、`0` 失败，其中 `dom_state_browser_test` `209/209`；额外提前实测 `C-02` `--release` Chromium 产物 `209/209`、`pageErrors=[]`）。
  - 预期 2（诊断正/负向资格化、`FunctionHost` 往返、跨元素直切 `ref`、多观察者共享 `RxDOMSize`、`Events` 微任务取消竞态与双层归零）：全部在真实 Node / Chromium 路径通过，具备退休 `R-04` 的完整实测证据。
  - 预期 3（强隔离路径门禁零越界）：`ISOLATION_OK`（相对基线 `ef73bd8bd91ab757f9316477c686aed642779763` 改动 100% 位于 `{src/dom_state/**, src/dom_state_browser_test/**, docs/facet-dom-state/**}`，越界 `0`）。
  - 自查发现并当场修复的细节：首跑 `T05` 在已滚动 `overflow: auto` 容器内修改 `margin-top` 时触发 Chromium 默认 Scroll Anchoring（`overflow-anchor: auto`）导致 `top` 自动补偿不变，已在测试容器显式声明 `overflow-anchor: none` 并补充 `T14`（延迟 `ReactiveRef`、`Window <-> Element` 直切、`border-box`/零宽夹紧、`ref_cb()`、重入销毁）验证全绿。
- **进度量的本步值及来源**：建议 `m01-checks-open(down)` 降至 `0`（全部 5 项 M-01 检查均已具备可执行全绿证据，详见 `docs/facet-dom-state/evidence/cycle-1/m01-gates.txt`；最终值由 `cycle 1` 验收者独立复跑裁定）。
- **下一步提案及理由**：若 `cycle 1` 验收者在干净克隆上复验通过并退休 `R-04`、将 `M-01` 标为 `已完成`，提案进入 `M-02.1`（在 `src/dom_state/` 补齐 `RxDOMScroll`、`RxDOMFocus`、`RxDOMHover`、`RxDOMIntersection`，扩展 Node 单测与 `src/dom_state_browser_test/` 全 6 类状态及 SSR+`hydrate_root` 联合场景，并运行 `C-02` Release Headless Chromium 门禁）。
- **复评或换量提案**：无需复评；待 `M-01` 完成后按设计进入 `M-02` 时由验收者正常 `progress redefine` 为 `m02-checks-open(down)`。
- **向主 agent 提过的问题及得到的回答**：无（设计决定与验收口径充分明确，未遇未定义阻塞）。
