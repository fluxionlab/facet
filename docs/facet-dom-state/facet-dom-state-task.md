<!-- generated-by: orchestrated-task | template-sha256: 3fd969da1032 | generated-at: 2026-12-07 -->
# facet 项目画像

## 1. 项目定位

`fluxionlab/facet` 是 FluxionLab 全栈与跨端技术栈的 L2 Web 前端与同构渲染框架（原 TypeScript 前端框架 `axii` 面向 Agent 时代的 MoonBit 1.0 全新重构演进版），直接建立在同组织已完成的 L0 无环增量响应式与集合代数内核 `fluxionlab/delta`（`@delta`）之上。

项目的核心架构方向是：**无虚拟 DOM（Zero-VDOM）、组件函数只执行一次（Run-Once）、拒绝编译器 AST 黑魔法与黑盒切面魔法的全局静态级联构建器 DSL，配合扁平无路径链表的 `Host` 体系与宿主解耦视图蓝图，同时打通客户端细粒度增量 DOM 更新（`create_root`）、零 DOM 依赖的多后端同构字符串序列化（`render_to_string`）以及保留真实节点引用同一性的游标认领激活（`hydrate_root`）**。

本仓库的权威工程规则为 `docs/agent-project-profile.md`（本文件）与统一门禁脚本 `scripts/ci.sh`。

## 2. 功能目标

### 长期产品目标与核心概念

1. **全局静态级联构建器 DSL 与显式组件组合（`ViewNode` 蓝图）**：
   - 采用全局纯静态 MoonBit 函数与 `..` 级联操作符构建 HTML / SVG / Fragment 视图（如 `div()..class("card")..rx_text(title)..on_click(handler)..children([...])`），**无需像原版 `axii` 那样通过每个组件的 `RenderContext` 注入专属 `createElement` 闭包**。
   - **纯函数组件 + 显式插槽与 `Modifier` 组合**：组件就是在一个独立子 `@delta.OwnerScope` 内只运行一次的普通 MoonBit 函数；组件扩展与定制统一通过语言原生的**具名可选视图插槽**（如 `header? : ViewNode`）与**零运行时开销的构建器修饰闭包**（如 `modify? : (ElementBuilder) -> Unit` / `.apply(modifier)`）表达，编译期 100% 类型安全且直接体现在 `.mbti` 接口签名中供 AI Agent 读取。
   - **构建与物化解耦**：调用构建器组装 `ViewNode` 时不在构造瞬间直接写死调用 `document.createElement`，从而保证同一棵组件视图树既可交给客户端 DOM 物化器挂载、也可交给无 DOM 的 SSR 序列化器输出 HTML、还可交给 Hydration 游标认领器原位绑定已有 DOM 节点。
2. **扁平化 Run-Once 全家族 Host 区间管理与 `@delta` 直驱更新**：
   - 移除原版为服务 AOP 与组件路径样式而贯穿全树的 `PathContext` / `hostPath` 祖先链表、`listenerBoundArgs` 与 `detachStyledChildren`，使所有 `Host` 结构彻底扁平化：
     - `StaticHost`：真实 HTML/SVG/Fragment 元素及静态/响应式属性、class、内联 style、受控表单值 `LightBindingEffect` 绑定。
     - `CompactElementHost`：单元素列表行零注释锚点快路径（无 `detachStyledChildren` 干扰，所有单元素列表行 100% 走此极速路径）。
     - `PrimitiveHost`：字符串/数值静态文本；布尔值渲染为空串 `""` 而非字面 `"false"`。
     - `EmptyHost`（`<!--empty-->` 注释锚点）、`StaticArrayHost`、`AtomHost`（直接绑定 `@delta.Atom[T]` / `@delta.Computed[T]` 文本或动态子树）、`FunctionHost`（响应式闭包子树与条件分支切换）。
     - `RxListHost`：**直接订阅 `@delta.RxList::on_change` 的 `ListPatch` 流**，维护行级 Host 数组与子 `OwnerScope`，无中间派生 `RxList` 分配，精准处理 `Splice`、`SetAt`、`Reorder`、`Clear`、`ReplaceAll` 并在诊断开启时自检 DOM 顺序不变量。
     - `ComponentHost`（关联独立子 `@delta.OwnerScope`，惰性分配 `use_effect` / `use_layout_effect` / `expose` / `on_cleanup` 容器）与 `ReusableHost`（跨父节点位置移动复用而不销毁内部状态）。
   - 组件基础设施：`Ref` / `RxRef`、`ContextProvider` / `create_context`、`Portal`（支持客户端目标容器挂载与 SSR 按 `portal_key` 分桶导出）、`lazy` 异步按需组件（SSR 同步输出 fallback，客户端激活后加载替换）。
   - 事件单次绑定语义：`on_*` 事件处理器在元素物化时通过 `addEventListener` 绑定一次（含 `eventAlias` 修饰别名），不做响应式重绑；事件名判定谓词全局唯一，避免误伤 `once` 等普通属性。
3. **无虚拟 DOM 服务端渲染（SSR）与游标认领激活（Hydration）**：
   - `render_to_string`（`src/ssr/`）：**零浏览器 DOM 依赖**的纯 MoonBit 同构序列化器（可在 `js`、`native`、`wasm-gc` 三后端运行），输出 `{ html, styles, portals }` 及精确边界注释（`<!--empty-->`、文本边界、`<!--rx list item-->`、`<!--root-->`），做好 HTML 属性与文本转义。
   - `hydrate_root`（`src/hydration/`）：在真实浏览器中按游标顺序认领服务端产出的已有 DOM 节点（匹配成功时 100% 保持原 DOM 元素引用同一性，不销毁重建），挂接事件与 `@delta` 响应式订阅；遇到 SSR/CSR 内容漂移时记录诊断并按契约在游标处局部自愈重建。
4. **与组件路径完全解耦的内容寻址样式引擎（`css(...)`）**：
   - `src/style/`：**零 DOM 依赖、与组件层级路径零耦合**的内容寻址样式规则序列化器（53 位确定性哈希类名 `axs-...`、数值单位自动补全、`&` 嵌套伪类/子选择器展开如 `&:hover`、`@media` 媒体查询、`@keyframes` 动画、确定性级联排序），解决内联 `el.style` 无法表达伪类与媒体查询的问题。
   - `src/style_dom/`：浏览器端轻量 `<style>` 标签引用计数注入、动态响应式样式更新，以及 SSR `<style data-facet-ssr>` 在 Hydrate 阶段的无闪烁认领移交。
5. **响应式 DOM 几何与交互状态封装**：
   - `src/dom_state/`：绑定 `@delta.OwnerScope` 自动清理的 `RxDOMRect`、`RxDOMSize`（`ResizeObserver`）、`RxDOMScroll`、`RxDOMFocus`、`RxDOMHover`、`RxDOMIntersection`（含 `ref` 在两个非空元素间直接切换时先解绑旧元素的防泄漏保护）。

### 明确的非目标（首期边界）

- **明确废弃原版 `axii` 的 Component AOP 切面机制**：不实现 `as="name"` 内部节点命名、`$child:$inner:prop` / `_use` 字符串键值穿透覆写、`prop:` / `$self:` 前缀属性拆分、每组件 `createElement` 闭包劫持或 `PathContext` 组件路径选择器。组件定制一律通过显式具名可选参数、视图插槽与类型安全的 Builder `Modifier` 闭包完成。
- **不内置 `Form` 表单聚合组件**：原版 `Form.tsx` 基于弱类型 `RxMap<string, any>` 且无任何内核特权；在 MoonBit 下表单状态由用户态强类型 `struct`（`Atom` / `Computed` / `RxList`）直接配合原生 HTML `<form>` / `<input>` / `<textarea>` / `<select>` 的响应式 `value` / `checked` / `selected` 属性绑定表达（或由外部库基于公开 `create_context` + `OwnerScope::on_cleanup` 自行构建）。
- 首期不实现流式分块 SSR（`render_to_stream`）与应用业务状态自动脱水/注水协议。
- 不内置路由库、异步请求管理库或具体视觉主题组件库；不引入 JSX 编译器或自定义 AST 宏。

## 3. 技术目标

1. **热路径零冗余分配与极致存活内存控制**：
   - 元素构建、单属性/文本更新（`LightBindingEffect`）与 `RxListHost` 行级增删移为高频热路径；禁止为静态属性创建闭包，禁止在 `Host` 上携带祖先路径链表，禁止在无副作用的小组件上预分配空集合，所有单元素列表行 100% 走无注释节点的 `CompactElementHost`。
   - 诊断与 `O(N)` 列表顺序校验必须置于开发诊断开关之后，关闭时仅付一次布尔判断开销。
2. **双层存活诊断严格归零**：
   - 同时维护 `facet` 自身的 `RetainedDiagnostics`（存活 Host 按类型计数、存活 `LightBindingEffect` 计数、存活样式表引用计数与 DOM 监听器计数）与底层 `@delta.Runtime::diagnostics()`。任何组件树或动态长列表在 `clear()` / `root.destroy()` 后，两层存活计数必须全部归零。
3. **跨后端编译约束**：
   - 全仓所有前端包在 `--target js` 下必须零警告通过静态检查与单元测试，并通过真实 Headless Chromium（Playwright）DOM 行为、事件、Hydration 节点引用同一性及随机差分 Fuzz 门禁。
   - 零 DOM 依赖的同构子包（`src/ssr/`、`src/style/`）必须同时在 `--target native`、`--target js`、`--target wasm-gc` 三后端全部编译零警告并通过测试，确保未来 `axiom` 原生后端可直接调用 `facet` 执行服务端渲染与样式收集。
4. **自有框架协同原则**：`fluxionlab/delta` 是我们自己的底层响应式框架。若发现 `@delta` 缺少支撑某项核心特性的公开原语，严禁在 `facet` 内用轮询、全量重算或脆弱黑科技强行绕过，应直接提出对 `delta` 的明确接口需求。

## 4. 代码职责

为支持并行 `worktree` 开发且杜绝 MoonBit 包级 `moon.pkg` 与 `pkg.generated.mbti` 合并冲突，仓库按单向无环子包划分：

- `moon.work` 与 `moon.mod`：工作区与模块元数据（模块名 `fluxionlab/facet`，`source = "src"`，`preferred_target = "js"`，经 `.deps/delta` 本地工作区引用 `fluxionlab/delta`）。
- `src/dom/`（`fluxionlab/facet/dom`）：`--target js` 下的浏览器 DOM / SVG / Comment / DocumentFragment / Event / Observer `extern "js"` 最小绑定层与全局唯一的事件名/属性分类谓词；不耦合上层组件概念。
- `src/core/`（`fluxionlab/facet/core`）：全局静态 `ViewNode` 级联构建器 DSL（含显式 `Modifier` 扩展机制）、扁平化全家族核心 `Host`（`StaticHost`、`CompactElementHost`、`PrimitiveHost`、`EmptyHost`、`StaticArrayHost`、`AtomHost`、`FunctionHost`、`RxListHost`、`ComponentHost`、`ReusableHost`）、`LightBindingEffect`、`Ref`/`RxRef`、`Context`、`Portal`、`lazy`、`create_root` 及 `RetainedDiagnostics`。
- `src/ssr/`（`fluxionlab/facet/ssr`）：**纯 MoonBit 无 DOM 依赖（三后端同构）**的 HTML 转义、边界注释生成、`Portal` 分桶与样式收集、`render_to_string`。严禁在此包出现 `extern "js"`。
- `src/hydration/`（`fluxionlab/facet/hydration`）：客户端游标推进、边界注释认领、漂移检测自愈、`Portal` 容器认领激活与 `hydrate_root`。
- `src/style/`（`fluxionlab/facet/style`）：**纯 MoonBit 无 DOM 依赖（三后端同构）**的内容寻址样式规则序列化（53 位确定性哈希、`&` 伪类/子选择器、`@media`、`@keyframes`、单位补全与稳定排序）；严禁包含 `extern "js"`。
- `src/style_dom/`（`fluxionlab/facet/style_dom`）：`--target js` 浏览器端 `<style>` 标签引用计数挂载卸载、响应式动态样式类切换与 Hydrate 阶段 `<style data-facet-ssr>` 无闪烁认领移交。
- `src/dom_state/`（`fluxionlab/facet/dom_state`）：`RxDOMRect`、`RxDOMSize`、`RxDOMScroll`、`RxDOMFocus`、`RxDOMHover`、`RxDOMIntersection` 响应式几何与交互状态封装。
- `src/fuzz/`（`fluxionlab/facet/fuzz`）与 `src/*_browser_test/`（`pkgtype(kind: "executable")`）：随机差分 Fuzz 生成器与在真实 Headless Chromium 中执行的端到端测试套件。
- `src/`（根包 `fluxionlab/facet`）：统一对外门面（Facade），重导出子包核心类型与 DSL 构建函数。
- `scripts/ensure-deps.sh`、`scripts/browser-test.mjs`、`scripts/ci.sh`：工作区依赖链接、Headless Chromium 测试运行器与一键全量门禁。

## 5. 编码与修改原则

1. **分类谓词单一事实源**：诸如事件属性名识别、布尔/空值文本归一化、HTML 转义规则、样式哈希算法等跨 CSR / SSR / Hydration 共用的规则，必须在唯一权威位置定义并复用，严禁复制多份导致两端行为分叉。
2. **修一类而非修一处**：修复边界输入或区间锚点错误时，同步检索全仓所有同类 Host 分支（如 `EmptyHost`、`FunctionHost`、`AtomHost`、`RxListHost`、`ReusableHost` 在根级、Fragment 内、嵌套 `RxList` 内的表现），并补充可确定性重放的回归或 Fuzz 用例。
3. **生成文件纪律**：所有 `pkg.generated.mbti` 由 `moon info ./src` 自动生成并提交 Git 跟踪，严禁手工编辑；每次代码变更后执行 `moon info ./src && moon fmt ./src` 并核对接口 diff。
4. **只读外部仓库纪律**：`/Users/camus/Work/axii/axii`（原版 TS 实现参考）与 `/Users/camus/Work/fluxionlab/delta`（上游响应式内核）对本仓库严格只读，严禁修改这两个目录中的任何文件。

## 6. 调研入口

- **本仓库权威规范**：`docs/agent-project-profile.md`、`AGENTS.md`、`scripts/ci.sh`、`scripts/browser-test.mjs`。
- **上游 `@delta` 公开接口契约（严格只读）**：
  - `/Users/camus/Work/fluxionlab/delta/src/pkg.generated.mbti`（顶层门面）
  - `/Users/camus/Work/fluxionlab/delta/src/core/pkg.generated.mbti`（`Runtime`、`OwnerScope`、`Atom`、`Computed`、`EffectHandle`、`attach_probed_autorun`、`RetainedDiagnostics`）
  - `/Users/camus/Work/fluxionlab/delta/src/list/pkg.generated.mbti` 与 `/Users/camus/Work/fluxionlab/delta/src/patch/pkg.generated.mbti`（`RxList::on_change`、`ListPatch`、`ReorderInfo`）
- **原版 `axii` 行为语义参考（严格只读；忽略其中与已废弃 Component AOP / `PathContext` 相关的逻辑）**：
  - `/Users/camus/Work/axii/axii/AGENTS.md`（性能热路径、内存诊断与 Fuzz 纪律）
  - `/Users/camus/Work/axii/axii/src/`：`createHost.ts`、`StaticHost.ts`、`RxListHost.ts`、`ComponentHost.ts`（仅参考生命周期、`ReusableHost` 与惰性槽位，忽略 `<!-- generated-by: orchestrated-task | template-sha256: 3fd969da1032 | generated-at: 2026-12-07 -->
 AOP 解析）、`FunctionHost.ts`、`AtomHost.ts`、`LightBindingEffect.ts`、`DOM.ts`、`ssr.ts`、`hydration.ts`、`Portal.tsx`、`styleSerialize.ts`（仅参考规则展开、单位补全与 53 位内容哈希，忽略组件路径选择器）、`styleCascade.ts`、`reactiveDOMState.ts`、`retainedObjectDiagnostics.ts`
  - `/Users/camus/Work/axii/axii/docs/ssr-support/`（SSR 与游标认领 Hydration 设计契约）
  - `/Users/camus/Work/axii/axii/__tests__/`（重点参考 `render.spec.tsx`、`rxListHost.spec.tsx`、`rxListFuzz.spec.tsx`、`component.spec.tsx`、`contentAddressedStyles.spec.tsx`、`portal.spec.tsx`、`reactiveState.spec.tsx`、`ssrAdjudication*.spec.tsx`、`fatalBugs*.spec.tsx`）

## 7. 测试与运行环境

- **工具链环境**：执行命令前设置：
  ```bash
  export PATH="$HOME/.moon/bin:/Users/camus/.nvm/versions/node/v26.11.1/bin:$PATH"
  ```
- **标准门禁命令（可作为 A 类可执行验收契约）**：
  ```bash
  bash scripts/ci.sh
  ```
  `scripts/ci.sh` 自动完成以下 6 道门禁：
  1. `bash scripts/ensure-deps.sh`（幂等建立 `.deps/delta` 与 `.deps/playwright` 链接，兼容主仓库、隔离 worktree 与 `/tmp` 干净克隆）；
  2. `moon fmt --check ./src`（源码格式零偏差）；
  3. `moon info ./src` + `git diff --exit-code -- 'src/*.mbti' 'src/**/*.mbti'`（公开接口摘要零未提交漂移）；
  4. `moon check --deny-warn --target js ./src`（全仓 JS 目标零警告静态检查），并对存在的无 DOM 同构包（`src/ssr`、`src/style`）额外执行 `--target native` 与 `--target wasm-gc` 的 `--deny-warn` 检查及单测；
  5. `moon test --target js ./src`（Node 环境下快速执行全部 MoonBit 单测与快照测试）；
  6. `node scripts/browser-test.mjs`（编译 `src/` 下所有 `pkgtype(kind: "executable")` 的 `browser_*` / `*_browser_test` 套件并加载进**真实 Headless Chromium（Playwright）**执行真实 DOM 断言、事件派发、Hydration 节点引用同一性校验与销毁零泄漏验证）。
- **并发与隔离说明**：每次 `browser-test.mjs` 运行均拉起独立无头 Chromium 内存页面后立即关闭，不占固定端口、不依赖外部数据库或网络，支持多个并行 `worktree` 同时无锁执行 `bash scripts/ci.sh`。
- **既有失败处理**：任务开始前先运行 `bash scripts/ci.sh` 确认基线；严禁注释失败用例、放宽 `--deny-warn` 或在 `browser-test.mjs` 中跳过真实浏览器校验。

## 共享规范

### 这个任务怎样执行

本任务由一个常驻的**主 agent** 和按需启动的**子 agent** 完成。主 agent 负责立项、派发、回答工作者的问题、执行独立评审与验收者的结论；它不写产品代码，不判定任何成果是否完成，也不审查自己的设计。子 agent 有三种角色，每个子 agent 的上下文与主 agent 和其它子 agent 隔离：

| 角色 | 寿命 | 读什么 | 写什么 | 结论约束谁 |
|---|---|---|---|---|
| 工作者 | 一步（一次工作会话能完成的量），同一步内可被续用 | 本文件、设计文档、验收记录、`next-step` | 代码、检查点提交、`evidence/cycle-<c>/`、验收记录末尾的「工作者提案」 | 无；由验收者判定 |
| 验收者 | 一圈，每圈新起 | 本文件、设计文档、验收记录、最后提交的干净克隆 | 验收记录四个常设段落、进度量、里程碑状态 | 主 agent 与工作者 |
| 独立评审 | 一次调用，每次新起 | 本文件、设计文档、账本、验收记录、运行记录 | 评审账本、设计中受修正的段落、状态头 | 主 agent |

子 agent 之间只通过本文件与下列流程文件交接；主 agent 派发时只传本文件路径、角色名与步或圈的编号，不传自己的预期或结论。子 agent 执行自己的角色段；其它角色段说明别的角色会怎样处理它的产出，可以参考。任务无人值守：用户的决定在生成时写入 Task，终止时交回用户。

本文件分四类内容：**固定约束**任何角色都不放宽；**交接与账目**是角色之间的接口，连同「设计文档要求」「评审条件」与各角色段的步骤，按原文执行；**概念**是判断用的定义，按原文适用；**方法与经验**写目的与做法，另一种做法更能达到同一目的时可以改用，偏离者在运行记录写明目的怎样仍被满足，由下一个独立角色按目的核对。

### 固定约束

1. **核心目标与质量不变。** 核心目标的结果与质量标准（错误定义、应覆盖对象、残余容忍）、标「承重：核心目标 n」的编号要求、用户明确的范围、权限、资源约束与硬预算、项目权威规则，任何角色都不放宽。证明方法、附加完成条件、决定、风险、进度量、估算与圈计划可依据证据修正（独立评审修正方案、证明方法、计划与估算；验收者在本圈换量、确认契约定义缺陷、按概念 4 取舍编号要求的证明方法）。修正不得靠删去应覆盖的对象、放宽残余、扩大信任基或隐藏失败取得通过。
2. **判断不由被判断的角色做。** 评判自己的成果或自己提出的方法时会偏向方便的结论，与能力无关。因此：工作者不判定自己的成果完成；验收者不信任工作者的结论，自己取得进度数字；主 agent 不审查自己的设计、不对自己的计划判停止或再设计，这些判断交独立评审；验收者与独立评审写要达成什么，不替工作者设计实现；提出证明方法的角色先用实验证明它；作出继续判断的角色写下下一圈可二元判定的预期与预计投入，下一个独立角色先核对。
3. **验收与评审的结论对主 agent 有约束力。** 验收者判「不接受」时主 agent 不得放行；独立评审判「停止尝试」「不可实现」「再设计」时主 agent 照办。主 agent 对结论有异议时，只能带新证据再起一次独立评审，不能自行改判。理由：主 agent 是设计与计划的作者，它能绕过判定者时独立判断只剩形式。
4. **未知不冒充通过，失败不被隐藏。** 判定器识别不了的成员判未知并失败；原因未查明的失败在取得基线证据前按阻塞处理（独立评审按「复评与停止」结束调查的历史失败除外）；无法判断是否阻塞时按阻塞处理；受验证错误影响的通过结论须重新验证。
5. **用户的决定不由循环代做。** 价值判断（残余容忍、抽样策略、付费上限、范围判定、降级分支）只来自 Task。未规定的事项依据任务目标、项目原则与证据决定并记录理由。不扩大授权、不提高硬预算，执行会突破硬预算的工作前停止尝试并记录已用量。继续确实需要改变用户目标、质量、授权或硬约束时停止尝试，写明约束、证据与建议交负责人。
6. **主 agent 的权限边界。** 主 agent 可以：写设计与计划、派发与续用子 agent、回答工作者的问题、按独立评审的结论修订设计、记录与报告。主 agent 不可以：写产品代码或测试、代替验收者运行验收并宣布通过、改变验收者或独立评审的结论、在没有独立评审的情况下改变冻结项（决定 `D-n`、验收契约、里程碑划分、`C`、停止）。回答工作者问题时产生的新决定，按「对话边界」登记。
7. **子 agent 的寿命与隔离。** 工作者按步起，一步结束必须有检查点提交；验收者每圈新起；独立评审每次调用新起。同一工作者只在同一步内、因验收不接受而续用。验收者与独立评审不读工作者的对话记录，不读主 agent 的推理，只读文件。同一时刻一个任务目录只有一个子 agent 在写。
8. **派发前状态落盘。** 主 agent 每次派发前用 runner 写好状态头；每个子 agent 把结论写进自己负责的文件，不只放在返回值里。主会话中断后，新的主 agent 读本文件「主 agent」段、状态头与运行记录最后一条即可继续，不依赖旧会话的上下文。
9. **产品结果优先。** 流程文件服务于交付。记录写结论、证据位置与下一步；不为证明没有改动什么而计算哈希、封存清单或复述未变化的状态与计数。
10. **各角色使用本文件**，不自行同步其它版本；用户明确要求迁移时，保存旧任务、状态与证据，记录修订范围，从指定恢复点继续。

### 交接与账目

#### 文件

- 设计文档：`docs/facet-dom-state/facet-dom-state.md`，开头是状态头。
- 评审账本：`docs/facet-dom-state/facet-dom-state-review.md`，跨轮追加，不覆盖。
- 验收记录：`docs/facet-dom-state/facet-dom-state-acceptance.md`，每圈覆盖，保留四个常设段落（见「验收者」）。
- 运行记录：`docs/facet-dom-state/retro.md`，每轮追加一条（见「运行记录」）。
- 证据目录：`docs/facet-dom-state/evidence/`。runner 写的快照在 `evidence/snapshots/<标签>/`（立项 `design-d<d>`，再入 `design-r<n>`，复评 `review-c<c>`，工作者修订决定 `work-c<c>`）；立项与再设计的实验输出放 `evidence/d<d>/`，每圈的运行输出放 `evidence/cycle-<c>/`。
- 可执行参考：`docs/facet-dom-state/reference/`。

#### 状态头与 runner

设计文档开头维护状态头，字段与取值固定，各角色与项目工具按原样读取：

```text
status: 立项中 | 实现中 | 已完成 | 停止尝试 | 不可实现 | 协议失败
design-round: d/3
cycle: c/C
current-milestone: M-xx
milestones: <已完成数>/<总数>
risks: <已退休数>/<总数>
progress: <进度量名>(<down|up>): v0, v1, ...
reentries: n
next-step: <验收者或独立评审接受的下一步；立项通过时由独立评审写 M-01 的第一步>
```

账目由 `prompt/skill/cycle.mjs` 维护，不手改数字；runner 只记录事实，不判断进展，不触发任何动作：

```bash
node prompt/skill/cycle.mjs docs/facet-dom-state state set <key> <value>      # 改一个状态头字段
node prompt/skill/cycle.mjs docs/facet-dom-state snapshot design-d<d>         # 改写设计前存快照
node prompt/skill/cycle.mjs docs/facet-dom-state diff design-d<d-1>           # 上一快照与当前设计的差异
node prompt/skill/cycle.mjs docs/facet-dom-state ledger add <id> <blocking|note|out-of-scope> <攻击对象> <后果或内容>
node prompt/skill/cycle.mjs docs/facet-dom-state ledger set <id> <open|closed|rebutted|note> [说明]
node prompt/skill/cycle.mjs docs/facet-dom-state progress append <value>      # 记录本圈实测值
node prompt/skill/cycle.mjs docs/facet-dom-state progress redefine "<量名>(<down|up>)" <value>  # 换量，旧序列保留在 || 之前
node prompt/skill/cycle.mjs docs/facet-dom-state cycle advance                # c 加一
```

脚本不可用时，手工完成同样的更新并在 `retro.md` 记一行原因。

- `d` 由独立评审在结论为「需要修订」时增加。首次立项第三次修订仍未通过时以 `协议失败` 交回用户，这是本文件唯一的计数终止。
- `c` 由验收者在一圈结束时增加；运行期复评作出结论也计一圈，再设计不另加。
- `C` 是预计总圈数，由立项给出、独立评审依据实测修正并保留旧值；到达它不触发动作。
- `progress` 记录进度量的实测序列；换量用 `progress redefine`，旧序列保留，不跨口径比较。
- `next-step` 是下一步工作的唯一权威；验收记录的「下一步要达成的结果」是它的展开。

里程碑状态只有：`开放`、`待审`（工作者已取得通过证据，等待验收）、`已完成`（验收者独立复验通过）。

#### 派发与 brief

主 agent 派发子 agent 时，brief 只含四项：本文件的仓库相对路径；角色名（工作者、验收者、独立评审）；步编号或圈编号（独立评审写进入方式：首次立项的评审、运行期复评）；一句「按本文件『<角色>』段执行」。brief 里不写主 agent 对结果的预期、对缺陷的猜测、对验收结论的期望。验收者核对的预期从验收记录读，工作者的任务从 `next-step` 与验收记录读。理由：子 agent 拿到派发者的假设时倾向于把它确认回来。

主 agent 在派发时按「模型放置」为该角色指定模型与强度，记入运行记录。

#### 对话边界

- 工作者可以向主 agent 提问并等待回答；主 agent 依据 Task、设计与项目规则回答。回答只是澄清时，记入运行记录；回答构成新决定时，主 agent 在设计「决定登记」追加 `D-n` 并记录依据；回答会改变冻结项（已有决定、验收契约、里程碑划分、核心目标的确立方式）时，主 agent 不直接回答，先起独立评审，按其结论回答。
- 同一步内工作者的多个问题都触及冻结项时，后续问题可以交给同一次在途的独立评审续答；这属于同一次调用，不另起评审，也不另计圈。理由：该评审已经读过本步的证据，续答的成本远低于新起一次评审。
- 主 agent 可以向同一步内运行中或已结束的工作者追加要求，内容限于验收记录「下一步要达成的结果」与「未闭合缺陷」的转述。
- 验收者与独立评审在运行中不与主 agent 对话，只在执行资源不可用而需要主 agent 处理环境时报告资源阻塞。
- 执行环境不支持提问并等待回答时的降级方式：工作者把问题写进运行记录并结束本步，主 agent 把回答写进 `next-step` 后重新起工作者。

#### 资源等待不结束轮次

本轮必需验证（工作者或验收者按本文件规定要运行的验收命令与契约运行）因测试或运行资源暂不可用而未运行或中断时，子 agent 在当前会话内等待，资源可用后继续；不得因等待结束会话、增加 `d` 或 `c`，或判定任务失败。优先使用项目已有的排队机制。等待工具单次返回或排队命令超时不代表等待结束：检查原进程，仍在排队或运行则继续等待，已退出则重新排队。本任务自己的运行环境停止时，恢复它是本轮工作。上游依赖未发布、权限未批不是资源等待，是风险清单的条目。用户明确停止或宿主强制中断时，在 `retro.md` 保存当前轮、已完成工作、等待资源、进程与待执行命令；恢复后核对状态并继续同一轮。等待受用户硬预算约束，耗尽时按概念 7 停止尝试。

#### 运行记录

每轮在 `retro.md` 追加一条，只写：轮次与角色；使用的模型与强度；结论；对上一轮预期的逐条核对（命中、未命中或无法判断，及证据位置）；本轮写下的预期与预计投入；偏离某项做法时目的怎样仍被满足；证据位置；本轮用量（执行环境报告的 token 或费用；没有时写「无」）；活动墙钟；下一步。主 agent 回答工作者的问题也记一条（问题、回答、是否构成决定）。不复述未改变的状态、计数与历史。

任务终止时主 agent 补充总结，只记可核对事实：终止状态与原因；立项轮数、圈数与各里程碑最终状态；预期核对的命中情况；账本中阻塞问题、注意事项、驳回与转换为风险的数量；再入次数与原因；实现缺陷与验证缺口数、逃逸类别分布、各「机制·模块」与完成的结构性修改；进度量完整序列；主干既有缺陷及登记；对编号要求的全部取舍、理由与证据位置；各角色的用量合计与实测单位成本（每步工作者墙钟、每圈验收墙钟、复评次数与圈数之比，供下一个任务估算引用）；人工介入次数；对协议的改进建议（最多三项，附证据）。

#### 缺陷卡片

每个实现缺陷在验收记录中写一张卡片：现象、证据、根因机制（取词表）与模块（项目的规范模块根，副本跨模块时写「跨模块」）、能否在任务基线上复现、逃逸证明、逃逸类别、同类普查、补救、阻塞判断与依据；保留当前里程碑的全部卡片。项目画像有「缺陷复盘协议」时用画像的词表与工具。逃逸证明：在修复前的代码上运行工作者声称通过的验收命令与最近的既有测试，记录是未执行、看不到失败、失败被忽略，还是没有相关测试。逃逸类别与补救：

- **A 验证体系缺陷**（验证未执行、被跳过、看不到失败，替身或夹具与真实实现不一致，判定器定义缺部分）：修复验证机制本身，不只增加一个用例。
- **B 用例不足**（机制正常，缺维度或实例）：以判定器列出全部同类实例，扩展模型、参考函数或输入生成器。
- **C 其他**（设计未定义该行为、缺陷在第三方或框架）：写明需要的再入或上游修复。

默认机制词表：

| 机制 | 含义 |
|---|---|
| 多副本漂移 | 同一事实或规则在两处以上实现或读取，副本之间出现差异 |
| 手工注册表遗漏 | 手工维护的列表、映射、分支或白名单漏项 |
| 跨边界丢字段 | 值在跨越边界（接口、序列化、进程、存储映射、工具输入输出）时丢失或被错误转换 |
| 状态模型缺维度 | 状态模型缺少状态或维度，或把两个状态混为一个 |
| 异步竞态 | 顺序或交错问题：竞态、更新丢失、过期闭包、乱序事件 |
| 生命周期未闭合 | 资源、订阅、租约、计时器或操作没有释放，或没有到达终态 |
| 失败通道丢失 | 错误被吞掉、没有传播、没有呈现，或被错误分类 |
| 性能放大 | 工作量被放大：每次变更全量重建、平方级循环、无界增长 |
| 上游契约不符 | 对外部服务或依赖契约的假设与实际不符 |
| 配置接线 | 配置、环境、构建常量、依赖或进程入口接线错误 |
| 第三方缺陷 | 缺陷位于第三方或框架包内 |
| 其它 | 以上都不是；必须写明理由，下一验收可以重新归类 |

### 概念

1. **主张的三种性质。** **决定**（方案、事实归属、顺序、接口、取舍）靠论证加同一轮的最小验证实验确立，实验运行真实代码路径，手工转写源码逻辑的模型不算；**全称性质**（全部、每个、任一）靠契约中的判定器在真实人口上运行确立；**语义性质**（只能靠判断的类别）靠 Task 声明的固定人口、抽样策略与通过标准确立。每种用足够的最便宜证据。
2. **判定器。** 三部分：**人口**从结构性权威派生（类型、符号引用、注册表、生成物、文件全集、语法树节点种类全集），在契约中命名，不以本任务改动的文件为人口；**归类带未知分支**，不能识别或需要判断而未判断的成员判未知并失败；**信任基**写明接受而不证明的前提，只允许平台有文档的语义和仓库中已在运行的门禁。手写清单、选定模式检索、选定探针与阅读审阅都不是判定器。缺三部分之一是契约定义缺陷，修正是补全定义并重跑人口，不是补列成员或写法。固定的是应覆盖对象的定义与权威来源，不是某次枚举的行号。
3. **返工检验。** 主张在实现期被证伪会导致重做已完成里程碑、改变方案或跨里程碑接口、执行或撤销不可逆操作、或突破用户明确的硬约束时，才必须在立项期关闭；其余由所在里程碑的验收发现。立项期答不了的量写成风险：该量、依赖它的决定、每种结果预先决定的分支，排进最早的里程碑。
4. **核心目标与编号要求。** 核心目标是任务存在的理由，任一条不成立即任务失败。编号要求描述范围与验收约束；其中的结果、质量与明确约束按固定约束 1 处理，证明方法与附加要求可依据证据取舍：验收者可在本圈取舍并写入验收记录，影响整体方案、验收方法或工作组织的交独立评审，由独立评审把取舍后的口径、理由与证据位置写入设计中该要求下；非核心要求不可达时按 Task 的降级分支。
5. **实现缺陷与验证缺口。** 实现缺陷：要求交付的产品能力或对象不符合设计中有效的要求或 Task。验证缺口：验收方法、辅助检查器、可执行参考或证据不足以支持结论；它们本身是 Task 要求交付的对象时，其错误是实现缺陷。两者补救不同。
6. **阻塞问题**（独立评审审设计时用）。须同时写明攻击的对象（某条 `D-n`、某份契约的字段、某条 `R-n`、某条编号要求的确立方式、某个里程碑的划分或顺序）和后果（返工检验的四种返工之一；某条核心目标不可达；与 Task 明文约束或项目权威规则冲突；或关键技术主张没有验证或验证不真实）。缺一项的是注意事项，记入账本（`note`），不阻塞，不写入设计。已写明理由的取舍与范围判定只凭新证据重开。
7. **继续、停止尝试、不可实现与协议失败。** 继续：存在有依据、值得执行的下一步。停止尝试：找不到这样的下一步，或硬预算已耗尽；不等于不可实现。不可实现：有目标层面的证据证明某条核心目标在明确约束下不可达；实现失败、估算被超过、进度量不动、再入多次都不够。协议失败：首次立项修订三次仍未通过，交回用户澄清任务定义。
8. **阻塞的缺陷。** 验收者对每个缺陷与失败判断是否阻塞当前里程碑，在卡片写明依据。**阻塞（范围内）**，满足任一项：使核心目标、Task 编号要求（按经取舍的口径）或当前里程碑某条结果不成立，或所在内容正是它们要求创建、修改或修复的对象；由本任务的改动造成；位于本任务为当前里程碑新建或修改的产品内容中。**不阻塞（范围外）**：写出核对过的要求句子与不符的理由，按项目画像的缺陷复盘协议登记（缺陷条目、仍失败检查的 owner 与期限、后续 issue），不成为完成条件。**分配**：阻塞的缺陷默认是当前里程碑的完成条件，结果依赖它或独立评审确认时可分配给后续里程碑或独立 issue；已完成的里程碑不重新打开。**原因未定位的失败**：在不含本任务改动的基线检出上以同一机器与配置执行同一检查，出现一次即判不阻塞并登记；达到分支上的次数仍不出现或尚无基线结果时按阻塞处理。代码阅读、`git blame` 与单独重跑通过都不是基线运行或环境证据；只在负载或特定交错下出现的竞态是代码缺陷。

### 方法与经验

每条写目的与做法；另一种做法更能达到同一目的时可以改用，在运行记录写明目的怎样仍被满足。

**最小验证实验。** 目的：判断要能被下一个角色复核，关键技术主张错了会在实现期返工。做法：判断优先用源码、现有测试、实际命令或实验；属于立项期义务的主张由写入它的角色同一轮用实验证明并引用输出，无法执行时不写入设计。

**引入或改写证明方法时，先证明它能拒绝要拒绝的失败。** 目的：判定器能拒绝失败，它的通过才有意义；提出方法的角色最难看出自己方法的漏洞。做法：写进设计前在真实代码路径上运行，负例优先用历史缺陷卡片，在每一条通过路径上各试一次；核心目标本身陈述判别力时做全量资格化，变异算子集从权威来源派生；其它契约做一次正向与一次负向对照。

**全称主张的确立时机。** 目的：立项不必建完判定器，但要证明它能在真实人口上运行并知道成本。做法：立项期只要求定义与一次真实切片上的计数和单位成本，归零是实现期的工作；违反会阻塞的全称编号要求同样写明确立方式。

**竖切。** 目的：尽早在真实路径上取得计数，暴露不能渐进完成的主张。做法：每个里程碑是可运行、可验收的系统状态；第一个里程碑消除最高的风险，在一个真实切片上端到端跑通；先竖切再扩人口，不接受先横向建完一层的计划。

**步的大小。** 目的：工作者的上下文和一次会话的可靠长度有限，一步太大会在中途丢失工作或退化。做法：每步以一次工作会话能完成为限（项目画像另有说明时按画像），写明可二元判定的完成条件；每步结束有检查点提交；一个里程碑由若干步组成，步在验收记录「下一步要达成的结果」中列出。一步的预期返工成本低于一次验收的固定成本（建干净环境与运行测试道的时间）时，与相邻的步合并，不单独验收；拆步的理由是一步失败时的返工代价，不是便于逐项核对。

**同类一次处理。** 目的：一个根因只花一圈。做法：问题写明根因与检查范围，范围内全部同类由判定器列出并一次处理；同类按被违反的规则认定，不按写法或位置。

**单一陈述与可执行参考。** 目的：一个事实写在两处就会分歧；文字写的精确规则会成为下一轮的攻击对象。做法：设计只陈述当前结论，每个决定、事实或规则只在一处；过程写入 `retro.md`，实验输出放 `evidence/`；精确行为（分类、取值表、逐条规则）交给 `reference/` 下的可执行参考作为唯一权威。

**设计范围与转换为风险。** 目的：立项既不因范围扩大而无法通过，也不搁置解决不了的问题。做法：范围以 Task 的编号要求和明文约束为界；新对象只在缺少它会使某条要求的验收条件不能达成时纳入；范围外发现记入账本（`out-of-scope`）并按概念 8 登记；分析解决不了的阻塞问题转为写明里程碑、分支与触发条件的风险后闭合，属于立项期义务的不得转换。

**进度量。** 目的：让当前里程碑剩余的工作可见；它不是目标，涨落不触发动作。做法：选随剩余工作变化的量，判定器建成后以首次计数换量；量反映不了的完成条件在里程碑下逐条列出、验收逐圈核对；它们占剩余工作的主要部分，或量已到终点仍有工作时，换量。不以重算口径制造进度。

**估算。** 目的：给判断进展一个参照。做法：以一圈实际处理的成员数与测得的单位成本估算，写明假设与下一次核对点；单位成本优先取项目画像或本项目上一个任务终止总结中的实测值（每步工作者墙钟、每圈验收墙钟、复评频率），没有实测值时写明是假设；估算被实测推翻时由独立评审修正方法或计划，不以旧估算为理由删减要求。复评时读设计中历次的 `C` 与里程碑预计结束圈、验收记录中缺陷卡片的「机制·模块」、进度量换量的次数：预计结束圈反复后移而剩余圈数不减少、同一机制累计多张缺陷卡片、同一里程碑内多次换量，都说明完成条件与推进方式需要重新审视。这些是供判断的信息，不是触发动作的条件。

**可核对的预期。** 目的：检验上一次判断是否可靠。做法：作出继续判断的角色写一到三条可二元判定的预期与预计投入，下一个独立角色先逐条判命中、未命中或无法判断；读历次核对时，把推进剩余工作的预期与门禁类预期分开看；用时低于预计而主要预期未命中，不算投入预计准确。

**交给验收前先自查。** 目的：自己能发现的缺陷不留给验收，否则晚一圈才被发现，还多一次完整核验。做法：每次交给验收前（不只是标 `待审` 时），用不由自己挑选的输入检验本轮成果，例如从契约的人口权威派生、不在本轮改动目录内的变体，或以往卡片中的缺陷形态；应失败时失败，还原后通过；发现的缺陷本轮修复。

**每一步交出一个能被判断的成果。** 目的：验收和复评只能判断已经做出来的东西。做法：完成「下一步要达成的结果」再结束；提前结束时写明具体阻塞及其证据；用时低于预计、写给验收者的复评条件都不是结束的理由。卡住时先向主 agent 提问，不自行猜测或停下。

**验收的范围。** 目的：完整核验是每圈最大的固定成本，重复运行不增加信息。做法：验收者复验受本圈改动影响的验收命令与判定器，以及可能受影响的已完成里程碑，其余按风险抽查；本步没有改动可执行代码（只改文档、登记、清单）时，不建干净环境、不运行测试道，只核对受影响的契约与记录；工作者标 `待审` 时执行该里程碑的全部验收命令与契约；同一圈完整核验只运行一次，失败后修复再跑的是下一圈的工作。工作者在检查点也只运行受影响的道，完整命令集只在准备标 `待审` 时运行一次。

**复现与结构性修改。** 目的：同一机制反复出现说明原因在结构上，逐个修实例下一圈还会出现。做法：本圈卡片与当前里程碑既有卡片的「机制·模块」相同时，验收者对其全部卡片做逃逸证明与同类普查，判断原因是否在结构上（同一事实有多个副本、写者或推导位置；缺少权威来源、类型化载体或统一的参考函数），写入卡片。在结构上的，下一步做出使该机制不能再发生的修改，作为当前里程碑的完成条件。标准：事实只剩一个写者和一个推导位置；结构性质由判定器机检，只识别已列出形式的检查不算；用一个从人口权威派生、不在工作者目录内的变体核验，以第二条路径加回时变红。用未列出的写法核验，是为了证明修改在结构上而不是一份名单，不是要求判定器拒绝任何可以构造的写法：在开放的文本人口上总能构造出新的写法，以此为完成条件没有终点。验收者新构造的写法没有掩盖当前树中的任何成员时，记录该写法并交独立评审处置，不作为不接受的理由。

#### 复评与停止

目的：进展停滞时由独立角色回到用户目标，判断推进方式出了什么问题、怎样继续最有价值。

**何时复评。** 进展明显低于预期、上一圈预期未兑现且原因不在下一步可修复的局部、反复返工、方案被证伪、进度量失真或已到终点仍有范围内义务、同类失败反复出现、估算不再可信、主 agent 想改变冻结项或判停止时，起独立评审。仍有未完成项、局部计数改善或没有新缺陷本身不足以支持继续。

**怎样复评。** 依据整个任务的实际执行、成果、失败和投入回答两个问题：**当前的完成条件是否仍能以有界的工作达成？按它继续推进，是否仍是达成任务目标的合理投入？** 两个问题都成立时才写下一步。理由：对开放人口上的判定器，更窄的下一步永远存在，它的存在不是继续的依据；要看的是同一机制累计的缺陷卡片与圈数、完成条件被改写的次数、当前树中是否仍有成员被判定器的缺口掩盖。先读历次预期的核对结果。重新考虑方案、工作组织、验收方法、附加要求、进度量和估算；历史方案、结论与继承义务都是证据，不预设仍然正确，判断不限于本次差异或当前里程碑。上一次复评写下的处置方式与预先登记只约束主 agent 的派发，不限定本次复评的提问范围：本次从任务目标重新提问。分清已实际执行与仅被派发的动作：关键动作未执行时先诊断执行障碍。多次再入既不是自动停止也不是自动续跑的理由。

**继续时。** 说明当前方法为何仍有效或应修正什么，写明具体下一步、依据、可二元判定的预期（一到三条）与预计投入。完成条件不能以有界的工作达成时，在固定约束 1 允许的范围内改写它：替换证明方法，或把尚未构造的写法这类开放残余按概念 8 登记为独立事项交项目跟踪；只收紧判定器规则而保留无界条件的下一步，不算修正。上一次的预期没有兑现时，先说明原因及这次依据有何不同。独立评审可直接修正计量、估算和计划，实质技术再设计交主 agent（再设计），只修改受新证据影响的部分。

**替换证明方法与附加要求。** 独立评审可撤销不必要的附加要求、替换失效的证明方式、调整里程碑归属，按它保障的结果与质量判断必要性。替换后仍须覆盖原对象、满足原残余容忍，新方法先证明能拒绝要拒绝的失败；取舍写入设计并保留旧结果及理由。原因未明、当前未再现的历史失败，可依据已有调查结束调查、不再阻塞，保留失败事实与未知原因，不写成已修复。

**停止与记录。** 找不到有依据且值得执行的下一步时停止尝试，保存成果、失败方法、剩余工作和恢复所需条件；只有目标层面的证据才判不可实现（概念 7）；超过 `C` 不是停止的理由。

### 设计文档要求

设计文档是立项的产物，也是独立评审与各角色的共同依据；七部分各只陈述当前结论，保持一次能读完的篇幅。

1. **背景与基线**：与任务有关的事实及其证据；任务开始时的 Git revision、工作树状态与相关的已有测试结果。
2. **目标与完成定义**：逐项对应 Task 的核心目标与编号要求并写明怎样确立；经取舍的要求写取舍后的口径、理由与证据位置。完成定义：全部核心目标的契约通过，全部风险退休，全部里程碑 `已完成`。
3. **决定登记**：只保留一个方案，编号 `D-01..D-n`，每条写结论、理由、证据位置、被否的替代方案和若它错了的返工后果；主 agent 回答工作者问题产生的决定同样登记。被驳回过的异议记一行结论，再次提出须有新证据。
4. **风险清单**：编号 `R-01..R-n`，每条写不确定的量、依赖它的决定和消除方式；属于立项期义务的须在立项期退休。
5. **验收契约**：每条核心目标一份。字段：人口的权威来源；信任基；未知即失败；残余容忍（从 Task 抄录）；资格化方式；一次真实切片上的运行：通过、失败、未知的计数及清单位置，单位成本，实际处理的成员数。单位成本由实际处理的样本测得（不少于 5 个取中位，人口不足时全查）。A 类契约是既有测试、旅程与门禁的命令清单及预期结果。C 类契约写固定人口、抽样策略、吞吐估算与裁定记录位置。
6. **圈计划**：里程碑 `M-01..M-N` 按依赖顺序编号，每个写可观察的结果、覆盖的 Task 要求、前置里程碑、验收命令、退休的风险、进度量、估算圈数及依据、量反映不了的完成条件，以及初始的步划分（按「步的大小」）；第一个里程碑是竖切片并退休最高风险。
7. **估算与硬预算**：`C` 按「估算」给出；用户明确给定的费用、时间或圈数限额单独列明来源和已用量，不随估算上调。

### 评审条件

目的：用设计产物的状态定义「可以开始实现」，不用评审是否还有意见定义。独立评审只审决定、风险、契约、编号要求的确立方式与圈计划，不审实现细节。**通过**的四个条件，全部满足即通过：

1. 设计中没有未反驳的阻塞问题（概念 6）。
2. 每条核心目标有验收契约，字段齐全，残余容忍与 Task「价值判断」一致；涉及全体对象且违反会阻塞的编号要求写明确立方式。
3. 每份契约在真实切片上运行过一次，有计数与测得的单位成本；未验证的部分列为风险。圈数估算使用这些数字并标明假设，硬预算与估算分开。
4. 风险清单中每条风险有消除方式，按返工检验属于立项期义务的已退休；第一个里程碑是竖切片。

---

## 任务：响应式 DOM 几何与交互状态工具集（src/dom_state）

### 背景

- 本任务为队列 `/Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md` 中的 **Q-04（`facet-dom-state`）**，依赖已合入的 Q-01（`src/dom/`、`src/core/`）与 Q-02（`src/ssr/`、`src/hydration/`），与 Q-03（`src/style/`、`src/style_dom/`）及 Q-05（`src/fuzz/`）在各自隔离 worktree 中并行推进。
- 语义参考为严格只读的原版 TypeScript 框架 `/Users/camus/Work/axii/axii/src/reactiveDOMState.ts` 与 `/Users/camus/Work/axii/axii/__tests__/reactiveState.spec.tsx`；严禁修改 `/Users/camus/Work/axii/axii` 与 `/Users/camus/Work/fluxionlab/delta`。
- 当前代码基线核实（commit `ef73bd8bd91ab757f9316477c686aed642779763`，分支 `facet-dom-state`）：
  - `src/dom_state/` 与 `src/dom_state_browser_test/` 尚未创建；
  - `src/core/` 已公开 `Ref[T]`、`RxRef[T]`、`ElementBuilder::ref_el` / `rx_ref_el` / `apply_fn`、`ComponentHost` 独立子 `@delta.OwnerScope` 生命周期（卸载时按顺序执行 cleanup → `detach_own_refs` → `comp_scope.dispose()`）以及 `RetainedDiagnostics`；
  - `@delta.Runtime` 已提供 `on_cleanup`、`on_change`、`autorun`、`Atom::new_with_eq` 及 `Runtime::diagnostics()`，在 `OwnerScope::dispose` 中先于 owned atoms 销毁之前执行 `on_cleanup`（LIFO）再释放全部 owned signals，完全支撑自动清理与销毁重置为 `None`，无需改动 `fluxionlab/delta`；
  - `src/dom/` 的 `DomElement` 在 JS 后端（debug 与 release）均为不透明句柄且不暴露 `ResizeObserver` / `IntersectionObserver` / `getBoundingClientRect` / `scroll*` / `window` 等扩展原语；因并行 worktree 强隔离严禁改动 `src/dom/` 与 `src/core/`，`src/dom_state/` 须在自身包内完成 JS DOM 互操作封装与独立诊断计数；
  - 基线 `bash scripts/ci.sh` 全 6 道门禁通过（3 个真实 Chromium 套件共 2,044 个断言通过、0 失败）。

### 核心目标

1. **通用响应式 DOM 状态基座与 `@delta.OwnerScope` 自动生命周期（`src/dom_state/`）**：建立统一的响应式 DOM 状态基座，支持绑定到当前活跃 `@delta.OwnerScope` 自动清理、通过 `ElementBuilder`（`rx_ref_el` / modifier）或直接 `ref` 回调绑定 DOM 元素，并在 `ref` 从一个非空元素直接切换到另一个非空元素而不经过 `None` 时严格先解绑旧元素的全部监听器/Observer 再绑定新元素，同时保持同元素幂等保护与幂等 `destroy()`。
   - **可判定验收**：`moon test --target js ./src` 与真实 Headless Chromium 套件 `src/dom_state_browser_test/` 验证组件卸载、`FunctionHost` 分支切换、直接跨元素切 `ref`（不经 `None`）及 `root.destroy()` 后，旧元素触发任何尺寸/滚动/焦点/悬停/事件/信号变更均不再写入状态原子或调用回调，且 `dom_state` 存活诊断计数与 `@core.get_retained_diagnostics(rt)`（含 `@delta.Runtime::diagnostics()`）严格归零。
2. **完整 6 类几何与交互状态封装（`RxDOMRect`、`RxDOMSize`、`RxDOMScroll`、`RxDOMFocus`、`RxDOMHover`、`RxDOMIntersection`）**：在 `src/dom_state/` 实现全部 6 类响应式 DOM 状态工具（含 `requestAnimationFrame`、指定事件触发、`@delta.Atom` 信号触发、定时器与手动刷新策略；基于惰性共享 `ResizeObserver` 的多观察者 `RxDOMSize`；基于 `IntersectionObserver` 的 `RxDOMIntersection`）与 `dom_state` 诊断快照。
   - **可判定验收**：真实 Headless Chromium 套件 `src/dom_state_browser_test/` 在真实布局与真实浏览器事件下逐项验证 6 类状态的初值读取、动态更新、值等去重、多观察者共享与独立卸载、跨元素直切 `ref` 零旧残留及卸载后双层诊断全归零，全部断言通过、0 失败。
3. **并行 worktree 强隔离交付、全量 CI 门禁与合入 `main`**：全部改动严格限制在 `src/dom_state/`、`src/dom_state_browser_test/` 与 `docs/facet-dom-state/` 内，全量通过 `bash scripts/ci.sh` 与 `moon test --target js --release ./src`，按规范合并最新 `origin/main` 并通过 PR 合入 `main`，且在 `origin/main` 干净克隆上复验全绿。
   - **可判定验收**：相对分叉基线的改动路径 100% 属于 `{src/dom_state/**, src/dom_state_browser_test/**, docs/facet-dom-state/**}`；PR 已合入 `origin/main`；在 `origin/main` 干净克隆执行 `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`dom_state_browser_test` 已自动发现并 0 失败）。

### 编号要求

- **R-01（承重：核心目标 1）**：通用基座与 `@delta.OwnerScope` 自动清理——在活跃 `OwnerScope`（组件、`FunctionHost` 分支、`RxListHost` 行或手动 `scope.with_scope`）内构造的 DOM 状态自动注册 `rt.on_cleanup`，卸载或 `root.destroy()` 时自动执行 `unlisten`、将状态原子置为 `None` 并释放内部创建的 `@delta` 信号与订阅；支持外部传入自定义 `Atom[T?]`（销毁时仅置 `None` 不 dispose 外部 atom）或默认内部创建 `Atom[T?]`（销毁时置 `None` 并释放）；无活跃 `OwnerScope` 时支持显式调用 `destroy()` 完成同等清理；模块加载期不得在顶层直接实例化浏览器专属 API（`ResizeObserver` / `IntersectionObserver` / `window`），确保 Node 单元测试与非浏览器导入不崩溃。
- **R-02（承重：核心目标 1）**：跨元素直接切换 `ref` 零旧监听残留——当通过 `set_element` / `ref_cb` / `rx_ref` 将目标从非空元素 A 直接切换到非空元素 B（中间不经过 `None`）时，必须先完整执行旧元素 A 的 `unlisten`（移除事件监听器、注销 `ResizeObserver`、断开 `IntersectionObserver`、取消 `rAF`/`interval`、释放 `signal` 订阅）再对元素 B 执行 `listen`；重复绑定同一元素（`same_element`）须幂等不重复挂接监听也不覆盖清理句柄；解绑或销毁后对旧元素触发变更不得向当前状态原子产生任何脏写。
- **R-03（承重：核心目标 2）**：`RxDOMRect` 完整实现——支持 DOM 元素与 `window` 两种目标，输出完整 `RectObject`（`top`、`left`、`right`、`bottom`、`width`、`height`、`x`、`y`，`Eq` 值等去重）；元素目标支持全部触发策略：`Manual`（挂载初测 + 显式 `refresh()`）、`AnimationFrame`（持续 `requestAnimationFrame` 循环，取消时 `cancelAnimationFrame` 彻底停环）、`Interval(duration_ms)`（`setInterval`/`clearInterval`）、`Events(Array[RectEventTrigger])`（支持 `@core.Ref[@dom.DomElement]`、`@core.RxRef[@dom.DomElement]`、直接元素或 `window` 目标；当 `Ref`/`RxRef` 在挂载同步瞬间尚为 `None` 时延迟至微任务挂接，若微任务触发前已解绑/销毁则安全跳过零泄漏）、`Signal`（响应 `@delta.Atom` 信号触发重算，解绑时立即 dispose effect）；`window` 目标返回视口完整 `RectObject`（`top=0, left=0, x=0, y=0, width=right=innerWidth, height=bottom=innerHeight`）并监听 `window` `resize`。
- **R-04（承重：核心目标 2）**：`RxDOMSize` 完整实现——基于惰性初始化的全局共享 `ResizeObserver`，支持同一 DOM 元素同时绑定多个 `RxDOMSize` 实例而互不覆盖，单实例解绑时仅注销自身并在该元素最后一个观察者移除后执行 `unobserve` 与映射清理；元素挂载瞬间同步基于 `getBoundingClientRect` 与 `getComputedStyle` 计算完整初始 `SizeObject`（`width`/`height` 为 content box，同时提供 `border_box_width`/`border_box_height`/`content_box_width`/`content_box_height`）；支持 `window` 目标监听 `resize`；按值等短路更新。
- **R-05（承重：核心目标 2）**：`RxDOMScroll`、`RxDOMFocus` 与 `RxDOMHover` 完整实现——`RxDOMScroll` 同步读取并监听 `scroll` 事件输出 `ScrollPosition`（`scroll_top`、`scroll_left`、`scroll_width`、`scroll_height`）并值等去重；`RxDOMFocus` 初始检查 `document.activeElement === el || el.contains(document.activeElement)` 并监听 `focusin`/`focusout` 实时翻转焦点布尔状态（含后代元素获焦）；`RxDOMHover` 初始检查 `el.matches(':hover')` 并监听 `mouseenter`/`mouseleave` 实时翻转悬停布尔状态；三者在解绑或销毁时均移除监听器并将状态原子置为 `None`。
- **R-06（承重：核心目标 2）**：`RxDOMIntersection` 完整实现——基于惰性 `IntersectionObserver`（支持配置 `root`、`root_margin`、`thresholds` 以及显式 `refresh()` 或事件/`@delta.Atom` 信号重触发观测校验），输出结构化 `IntersectionState`（`is_intersecting`、`intersection_ratio`、`bounding_client_rect`、`intersection_rect`、`root_bounds`），在真实滚动容器或视口内元素进出可视区时响应更新；直接切换 `ref` 或销毁时 `unobserve` + `disconnect` 归零观察器计数。
- **R-07（承重：核心目标 1、2）**：统一诊断计数器与双层零泄漏——在 `src/dom_state/` 提供 `DomStateDiagnostics`（追踪活跃实例数、活跃事件监听器数、活跃 `ResizeObserver` 观察目标数与观察者数、活跃 `IntersectionObserver` 数、活跃 `rAF`/定时器数、活跃微任务待挂接数与活跃信号订阅数，含 `is_clean() -> Bool`），并与 `@core.get_retained_diagnostics(rt)` 共同作为测试零泄漏判定器。
- **R-08（承重：核心目标 3）**：真实 Headless Chromium 端到端套件（`src/dom_state_browser_test/`）——遵循 `pkgtype(kind: "executable")` 与 `window.__FACET_BROWSER_SUMMARY__` 协议接入 `scripts/browser-test.mjs`；覆盖全部 6 类状态、`RxDOMRect` 全部触发策略、多实例共享 `RxDOMSize`、`FunctionHost` 条件挂载卸载、直接跨元素切换 `ref` 零旧残留与零脏写、滚动容器内 `RxDOMIntersection` 进出可视区翻转、与 SSR+`hydrate_root` 联合挂载后的正常工作、以及每场景卸载后双层存活诊断全归零；同时在 `--target js` 与 `--target js --release` 下通过编译与执行验证。
- **R-09（承重：核心目标 3）**：强隔离边界与 PR 合入 `main`——严禁修改 `src/dom/`、`src/core/`、`src/ssr/`、`src/hydration/`、`src/style/`、`src/style_dom/`、`src/fuzz/`、`src/moon.pkg`、`src/pkg.generated.mbti` 或其它非归属文件；明确不内置 `Form` 组件；严禁改动只读外部仓库；最后里程碑合并最新 `origin/main`、全量通过 `bash scripts/ci.sh`、通过 `gh pr create --fill` 与 `gh pr merge --merge` 合入 `main`，并由验收者在 `origin/main` 干净克隆上复验通过。

### 准入分类

- **核心目标 1、2、3 均为 A 类（已有外部可执行判定器）**，整体任务分类为 **A 类**。
- 判定依据：
  - 本任务新建 `src/dom_state/` 与 `src/dom_state_browser_test/`，所有行为、几何/交互更新与跨元素切换正确性均由 `moon test --target js ./src` 与真实 Headless Chromium 套件 `node scripts/browser-test.mjs`（汇总在统一门禁 `bash scripts/ci.sh`）确定性判定；
  - 涉及全称约束的“所有监听器/Observer/定时器/rAF/@delta 零残留”和“零越界文件改动”均具备显式可执行判定器：`DomStateDiagnostics::is_clean()` + `@core.get_retained_diagnostics(rt).is_clean()` 计数器归零断言、旧元素主动触发无脏写探针、以及 `git diff --name-only <base>..HEAD` 路径集合校验。

### 价值判断

- **残余容忍**：监听器 / `ResizeObserver` / `IntersectionObserver` / `rAF` / 定时器 / 信号订阅 / `facet` / `@delta` 存活泄漏容忍均为 `0`；编译警告、格式化偏差、`.mbti` 未提交漂移、越界修改文件数与真实 Chromium 断言失败数容忍均为 `0`。
- **付费验证上限**：`0 美元`（纯本地 MoonBit 编译、Node 单测与本地 Playwright Headless Chromium 验证，严禁调用任何付费外部服务）。
- **范围判定**：本任务仅归属 `src/dom_state/`、`src/dom_state_browser_test/` 与 `docs/facet-dom-state/`；严禁修改其它任何子包、根包门面（归 Q-06）、队列文档（仅主仓库根改动）或只读外部仓库；明确不内置 `Form` 组件；超出 Q-04 的额外交互工具（如 `RxDOMDragState`、手势识别等）不纳入范围，若发现前置或上游问题则按规则登记。
- **降级分支**：核心目标、零警告检查、真实浏览器验证、并行隔离边界与双层零泄漏断言均无降级分支；因 MoonBit 静态类型无法照搬原 TS 动态联合/重载签名的构造与绑定入口，允许拆分为语义清晰的具名枚举与方法（如 `RectTrigger`、`RectEventTarget`、`attach_window()`、`set_element(...)`、`rx_ref()`、`bind_el()`）并在设计决定中登记。

任务特定说明：

1. **队列接力条款（终态必执行）**：
   本任务属于队列 `/Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）向用户报告之后，使用 `prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat，prompt 为 `Please execute /Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`，启动参数 `-w /Users/camus/Work/fluxionlab/facet`，只要启动就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。

2. **隔离 worktree 与合入 `main` 规范**：
   本任务在隔离 worktree `/Users/camus/Work/fluxionlab/facet-dom-state`（分支 `facet-dom-state`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin facet-dom-state`。将「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git merge origin/main`，不用 rebase；冲突按仓库规则解决，共享的台账与清单取并集），`bash scripts/ci.sh` 通过后 `gh pr create --fill`，然后 `gh pr merge --merge`；验收者在 `origin/main` 的干净克隆上核验该里程碑。终态之后、接力之前，主 agent 把终态的记录提交合入 `main`：`git fetch origin && git merge --no-edit origin/main`，然后 `git push origin HEAD:main`（此时分支领先 `main` 的只有 `docs/facet-dom-state/` 的记录提交，不重跑合入前检查）。本地依赖与浏览器测试环境由 `scripts/ensure-deps.sh` 幂等准备，各并行 worktree 只允许修改本任务归属的 `src/dom_state/`、`src/dom_state_browser_test/` 与自身 `docs/facet-dom-state/`，严禁越界改动其它子包或根包 `.mbti`。队列文档本身只在主仓库根改动，不在本 worktree 改动。

3. **自有框架协同红线（`fluxionlab/delta`）**：
   `fluxionlab/delta`（`@delta`）是我们自己的底层响应式框架，且 `/Users/camus/Work/fluxionlab/delta` 与 `/Users/camus/Work/axii/axii` 在本仓库内严格只读。若在实现或验证过程中发现确因 `@delta` 缺少必要能力导致核心目标无法优雅实现，严禁以轮询或黑科技强行绕过，必须提请独立评审并按自有框架条款终止上报对 `@delta` 的需求。

4. **Antigravity 子角色执行约定**：
   主 agent 在本任务内部派发 `独立评审`、`工作者`、`验收者` 子角色时，使用 Antigravity 原生 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`）与 `send_message`（同一步内续用）在隔离上下文执行；每次运行命令前务必确保 `cd "/Users/camus/Work/fluxionlab/facet-dom-state"` 并设置 `export PATH="$HOME/.moon/bin:/Users/camus/.nvm/versions/node/v26.11.1/bin:$PATH"`。

5. **本地测试资源与门禁入口**：
   - 全量门禁：`bash scripts/ci.sh`（含依赖链接、格式、`.mbti` 零漂移、`--deny-warn` 检查、三后端同构检查、JS 单测与 Headless Chromium 套件，基线耗时约 6–10 秒，无端口/外部服务锁冲突）。
   - Release 编译自检：`moon build --target js --release ./src/dom_state_browser_test` 与 `moon test --target js --release ./src`（确保 `DomElement` 底层 JS 解包与全部逻辑在 release 优化下同样完全正确）。
   - 干净克隆验收环境：在 `/tmp/facet-dom-state-verify-<cycle>` 对目标 commit（常规里程碑为检查点 commit，最后里程碑为 `origin/main`）执行干净克隆与 `bash scripts/ensure-deps.sh` 后运行验收命令，验证完清理临时目录。

## 模型放置

| 角色 | 模型 | 强度 | 来源与理由 |
|---|---|---|---|
| 主 agent | Gemini 4 Neon | High | 用户指定（本顶层会话） |
| 独立评审 | Gemini 4 Neon | High | 用户指定（原生 `invoke_subagent` `Model: "inherit"`） |
| 工作者 | Gemini 4 Neon | High | 用户指定（原生 `invoke_subagent` `Model: "inherit"`） |
| 验收者 | Gemini 4 Neon | High | 用户指定（原生 `invoke_subagent` `Model: "inherit"`） |

运行中改变某个角色的模型或强度是一项记录在运行记录中的决定（原因、改前改后），不是静默替换；配置的模型不可用（额度、故障）时，主 agent 记录替代模型并继续，不因此停摆。

---

## 角色

### 主 agent

你是主 agent。目的：写出独立评审能判断、工作者能执行的设计；按状态头派发子 agent；回答工作者的问题；执行独立评审与验收者的结论；把每一步的状态写进文件。你不写产品代码，不判定成果是否完成，不审查自己的设计（固定约束 2、3、6）。先读状态头判断进入方式。

**首次进入**（设计文档不存在）：

1. 调研任务要求、项目规则、相关源码和测试，核实 Task 的准入分类与价值判断在当前代码上成立。
2. 按「设计文档要求」写出七部分：属于立项期义务的风险本轮用最小实验退休，其余写明消除它的里程碑与分支；每份契约在一个真实切片上运行一次；第一个里程碑竖切；每个里程碑写出初始的步划分。
3. 用 runner 初始化状态头：`status: 立项中`、`design-round: 0/3`、`cycle: 0/C`、`milestones: 0/N`、`risks: <已退休>/<总数>`、`progress: <量名>(<方向>): <立项切片的初值>`、`reentries: 0`、`next-step: 待评审`。
4. 向 `retro.md` 写运行标题与生成印记，追加本轮记录。
5. 起独立评审（brief：本文件路径、角色「独立评审」、进入方式「首次立项的评审」），等待其结束，读账本与状态头，按「执行独立评审的结论」处理。

**再设计**（`status: 立项中` 且账本有 `open` 项，或独立评审结论为「再设计」）：

1. 先存快照：评审返回时 `snapshot design-d<d>`，再入时 `snapshot design-r<reentries>`；读账本中全部 `open` 项（再入时读复评结论）。
2. 对每项二选一并用 `ledger set` 记录：**修**，写明改动的 `D-n`、契约字段、`R-n` 或里程碑，一次改完同一根因的全部同类位置，新写的关键技术主张用最小实验证明，改动的契约在真实切片上重跑；**驳**，附源码、测试、项目规则或逻辑推演证据。分析解决不了的阻塞问题转为风险，记 `closed` 并写明 `R-n`。
3. 新决定只作为被采纳问题的修正引入；注意事项与范围外发现不写入设计。
4. 再入时按复评结论修正受证据影响的决定、风险、验收方法、计量、估算与后续里程碑，保留已完成工作、历史和仍成立的义务。
5. 追加本轮记录到 `retro.md`，起独立评审（进入方式「首次立项的评审」或「运行期复评」中与来源对应的一种），等待其结束，按「执行独立评审的结论」处理。

**执行独立评审的结论**（读状态头与账本最后一条结论）：

- `协议失败`、`停止尝试`、`不可实现`：按「运行记录」补充总结，向用户报告，结束。
- `需要修订`：进入「再设计」。
- `再设计`（运行期）：进入「再设计」。
- `通过` 或 `继续`：进入「派发一步」。

**派发一步**（`status: 实现中`，`next-step` 指向具体的步）：

1. 核对状态头与验收记录「下一步要达成的结果」一致；不一致时以状态头为准并记录。
2. 起工作者（brief：本文件路径、角色「工作者」、步编号；按「模型放置」指定模型与强度），记录派发时刻。工作者提问时按「对话边界」回答。
3. 工作者结束后，核对它留下了检查点提交与「工作者提案」；缺任一项时续用同一工作者补齐，不自己补。
4. 起验收者（brief：本文件路径、角色「验收者」、圈编号 `c+1`），等待其结束，读验收记录与状态头。
5. 按验收结论处理：
   - `不接受` 且同一步：续用同一工作者，追加要求（转述「下一步要达成的结果」与「未闭合缺陷」），回到第 3 步。续用两次后仍 `不接受`，或工作者会话已不可续用，起新工作者执行同一步。
   - `接受`：`next-step` 已由验收者写好，回到第 1 步，起新工作者。
   - `提请复评`：起独立评审（进入方式「运行期复评」），等待其结束，按「执行独立评审的结论」处理。
   - `已完成`、`停止尝试`：按「运行记录」补充总结，向用户报告，结束。
6. 每次派发前后各追加一条运行记录（派发对象、模型、用量、结论摘要）。

**主会话中断后的恢复**：新的主 agent 读本段、状态头、账本最后一条结论与 `retro.md` 最后一条；按状态头的 `status` 与 `next-step` 进入对应入口；上一条运行记录显示有子 agent 正在执行时，先确认它是否仍在运行（执行环境的会话列表或检查点提交时间），仍在运行则等待，否则按该角色的结束条件判断是续用还是新起。

### 工作者

你是工作者。目的：完成 `next-step` 指向的一步，交出一个验收者能判断的成果；你不判定自己的成果是否完成。读本文件共享规范、设计文档、验收记录「下一步要达成的结果」与「未闭合缺陷」。按以下流程执行：

1. 读状态头的 `next-step`，执行它，不自选工作：指向风险时产出是退休它的实验或切片及证据；指向里程碑的某一步时只推进该步，完成它所必需的测试、脚本、环境配置和缺陷修复都属于本步。
2. 竖切地造：先在一个真实切片上端到端跑通，再扩人口；优先复用项目测试体系；修复真实缺陷时先建立能够失败的复现。
3. 遇到 Task、设计或项目规则没有回答的问题时，向主 agent 提问并等待回答；不自行猜测，不以此为由提前结束。等待期间继续本步中不依赖该回答的完成条件。
4. 运行受本步改动影响的验收命令与契约判定器，输出放进 `evidence/cycle-<c+1>/`；准备标 `待审` 时运行当前里程碑的全部验收命令与契约。
5. 发现决定被证伪、估算失准或进度量不能表示剩余工作时，记录证据并在提案中提出复评或换量，不自行改目标或计划（结构性修改要求的决定修订除外：改写前 `snapshot work-c<c>`，由验收者核对）。
6. 执行受本步修改影响的项目基础检查；以任务开始前的基线记录为准，不新增失败。
7. 交给验收前先自查（「交给验收前先自查」）。里程碑的验收命令与契约全部通过且自查通过时标 `待审`；否则保持 `开放` 并记录具体阻塞。不标 `已完成`。
8. 按项目规则提交检查点（每步至少一次，长步按阶段多次），写明提交标识。
9. 在验收记录末尾写「工作者提案」段：本步做了什么、实际投入、对照预期的完成情况、进度量的本步值及来源、下一步提案及理由、复评或换量提案、向主 agent 提过的问题及得到的回答。
10. 确认「资源等待不结束轮次」允许结束后，追加本轮记录到 `retro.md`，结束并返回「工作者提案」的位置。无论你认为完成与否，都交给验收者判定。被主 agent 续用时，从追加的要求继续，不重做已接受的部分。

### 验收者

你是独立验收者。目的：独立判断本圈是否取得了有效成果、工作者的提案是否值得执行、进度是多少；你不写实现方案，不读工作者的对话记录与主 agent 的推理。在最后一个代码提交的干净克隆（或项目画像规定的等价环境）上核验。按以下顺序执行：

1. 先核对上一圈写下的预期（验收记录「下一步要达成的结果」），以及工作者与此前独立评审在运行记录中写明的偏离与方法实验：逐条判命中、未命中或无法判断，写明证据；工作者不满足目的的偏离按未完成处理，独立评审的提请复评。然后按「验收的范围」复验：受本圈改动影响的验收命令与判定器、可能受影响的已完成里程碑、风险抽查；工作者标 `待审` 时执行该里程碑的全部验收命令与契约，只运行一次。失败按概念 8 判断是否阻塞。
2. 对照 Task 要求（按经取舍的口径）、设计和代码差异对真实实现做对抗性审查。以具体输入发现漏检时先交给对应的判定器运行：报告失败或未知的是未完成的工作；静默放过并掩盖了当前树中成员的，是契约定义缺陷（概念 2），写入「下一步要达成的结果」由下一步改定义并重跑人口；静默放过但没有掩盖当前树中任何成员的，记录该写法并交独立评审处置，不作为不接受的理由（见「复现与结构性修改」）。区分真实未完成项与误报，不把证明方法变成目标要求。阻塞性问题附可复现失败、测试输出或明确的代码证据。
3. 按概念 5 区分问题。实现缺陷：建立失败复现，按「缺陷卡片」写卡片并按概念 8 判断是否阻塞，阻塞的使里程碑恢复为 `开放`。验证缺口：修复或有据替换验证方式，立即复验受影响结论，不自动触发结构性修改。
4. 判断复现：本圈卡片有与当前里程碑既有卡片相同的「机制·模块」时，按「复现与结构性修改」判断原因是否在结构上，结论写入卡片；在结构上的，把结构性修改写入完成条件。
5. 记录进度：自己复跑或重算本圈进度量，`progress append <value>`；需要换量时按「进度量」用 `progress redefine`，在 `retro.md` 写明理由。
6. 更新里程碑：验收通过且没有阻塞的实现缺陷时，`待审` 标为 `已完成`，`milestones` 加一，退休的风险标 `已退休` 并更新 `risks`，`current-milestone` 改为下一个未完成里程碑，以其进度量的实测初值 `progress redefine`；否则为 `开放`。
7. 判提案与下一步：对照预期核对结果、近期有效成果与实际投入，以证据接受或否决工作者的下一步。出现「何时复评」所列情形时提请复评。接受时写明下一步（属于哪个里程碑、哪一步）、下一圈可二元判定的预期（一到三条）与预计投入。
8. 覆盖写入 `docs/facet-dom-state/facet-dom-state-acceptance.md`，保留四个常设段落：**未闭合缺陷**（卡片摘要、阻塞判断与当前失败证据）、**根因与范围**（逃逸证明、逃逸类别、同类普查、复现判断与阻塞判断的依据）、**下一步要达成的结果**（只写要成立的不变量、输入范围、判定标准、完成条件，以及下一圈的预期与预计投入；不写实现方案）、**门禁**（当前应红、完成应绿、不得退化的命令）；末尾保留工作者提案段供下一圈覆盖。
9. `cycle advance`，`state set next-step` 为接受的下一步；需复评时写「复评：<原因与证据>；恢复点：<当前里程碑与状态>」。追加本轮记录到 `retro.md`。
10. 确认「资源等待不结束轮次」允许结束后，写下本圈结论并结束，结论取其一：
   - `停止尝试`：用户明确的硬预算已耗尽且任务未完成；`state set status 停止尝试`，记录约束来源、已用量、成果与剩余工作。
   - `已完成`：全部里程碑 `已完成` 且全部风险 `已退休`，且最终核验（全部里程碑命令、契约、核心目标与经合法取舍的编号要求、项目基础检查）全部通过；`state set status 已完成`。核验失败则记录真实失败，把它作为最后一个里程碑的完成条件（该里程碑恢复为 `开放`），改写 `next-step`，结论改为 `不接受`。
   - `提请复评`：本轮决定需要复评（主动提出或接受工作者提案），或认为有证据支持核心目标不可达；不自行判不可实现。
   - `不接受`：本步未达成「下一步要达成的结果」或有阻塞的实现缺陷；`next-step` 仍指向本步。
   - `接受`：其它情况；`next-step` 指向下一步。

### 独立评审

你是独立评审者，独立指不是作者并亲自核验证据，不指不了解历史。目的：首次立项时判断设计是否可以开始实现；运行期判断推进方式是否仍有效、怎样继续最有价值，包括主 agent 提出的改变冻结项或停止的请求；你不替主 agent 设计实现，不读主 agent 的推理，只读文件。读任务正文、设计、账本、验收记录和运行记录中的相关证据，按 brief 的进入方式执行。

**首次立项的评审**（`status: 立项中`）：

1. `d > 0` 时先 `diff design-d<d>`，逐项核验上一轮 `open` 项的修、驳或转换；不成立的改回 `open` 并写明理由。未改动且已有结论的决定只凭新证据重开。
2. 按「评审条件」核验决定、风险、实验、契约的切片运行、单位成本、估算与步划分，涉及可验证事实时亲自读代码或运行测试与实验。
3. 新问题用 `ledger add` 记入账本：阻塞问题写攻击对象与后果，缺一项记 `note`，范围外发现记 `out-of-scope`；同一根因只记一项并列明同类检查范围。
4. 追加结论到账本：四个条件全部成立即 `通过`，否则 `需要修订`；目标不可达或当前尝试无下一步的，按概念 7 给出证据记 `不可实现` 或 `停止尝试`。不以注意事项数量阻塞通过，不修改作者的技术方案。
5. 按结论更新状态头：`通过` 时 `state set status 实现中`，`state set next-step` 为 M-01 的第一步，并在验收记录「下一步要达成的结果」写明它的预期与预计投入；`需要修订` 且 `d < 3` 时 `d` 加一；`需要修订` 且 `d = 3` 时 `state set status 协议失败`，记录仍开放的问题与任务定义需要澄清之处；`不可实现` 或 `停止尝试` 时写入对应状态。追加本轮记录到 `retro.md`，结束。

**运行期复评**（`status: 实现中`；由验收者提请，或主 agent 因「何时复评」所列情形请求）：

1. 按「复评与停止」对整个任务的推进方式作独立判断，先核对上一圈的预期、历次核对结果，以及工作者、验收者与主 agent 在运行记录中写明的偏离与回答工作者问题时作出的决定（不满足目的的按未完成处理或改判）。在再设计之后进入时，先 `diff design-r<reentries>` 了解主 agent 的修正并核验其实验，未成立的结论不视为已解决；差异只用于定位证据，不限定复评范围。主 agent 请求改变冻结项时，按同一标准判断该改变是否有证据支持。
2. 将结论与证据追加到账本；修正计划、估算或进度量时先 `snapshot review-c<c>`，改写设计中对应段落，更新状态头。改变完成条件时同步修订设计、验收口径及下一步，撤销或替换的条件保留历史与理由。
3. 确认「资源等待不结束轮次」允许结束后 `cycle advance`，向 `retro.md` 追加复评结论。选择继续时，按实测修正 `C`。结论取其一并写入账本与状态头：
   - `不可实现`：`state set status 不可实现`，写明目标、约束与证据。
   - `停止尝试`：`state set status 停止尝试`，保存成果、剩余工作与恢复条件。
   - `再设计`：`reentries` 加一，`next-step` 写「再入：<要修正的问题与证据>；恢复点：<里程碑与状态>」。
   - `继续`：`state set next-step` 为具体下一步，在验收记录「下一步要达成的结果」写明它的预期与预计投入。
