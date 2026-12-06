```text
status: 已完成
design-round: 1/3
cycle: 12/6
current-milestone: M-03
milestones: 3/3
risks: 5/5
progress: m03-checks-open(down): 5, 5, 4, 0 || 5, 4, 2, 0 || 4, 3, 3, 2, 2, 1, 0
reentries: 0
next-step: 已完成
```

# facet 核心竖切主干设计文档

## 1. 背景与基线

- **任务来源**：队列 `/Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md` 中的 `Q-01`（P0），详见任务文件 `docs/facet-core-spine/facet-core-spine-task.md`。
- **基线 Git Revision**：`a0331b2db2ba81b3832ed5d641712bfb77d6ff5e`（`main` 分支，干净工作树）。
- **基线仓库状态**：仅存在根包 `src/facet.mbt`（`version()`、`delta_version()`）与冒烟浏览器测试 `src/browser_smoke/`；`src/dom/`、`src/core/`、`src/core_browser_test/` 均未创建。
- **基线门禁实测**：`bash scripts/ci.sh` 全绿通过（MoonBit JS 单测 `1/1`、Headless Chromium `browser_smoke` `1/1`、`moon fmt --check` / `.mbti` / `moon check --deny-warn` 均通过，总耗时 `662ms`，证据：`docs/facet-core-spine/evidence/d0/ci-baseline.log`）。
- **上游 `@delta` 核验**：已核对 `/Users/camus/Work/fluxionlab/delta/src/{,core/,list/,patch/}pkg.generated.mbti` 并通过 Exp 2 实测（`docs/facet-core-spine/evidence/d0/exp2-delta-primitives.log`），确认 `@delta` 公开原语完整满足本任务全部需求，无需绕过。

## 2. 目标与完成定义

### 目标与要求映射

| 核心目标 / 编号要求 | 承重关系 | 确立方式 | 覆盖里程碑 |
|---|---|---|---|
| 核心目标 1（DSL + `src/dom`） | — | 验收契约 1（A 类：三后端检查 + Node 单测 + Chromium 断言） | `M-01` |
| 核心目标 2（全家族 Host + `RxListHost`） | — | 验收契约 2（A 类：Chromium Run-Once / Compact / Reusable / Context / 200 步差分） | `M-01`, `M-02`, `M-03` |
| 核心目标 3（零残留诊断 + CI 全绿） | — | 验收契约 3（A 类：`bash scripts/ci.sh` + 双层存活计数归零） | `M-01`, `M-02`, `M-03` |
| `R-01` (`src/dom/` 原语与单一谓词) | 核心目标 1 | `src/dom/` 三后端 `check`+`test` + 谓词单测 | `M-01` |
| `R-02` (宿主解耦静态级联 DSL 蓝图) | 核心目标 1 | Node 无 DOM 构造与遍历蓝图单测 + `src/core` 三后端检查 | `M-01` |
| `R-03` (HTML/SVG/Fragment/响应式属性/表单/事件/插槽/Modifier) | 核心目标 1 | `src/core_browser_test/` 真实 Chromium 断言 | `M-01` |
| `R-04` (扁平化全家族 Host) | 核心目标 2 | `src/core_browser_test/` 逐 Host 行为与 CompactElementHost 100% 断言 | `M-01`, `M-02`, `M-03` |
| `R-05` (`Ref`/`RxRef`/`Context`/`lazy`/`create_root`) | 核心目标 2 | `src/core_browser_test/` 真实 Chromium 生命周期与透传断言 | `M-01`, `M-02` |
| `R-06` (直驱 `RxListHost` + LIS + 诊断校验) | 核心目标 2 | `src/core/` LIS 单测 + `src/core_browser_test/` 200 步差分与顺序自检 | `M-03` |
| `R-07` (双层 `RetainedDiagnostics` 严格归零) | 核心目标 3 | 各测试场景与 200 步列表清空/销毁后 `is_clean() == true` | `M-01`, `M-02`, `M-03` |
| `R-08` (`src/core_browser_test/` 全覆盖 + `ci.sh`) | 核心目标 1–3 | `bash scripts/ci.sh` 全绿 | `M-01`, `M-02`, `M-03` |
| `R-09` (范围与非目标边界) | 边界约束 | `git diff --name-only` 仅含 `src/dom/`、`src/core/`、`src/core_browser_test/` 与 `docs/facet-core-spine/`；零 AOP/`PathContext`/`Form` | `M-01`, `M-02`, `M-03` |

### 完成定义

全部 3 份核心目标验收契约通过、全部风险（`R-01`..`R-05`）标为 `已退休`、全部里程碑（`M-01`..`M-03`）标为 `已完成`，且 `bash scripts/ci.sh` 与 `src/dom`/`src/core` 三后端检查全绿。

## 3. 决定登记

### D-01：`src/dom/` 通过 MoonBit 显式 `targets` 隔离 `extern "js"` 并作为分类谓词单一事实源

- **结论**：`src/dom/moon.pkg` 使用 `options(targets: { "dom_js.mbt": ["js"], "dom_stub.mbt": ["not", "js"], ... })` **逐一显式列出每个平台文件名**（MoonBit 1.0 `targets` 不支持 `*_js.mbt` 通配符）隔离全部 `extern "js"` 浏览器 FFI；对外暴露的 opaque DOM 句柄（`DomNode`、`DomElement`、`DomText`、`DomComment`、`DomFragment`、`DomEvent` 等）全部在目标无关的共享 `.mbt` 中统一声明为 `pub struct <Name> { priv raw : Raw<Name> }`，内部包装目标私有的 `Raw<Name>`（`js` 目标用 `#external priv type Raw<Name>`，非 `js` 目标用 `priv struct Raw<Name>`），确保 `moon info --target js|native|wasm-gc` 产出的 `pkg.generated.mbti` 逐字节一致、零跨后端分叉。事件名判定（`is_event_name`：严格 `on` + ASCII `A..Z`，不误伤 `once`/`online`）、事件别名与捕获解析（`parse_event_spec`：`change -> input`、`doubleclick -> dblclick`、`Capture` 后缀）、SVG 专属标签表（`is_svg_only_tag`）、布尔/空值文本归一化（`normalize_bool_text` -> `""`）、`aria-*`/`data-*`/`contenteditable` 布尔字面规则、CSS 自动补单位属性表均在共享目标无关 `.mbt` 中唯一定义。
- **理由**：使 `src/dom/` 与依赖它的 `src/core/` 可直接在 `js`/`native`/`wasm-gc` 三后端零警告编译且 `.mbti` 零分叉，为 `Q-02` 无 DOM `src/ssr/` 直接消费 `ViewNode` 与共享分类谓词扫清跨后端障碍，消除 CSR/SSR 规则分叉。
- **证据**：`docs/facet-core-spine/evidence/d1/exp1-moon-targets-v2.log`（显式文件名 `targets` + 共享 `pub struct DomNode { priv raw : RawDomNode }`，三后端 `moon check --deny-warn`、`moon test`、`moon info` 全部通过，`diff -u` 验证三后端 `.mbti` 零差异，实测耗时 `2831ms`）。
- **被否替代方案**：在 `targets` 中写 glob 通配符（实测三后端均报错）；在 JS 与非 JS 目标分别声明 `#external pub type` 与 `pub struct`（`moon info --target native` 报接口分叉）；仅写无条件 `extern "js"`（破坏 `Q-02` 无 DOM `src/ssr/` 三后端复用）。
- **返工后果**：若错，需重构整个 `src/dom/` 与 `src/core/` 依赖边界。

### D-02：宿主解耦的全局静态级联构建器 DSL（`ViewNode` 蓝图 + `.apply(modifier)`）

- **结论**：`src/core/` 定义宿主解耦的纯数据蓝图 `ViewNode`（涵盖 `Empty`、`Text`、`BoolText`、`Element`、`Fragment`、`StaticArray`、`AtomText`、`Dynamic`、`RxList`、`Component`、`Reusable`、`ContextProvider`），构造期间严禁触发任何 `document.createElement` 或 DOM 写入。提供全局静态构建函数（常用 HTML 标签如 `div()`、`span()`、`p()`、`button()`、`input()`、`textarea()`、`select()`、`option()`、`optgroup()`、`form()`、`label()`、`ul()`、`ol()`、`li()`、`table()`、`thead()`、`tbody()`、`tr()`、`td()`、`th()`、`a()`、`img()`、`h1()`..`h6()`、`section()`、`header()`、`footer()`、`main_el()`、`nav()`、`article()`、`aside()`；常用 SVG 标签如 `svg()`、`g()`、`path()`、`rect()`、`circle()`、`line()`、`polyline()`、`polygon()`、`svg_text()`；通用 `el(tag)`、`svg_el(tag)`、`fragment(children)`），返回 `ElementBuilder` 支持 MoonBit `..` 级联调用与 `.to_view()`（同时提供静态与响应式具名方法：`.attr`/`.rx_attr`/`.rx_attr_opt`/`.rx_bool_attr`、`.class`/`.rx_class`/`.rx_class_toggle`、`.style`/`.rx_style`/`.rx_style_prop`、`.value`/`.rx_value`、`.checked`/`.rx_checked`、`.selected`/`.rx_selected`、`.text`/`.rx_text`/`.rx_text_fn`、`.on`/`.on_click`/`.on_input`/`.on_change`/`.on_dblclick` 等、`.ref_el`/`.rx_ref_el`、`.child`/`.children`）。组件扩展通过语言原生具名可选插槽（`header? : ViewNode`）与 `ElementBuilder::apply(modifier : ((ElementBuilder) -> Unit)?)` 零开销修饰闭包完成。
- **理由**：与 `Q-02` 无 DOM SSR 和游标认领 Hydration 天然同构；静态类型签名全部体现在 `.mbti` 中；彻底摒弃 `createElement` 闭包劫持与 Component AOP；因 MoonBit 无 TS 动态重载，将静态与响应式拆分为语义清晰的具名方法（符合 Task 降级分支约定）。
- **证据**：`docs/agent-project-profile.md` 第 2 节与 Task「价值判断」。
- **被否替代方案**：构造时立即调用 `document.createElement`（破坏无 DOM SSR 同构并引入 deferred/reclaim 复杂度）；引入字符串键 AOP 覆盖（违反非目标 `R-09`）。
- **返工后果**：影响全部视图代码与 `Q-02` SSR/Hydration 契约。

### D-03：受控表单、属性/样式/类与单次事件绑定语义

- **结论**：
  1. 静态属性/class/内联 style 在元素物化时直接写入 DOM，不分配任何 `@delta` effect。
  2. 响应式属性/class/style/表单值经 `LightBindingEffect` 原地更新 DOM，不重建父元素；`class` 维持静态基类、响应式 class 文本与 `rx_class_toggle` 独立槽位合成，互不覆盖；响应式内联 `style` 追踪上次写入的 key 集合，新值省略或为 `None`/`""` 时显式清空旧 key。
  3. 受控表单对齐 `axii/src/DOM.ts`：`<input>`/`<textarea>` `value` 写 property（`None` 清为 `""`）；`<input type="checkbox">` `checked` 同时同步 `.checked` property 与 attribute；`<select>` 保存期望值（支持单选与 `multiple` 多选）并在 `<option>` 挂载或文本变更时自动重放选中；`aria-*`/`data-*`/`contenteditable` 的 `false` 保留字面 `"false"`，其它布尔属性 `false` 移除 attribute；`list`/`type`/`form` 走 attribute 路径。
  4. 事件在元素物化时通过 `addEventListener` 单次绑定，不做响应式重绑；经 `dom.parse_event_spec` 统一解析 `capture` 与别名（`change -> input`、`doubleclick -> dblclick`）；同事件名多注册（例如组件内置 + 外部 `Modifier` 叠加）按顺序隔离调用，卸载时逐一 `removeEventListener` 并归零监听器诊断计数。
- **理由**：覆盖真实 Web 交互中所有高发边缘语义，同时保持静态热路径零开销。
- **证据**：`/Users/camus/Work/axii/axii/src/DOM.ts` 对应注释与 Task `R-03`。
- **被否替代方案**：仅用 `setAttribute` 处理所有属性（会导致用户编辑后的 `<input>`/`<textarea>`/`<input type="checkbox">`/`<select>` 失控）；事件绑定做成响应式重绑（违背 `R-03` 单次绑定语义）。
- **返工后果**：破坏表单交互与事件测试契约。

### D-04：`LightBindingEffect` 直连 `@delta` 底层原语与所有权分离

- **结论**：
  - 已知单一 `Atom[T]` 或 `Computed[T]` 绑定：同步读初值并写入 DOM；若 `Atom::id()` 为 `None`（`fixed_atom`）则不创建任何 effect；否则在 `rt.without_owner` 下使用 `rt.create_manual_effect` + `rt.manual_track(effect_id, sig)`（对 `Computed` 先调用一次 `get()` 激活上游追踪再 `manual_track`），销毁时显式 `rt.dispose_effect(effect_id)`。
  - 任意响应式闭包 `() -> T` 绑定（`FunctionHost` / 通用 `rx_*_fn`）：用 `rt.enter_dep_probe(deps)` 同步求初值，`rt.exit_dep_probe()`；若 `deps.is_empty()` 不创建 effect；否则在 `rt.without_owner` 下 `rt.attach_probed_autorun_plain(deps, on_rerun)`，销毁时 `handle.dispose()`。
  - 所有 Host 级 `LightBindingEffect` 与 `PatchSubscription` 均在 `rt.without_owner` 下创建，由 Host 树 `destroy(parent_handle)` 显式确定性销毁；组件函数体内用户创建的 `Atom`/`Computed`/`autorun`/`on_cleanup` 归属于该 `ComponentHost` 的独立子 `OwnerScope`。
- **理由**：单次初值求值、无多余闭包与中间对象、销毁顺序确定（不会出现 `OwnerScope` 提前销毁 Host 内部 effect 与 DOM 移除顺序冲突），并经 Exp 2 验证 `rt.diagnostics().is_clean() == true`。
- **证据**：`docs/facet-core-spine/evidence/d0/exp2-delta-primitives.log`。
- **被否替代方案**：一律用普通 `autorun` 挂进父 `OwnerScope`（多一次初始冗余执行或与 Host 区间 `destroy(parent_handle)` 生命周期冲突）。
- **返工后果**：长列表内存/性能退化或卸载残留非零。

### D-05：扁平化 Run-Once Host 家族（零 `PathContext` / 零 `hostPath`）

- **结论**：定义扁平 `Host` trait（`first_node`、`last_node`、`force_handle_element`、`destroy(parent_handle : Bool)`），不含任何 `PathContext` 或 `hostPath` 链表。完整实现以下 10 类 Host：
  1. `StaticHost`（HTML/SVG 元素与 Fragment；Fragment 透传子 Host 的 `force_handle_element`）
  2. `CompactElementHost`（单元素 `RxList` 行零注释锚点快路径：`first_node == last_node == element`）
  3. `PrimitiveHost`（静态文本；布尔值渲染为 `""`）
  4. `EmptyHost`（`<!--empty-->` 注释锚点）
  5. `StaticArrayHost`（文本项直挂，动态/复杂项各自带 `<!--array item-->`，透传 `force_handle_element`）
  6. `AtomHost`（元素子位置复用乐观 `Text` 占位符，Comment 占位符位置插在占位符之前）
  7. `FunctionHost`（原始文本原地复用 `Text.nodeValue`，结构节点经 `<!--computed node-->` 子锚点重建并在 `rt.untrack` 下挂载子 Host，重算与销毁时运行 `on_cleanup`；透传 `force_handle_element`）
  8. `ComponentHost`（创建独立子 `OwnerScope` 并严格只执行组件函数 `1` 次；`ComponentCtx` 惰性分配 `effects`/`layout_effects`/`cleanups`/`attach_refs`/`detach_refs`/`reusable_hosts`，组件对外暴露句柄通过强类型 `ctx.expose_to(target, value)` / `ctx.expose_to_rx(target, value)` 登记类型安全闭包，零 `Any`；销毁顺序严格为：`layout_effect` cleanup & `use_effect` cleanup & `on_cleanup` → `detach_refs` → 释放 `OwnerScope` → 销毁 `inner_host` 与 `reusable_hosts`）
  9. `ReusableHost`（`force_handle_element == true`；持有独立 `<!--reusable-->` 锚点，首次渲染挂载子树，再次挂载到新占位符时将 `[inner_host.first_node .. inner_placeholder]` 整段搬移至新位置并保留真实 DOM 引用与输入框状态；父区间 `destroy` 时仅把节点区间移入 detached fragment 保留状态，仅在所属组件或显式 `destroy_reusable()` 时彻底销毁）
  10. `RxListHost`（见 `D-06`）。
- **理由**：与项目画像及 `R-04` 完全一致，彻底消除原版 `PathContext` 内存与复杂度包袱。
- **证据**：`/Users/camus/Work/axii/axii/src/{createHost,StaticHost,ComponentHost,FunctionHost,AtomHost,StaticArrayHost}.ts` 与 `docs/agent-project-profile.md`。
- **被否替代方案**：引入简化版 `hostPath` 链表供 `Context` 查找（违背无路径链表原则，增加每个 Host 槽位开销；改用 `D-07` 挂载期栈式 `ContextEnv`）。
- **返工后果**：影响全家族 Host 内存布局与销毁语义。

### D-06：直驱 `RxListHost`、`CompactElementHost` 100% 命中与 LIS 最小搬移

- **结论**：
  - 提供 `rx_list(list : @delta.RxList[T], render : (T) -> ViewNode) -> ViewNode` 与 `rx_list_indexed(list : @delta.RxList[T], render : (T, @delta.Atom[Int32]) -> ViewNode) -> ViewNode`（同时支持 `rx_list_views(list : @delta.RxList[ViewNode])`），直接封装类型擦除的 `RxListBlueprint`，零中间派生 `RxList` 分配。
  - 若某行渲染结果为 `ViewNode::Element(_)`，100% 创建无注释节点的 `CompactElementHost`；其它变体创建带 `<!--rx list item-->` 的常规 Host；每行拥有独立行级 `OwnerScope`（在 `render(item)` 内创建的用户信号归属该行并在行移除/替换/列表清空时自动释放）。
  - 直接通过 `rt.without_owner(() => list.on_change(...))` 订阅 `Array[@delta.ListPatch[T]]`：
    - `Splice`：经 `DocumentFragment` 批量挂载新行后一次插入目标锚点并 flush attach queue；删除区间若全无 `force_handle_element`，按父唯一内容走 `replaceChildren(placeholder)`、否则走 `Range::deleteContents()`，随后对每行调 `destroy(true)` 与释放行 `OwnerScope`；若存在 `force_handle_element` 则逐行 `destroy(false)`。
    - `SetAt`：销毁旧行 Host 与行 `OwnerScope`，原地挂载新行并插入对应锚点。
    - `Reorder(info)`：按 `info.moves` 更新行 Host（与 `rx_list_indexed` 索引 `Atom`），在受影响范围 `[min, max]` 内对旧下标序列执行 $O(k \log k)$ LIS，仅对非 LIS 行执行 `[first_node .. last_node]` 区间搬移。
    - `Clear` / `ReplaceAll`：批量清理旧行与行 `OwnerScope`，`ReplaceAll` 再经 `DocumentFragment` 批量插入新行。
  - 开发诊断开关（`is_dev_diagnostics_enabled()`）开启时，每个 patch 批次结束后校验 `rows.length() == list.peek_length()` 及所有已渲染行区间在 DOM 中按序排列且位于列表 `placeholder` 之前。
- **理由**：满足 `R-04` 与 `R-06`，无中间派生 `RxList`，`Swap`/`Reposition`/`Sort` 保持最小 DOM 移动与原节点引用。
- **证据**：`/Users/camus/Work/axii/axii/src/RxListHost.ts` 与 Exp 2。
- **被否替代方案**：`Reorder` 时全量销毁重建（违背性能放大禁忌且丢失行内 DOM 状态）；先 `list.map` 成派生 `RxList[ViewNode]`（违反 `R-06` 无中间派生 `RxList` 要求）。
- **返工后果**：影响 200 步差分测试与 Q-06 1,000 行基准性能。

### D-07：组件基础设施（强类型 `Ref`/`RxRef` 与 `expose_to`、纯 MoonBit 栈式 `Context[T]`、`lazy`、`create_root`）

- **结论**：
  - **强类型 `Ref[T]`、`RxRef[T]` 与 `ComponentCtx::expose_to`**：`Ref[T]`（`{ mut current : T? }`）与 `RxRef[T]`（包装 `@delta.Atom[T?]`）全程强类型无 `Any`。DOM 元素绑定 `Ref[DomElement]`/`RxRef[DomElement]`；组件对外暴露句柄 `H` 时接收可选参数 `handle_ref? : Ref[H]`/`rx_handle_ref? : RxRef[H]` 并调用 `ctx.expose_to(target, value)` / `ctx.expose_to_rx(target, value)`，内部仅向 `ComponentHost` 惰性追加 `Array[() -> Unit]?` 形态的 `attach_refs`/`detach_refs` 闭包（零运行时向下转型、三后端一致、零未使用分配）。由 `Root` 维护 `attach_queue`，子树真正插入连通文档（`is_connected`）后统一按序触发元素/组件 `attach_refs` 与 `use_layout_effect`；销毁时严格先执行清理回调，再触发 `detach_refs` 置 `None`。
  - **纯 MoonBit 三后端类型安全 `Context[T]`**：`pub struct Context[T] { default_value : T; priv stack : Array[T] }`，无任何 `value_any` 或运行时强转。`Context::provide(self, value : T, child : ViewNode)` 生成 `ViewNode::ContextProvider(ContextProviderBlueprint)`，仅存储两个零参闭包 `push : () -> Unit`（向 `self.stack` 压入 `value`）与 `pop : () -> Unit`（从 `self.stack` 弹出）以及 `child`。挂载器 `MountCtx` 仅在遇到 `ContextProvider` 时压入轻量不可变节点 `ContextFrame { push, pop, parent : ContextFrame? }`（普通元素与组件零额外分配，不恢复 `hostPath`）；挂载 `child` 前执行 `push()` 并以 `defer pop()` 保证退出清空。`FunctionHost`/`RxListHost`/`ReusableHost`/`lazy` 捕获创建时的 `ContextFrame?`，在后续延迟重算/插入时通过 `with_context_env(env, f)` 从最外层到最内层重放 `push` 并以 `defer` 逆序 `pop`；期间 `ctx.get()` / `use_context(ctx)` 直接以 $O(1)$ 读取 `ctx.stack` 栈顶（空栈回退 `default_value`）。该机制零 `extern "js"`、全栈静态类型安全且在 `Q-02` 三后端 SSR 中同样直接可用。
  - `lazy(rt, loader, fallback?)`：返回一个组件蓝图构造器；`loader` 推迟至首次真实挂载时仅触发一次（接收 `(resolve : (Component) -> Unit, reject : (String) -> Unit) -> Unit` 回调，兼容 JS Promise 桥接与纯 MoonBit 测试），内部用 `@delta.Atom` 驱动切换并在所属 `Root`/组件销毁后忽略迟到 settle；加载中渲染 `fallback(None)`（缺省 `Empty`），失败渲染 `fallback(Some(err))`，成功后渲染目标组件（且只执行 1 次）。
  - `create_root(rt, container)`：提供 `render(view)`、`destroy()`、`on_error(handler)`，统一管理 `root_scope`、根 `<!--root-->` 锚点、`attach_queue` 与完整销毁清理。
- **理由**：彻底消除对 MoonBit 1.0 不存在的运行时 `Any` 向下转型依赖，同时保持零 `hostPath` 链表、零未使用组件槽位分配、全三后端编译通过与延迟重算下 `Context` 透传/就近覆盖正确性。
- **证据**：`docs/facet-core-spine/evidence/d1/exp3-context-and-expose.log`（三后端 `js`/`native`/`wasm-gc` 通过 `moon check --deny-warn`、`moon test` 与 `moon info` 零分叉校验，覆盖 `Context[String]`/`Context[Int]` 嵌套覆盖、兄弟隔离、延迟重放、栈归零及 `expose_to[H]` 挂载/卸载顺序，实测耗时 `1093ms`）。
- **被否替代方案**：在 `ContextEnv` 中存 `value_any` 并靠 `extern "js"` 强转（破坏 `native`/`wasm-gc` 三后端同构编译，无法被 `Q-02` SSR 复用）；用 `hostPath` 链表查 `Context`（违背无路径链表原则）；用无类型 `Map[String, Any]` 实现 `exposed`（MoonBit 1.0 静态类型不安全）。
- **返工后果**：跨 `M-01`/`M-02` 及 `Q-02` SSR 接口失效。

### D-08：双层 `RetainedDiagnostics` 诊断与归零契约

- **结论**：`src/core/` 维护轻量全局开关 `diagnostics_enabled : Bool` 与 `RetainedDiagnostics` 计数器（`hosts_created`/`hosts_destroyed`/`hosts_active` 按 10 类 Host 名分类、`compact_hosts_active`、`light_bindings_created`/`destroyed`/`active`、`dom_listeners_active`），`get_retained_diagnostics(rt)` 返回同时包含 `facet` 计数与 `rt.diagnostics()` 的组合快照并提供 `is_clean() -> Bool`（要求 `total_active_hosts == 0 && compact_hosts_active == 0 && total_active_light_bindings == 0 && dom_listeners_active == 0 && delta.is_clean()`）。每个 Host 与 `LightBindingEffect` 用防重入 `destroyed : Bool` 标记保证重复 `destroy` 不会造成负计数。
- **理由**：满足 `R-07` 且诊断关闭时热路径仅付单次布尔判断。
- **证据**：`/Users/camus/Work/axii/axii/src/retainedObjectDiagnostics.ts` 与 Task `R-07`。
- **被否替代方案**：仅检查 `@delta.Runtime::diagnostics()`（无法捕获未释放的 DOM 事件监听器或 Host 泄漏，违反 `R-07`）。
- **返工后果**：无法通过双层零泄漏门禁。

### D-09：开发期包边界与测试分层

- **结论**：本任务仅新建/修改 `src/dom/`、`src/core/`、`src/core_browser_test/` 与 `docs/facet-core-spine/`，严禁修改 `src/facet.mbt`、`src/moon.pkg`（留待 `Q-06` 统一门面汇总）及外部只读仓库。在 MoonBit 1.0 中使用 `Ref(x)` 替代已弃用的 `Ref::new(x)`，所有变更后执行 `moon info ./src && moon fmt ./src` 保证零 `.mbti` 漂移与 `--deny-warn` 全绿。
- **理由**：严格遵守 `R-09` 边界约束与 `AGENTS.md` 规范。
- **被否替代方案**：提前把 `src/core` 重导出到根包 `src/`（违反 `R-09` 范围边界）。
- **返工后果**：违反任务边界并在后续 `Q-06` 产生不必要冲突。

## 4. 风险清单

| 编号 | 风险描述（不确定的量） | 依赖它的决定 | 状态 | 消除方式与分支 |
|---|---|---|---|---|
| `R-01` | MoonBit 1.0 `moon.pkg` 显式文件名 `targets` 条件编译与共享 `pub struct { priv raw }` 包装能否零警告、零 `.mbti` 分叉地通过 `js`/`native`/`wasm-gc` 三后端检查、单测与 `moon info` | `D-01` | **已退休**（立项期 `d1`） | Exp 1 v2（`docs/facet-core-spine/evidence/d1/exp1-moon-targets-v2.log`）在 `js`/`native`/`wasm-gc` 三后端 `moon check --deny-warn`、`moon test`、`moon info` 全部通过且三后端 `.mbti` 逐字节一致（`2831ms`）。 |
| `R-02` | `@delta` 公开原语（`attach_probed_autorun_plain`、`create_manual_effect` + `manual_track`、`RxList::on_change`、`without_owner`、`OwnerScope`）是否完整支撑 `LightBindingEffect` 与直驱 `RxListHost` 且销毁归零 | `D-04`, `D-06` | **已退休**（立项期 `d0`） | Exp 2（`docs/facet-core-spine/evidence/d0/exp2-delta-primitives.log`）在 `js`/`native` 均通过且 `rt.diagnostics().is_clean() == true`。 |
| `R-03` | `RxListHost` 在混合 `CompactElementHost` 与非紧凑行（`Empty`/`Atom`/`Function`/`Component`/`Reusable`）及连续 `Splice`/`SetAt`/`Reorder`(`Swap`/`Reposition`/`Sort`)/`Clear`/`ReplaceAll` 下，DOM 锚点与 LIS 多节点区间搬移可能错位或泄漏行 `OwnerScope` | `D-05`, `D-06` | **已退休**（`M-03`，第 12 圈） | 在 `M-03`（提交 `174a516`）闭合 `DEF-04`..`DEF-08` 全部生命周期与锚点边界；`src/core_browser_test/`（`1322/1322`）及第 12 圈干净克隆独立对抗验证（`accept12_browser_test` + `accept12b_browser_test`）确认 400 步纯行与 200 步混合 11 类行形态/嵌套 `RxList`/`ReusableHost` 跨行搬移随机差分零错位、4+1 类开发诊断 DOM 顺序篡改捕错全绿、`MutationObserver` 验证 LIS 最小 DOM 搬移与纯行 O(1) `replaceChildren` 快路径、全部场景 `clear()`/`root.destroy()` 双层诊断严格归零。 |
| `R-04` | `ReusableHost` 在 `FunctionHost` 分支切换、`RxListHost` 跨行搬移及父级整段清空场景下可能被误删节点、丢失焦点/输入值或组件销毁后残留 | `D-05` | **已退休**（`M-02`，第 6 圈） | 在 `M-02`（提交 `daf51b2`）完成全链路 `force_handle_element` 向上透传，并在 `src/core_browser_test/`（`671/671`）与第 6 圈独立干净克隆对抗探针（`103/103`）验证跨父移动 DOM 引用 `===`、`<input>`/`<select>` 保值、重叠挂载保护、卸载保活再挂载及宿主/Root 销毁双层诊断严格归零；`RxListHost` 跨行搬移继续在 `M-03`（`R-03`）中验证。 |
| `R-05` | 纯 MoonBit 三后端（无 `Any`/无 `extern "js"`）能否支持泛型 `Context[T]`（含嵌套覆盖、兄弟隔离与延迟重放）及强类型组件 `expose_to[H]` 生命周期且 `.mbti` 零分叉 | `D-05`, `D-07` | **已退休**（立项期 `d1`） | Exp 3（`docs/facet-core-spine/evidence/d1/exp3-context-and-expose.log`）在 `js`/`native`/`wasm-gc` 三后端 `moon check --deny-warn`、`moon test`（`2/2`）与 `moon info` 零分叉全部通过（`1093ms`）。 |

## 5. 验收契约

本任务为 **A 类**，全部三条核心目标均由仓库内确定性外部命令与真实 Headless Chromium 断言刚性判定。

### 契约 1（对应核心目标 1：宿主解耦静态级联 DSL 与 `src/dom/`）

- **人口的权威来源**：`src/dom/` 与 `src/core/` 全部 `.mbt` 源码及公开 `.mbti` 接口、`src/core_browser_test/` 真实浏览器 DSL 断言集（涵盖事件谓词与别名、HTML/SVG/Fragment、静态与响应式属性/class/style/受控表单、显式插槽与 `.apply(modifier)`）。
- **信任基**：MoonBit 1.0 编译器（`moon check --deny-warn`、`moon test`、`moon info`、`moon fmt --check`）、Node.js v26、Playwright Headless Chromium 引擎。
- **未知即失败**：任一包编译警告、`.mbti` 漂移、断言未执行（`passed <= 0`）、未捕获 `pageerror` 均由 `scripts/ci.sh` 与 `scripts/browser-test.mjs` 判非零退出失败。
- **残余容忍**：`0`（编译警告、`.mbti` 漂移、谓词误判、父元素意外重建均为 `0`，与 Task 价值判断一致）。
- **资格化方式**：
  - 命令清单：
    1. `moon check --deny-warn --target js ./src`
    2. `moon check --deny-warn --target native ./src/dom ./src/core && moon check --deny-warn --target wasm-gc ./src/dom ./src/core`
    3. `moon test --target js ./src && moon test --target native ./src/dom ./src/core && moon test --target wasm-gc ./src/dom ./src/core`
    4. `node scripts/browser-test.mjs`（含 `src/core_browser_test/` DSL 全部断言）
  - 正向与负向对照：`src/dom/` 单元测试对 `is_event_name` 验证正向（`onClick`/`onChangeCapture`）与负向（`once`/`online`/`on`）；`src/core_browser_test/` 验证响应式属性/文本更新前后父 DOM 引用 `===`（若重建立即红灯）与受控表单脏写同步。
- **真实切片运行（立项基线）**：
  - Exp 1 v2 三后端切片（`docs/facet-core-spine/evidence/d1/exp1-moon-targets-v2.log`）：`3/3` 目标（`js`/`native`/`wasm-gc`）`check`、`test` 与 `moon info` 零分叉全部通过，`0` 失败，`0` 未知，实测耗时 `2831ms`（处理 `3` 个目标后端）。
  - 仓库基线 `bash scripts/ci.sh`（`docs/facet-core-spine/evidence/d0/ci-baseline.log`）：`1` 单测 + `1` Chromium 套件通过，`0` 失败，`0` 未知，实测单位成本 `662ms/次`。

### 契约 2（对应核心目标 2：扁平化 Run-Once 全家族 Host 与直驱 `RxListHost`）

- **人口的权威来源**：`src/core/` 全部 10 类 Host 与 5 项组件基础设施（`Ref`/`RxRef`/`Context`/`lazy`/`create_root`）以及 `src/core_browser_test/` 真实 Chromium 端到端断言套件（含 200 步确定性种子 `RxListHost` 差分模型）。
- **信任基**：MoonBit 1.0 编译器、Playwright Headless Chromium、上游 `@delta` 已验收的 `RxList` patch 语义。
- **未知即失败**：`src/core_browser_test/` 中任一断言失败、200 步差分任一步 DOM 序列化与参考模型不一致、开发诊断抛出顺序不变量异常、或 `pageerror` 均直接导致 `node scripts/browser-test.mjs` 退出码非零。
- **残余容忍**：`0`（组件重复执行 `0`、单元素行逃逸 `CompactElementHost` `0`、200 步差分 DOM 错位 `0`，与 Task 价值判断一致）。
- **资格化方式**：
  - 命令清单：`moon test --target js ./src/core && node scripts/browser-test.mjs`
  - 正向与负向对照：组件执行计数器严格 `== 1`；单元素列表行后断言 `compact_hosts_active == N` 且容器内注释节点数仅含列表自身 `1` 个 `<!--rx list-->`（不含任何 `<!--rx list item-->`）；`ReusableHost` 搬移断言元素 `===` 且 `input.value` 保留；开发诊断顺序校验对人为篡改 DOM 节点顺序的负向用例必须触发错误。
- **真实切片运行（立项基线）**：
  - Exp 2 `@delta` 原语切片（`docs/facet-core-spine/evidence/d0/exp2-delta-primitives.log`）：`probed autorun`、`manual_effect`、`RxList::on_change`（`push`/`swap`/`set`/`clear` 4 类 patch）在 `js` 与 `native` 全通（`2/2` 通过、`0` 失败、`0` 未知）。
  - Exp 3 纯 MoonBit `Context[T]` 与 `expose_to[H]` 三后端切片（`docs/facet-core-spine/evidence/d1/exp3-context-and-expose.log`）：`3/3` 目标（`js`/`native`/`wasm-gc`）各 `2/2` 单测及 `moon info` 零分叉全部通过，`0` 失败，`0` 未知，实测耗时 `1093ms`。
  - 真实浏览器基线切片（`docs/facet-core-spine/evidence/d0/ci-baseline.log`）：`browser_smoke` 通过 `1/1`，整条 `bash scripts/ci.sh` 实测 `662ms`。

### 契约 3（对应核心目标 3：双层存活诊断严格归零与全量 CI 门禁）

- **人口的权威来源**：全仓库 `bash scripts/ci.sh` 6 道门禁，以及 `src/core_browser_test/` 中每个测试场景与 200 步差分测试卸载/清空后的双层存活诊断快照（`facet` `RetainedDiagnostics` + `@delta.Runtime::diagnostics()`）。
- **信任基**：`scripts/ci.sh`、`scripts/browser-test.mjs`、`@delta.Runtime::diagnostics()`。
- **未知即失败**：任一门禁非零退出、任一存活计数器 `!= 0`（含负数保护触发）均判失败。
- **残余容忍**：`0`（存活 Host / CompactHost / LightBinding / DOM 监听器 / `@delta` 全部存活计数残留 `0`，与 Task 价值判断一致）。
- **资格化方式**：
  - 命令清单：`bash scripts/ci.sh`
  - 正向与负向对照：挂载期间断言对应存活计数 `> 0`（证明计数器真实工作，非恒零假通过），`clear()` 与 `root.destroy()` 后断言 `is_clean() == true` 且全部计数严格 `== 0`。
- **真实切片运行（立项基线）**：
  - `docs/facet-core-spine/evidence/d0/ci-baseline.log`：6 道门禁全绿，`passed=2`（1 unit + 1 browser），`failed=0`，`unknown=0`，实测单位成本 `662ms/次`。

## 6. 圈计划

| 里程碑 | 状态 | 覆盖要求 | 前置 | 退休风险 | 进度量 | 估算圈数 |
|---|---|---|---|---|---|---|
| `M-01` | 已完成 | `R-01`, `R-02`, `R-03`, 部分 `R-04`/`R-07`/`R-08`, `R-09` | 无 | — | `m01-checks-open(down): 5` | 2 圈 |
| `M-02` | 已完成 | `R-04`, `R-05`, `R-07`, 部分 `R-08`, `R-09` | `M-01` | `R-04` | `m02-checks-open(down): 5` | 2 圈 |
| `M-03` | 已完成 | `R-04`, `R-06`, `R-07`, `R-08`, `R-09` | `M-02` | `R-03` | `m03-checks-open(down): 4` | 2 圈 |

### M-01：端到端核心竖切（`src/dom/` + `src/core/` 蓝图 DSL 与基础 Host + `src/core_browser_test/`）

- **可观察结果**：建立 `src/dom/`（三后端 `targets` 隔离 + 完整 DOM/SVG/Comment/Fragment/Event 绑定 + 单一事实源谓词）、`src/core/` 宿主解耦 `ViewNode` 蓝图与全局静态级联 DSL（含 `.apply(modifier)`）、`LightBindingEffect`、`RetainedDiagnostics`、`StaticHost`/`PrimitiveHost`/`EmptyHost`/`StaticArrayHost`/`AtomHost`/`create_root`，以及 `src/core_browser_test/` 在真实 Headless Chromium 中端到端跑通。
- **验收命令**：
  - `bash scripts/ci.sh`
  - `moon check --deny-warn --target native ./src/dom ./src/core && moon check --deny-warn --target wasm-gc ./src/dom ./src/core`
  - `moon test --target native ./src/dom ./src/core && moon test --target wasm-gc ./src/dom ./src/core`
- **进度量**：`m01-checks-open(down)`（初值 `5`，对应 5 项检查：1.`src/dom` 三后端 check+test；2.`src/core` 无 DOM 蓝图单测与三后端 check；3.`src/core_browser_test` 静态/SVG/Fragment/插槽/Modifier/响应式属性&文本局部更新；4.受控表单与事件别名/单次绑定；5.`RetainedDiagnostics` 销毁归零与 `bash scripts/ci.sh` 全绿）。
- **量反映不了的完成条件**：`git diff --name-only` 严守 `R-09` 范围边界；静态属性与 `fixed_atom` 零 effect 分配；`src/core` 构造蓝图零 DOM 调用。
- **初始步划分**：
  - `M-01.1`：实现 `src/dom/`（`moon.pkg` 三后端 `targets`、JS FFI、非 JS 桩、单一事实源分类谓词与完整单测），通过三后端 `check`/`test` 与 `bash scripts/ci.sh`。
  - `M-01.2`：实现 `src/core/` 蓝图 DSL、`LightBindingEffect`、`RetainedDiagnostics`、`StaticHost`/`PrimitiveHost`/`EmptyHost`/`StaticArrayHost`/`AtomHost`/`create_root` 及 `src/core_browser_test/` 竖切用例，通过全部 `M-01` 验收命令并标 `待审`。

### M-02：动态子树、Run-Once 组件生命周期与组件基础设施

- **可观察结果**：在 `src/core/` 完成 `FunctionHost`、`ComponentHost`（独立子 `OwnerScope`、严格只执行 1 次、惰性 `use_effect`/`use_layout_effect`/`expose`/`on_cleanup`）、`Ref`/`RxRef`、`ContextProvider`/`create_context`、`ReusableHost`（跨父移动保留 DOM 引用与输入状态，退休 `R-04`）、`lazy` 异步按需组件，并在 `src/core_browser_test/` 全部验证通过且双层诊断归零。
- **验收命令**：`bash scripts/ci.sh` + `src/dom` & `src/core` 三后端 `check`+`test`。
- **进度量**：`m02-checks-open(down)`（初值 `5`：1.`FunctionHost` 文本快路径/结构切换/`on_cleanup`；2.`ComponentHost` Run-Once 与生命周期/清理顺序；3.`Ref`/`RxRef` 与 `Context` 透传覆盖；4.`ReusableHost` 跨父移动保活与 `R-04` 退休；5.`lazy` 首次渲染加载/fallback/错误态与全量销毁归零）。
- **量反映不了的完成条件**：所有容器 Host 正确向上透传 `force_handle_element`；组件销毁严格先跑清理再 `detach_ref` 再拆 DOM；无 `PathContext`/`hostPath`。
- **初始步划分**：
  - `M-02.1`：实现 `FunctionHost`、`ComponentHost`、`Ref`/`RxRef`、`ContextProvider`/`create_context` 及对应单测与 `src/core_browser_test/` 用例。
  - `M-02.2`：实现 `ReusableHost`（含全链路 `force_handle_element` 透传）与 `lazy` 异步按需组件，完善 `M-02` 真实 Chromium 验收用例与销毁归零断言，通过全部验收命令并标 `待审`。

### M-03：直驱 `RxListHost`、`CompactElementHost` 与 200 步确定性差分验收

- **可观察结果**：在 `src/core/` 完成 `CompactElementHost`（单元素列表行 100% 零注释锚点快路径）与直驱 `@delta.RxList::on_change` 的 `RxListHost`（完整处理 `Splice`/`SetAt`/`Reorder`（含 `Swap`/`Reposition`/`Sort` 的 LIS 最小搬移）/`Clear`/`ReplaceAll`、行级 `OwnerScope` 回收、开发诊断 DOM 顺序不变量校验，退休 `R-03`）；在 `src/core_browser_test/` 通过单元素行 100% `CompactElementHost`、混合行与嵌套列表、确定性种子 200 步随机混合差分测试、开发诊断篡改捕错负向测试及全部场景 `clear()`/`destroy()` 双层诊断严格归零。
- **验收命令**：`bash scripts/ci.sh` + `src/dom` & `src/core` 三后端 `check`+`test`。
- **进度量**：`m03-checks-open(down)`（初值 `4`：1.`CompactElementHost` 100% 命中与零注释断言；2.`RxListHost` 全 patch 变体与 LIS 最小搬移单测及浏览器断言；3.200 步确定性种子随机混合差分测试 + 开发诊断正负向校验；4.全量场景 `clear()`/`root.destroy()` 双层存活诊断严格归零与 `bash scripts/ci.sh` 全绿）。
- **量反映不了的完成条件**：零中间派生 `RxList` 分配；`R-03` 退休；全任务 `R-01`..`R-09` 与 3 份核心目标契约最终全检通过。
- **初始步划分**：
  - `M-03.1`：实现 `CompactElementHost`、`RxListHost`（全 patch 变体、LIS 最小搬移、行 `OwnerScope`、开发诊断顺序自检）与 `src/core/` 纯逻辑单测（含 LIS 与 `rx_list` 蓝图单测）。
  - `M-03.2`：在 `src/core_browser_test/` 补齐 100% `CompactElementHost`、混合行/嵌套 `RxList`、200 步确定性种子随机混合差分、开发诊断负向捕错与全部零残留断言，通过全部验收命令并标 `待审`。

## 7. 估算与硬预算

- **预计总圈数 `C = 6`**（`M-01`: 2 圈、`M-02`: 2 圈、`M-03`: 2 圈）。
- **估算假设与实测依据**：
  - 门禁验证单位成本已实测：`bash scripts/ci.sh` 实测 `662ms`（随着 `core_browser_test` 增长预计在 `2s–5s` 区间），MoonBit 三后端 `check`+`test`+`moon info` 实测 `2831ms`（Exp 1 v2）与 `1093ms`（Exp 3）。
  - 工作者每步墙钟与验收者每圈墙钟尚无本项目上一任务实测值，按假设估算：工作者每步 `3–6 min`、验收者每圈 `1.5–3 min`（含干净克隆、依赖链接与 `ci.sh` 执行）。
  - 下一次估算核对点：`M-01` 完成（第 2 圈结束）时按实测步/圈墙钟校验 `M-02`、`M-03` 估算。
- **硬预算**：
  - 付费验证上限：`0 美元`（来源：Task「价值判断」）。当前已用量：`0 美元`。
  - 无硬时间或圈数上限约束。
