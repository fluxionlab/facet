# facet 项目画像

## 1. 项目定位

`fluxionlab/facet` 是 FluxionLab 全栈与跨端技术栈的 L2 Web 前端与同构渲染框架（原 TypeScript 前端框架 `axii` 的 MoonBit 1.0 全新重构演进版），直接建立在同组织已完成的 L0 无环增量响应式与集合代数内核 `fluxionlab/delta`（`@delta`）之上。

项目的核心架构方向是：**无虚拟 DOM（Zero-VDOM）、组件函数只执行一次（Run-Once）、拒绝编译器 AST 黑魔法的纯原生 MoonBit 级联构建器 DSL，配合与宿主解耦的双模视图蓝图，同时打通客户端细粒度增量 DOM 更新（`create_root`）、零 DOM 依赖的多后端同构字符串序列化（`render_to_string`）以及保留真实节点引用同一性的游标认领激活（`hydrate_root`）**。

本仓库的权威工程规则为 `docs/agent-project-profile.md`（本文件）与统一门禁脚本 `scripts/ci.sh`。

## 2. 功能目标

### 长期产品目标与核心概念

1. **原生级联视图构建器 DSL（`ViewNode` 蓝图）**：
   - 采用纯 MoonBit 函数与 `..` 级联操作符构建 HTML / SVG / Fragment / 组件视图（如 `div()..class("card")..rx_text(title)..on_click(handler)..children([...])`），不依赖 JSX 编译器转译或运行时反射。
   - **构建与物化解耦**：调用构建器组装 `ViewNode` 时不提前写死调用浏览器 `document.createElement`，从而保证同一棵组件视图树既可交给客户端 DOM 物化器挂载、也可交给无 DOM 的 SSR 序列化器输出 HTML、还可交给 Hydration 游标认领器原位绑定已有 DOM 节点。
2. **Run-Once 全家族 Host 区间管理与 `@delta` 直驱更新**：
   - 完整对齐原版 `axii` 的 Host 体系：`StaticHost`（真实 HTML/SVG/Fragment 元素及静态/响应式属性、class、内联 style、受控表单值 `LightBindingEffect` 绑定）、`CompactElementHost`（单元素列表行零注释锚点快路径）、`PrimitiveHost`（字符串/数值静态文本；布尔值渲染为空串 `""` 而非字面 `"false"`）、`EmptyHost`（`<!--empty-->` 注释锚点）、`StaticArrayHost`、`AtomHost`（直接绑定 `@delta.Atom[T]` / `@delta.Computed[T]` 文本或动态子树）、`FunctionHost`（响应式闭包子树与条件分支切换）、`RxListHost`（**直接订阅 `@delta.RxList::on_change` 的 `ListPatch` 流**，维护行级 Host 数组与子 `OwnerScope`，无中间派生 `RxList` 分配，精准处理 `Splice`、`SetAt`、`Reorder`、`Clear`、`ReplaceAll` 并在诊断开启时自检 DOM 顺序不变量）、`ComponentHost`（组件只执行一次，绑定独立子 `@delta.OwnerScope`，惰性分配 `use_effect` / `use_layout_effect` / `expose` / `cleanup` 容器）以及 `ReusableHost`（跨父节点位置移动复用而不销毁内部状态）。
   - 组件基础设施：`Ref` / `RxRef`、`ContextProvider` / `create_context`、`Portal`（支持客户端目标容器挂载与 SSR 按 `portal_key` 分桶导出）、`lazy` 异步按需组件（SSR 同步输出 fallback，客户端激活后加载替换）。
   - 事件单次绑定语义：`on_*` 事件处理器在元素物化时通过 `addEventListener` 绑定一次（含 `eventAlias` 修饰别名），不做响应式重绑；事件名判定谓词全局唯一，避免误伤 `once` 等普通属性。
3. **无虚拟 DOM 服务端渲染（SSR）与游标认领激活（Hydration）**：
   - `render_to_string`（`src/ssr/`）：**零浏览器 DOM 依赖**的纯 MoonBit 同构序列化器（可在 `js`、`native`、`wasm-gc` 三后端运行），输出 `{ html, styles, portals }` 及精确边界注释（`<!--empty-->`、文本边界、`<!--rx list item-->`、`<!--root-->`），做好 HTML 属性与文本转义。
   - `hydrate_root`（`src/hydration/`）：在真实浏览器中按游标顺序认领服务端产出的已有 DOM 节点（匹配成功时 100% 保持原 DOM 元素引用同一性，不销毁重建），挂接事件与 `@delta` 响应式订阅；遇到 SSR/CSR 内容漂移时记录诊断并按契约在游标处局部自愈重建。
4. **内容寻址样式表引擎与 Component AOP 切面机制**：
   - `src/style/`：零 DOM 依赖的样式规则序列化（53 位确定性内容哈希 `axs-...`、数值单位自动补全、`&` 嵌套选择器展开、`@media`、`@keyframes`、`StyleSheetOrder` 确定性级联排序），同时服务客户端 `<style>` 动态注入与 SSR `<style data-facet-ssr>` 输出及 Hydrate 样式移交。
   - `src/aop/`：Component AOP 外部切面配置（按组件内部命名元素覆写/扩展属性、事件与样式；严格保证外部事件前置执行以便 `preventDefault`、外部样式后置追加以便覆写；无 AOP 组件保持零额外对象分配）。
5. **响应式 DOM 几何/交互状态与声明式表单**：
   - `src/dom_state/`：绑定 `@delta.OwnerScope` 自动清理的 `RxDOMRect`、`RxDOMSize`（`ResizeObserver`）、`RxDOMScroll`、`RxDOMFocus`、`RxDOMHover`、`RxDOMIntersection`（含 `ref` 在两个非空元素间直接切换时先解绑旧元素的防泄漏保护）。
   - `src/form/`：基于 `Context` 与 `@delta.RxMap` / `@delta.RxList` 的声明式 `Form` 与表单项注册、多值字段自动收敛 `RxList`、`on_change` / `submit` / `reset` / `clear` 联动。

### 明确的非目标（首期边界）

- 首期不实现流式分块 SSR（`render_to_stream`）与应用业务状态自动脱水/注水协议（与原版 `axii` 边界一致）。
- 不内置路由库、异步请求管理库或具体视觉主题组件库（属上层独立仓库职责）。
- 不引入 JSX 编译器或自定义构建时 AST 宏。

## 3. 技术目标

1. **热路径零冗余分配与极致存活内存控制**：
   - 构建器分发、单属性/文本更新（`LightBindingEffect`）与 `RxListHost` 行级增删移为高频热路径；禁止为静态属性创建闭包，禁止在无副作用的小组件上预分配空集合，单元素列表行优先走无注释节点的 `CompactElementHost`。
   - 诊断与 `O(N)` 列表顺序校验必须置于开发诊断开关之后，关闭时仅付一次布尔判断开销。
2. **双层存活诊断严格归零**：
   - 同时维护 `facet` 自身的 `RetainedDiagnostics`（存活 Host 按类型计数、存活 `LightBindingEffect` 计数、存活样式状态与 DOM 监听器计数）与底层 `@delta.Runtime::diagnostics()`。任何组件树或动态长列表在 `clear()` / `root.destroy()` 后，两层存活计数必须全部归零。
3. **跨后端编译约束**：
   - 全仓所有前端包在 `--target js` 下必须零警告通过静态检查与单元测试，并通过真实 Headless Chromium（Playwright）DOM 行为、事件、Hydration 节点引用同一性及随机差分 Fuzz 门禁。
   - 零 DOM 依赖的同构子包（`src/ssr/`、`src/style/`）必须同时在 `--target native`、`--target js`、`--target wasm-gc` 三后端全部编译零警告并通过测试，确保未来 `axiom` 原生后端可直接调用 `facet` 执行服务端渲染。
4. **自有框架协同原则**：`fluxionlab/delta` 是我们自己的底层响应式框架。若发现 `@delta` 缺少支撑某项核心特性的公开原语，严禁在 `facet` 内用轮询、全量重算或脆弱黑科技强行绕过，应直接提出对 `delta` 的明确接口需求。

## 4. 代码职责

为支持并行 `worktree` 开发且杜绝 MoonBit 包级 `moon.pkg` 与 `pkg.generated.mbti` 合并冲突，仓库按单向无环子包划分：

- `moon.work` 与 `moon.mod`：工作区与模块元数据（模块名 `fluxionlab/facet`，`source = "src"`，`preferred_target = "js"`，经 `.deps/delta` 本地工作区引用 `fluxionlab/delta`）。
- `src/dom/`（`fluxionlab/facet/dom`）：`--target js` 下的浏览器 DOM / SVG / Comment / DocumentFragment / Event / Observer `extern "js"` 最小绑定层与全局唯一的事件名/属性分类谓词；不耦合上层组件概念。
- `src/core/`（`fluxionlab/facet/core`）：宿主无关的 `ViewNode` 级联构建器 DSL、全家族核心 `Host`（`StaticHost`、`CompactElementHost`、`PrimitiveHost`、`EmptyHost`、`StaticArrayHost`、`AtomHost`、`FunctionHost`、`RxListHost`、`ComponentHost`、`ReusableHost`）、`LightBindingEffect`、`Ref`/`RxRef`、`Context`、`lazy`、`create_root` 及 `RetainedDiagnostics`。
- `src/ssr/`（`fluxionlab/facet/ssr`）：**纯 MoonBit 无 DOM 依赖（三后端同构）**的 HTML 转义、边界注释生成、`Portal` 分桶收集与 `render_to_string`。严禁在此包出现 `extern "js"`。
- `src/hydration/`（`fluxionlab/facet/hydration`）：客户端游标推进、边界注释认领、漂移检测自愈、`Portal` 容器认领激活与 `hydrate_root`。
- `src/style/`（`fluxionlab/facet/style`）：**纯 MoonBit 无 DOM 依赖（三后端同构）**的样式对象解析、53 位哈希、`&`/`@media`/`@keyframes` 展开与 `StyleSheetOrder` 排序，外加独立在 JS 侧的 `<style>` 挂载管理接口。`src/style/` 本体严禁包含 `extern "js"`（浏览器 DOM `<style>` 注入胶水放在 `src/aop/` 或独立 JS 适配包中）。
- `src/aop/`（`fluxionlab/facet/aop`）：Component AOP 切面配置合并、命名节点拦截与浏览器端动态 `<style>` 表生命周期挂载管理。
- `src/dom_state/`（`fluxionlab/facet/dom_state`）：`RxDOMRect`、`RxDOMSize`、`RxDOMScroll`、`RxDOMFocus`、`RxDOMHover`、`RxDOMIntersection` 响应式几何与交互状态封装。
- `src/form/`（`fluxionlab/facet/form`）：声明式 `Form` 上下文与受控/多值字段双向聚合管理。
- `src/fuzz/`（`fluxionlab/facet/fuzz`）与 `src/*_browser_test/`（`pkgtype(kind: "executable")`）：随机差分 Fuzz 生成器与在真实 Headless Chromium 中执行的端到端测试套件。
- `src/`（根包 `fluxionlab/facet`）：统一对外门面（Facade），重导出子包核心类型与 DSL 构建函数。
- `scripts/ensure-deps.sh`、`scripts/browser-test.mjs`、`scripts/ci.sh`：工作区依赖链接、Headless Chromium 测试运行器与一键全量门禁。

## 5. 编码与修改原则

1. **分类谓词单一事实源**：诸如事件属性名识别、布尔/空值文本归一化、HTML 转义规则、样式哈希算法等跨 CSR / SSR / Hydration 共用的规则，必须在唯一权威位置定义并复用，严禁复制多份导致两端行为分叉（SSR 产出与 Hydrate 期望不一致是最典型的致命缺陷源）。
2. **修一类而非修一处**：修复边界输入或区间锚点错误时，同步检索全仓所有同类 Host 分支（如 `EmptyHost`、`FunctionHost`、`AtomHost`、`RxListHost`、`ReusableHost` 在根级、Fragment 内、嵌套 `RxList` 内的表现），并补充可确定性重放的回归或 Fuzz 用例。
3. **生成文件纪律**：所有 `pkg.generated.mbti` 由 `moon info ./src` 自动生成并提交 Git 跟踪，严禁手工编辑；每次代码变更后执行 `moon info ./src && moon fmt ./src` 并核对接口 diff。
4. **只读外部仓库纪律**：`/Users/camus/Work/axii/axii`（原版 TS 实现参考）与 `/Users/camus/Work/fluxionlab/delta`（上游响应式内核）对本仓库严格只读，严禁修改这两个目录中的任何文件。

## 6. 调研入口

- **本仓库权威规范**：`docs/agent-project-profile.md`、`AGENTS.md`、`scripts/ci.sh`、`scripts/browser-test.mjs`。
- **上游 `@delta` 公开接口契约（严格只读）**：
  - `/Users/camus/Work/fluxionlab/delta/src/pkg.generated.mbti`（顶层门面）
  - `/Users/camus/Work/fluxionlab/delta/src/core/pkg.generated.mbti`（`Runtime`、`OwnerScope`、`Atom`、`Computed`、`EffectHandle`、`attach_probed_autorun`、`RetainedDiagnostics`）
  - `/Users/camus/Work/fluxionlab/delta/src/list/pkg.generated.mbti` 与 `/Users/camus/Work/fluxionlab/delta/src/patch/pkg.generated.mbti`（`RxList::on_change`、`ListPatch`、`ReorderInfo`）
- **原版 `axii` 行为语义与历史深水区参考（严格只读）**：
  - `/Users/camus/Work/axii/axii/AGENTS.md`（性能热路径、内存诊断与 Fuzz 纪律）
  - `/Users/camus/Work/axii/axii/src/`：`createHost.ts`、`StaticHost.ts`、`RxListHost.ts`、`ComponentHost.ts`、`FunctionHost.ts`、`AtomHost.ts`、`LightBindingEffect.ts`、`DOM.ts`、`ssr.ts`、`hydration.ts`、`Portal.tsx`、`styleSerialize.ts`、`styleCascade.ts`、`reactiveDOMState.ts`、`Form.tsx`、`retainedObjectDiagnostics.ts`
  - `/Users/camus/Work/axii/axii/docs/ssr-support/`（SSR 与游标认领 Hydration 完整设计契约）
  - `/Users/camus/Work/axii/axii/__tests__/`（重点参考 `render.spec.tsx`、`rxListHost.spec.tsx`、`rxListFuzz.spec.tsx`、`component.spec.tsx`、`configuration.spec.tsx`、`contentAddressedStyles.spec.tsx`、`portal.spec.tsx`、`form.spec.tsx`、`reactiveState.spec.tsx`、`ssrAdjudication*.spec.tsx`、`fatalBugs*.spec.tsx`）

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
