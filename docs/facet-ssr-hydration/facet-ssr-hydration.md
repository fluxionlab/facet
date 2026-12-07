```text
status: 已完成
design-round: 2/3
cycle: 11/11
current-milestone: M-03
milestones: 3/3
risks: 5/5
progress: m03-checks-open(down): 5, 5, 4, 2, 0 || 5, 3, 2, 0 || 4, 2, 2, 0
reentries: 0
next-step: 无（M-01..M-03 全部已完成，全任务终验通过）
```

# facet 无虚拟 DOM 同构 SSR、Portal 与客户端游标认领 Hydration 设计文档

## 1. 背景与基线

- **任务来源**：队列 `/Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md` 中的 `Q-02`（P0），详见任务文件 `docs/facet-ssr-hydration/facet-ssr-hydration-task.md`。
- **基线 Git Revision**：`fb8bde78cc33b397f8863cd885ecfaf8aab91fb5`（`main` 分支；除本任务新建 `docs/facet-ssr-hydration/` 外工作树干净）。
- **基线仓库状态**：`Q-01` 已交付 `src/dom/`（`dom_js.mbt` + 非 JS 桩 `dom_stub.mbt` + 纯 MoonBit 谓词 `predicates.mbt`）、`src/core/`（宿主解耦 `ViewNode` 蓝图、全局静态级联 DSL、扁平 10 类 `Host`、纯 MoonBit 栈式 `Context[T]`、`LightBindingEffect`、`RetainedDiagnostics`、`lazy_component`/`lazy_component_with`）与 `src/core_browser_test/`；`src/ssr/`、`src/hydration/`、`src/ssr_hydration_browser_test/` 均未创建。
- **基线门禁实测**（证据：`docs/facet-ssr-hydration/evidence/d0/baseline-tri-backend.log`、`docs/facet-ssr-hydration/evidence/d0/slice-unit-costs.log`、`docs/facet-ssr-hydration/evidence/d0/static-checks.log`）：
  - `bash scripts/ci.sh` 全绿通过（5 次中位耗时 `0.790s`；MoonBit JS 单测 `1/1`，Headless Chromium `browser_smoke` `1/1` + `core_browser_test` `1322/1322`，总计 `1323/1323`）；
  - `./src/dom` 与 `./src/core` 在 `--target js` / `--target native` / `--target wasm-gc` 三后端 `moon check --deny-warn` 与 `moon test` 全绿（每后端 `23/23` 通过，5 次中位总耗时 `0.181s`），`src/core/pkg.generated.mbti` 跨三后端逐字节一致，且 `src/core/` 源码声明中 `0` 处 `extern "js"`；
  - `src/dom/pkg.generated.mbti` 已具备本任务所需的全部 DOM 原语与谓词（`get_element_by_id`、`document_body`、`query_selector`、`get_attribute`、`same_element`、`same_node`、`child_nodes`、`insert_before`、`remove` 等），无需修改 `src/dom/`；
  - 上游 `@delta`（只读）公开 API（`Runtime::untrack`、`without_owner`、`create_detached_scope`、`attach_probed_autorun_plain`、`diagnostics`、`Atom::peek`、`Computed::get`、`RxList::peek_array`/`peek_length`/`on_change`）完整支撑本任务，无对 `@delta` 的接口缺口。

## 2. 目标与完成定义

### 目标与编号要求映射

| 核心目标 / 编号要求 | 承重关系 | 确立方式 | 覆盖里程碑 |
|---|---|---|---|
| 核心目标 1（Portal 跨端与零泄漏） | — | 验收契约 1（A 类：三后端 `./src/core` 检查单测 + 真实 Chromium 断言 + 双层诊断归零） | `M-01`, `M-02` |
| 核心目标 2（无 DOM 三后端同构 SSR） | — | 验收契约 2（A 类：零 `extern "js"` 扫描 + 三后端 `check`/`test`/`moon info` `.mbti` 逐字节一致 + `@delta` 零残留） | `M-01`, `M-02` |
| 核心目标 3（客户端游标认领 Hydration 与漂移局部自愈） | — | 验收契约 3（A 类：真实 Chromium `same_element`/`same_node` 引用判等、交互增量一致性、漂移诊断自愈与双层零残留） | `M-01`, `M-02`, `M-03` |
| `R-01`（`Portal`、样式槽位与 `HydrateAdapter` 最小扩展） | 承重：核心目标 1 | 三后端 `./src/core` 检查单测、`core_browser_test` 与 `ssr_hydration_browser_test`、零 `extern "js"`/AOP 扫描 | `M-01` |
| `R-02`（`src/ssr/` 三后端无 DOM 同构零警告） | 承重：核心目标 2 | `rg` 零 `extern "js"`、`bash scripts/ci.sh` 与显式三后端 `check`/`test`/`.mbti` 对比 | `M-01`, `M-02` |
| `R-03`（元素/属性/class/内联 style/受控表单/转义/RAWTEXT） | 承重：核心目标 2 | `src/ssr/` 三后端单测矩阵 + `ssr_hydration_browser_test` 真实浏览器 DOM 解析核验 | `M-01`, `M-02` |
| `R-04`（边界注释契约/RxList/table/lazy/Portal/样式槽位/零残留） | 承重：核心目标 2 | `src/ssr/` 三后端单测矩阵 + `@delta` `diagnostics().is_clean()` 断言 | `M-01`, `M-02` |
| `R-05`（`hydrate_root` 主树与 Portal 游标认领零重建） | 承重：核心目标 3 | `src/ssr_hydration_browser_test/` 真实 Chromium `same_element`/`same_node` 引用同一性断言 | `M-01`, `M-02` |
| `R-06`（激活后全交互增量更新与卸载双层零残留） | 承重：核心目标 3 | `src/ssr_hydration_browser_test/` 真实 Chromium 全 Host 交互、同步重入自销毁与 `is_clean()` 断言 | `M-01`, `M-02` |
| `R-07`（结构化漂移诊断与游标处局部自愈重建） | 承重：核心目标 3 | `src/ssr_hydration_browser_test/` 真实 Chromium 漂移矩阵（诊断回调+局部自愈+兄弟 `same_element === true`+零残留） | `M-03` |
| `R-08`（`ssr_hydration_browser_test` 接入 CI 6 道门禁全绿） | 承重：核心目标 1, 2, 3 | `bash scripts/ci.sh` 全 6 道门禁 + 显式全子包检查单测 | `M-01`, `M-02`, `M-03` |
| `R-09`（严格改动范围、格式与 `.mbti` 零漂移） | — | `git diff --name-only fb8bde7..HEAD` 范围审计、`moon fmt --check`、`.mbti` 零 diff | `M-01`, `M-02`, `M-03` |

### 完成定义

全部 3 份核心目标验收契约通过、全部 5 项风险（`R-01`..`R-05`）状态为 `已退休`、全部 3 个里程碑（`M-01`..`M-03`）状态为 `已完成`、且最终全量门禁（含 `bash scripts/ci.sh`、显式三后端 `./src/core` & `./src/ssr` 检查单测与 `.mbti` 一致性、`./src/hydration` 检查、以及 `R-09` 范围审计）全部退出码 `0`。

## 3. 决定登记

### D-01：`Portal` 作为宿主解耦 `ViewNode::Portal(PortalBlueprint)` 纳入 `src/core/`

- **结论**：在 `src/core/` 新增 `PortalTarget`（`Element(@dom.DomElement)` | `ElementId(String)` | `Selector(String)`）、`PortalBlueprint`（`target`、`content`、`portal_key : String?`、`destroy_on_unmount : Bool`、`root_ref : Ref[Root]?`）与构造器 `portal` / `portal_to_element` / `portal_to_id` / `portal_to_selector`，及单一事实源键解析函数 `PortalBlueprint::resolve_export_key()`（优先级：`portal_key` 非空 → `ElementId` 非空 → `Element` 的非空 `id` 属性 → `Selector` 的简单 `#<id>` 裸 ID；均不满足返回 `None`）。客户端 CSR 挂载为 `PortalHost`（主树留 `<!--empty-->` 锚点并计入 `HostKind::EmptyHost`，不破坏 `HostKind` 既有 10 变体；内层持有独立 `Root` 并继承外层 `MountCtx.context_env` 与错误转发；当目标容器尚未连通时通过外层 `RenderGeneration::defer_until_attached` 桥接 `inner_root.notify_attach()`；`has_lifecycle_cleanup()` 返回 `true` 确保列表/分支卸载时执行 `inner_root.destroy()`，除非 `destroy_on_unmount == false`）。
- **理由**：与 `facet` 的宿主解耦蓝图一致，无需像原版 `axii` 在 `RenderContext` 上注入 `createPortal` 闭包或 `__axiiPortal` 标记；同时支持 `dom_stub` 三后端编译与无 DOM SSR 直接遍历。
- **证据位置**：`src/core/blueprint.mbt`、`src/core/root.mbt`、`src/dom/pkg.generated.mbti`、`docs/facet-ssr-hydration/evidence/d0/blueprint-callsites.log`。
- **被否的替代方案**：把 `Portal` 做成普通 `ViewNode::Component` 并在渲染闭包内用全局 `isHydrating()` 标志分支——缺点是无法在 SSR 中统一以静态模式匹配识别（必须引入魔数标志）且会污染组件渲染路径。
- **若错了的返工后果**：影响 `src/core/`、`src/ssr/`、`src/hydration/` 三处 Portal 接口，需同时修订三个包。

### D-02：面向 `Q-03` 强隔离并行 worktree 的纯数据样式收集槽位

- **结论**：在 `src/core/` 新增纯数据结构 `StyleSheetEntry`（`class_name : String`、`css_text : String`、`order_tier : Int32`、`order_sub : Int32`、`order_key : String`）与可选绑定槽位（`ElementBuilder::style_sheet(entry)`、`ElementBuilder::rx_style_sheet(getter)`/`rx_style_sheet_atom(atom)`，其 `class_name` 参与 CSR/SSR/Hydration 的统一 `ClassComposer` 类名合并），并提供支持受检错误通道与 `defer` 无条件恢复的同步栈式 `pub fn[R] with_ssr_style_sink(sink : (StyleSheetEntry) -> Unit, f : () -> R raise?) -> R raise?` 及 `pub fn emit_ssr_style(entry : StyleSheetEntry) -> Unit`（非 SSR 时为空操作零开销）。`src/ssr/` 的 `render_to_string` 自动为根树与每个 `Portal` 分桶建立独立样式收集桶，同时收集来自 `ElementBlueprint.style_sheets` 与 `emit_ssr_style` 的条目，按 `class_name` 去重、按 `(order_tier, order_sub, order_key, class_name)` 确定性排序、用 `\n` 拼接并通过受检 `assert_no_raw_text_terminator(..., "style")`（`raise SsrError`）守卫后写入 `SsrResult.styles` 与 `PortalSsrPayload.styles`。
- **理由**：队列 `Q-03`（`facet-content-style`）在独立并行 worktree 中运行且**严禁修改 `src/core/` 与 `src/ssr/`**；本设计通过纯数据值对象完成解耦，使 `Q-03` 的 `src/style/` 无需修改 `src/core/` 或 `src/ssr/` 即可同时通过声明式 `Modifier` 与命令式 `emit_ssr_style` 接入 SSR `styles` 输出。
- **证据位置**：`docs/facet-roadmap/facet-roadmap.md`（Q-03 边界）、`docs/facet-ssr-hydration/evidence/d0/blueprint-callsites.log`（全仓 0 处字面量构造 `ElementBlueprint`）。
- **被否的替代方案**：仅在 `SsrResult` 留空字符串 `styles: ""` 等 `Q-06` 再接线——会导致 `Q-03` 无法在独立 worktree 内验收“支持将使用到的样式规则同步汇入 SSR `styles` 输出”。
- **若错了的返工后果**：会阻塞下游并行任务 `Q-03` 或迫使打破 `Q-03` 的 worktree 隔离边界。

### D-03：SSR 与 Hydration 共享的 LL(1) 前缀无歧义边界注释契约与单源谓词（`c10` 复评统一修订）

- **结论**：利用 `facet` 蓝图驱动的自顶向下遍历优势，确立与 `create_root` 完全对齐的 SSR 边界标记文法，并在 `src/core/` 暴露单源纯函数供 `src/ssr/` 与 `src/hydration/` 复用：
  1. **文本单元（Normal 模式）**：非空文本统一输出 `<!--facet:t-->${escape_text(s)}<!--facet:/t-->`，空文本（含 `BoolText` 与空串 `AtomText`/`FunctionHost` 文本分支）输出 `<!--facet:0-->`；`hydrate_root` 线性剥离 `<!--facet:t-->`/`<!--facet:/t-->` 保留原 `DomText` 引用，或将 `<!--facet:0-->` 替换为绑定 `Text("")`。
  2. **RCDATA（`textarea`/`title`）与 RAWTEXT（`style`/`script`/`xmp`/`iframe`/`noembed`/`noframes`/`noscript`）**：不输出任何 `<!--facet:*-->` 或结构边界注释；RCDATA 仅做文本转义（`<textarea>` 正文若以 `\n` 开头则补发一个前导 `\n` 抵消 HTML5 §13.3 剥离）；RAWTEXT 强制执行大小写不敏感 `</<tag>`（后接空白、`/`、`>` 或串尾）防终止校验。
  3. **结构锚点与全 6 类宿主槽位 1:1 平衡括号文法（`c10` 运行期复评统一收敛）**：
     - 全框架在 `mount_view_hydrate` / `hydrate_children_into` 中存在**有限且封闭的 6 类宿主位闭合锚点**：`<!--root-->`（由 `finish_root` 界定容器首尾）以及 5 类内部宿主位闭合锚点；为彻底消除无开括号导致的嵌套/跨结构漂移越界与多处特例分叉（并正式补记 `c7` 引入的 `facet:r` 与 `c9` 引入的 `facet:d`），5 类内部宿主位闭合锚点在 Normal 模式下**全部**采用 1:1 平衡 LL(1) 开闭括号配对，配对映射表在 `src/core/` 作为单一事实源定义并由 `src/ssr/`、`src/core/`、`src/hydration/` 共享：
       - `Dynamic` 结构分支：`<!--facet:d-->` ↔ `<!--computed node-->`（元素内再尾随 `<!--facet:0-->`；文本快路径仍为无括号文本单元）；
       - `RxList` 非单元素行：`<!--facet:r-->` ↔ `<!--rx list item-->`（`ViewNode::Element` 行 100% 维持零注释 `CompactElementHost`，不输出任何开闭括号）；
       - `StaticArray` 非文本项：`<!--facet:a-->` ↔ `<!--array item-->`（`Text`/`BoolText` 项仍为直接文本单元）；
       - `Reusable` 内层槽位（仅未销毁时）：`<!--facet:u-->` ↔ `<!--reusable-->`；
       - `unhandledChild` 宿主槽位（元素/宿主位 `Fragment` 子项中引入 `<!--unhandledChild-->` 的全部 7 类分支：`StaticArray`、`Component`、`Reusable`，以及非元素父级下的 `Empty`/`AtomText`/`Dynamic`/`Portal`）：`<!--facet:c-->` ↔ `<!--unhandledChild-->`（继承外层 `anchor_label` 的 `Component` 不额外输出 `facet:c`）。
     - 其余静态/容器锚点保持不变：`Empty`（元素内）→ `<!--empty-->`；`Fragment`（元素内展平无注释；宿主位输出 `<!--fragment start-->` 并由外层平衡括号或 `<!--root-->` 界定）；`RxList` 列表尾 → `<!--rx list-->`（或外层 `anchor_label`）；`Portal`（主树留 `<!--empty-->`，分桶输出 `[content]<!--root-->`）；顶层末尾 `<!--root-->`。
     - **零残留与零热路径负担不变量**：全部 `<!--facet:*-->`（`facet:t`/`facet:/t`/`facet:0`/`facet:d`/`facet:r`/`facet:a`/`facet:u`/`facet:c`）均为 SSR 传输期边界标记，在 `hydrate_root`（匹配与自愈路径）全部剥离，激活后 DOM 中严禁残留任何 `facet:` 前缀注释；单元素 `RxList` 行（`CompactElementHost`）与普通静态元素保持零结构括号。
  4. **`<table>` 隐式 `<tbody>` 单源谓词**：在 `src/core/` 提供 `table_needs_tbody_wrap(children : Array[ViewNode]) -> Bool`（与 `axii` 对齐：当直接子项不含 `tbody`/`thead`/`tfoot`/`caption`/`colgroup` 且存在裸 `tr` / `RxList` / `Dynamic` / `StaticArray` / 穿透 `Fragment` 与 `ContextProvider` 的此类子项时返回 `true`）。SSR 对其输出显式 `<tbody>...</tbody>`，Hydration 对同一 `<table>` 进入该 `<tbody>` 游标认领，消除 HTML5 解析器自动补 `<tbody>` 导致的游标错位与 foster-parenting。
  5. **HTML 转义与受控表单序列化**：文本转义 `& < >`、属性转义 `& < > "`；`Computed` 在 SSR 中统一通过 `rt.untrack(fn() { comp.get() })` 获取最新值且零追踪订阅；`<textarea>` 的 `value` 序列化为转义正文；`<select>` 的单选/多选 `value`/`select_values` 沿 `SelectContext` 向下驱动 `<option>`（穿透 `<optgroup>`/`Fragment`/`StaticArray`/`RxList`/`Component`/`Dynamic`/`ContextProvider`，遇嵌套 `<select>` 重置）输出 `selected="true"` 且不在 `<select>` 自身输出 `value` 属性。
- **修订历史与理由（`c10` 复评）**：初版 `D-03` 未为复合宿主槽位定义开括号；`c7`（闭合 `DEF-04`）与 `c9`（闭合 `DEF-07`）先后仅对 `RxList` 非单元素行（`facet:r`）与 `Dynamic`（`facet:d`）引入局部开括号，导致 `c9` 检出同根因二次复现 `DEF-09`（其余 4 类非根宿主槽位无统一边界栈保护）。`c10` 独立评审裁定将全 5 类非根宿主槽位统一收口至单一事实源平衡括号表，一次封闭全部结构边界，同时不破坏单元素 `CompactElementHost` 零注释与既有 `CommentAnchorMissing` 契约（证据：`docs/facet-ssr-hydration/facet-ssr-hydration-review.md` `c10` 复评结论）。
- **理由**：自顶向下 LL(1) 文法彻底消除原版 JSX 底向上构建所需的 `tryClaimElement` 深度扫描与 `AXII_HYDRATE_DEFERRED`/`RECLAIM` 复杂补丁，天然防止相邻文本合并与兄弟节点窃取，且三后端无 DOM 依赖。
- **证据位置**：`src/core/host.mbt`、`src/core/rx_list.mbt`、`axii/src/ssr.ts`、`axii/src/hydration.ts`。
- **被否的替代方案**：在 `src/ssr/` 与 `src/hydration/` 各自手写一份标签分类或 `table` 包裹规则——违反项目原则 1（多副本漂移高发根因）。
- **若错了的返工后果**：SSR 与 Hydration 边界不匹配会导致大面积误报漂移或节点重建，影响 `M-01`–`M-03`。

### D-04：`LazyComponent` 的 SSR 同步 fallback 协议

- **结论**：在 `src/core/` 增加纯同步嵌套计数开关 `pub fn is_ssr_mode() -> Bool` 与支持受检错误通道的 `pub fn[R] with_ssr_mode(f : () -> R raise?) -> R raise?`（内部以 `defer` 无条件递减嵌套计数，确保无论正常返回或 `raise` 均恢复 `is_ssr_mode() == false`）。`LazyComponentWith::view` 在渲染闭包内当 `is_ssr_mode() == true` 时**严禁调用 `ensure_started`**、不分配 `tick` `Atom` 或监听器，直接返回 `ViewNode::Dynamic(fn() { self.fallback_view(err=None) })`；`src/ssr/render_to_string` 全程在 `with_ssr_mode` 与独立临时根 `OwnerScope`（退出时 `defer scope.dispose()`）内执行。
- **理由**：既保证 SSR 同步输出 fallback 且绝对不触发 `loader`、不泄漏 `@delta` 节点，又让 SSR 输出的 `ComponentHost` + `FunctionHost` 边界结构与客户端 `hydrate_root`（`Pending` 状态）的 Host 结构逐节点完全对齐，实现 fallback DOM 零重建认领，待 `loader` 异步 `resolve`/`reject` 后原位切换为真实组件。
- **证据位置**：`src/core/lazy.mbt:181-211`。
- **被否的替代方案**：在 `ViewNode` 新增 `Lazy` 变体重写 `lazy.mbt`——变动面更大且破坏 `Q-01` 已验证的 `LazyComponent` `ViewNode::Component` 封装与 `core_test.mbt` 模式匹配。
- **若错了的返工后果**：SSR 意外触发异步 loader 或导致 `hydrate_root` 无法认领 fallback DOM。

### D-05：`src/core/` 暴露最小 `HydrateAdapter` Trait，由 `src/hydration/` 承载完整游标认领与漂移自愈引擎

- **结论**：为保持单向包依赖（`src/hydration` → `src/core` → `src/dom`）且杜绝复制 10 类 `Host` 的运行期逻辑，`src/core/` 定义最小 `pub(open) trait HydrateAdapter`（涵盖 `claim_element`、`enter_element`、`exit_element`、`claim_text`、`claim_comment`、`resolve_portal_container`、`hydrate_portal`、`on_attr_drift`、`reconcile_rx_list_tail`、`finish_root` 等最小游标原语）与 `Root::hydrate_with(self, view, adapter)`；`MountCtx` 新增 `hydrate : &HydrateAdapter?`（CSR `create_root` 恒为 `None`，Hydration 完成后动态重算/列表 patch 亦为 `None`，稳态零额外开销）。`src/hydration/` 实现游标栈、元素/文本/注释认领、结构化 `HydrationMismatch` 诊断、局部自愈回退（对失配子树将 `hydrate` 切换为 `None` 原位重建并恢复兄弟游标）、容器首尾孤儿清理与公开入口 `hydrate_root(rt, container, view, options?) -> Root`。
- **理由**：激活后的 `Root` 与全部 10 类 `Host`（含 `CompactElementHost`、`RxListHost`、`ReusableHost`、`ComponentHost`、`PortalHost`）与 `create_root` 100% 共享同一套运行期实现与 `RetainedDiagnostics` 记账，同时保持 `src/core/` 零 `extern "js"` 且继续在 `native`/`js`/`wasm-gc` 三后端编译通过。
- **证据位置**：`src/core/host.mbt`、`src/core/rx_list.mbt`、`src/core/root.mbt`、`docs/facet-ssr-hydration/evidence/d0/static-checks.log`。
- **被否的替代方案**：在 `src/hydration/` 复制一套 `HydratedStaticHost` / `HydratedRxListHost` 等 10 个 Host——会制造 1500+ 行重复代码并破坏 `RetainedDiagnostics` 私有记账与 `Q-01` 已闭合的 `DEF-01`..`DEF-08` 生命周期不变量。
- **若错了的返工后果**：若 `HydrateAdapter` 原语粒度不合理，可能需在 `M-02`/`M-03` 微调 trait 方法签名；因 `M-01` 即竖切跑通，返工可控。

### D-06：Hydration 漂移诊断结构与游标局部自愈契约

- **结论**：在 `src/hydration/` 定义强类型 `HydrationMismatchKind`（`TextMismatch`、`EmptySentinelMissing`、`TagMismatch`、`AttrDrift`、`CommentAnchorMissing`、`OrphanNode`、`ListLengthMismatch`、`PortalTargetMissing`）、`HydrationMismatch` 结构体（`kind`、`expected`、`actual`）与 `HydrateOptions`（`portals : Map[String, @dom.DomElement]?`、`on_mismatch : ((HydrationMismatch) -> Unit)?`）。每次漂移同步触发 `options.on_mismatch`（若提供）并通过 `root.dispatch_error(...)` 上报；局部自愈规则如下：
  - **文本内容漂移 / `<!--facet:0-->` 缺失**：报告漂移，移除游标处失配文本单元（或失配节点），插入新 `DomText(expected)`（新节点身份）并推进游标，后续响应式更新绑定到新 `DomText`；
  - **元素静态属性 / `id` 漂移**（同标签命中）：保留元素实例身份，报告 `AttrDrift`，将客户端属性值覆写到该元素；
  - **带静态 `id` 元素前出现不同标签或错误 `id` 垃圾节点**：若当前游标节点本身不带该 `id` 且同父节点后方存在未认领的同标签同 `id` 元素，则报告漂移、移除游标至目标间的垃圾节点并认领该精确 `id` 元素（保身份）；否则（如当前节点带该 `id` 但标签错误）绝不窃取后方同标签兄弟，移除当前失配节点并在游标处以 `hydrate = None` 局部 CSR 重建该子树；
  - **无静态 `id` 标签失配**：绝不向前窃取后方同标签兄弟，报告 `TagMismatch`，移除当前游标节点并在游标处局部 CSR 重建；
  - **元素尾部孤儿与容器首尾孤儿**：`exit_element` 清理游标之后残留未认领 Element/Text 节点并报告 `OrphanNode`；`finish_root` 清理容器 `[first_node .. <!--root-->]` 区间之外的前导/尾随孤儿节点（保留带有 `data-facet-ssr` 属性的 `<style>` 标签供 `Q-03` 认领移交）；
  - **`RxList` 长度/结构漂移**：逐行认领至边界或列表结束；多余服务端行在到达 `<!--rx list-->` 前按平衡槽位深度清理并报告 `ListLengthMismatch`；不足行在 `<!--rx list-->` 前局部 CSR 补齐并报告 `ListLengthMismatch`；缺失 `<!--rx list-->` 或其它结构注释锚点时报告 `CommentAnchorMissing` 并原位补插锚点注释；
  - **全 6 类宿主槽位平衡边界自愈与有界契约（`c10` 复评明确）**：
    - `CursorFrame` 维护统一的通用平衡槽位边界栈（取代仅针对 `Dynamic` 的特例 `function_bounds`），统一托管全部 5 类内部宿主槽位（`computed node`、`rx list item`、`array item`、`reusable`、`unhandledChild`），配对根级 `finish_root` 覆盖全部 6 类宿主位闭合锚点；
    - 任一平衡宿主槽位内部发生结构增减、类型异构或嵌套子树漂移时，闭合该槽位时清扫游标至配对闭合锚点之间的全部残留节点并报告 `OrphanNode`，使紧随其后的全部未失配兄弟（无论是否带静态 `id`）100% 保持原 DOM 引用同一性；同时前瞻 `id` 搜索严禁穿透任何平衡槽位开括号与 `<!--fragment start-->`；
    - 若配对闭合锚点自身在服务端 HTML 中被删除（平衡深度扫描未找到配对闭合节点，即 `bound == None`），闭合时必须回退至普通 `CommentAnchorMissing` 路径在当前游标原位补插锚点，严禁吞噬后续兄弟节点；
    - 对于无宿主槽位边界的元素展平兄弟（同一 `Element` 下的普通静态兄弟元素或展平 `Fragment` 子项），遵循前述「带静态 `id` 前瞻清垃圾 / 无 `id` 绝不窃取后方同标签兄弟」契约，不扩大至无界启发式 diff。
- **理由**：完全覆盖原版 `ssrAdjudication*.spec.tsx` 与 `ssrHydrate.mismatch.spec.tsx` 核心自愈语义，避免静默错误绑定、边界注释残留或波及匹配兄弟节点，并预留 `Q-03` `<style data-facet-ssr>` 无闪烁认领兼容性。
- **证据位置**：`axii/__tests__/ssrHydrate.mismatch.spec.tsx`、`axii/src/hydration.ts`。
- **被否的替代方案**：遇任何漂移直接清空整个 `container` 全量重绘——违背 Q-02「在当前游标处局部自愈重建而不破坏相邻兄弟节点」的要求。
- **若错了的返工后果**：导致 `M-03` 漂移矩阵测试失败，需在 `src/hydration/` 内修正游标恢复逻辑。

### D-07：`render_to_string` 入口签名与 SSR `@delta` 零残留保证

- **结论**：在 `src/ssr/` 定义强类型受检错误与公开入口（避免 `abort` 跳过 `defer` 且无法在三后端单测与浏览器可执行套件中捕获验证零残留）：
  - `pub suberror SsrError { InvalidPortalKey(String); DuplicatePortalKey(String); RawTextTerminator(tag~ : String, payload_preview~ : String); UnsupportedRawTextChild(tag~ : String) }`（派生 `Eq`、`@debug.Debug`）；
  - `pub(all) struct PortalSsrPayload { html : String; styles : String }`
  - `pub(all) struct SsrResult { html : String; styles : String; portals : Map[String, PortalSsrPayload] }`
  - `pub fn assert_no_raw_text_terminator(payload : String, tag : String) -> Unit raise SsrError`
  - `pub fn render_to_string(rt : @delta.Runtime, view : @core.ViewNode) -> SsrResult raise SsrError`（同步提供便捷入口 `pub fn render_to_string_el(rt : @delta.Runtime, builder : @core.ElementBuilder) -> SsrResult raise SsrError` 与 `pub fn render_to_string_stateless(view : @core.ViewNode) -> SsrResult raise SsrError` —— 后者内部创建独立临时 `@delta.Runtime` 用于无外部信号纯视图树）。
  - 执行期全程嵌套在 `rt.untrack` + `with_ssr_mode` + `with_ssr_style_sink` + 临时根 `OwnerScope`（组件各自在其子 `OwnerScope` 内运行一次；`ContextProvider` 以 `(cp.push)(); defer { (cp.pop)() }` 保护；`use_effect`/`use_layout_effect`/`on_cleanup`/`Ref` 在 SSR 均不执行）中，并在各层 `defer` 块中无条件销毁临时 SSR `OwnerScope`、弹出全部 `ContextFrame` 与恢复 SSR 标志/样式桶；因全部入口与辅助包装器均贯通 `raise SsrError` / `raise?`（与 `@delta` `Runtime::untrack`/`with_scope`/`without_owner` 及 `src/core` `Context::with_value` 一致，证据：`evidence/d1/raise-defer-verification.log`），无论是正常返回还是因非法/重复 `portal_key`、RAWTEXT 终止序列或非法 RAWTEXT 子节点 `raise SsrError`，`defer` 均保证确定性执行，调用方捕获 `SsrError` 后可断言 `rt.diagnostics().is_clean()`、`is_ssr_mode() == false` 与 `Context::stack_depth() == 0`。
- **理由**：与 `facet` 显式传入 `@delta.Runtime` 的无全局隐式状态架构一致；在 `native`/`js`/`wasm-gc` 三后端均无任何全局状态污染。
- **证据位置**：`src/core/component.mbt`、`src/core/context.mbt`、`delta/src/core/pkg.generated.mbti`。
- **被否的替代方案**：不传入 `rt`、组件 SSR 时临时新建隐藏 `Runtime`——若组件内部将外部传入的 `Atom`/`Computed` 与 `ctx.runtime()` 混用（如 `computed(ctx.runtime(), ...)`），会造成跨 Runtime 信号失配。
- **若错了的返工后果**：会破坏组件在 SSR 与 CSR 间的同构代码复用，影响 `M-01`/`M-02`。

### D-08：公开 API 强类型具名化约定（对应 Task 降级分支）

- **结论**：受 MoonBit 静态类型系统约束，不强行模拟 TS 动态联合参数重载：
  - `Portal` 目标使用强类型 `PortalTarget` 枚举 + `portal_to_element`/`portal_to_id`/`portal_to_selector` 具名构造器；
  - `hydrate_root(rt, container, view, options? : HydrateOptions)` 采用可选结构体参数 `HydrateOptions::new(portals?, on_mismatch?)`；
  - 样式收集槽位采用纯数据 `StyleSheetEntry` 结构体与 `ElementBuilder::style_sheet` / `core::emit_ssr_style`。
- **理由**：完全符合 Task「价值判断—降级分支」与项目画像“编译期 100% 类型安全且直接体现在 `.mbti` 供 AI Agent 读取”原则。
- **证据位置**：`docs/facet-ssr-hydration/facet-ssr-hydration-task.md`（价值判断）。
- **被否的替代方案**：引入弱类型 JSON/字符串编码或 JS `Any` 包装——违背三后端同构与强类型原则。
- **若错了的返工后果**：无架构返工，仅涉及 API 命名微调。

## 4. 风险清单

| 编号 | 状态 | 不确定的量 | 依赖它的决定 | 消除方式与分支 |
|---|---|---|---|---|
| `R-01` | `已退休` | `src/core/` 与 `@delta` 是否具备无 `extern "js"` 三后端（`js`/`native`/`wasm-gc`）编译测试基础及全部所需 DOM/响应式原语（无需改动 `src/dom/` 与 `@delta`） | `D-01`, `D-05`, `D-07` | **立项期义务（已退休）**：`d0` 实测三后端 `./src/dom ./src/core` 全部 `23/23` 通过、`.mbti` 跨三后端逐字节一致、`src/core/` 零 `extern "js"`、`src/dom` 与 `@delta` 所需原语 100% 就绪（证据：`evidence/d0/baseline-tri-backend.log`、`evidence/d0/static-checks.log`）。 |
| `R-02` | `已退休` | `src/ssr/` 与 `src/core/` 的纯数据样式槽位能否在不修改 `src/core/`/`src/ssr/` 的前提下满足下游 `Q-03` 并行 worktree 接入，且不破坏既有 `ElementBlueprint` 调用点 | `D-02` | **立项期义务（已退休）**：`d0` 全仓扫描确认 `ElementBlueprint` 零外部字面量构造（证据：`evidence/d0/blueprint-callsites.log`），纯数据 `StyleSheetEntry` + `emit_ssr_style` 双向槽位可在 `M-01` 通过独立纯数据单测验证去重、排序、分桶与 RAWTEXT 防终止。 |
| `R-03` | `已退休` | `src/core/` 引入 `Portal` 与 `HydrateAdapter` 钩子后，是否引入 `core_browser_test` 退化、CSR 稳态额外分配或三后端 `.mbti` 分叉 | `D-01`, `D-05` | **已在 `M-01`（`cycle 4`）退休**：干净克隆 `/tmp/facet-ssr-accept-4`（提交 `2c557c9`）独立复验 `./src/dom ./src/core ./src/ssr` 三后端 `37/37` 通过、`.mbti` 跨三后端逐字节一致、`core_browser_test` 只读 `1322/1322` 零退化、`ssr_hydration_browser_test` `260/260` + 36 项额外衍生对抗断言全绿且双层存活诊断严格归零。 |
| `R-04` | `已退休` | 真实 Chromium HTML5 解析器对 `<table>` 隐式 `<tbody>` 与 `RxListHost` 零注释 `CompactElementHost`/嵌套 `RxList` 的游标认领是否存在错位或引用破坏 | `D-03`, `D-05` | **已在 `M-02`（`cycle 7`）退休**：干净克隆 `/tmp/facet-ssr-accept-7`（提交 `e52bb19`）独立复验 `<table>` 显式 `<tbody>`（裸 `<tr>`、裸 `RxList`、非单元素 `Fragment`/嵌套 `RxList` 行、显式 `<tbody>`/`<thead>`）与 2–3 层嵌套/宿主槽位空容器 `RxList`（`<!--facet:r-->` LL(1) 标记）全部 0 漂移、100% 引用保真、`CompactElementHost` 零行注释与全量 `push`/`splice`/`reorder`/`clear` 零错误零残留。 |
| `R-05` | `已退休` | 漂移局部自愈在复合边界（标签失配、带 `id` 前置垃圾节点、`RxList` 长度漂移、缺失结构锚点、同步重入自销毁）下是否误窃兄弟节点、残留边界注释或泄漏 Host/监听器 | `D-06` | **已在 `M-03`（`cycle 11`）退休**：干净克隆 `/tmp/facet-ssr-accept-11`（提交 `4350a55559901342afcd111417036da5592adca9`）独立复验全 5 类非根宿主槽位单源 1:1 平衡括号表与单一通用 `slot_bounds` 边界栈，覆盖全部 8 类 `HydrationMismatchKind`、`DEF-07`/`DEF-08`/`DEF-09` 回归（`ssr_hydration_browser_test` `721/721`）及 12 组 20 项未列出衍生对抗探针 `C11-1..C11-12`（`741/741` 全绿），通用 `has_prefix("facet:")` 零残留、兄弟引用 `same_element === true`、`CommentAnchorMissing` 不吞兄弟、全场景双层存活诊断 `is_clean() == true`。 |

## 5. 验收契约

本任务为准入分类 **A 类**，全部 3 条核心目标对应仓库内可执行命令与确定性断言：

### 验收契约 1（对应核心目标 1：`Portal` 跨端与零泄漏）

- **人口权威来源**：`src/core/` 三后端单测与 `src/ssr_hydration_browser_test/` 中全部 `Portal` 相关 Chromium 断言（覆盖目标元素/ID/选择器、`portal_key` 解析与非法空 key 报错、`destroy_on_unmount` `true`/`false`、祖先 `Context[T]` 透传、离线容器 `attach` 转发与双层诊断归零），以及 `src/core/` 全文件静态扫描；`src/core_browser_test/` 保持只读，仅作为零退化门禁同步通过。
- **信任基**：MoonBit 1.0 编译器（`js`/`native`/`wasm-gc`）、Playwright Headless Chromium DOM 运行时、`@delta.Runtime::diagnostics()` 与既有 `scripts/ci.sh` 门禁。
- **未知即失败**：任一目标后端编译/测试非 0 退出、任一 Chromium 断言失败或产出 `0` 断言、或 `RetainedDiagnosticsSnapshot::is_clean() == false` 均直接失败。
- **残余容忍**：`0`（卸载后存活残留 `0`、`src/core/` `extern "js"` 声明 `0`、既有 `core_browser_test` 退化 `0`）。
- **可执行命令与预期**：
  1. `for t in js native wasm-gc; do moon check --deny-warn --target "$t" ./src/dom ./src/core && moon test --target "$t" ./src/dom ./src/core; done` → 退出码 `0`、`0` 失败；三后端 `moon info --target "$t" ./src/core` 产出的 `src/core/pkg.generated.mbti` 逐字节一致。
  2. `! rg -n '^\s*(pub\s+)?extern\s+"js"' src/core` → 退出码 `0`（0 匹配）。
  3. `bash scripts/ci.sh` → 退出码 `0`，`core_browser_test` 与 `ssr_hydration_browser_test` 全绿。
- **资格化方式**：正向验证全量门禁全绿；负向验证（工作者交付前自查）临时跳过 `inner_root.destroy()` 确认双层诊断断言立即转红，还原后全绿。
- **立项真实切片运行实测**（证据：`evidence/d0/slice-unit-costs.log`、`evidence/d0/static-checks.log`）：
  - 切片：`./src/dom` + `./src/core` 三后端检查单测与 `core_browser_test` 基线；
  - 计数：三后端 `23` 通过 / `0` 失败 / `0` 未知；Chromium `1323` 通过 / `0` 失败 / `0` 未知；`extern "js"` `0` 处；
  - 单位成本（5 次中位）：三后端 `./src/dom ./src/core` = `0.181s`，全量 `bash scripts/ci.sh` = `0.790s`；实际处理成员数：5 次完整采样。

### 验收契约 2（对应核心目标 2：零 DOM 依赖三后端同构 SSR `render_to_string`）

- **人口权威来源**：`src/ssr/` 全部源码文件（静态零 `extern "js"` 扫描与三后端编译单测）以及 `src/core/blueprint.mbt` 中 `ViewNode` 全部 13 类变体（含新增 `Portal`）与全部绑定枚举（`AttrBinding`、`ClassBinding`、`StyleBinding`、`FormBinding`、`StyleSheetEntry`）的序列化测试人口。
- **信任基**：MoonBit 1.0 编译器（`native`/`js`/`wasm-gc`）、`@delta.Runtime::diagnostics()` 与 `scripts/ci.sh` 第 4 步自动三后端同构门禁。
- **未知即失败**：任一后端编译/单测失败、`src/ssr/` 出现任何 `extern "js"`、任一 `ViewNode` 变体未覆盖或三后端 `.mbti` 不一致、或单次 SSR 后 `@delta` 存在残留计数，均判失败。
- **残余容忍**：`0`（`extern "js"` `0`、警告 `0`、SSR 后 `@delta` 残留 `0`、跨后端 `.mbti` 差异 `0`）。
- **可执行命令与预期**：
  1. `! rg -n '^\s*(pub\s+)?extern\s+"js"' src/ssr` → 退出码 `0`（0 匹配）。
  2. `for t in js native wasm-gc; do moon check --deny-warn --target "$t" ./src/ssr && moon test --target "$t" ./src/ssr; done` → 退出码 `0`、`0` 失败；三后端 `moon info --target "$t" ./src/ssr` 产出的 `src/ssr/pkg.generated.mbti` 逐字节一致。
  3. `bash scripts/ci.sh` → 第 4 步自动检测到 `./src/ssr` 并全绿通过 `native` + `wasm-gc` 检查与单测。
- **资格化方式**：正向验证三后端全量单测与 `scripts/ci.sh` 全绿；负向验证（交付前自查）临时破坏 HTML 属性转义或 RAWTEXT `</style` 守卫确认三后端单测立即转红，还原后全绿。
- **立项真实切片运行实测**（证据：`evidence/d0/slice-unit-costs.log`）：
  - 切片：当前同构无 DOM 基线包 `./src/core` 三后端检查单测与 `scripts/ci.sh`；
  - 计数：`src/ssr/` 尚未创建（基线 `0` 通过 / `0` 失败 / `0` 未知，同构对照基线 `./src/core` 三后端 `23/23` 通过）；
  - 单位成本（5 次中位）：单同构包三后端检查+单测 `~0.181s`，全量 `bash scripts/ci.sh` `0.790s`；实际处理成员数：5 次完整采样。

### 验收契约 3（对应核心目标 3：客户端游标认领 Hydration 与漂移局部自愈）

- **人口权威来源**：`src/hydration/` 全部源码与 `src/ssr_hydration_browser_test/` 中覆盖全部 13 类 `ViewNode` 的匹配认领用例、交互增量更新用例、漂移注入与局部自愈用例、同步重入自销毁用例，以及 `R-09` 的 `git diff --name-only` 文件全集。
- **信任基**：真实 Headless Chromium（Playwright `scripts/browser-test.mjs`）DOM 实例引用判等（`same_element`/`same_node`）、`RetainedDiagnosticsSnapshot::is_clean()` 与 `scripts/ci.sh`。
- **未知即失败**：任一匹配场景 `same_element`/`same_node` 为 `false`、任一交互后 DOM 与 `create_root` 语义偏离、任一漂移未触发结构化诊断或破坏未失配兄弟节点引用、任一残留 `<!--facet:t-->`/`<!--facet:0-->`、任一卸载后双层诊断非零、或 `R-09` 越界改文件，均判失败。
- **残余容忍**：`0`（匹配场景意外重建数 `0`、卸载残留 `0`、范围外改动 `0`）。
- **可执行命令与预期**：
  1. `moon fmt --check ./src ./src/dom ./src/core ./src/ssr ./src/hydration ./src/core_browser_test ./src/ssr_hydration_browser_test` → 退出码 `0`。
  2. `moon check --deny-warn --target js ./src/hydration ./src/core_browser_test ./src/ssr_hydration_browser_test` → 退出码 `0`。
  3. `bash scripts/ci.sh` → 退出码 `0`，`node scripts/browser-test.mjs` 自动发现并运行 `browser_smoke`、`core_browser_test`、`ssr_hydration_browser_test` 均 `failed=0` 且 `passed > 0`。
  4. `git diff --name-only fb8bde7..HEAD` → 所有路径均位于允许前缀集合 `{src/core/, src/ssr/, src/hydration/, src/ssr_hydration_browser_test/, docs/facet-ssr-hydration/}`。
- **资格化方式**：正向验证真实 Headless Chromium 全量断言通过；负向验证（交付前自查）临时在 `claim_element` 改为新建元素或注释掉漂移上报确认 Chromium 引用同一性/漂移诊断断言立即转红，还原后全绿。
- **立项真实切片运行实测**（证据：`evidence/d0/slice-unit-costs.log`）：
  - 切片：`node scripts/browser-test.mjs` 真实 Headless Chromium 端到端运行器；
  - 计数：基线 `suites=2 passed=1323 failed=0`（`ssr_hydration_browser_test` 于 `M-01.1` 创建基础套件承载 `Portal` 浏览器断言，于 `M-01.2` 扩展 SSR/Hydration 断言）；
  - 单位成本（5 次中位）：`node scripts/browser-test.mjs` = `0.372s`，全量 `bash scripts/ci.sh` = `0.790s`；实际处理成员数：5 次完整采样。

## 6. 圈计划

### M-01：竖切片 — `Portal` + `src/core/` 最小接口扩展 + 端到端 SSR → 真实 Chromium 游标认领闭环

- **状态**：`已完成`
- **前置里程碑**：无
- **覆盖 Task 要求**：`R-01`、`R-02`、`R-08`（基础闭环）、`R-09`，以及 `R-03`/`R-04`/`R-05`/`R-06` 的核心竖切（HTML/SVG/void 元素、静态与响应式属性/class/内联 style、HTML 转义、文本边界 `<!--facet:t-->`/`<!--facet:/t-->`/`<!--facet:0-->`、`EmptyHost`、`AtomHost`、`ComponentHost`、`Context[T]`、`Portal`、纯数据 `StyleSheetEntry` 槽位与 RAWTEXT `</style` 防终止、`<!--root-->`）。
- **可观察结果**：`Portal` 在 `create_root`、`render_to_string`（分桶导出 `{ html, styles }`）与 `hydrate_root` 三路径全部跑通；`src/ssr/` 在 `native`/`js`/`wasm-gc` 三后端零警告零 `extern "js"` 编译并通过单测；`src/ssr_hydration_browser_test/` 在真实 Headless Chromium 验证主树与 `portals` 匹配路径 100% 保持 DOM 节点引用同一性、事件与 `Atom` 更新生效、卸载后双层存活诊断严格归零。
- **退休风险**：`R-03`
- **进度量**：`m01-checks-open(down)`（初值 `5`：
  1. `src/core/` `Portal` + `StyleSheetEntry` 槽位 + `LazyComponent` SSR 模式 + `HydrateAdapter` 钩子，三后端检查单测/`.mbti` 一致与 `core_browser_test` 零退化；
  2. `src/ssr/` 零 `extern "js"`、三后端 `check`/`test`/`.mbti` 一致、覆盖竖切节点/转义/样式槽位/`Portal` 分桶与 SSR 后 `@delta` 零残留；
  3. `src/hydration/` `hydrate_root` 主树与 `portals` 游标认领在真实 Chromium 保持 `100%` 节点引用同一性；
  4. 激活后点击/输入事件、`Atom`/`Computed`、`Context`、`Portal` 交互更新与卸载后双层诊断 `is_clean() == true`；
  5. `bash scripts/ci.sh` 全 6 道门禁含 `ssr_hydration_browser_test` 全绿且严守 `R-09` 范围）。
- **量反映不了的完成条件**：`src/core/` 与 `src/ssr/` 零 `extern "js"` 声明、`src/core/` 零 `PathContext`/AOP、`R-09` 文件范围零越界。
- **验收命令**：契约 1、2、3 全部命令（含三后端 `./src/core` & `./src/ssr`、JS `./src/hydration` & 浏览器套件、`bash scripts/ci.sh` 与 `git diff --name-only`）。
- **初始步划分**：
  - `M-01.1`：在 `src/core/` 实现 `Portal`（`D-01`）、纯数据 `StyleSheetEntry` 槽位与 `emit_ssr_style`（`D-02`）、`table_needs_tbody_wrap` 单源谓词（`D-03`）、`is_ssr_mode`/`with_ssr_mode` + `LazyComponent` SSR fallback（`D-04`）及 `HydrateAdapter` trait + `Root::hydrate_with`（`D-05`），补充 `./src/core` 三后端单测，并在允许目录 `src/ssr_hydration_browser_test/` 新建基础浏览器套件承载 `Portal` 完整 Chromium 用例（目标元素/ID/选择器、`Context` 透传、`destroy_on_unmount`、离线 `attach` 转发、卸载零残留），保持 `src/core_browser_test/` 只读且零退化通过，`m01-checks-open` 预期 `5 -> 4`。
  - `M-01.2`：创建 `src/ssr/`（竖切 `render_to_string` 与三后端单测）、`src/hydration/`（竖切 `hydrate_root` 游标引擎）并扩展 `src/ssr_hydration_browser_test/`（真实 Chromium 竖切端到端引用同一性、事件/`Atom`/`Context`/`Portal` 交互与双层零残留断言），`bash scripts/ci.sh` 全绿并标 `M-01` 为 `待审`，`m01-checks-open` 预期 `4 -> 0`。
- **估算圈数**：`3` 圈（2 步首做 + 1 圈对抗收敛预留）。

### M-02：完整同构 SSR 语义与全家族 Host 游标认领

- **状态**：`已完成`
- **前置里程碑**：`M-01`
- **覆盖 Task 要求**：补全 `R-03`、`R-04`、`R-05`、`R-06` 全部节点类型、受控表单、动态 Host、列表、表格、可复用子树与异步按需组件契约。
- **可观察结果**：`render_to_string` 与 `hydrate_root` 在全家族 13 类 `ViewNode`、受控表单（`<input>`/`<textarea>`/`<select>`/`<option>`/`<optgroup>`）、RAWTEXT（`<style>`/`<script>` 防终止）、`Fragment`、`StaticArray`、`FunctionHost`（文本原地复用 + 结构切换）、`RxListHost`（100% 零注释 `CompactElementHost` 行 + `<!--rx list item-->` 动态行 + 嵌套 `RxList` + `push`/`splice`/`reorder`/`clear`）、`<table>` 隐式 `<tbody>` 规避、`ReusableHost` 跨父搬移保留 DOM 引用与输入值、`lazy` fallback 认领与异步 resolve/reject 替换、以及同步重入自销毁场景下 100% 保持匹配节点引用同一性与双层诊断严格归零。
- **退休风险**：`R-04`
- **进度量**：`m02-checks-open(down)`（初值 `5`：
  1. 受控表单 `<input>`/`<textarea>`/`<select>`/`<option>` 与 RAWTEXT 防终止 SSR + Hydrate；
  2. `Fragment`（元素内展平 & 宿主位 `<!--fragment start-->`）、`StaticArray`、`FunctionHost` 双路径 SSR + Hydrate + 分支切换；
  3. `RxListHost`（`CompactElementHost` 零行注释 + 非单元素 `<!--rx list item-->` + 嵌套 `RxList`）与 `<table>` 显式 `<tbody>` SSR + Hydrate + 全量增删改重排；
  4. `ReusableHost` 认领与跨父搬移保值 + `lazy` SSR 零 `loader` 触发、fallback 认领与异步加载替换；
  5. 全场景同步重入自销毁与双层诊断 `is_clean() == true` + 三后端/`scripts/ci.sh` 全绿）。
- **量反映不了的完成条件**：`RxList` 单元素行在 SSR 与 Hydration 后均为零行注释 `CompactElementHost`（`active_hosts_of(CompactElementHost) == row_count`）；`lazy` 在 SSR 期间 `is_started() == false`。
- **验收命令**：契约 1、2、3 全部命令。
- **初始步划分**：
  - `M-02.1`：补全 `src/ssr/` 全部剩余节点与表单/RAWTEXT/`table`/`RxList`/`Reusable`/`lazy` 序列化逻辑及三后端单测矩阵，校验三后端 `check`/`test`/`.mbti` 一致与 `@delta` 零残留，`m02-checks-open` 预期 `5 -> 3`（确认 SSR 侧语义闭环）。
  - `M-02.2`：补全 `src/hydration/` 全家族 Host 认领与激活后增量更新支持，在 `src/ssr_hydration_browser_test/` 覆盖全部 5 项检查（含同步重入自销毁与双层零残留），标 `M-02` 为 `待审`，`m02-checks-open` 预期 `3 -> 0`。
- **估算圈数**：`3` 圈（2 步首做 + 1 圈对抗收敛预留）。

### M-03：Hydration 漂移诊断、游标处局部自愈重建与全任务终验

- **状态**：`已完成`
- **前置里程碑**：`M-02`
- **覆盖 Task 要求**：补全 `R-07`、`R-08`、`R-09` 及全任务最终核验。
- **可观察结果**：针对文本漂移、空文本哨兵缺失、标签失配（带/不带静态 `id`）、静态属性/`id` 漂移、前置垃圾节点、元素尾部与容器首尾孤儿节点（保留 `<style data-facet-ssr>`）、`FunctionHost` 分支漂移、`RxList` 长度与行结构漂移、结构锚点注释缺失、`Portal` 目标/内容漂移，均能触发结构化 `HydrationMismatch` 诊断并在当前游标处局部自愈重建；自愈后无残留 `<!--facet:*-->` 注释、后续响应式与事件更新正常、未失配兄弟节点 100% 保持原 DOM 引用同一性、全部场景卸载后双层诊断严格归零。
- **退休风险**：`R-05`
- **进度量**：`m03-checks-open(down)`（初值 `4`：
  1. 文本内容漂移、空文本哨兵缺失与静态属性/`id` 漂移诊断与局部自愈；
  2. 标签失配不窃取同标签兄弟、带 `id` 前置垃圾节点清理、元素尾部与容器首尾孤儿清理（保留 `<style data-facet-ssr>`）；
  3. `FunctionHost`/`RxList`/结构锚点注释缺失/`Portal` 漂移局部自愈与后续增量更新正常；
  4. 全任务三后端/Chromium/`R-09` 范围审计与全场景双层零残留终验全绿）。
- **量反映不了的完成条件**：所有漂移用例均通过正向（触发预期 `HydrationMismatch` 且自愈后更新生效）与兄弟引用保真断言，无任何 `facet:` 前缀残留边界注释（以通用前缀 `facet:` 机检，非手工白名单）；全 6 类宿主位闭合锚点统一由单源平衡槽位表与通用边界栈覆盖，既有 `CommentAnchorMissing` 与 `CompactElementHost` 零行注释不退化；且 `git diff --name-only fb8bde7..HEAD` 严格满足 `R-09`。
- **验收命令**：契约 1、2、3 全部命令（全任务最终核验）。
- **初始步划分**：
  - `M-03.1`：在 `src/hydration/` 完善 `D-06` 全部漂移检测、结构化诊断与局部自愈路径（含 `c10` 复评裁定的 `D-03`/`D-06` 全 5 类非根宿主槽位单源平衡括号与通用边界栈结构性收敛，一次闭合 `DEF-09` 全部 11 项失败并保持既有 `CommentAnchorMissing` 零退化），并在 `src/ssr_hydration_browser_test/` 对照 `ssrAdjudication*.spec.tsx` 与 `ssrHydrate.mismatch.spec.tsx` 建立完整漂移与兄弟引用保真测试矩阵，全量自查与门禁通过后标 `M-03` 为 `待审`，`m03-checks-open` 预期 `4 -> 0`。
- **估算圈数**：原估算 `2` 圈 → `c10` 复评按实测修正为 `4` 圈（`c8` 首做 + `c9` `DEF-07`/`DEF-08` 收敛 + `c10` 运行期复评 + `c11` `DEF-09` 结构性收敛与全任务终验）。

## 7. 估算与硬预算

- **预计总圈数 `C = 11`（原立项估算 `C = 8`，`c10` 运行期复评依据实测修正并保留旧值）**：
  - **分阶段实测与修正明细**：
    - `M-01`：预计 `3` 圈 → 实测 `4` 圈（`c1`–`c4`，含 `DEF-01`、`DEF-02`/`DEF-03` 对抗收敛与单一事实源收口）；
    - `M-02`：预计 `3` 圈 → 实测 `3` 圈（`c5`–`c7`，与预计完全一致）；
    - `M-03`：原预计 `2` 圈 → 修正为 `4` 圈（`c8` 首做 + `c9` 闭合 `DEF-07`/`DEF-08` + `c10` 运行期复评裁定全 5 类宿主槽位统一平衡边界 + `c11` `DEF-09` 最终收口与全任务终验）。
  - **本任务截至 `c9` 实测单位成本（参照 `Q-01` 基线）**：
    - 工作者首做步均值：`~15.4 min/步`（5 步：`17, 15, 11, 15, 19 min`，高于 `Q-01` `11.3 min/步`）；
    - 工作者对抗修复续做均值：`~6.3 min/轮`（4 轮：`5, 5, 6, 9 min`，高于 `Q-01` `4.0 min/轮`）；
    - 验收者独立干净克隆 + 对抗 Chromium 验证均值：`~6.3 min/圈`（9 圈：`6, 5, 6, 4, 5, 8, 5, 10, 8 min`）；
    - 本任务自动化门禁单次实测（`c9` 2018 断言规模）：全量 `bash scripts/ci.sh` 约 `~1–2s`。
  - **估算假设**：`c10` 将全 5 类非根宿主槽位统一收口至单一事实源平衡括号与单一 `slot_bounds` 边界栈，彻底消除“每圈暴露一类宿主槽位”的结构性根因，预计 `c11`（工作者 `~10–14 min` + 验收者 `~5–6 min`）一次完成 `M-03` 与全任务终验。
  - **下一次核对点**：`c11` 验收者对 `M-03` 独立终验时核对是否一次归零闭合。
- **用户硬预算**：
  - 付费验证硬预算上限：`0 美元`（来源：Task「价值判断」）；当前已用量：`0 美元`。
  - 时间与圈数：Task 未设定硬上限。
