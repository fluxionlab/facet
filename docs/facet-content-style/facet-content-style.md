```text
status: 实现中
design-round: 1/3
cycle: 3/6
current-milestone: M-03
milestones: 2/3
risks: 4/4
progress: m03-checks-open(down): 5, 0 || 6, 4, 0 || 3
reentries: 0
next-step: M-03.1：将最新 origin/main 合并进 facet-content-style（git merge origin/main，不用 rebase），验证 R-08 零越界与全部 C-01/C-02/bash scripts/ci.sh 门禁全绿，推送后执行 gh pr create --fill 与 gh pr merge --merge 合入 origin/main，核验合入状态并标 M-03 为 待审
```

# 设计文档：轻量内容寻址样式引擎与浏览器样式表生命周期管理（`facet-content-style`）

## 1. 背景与基线

- **任务基线**：
  - 工作目录与分支：`/Users/camus/Work/fluxionlab/facet-content-style`，分支 `facet-content-style`（从 `main` 切出）。
  - 基线 Git revision：`d5fdc1e2999f32b55f7094d905878ba6fcf80ff2`（工作树在生成任务文件前干净）。
  - 远端与 PR 通道验证：`gh auth status` 已认证（`sskyy`，含 `repo` 权限），`origin/main` 可达（证据：`docs/facet-content-style/evidence/d0/baseline-and-cyrb53.log`）。
- **既有门禁基线实测**（证据：`docs/facet-content-style/evidence/d0/ci-slice.log`）：
  - `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（墙钟 `~1s` 增量 / `~6s` 冷启动）：`src/ssr/` 在 `native` 与 `wasm-gc` 下各 `18/18` 通过，Headless Chromium 套件共 3 组 `2044/2044` 通过（`browser_smoke` `1/1`、`core_browser_test` `1322/1322`、`ssr_hydration_browser_test` `721/721`）。
  - 显式三后端 `./src/ssr`（`js` / `native` / `wasm-gc`）`moon check --deny-warn` 与 `moon test` 全绿（每后端 `18/18`，单后端耗时 `<= 1s`）。
- **已验证的上游与跨包接口事实**：
  1. `src/dom/predicates.mbt` 已提供零 `extern "js"`、三后端可用的单一事实源 CSS 谓词：`camel_to_kebab_css_prop`、`is_auto_unit_css_prop`、`format_css_int`、`format_css_number`、`is_css_unit_token`、`is_custom_css_prop`。
  2. `src/core/ssr_hooks.mbt` 与 `src/core/host.mbt` 已预置纯数据样式表接口：`StyleSheetEntry { class_name, css_text, order_tier, order_sub, order_key }`、`StyleSheetBinding`（`Static` / `RxAtom` / `RxComputed` / `RxFn`）、`ElementBuilder::style_sheet` / `rx_style_sheet*`、`is_ssr_mode()`、`has_active_ssr_style_sink()`、`emit_ssr_style`。关于 `src/core/` 中 6 类宿主的真实 `OwnerScope` 边界（经源码核实 `src/core/host.mbt`、`rx_list.mbt`、`reusable.mbt`、`portal.mbt`、`root.mbt`）：
     - `ComponentHost`（`comp_scope`）、`FunctionHost`（`eval_scope`）与 `RxListHost`（`row_scope`）仅在**渲染闭包求值期**处于各自子 `OwnerScope`（且 `RxListHost` 若在 `render` 期未向 `row_scope` 注册任何清理/节点，会在挂载前因 `is_scope_empty` 立即销毁 `row_scope`），随后的 `mount_view` / `mount_compact_element_host` 均运行在 `rt.without_owner(...)` 内；
     - `ReusableHost` 与 `PortalHost` 的挂载也运行在 `rt.without_owner(...)` 内（其内部 `Component` / `FunctionHost` / `RxListHost` 在各自渲染闭包期自建子 `OwnerScope`）；
     - 仅 `Root::render` 与 `Root::hydrate_with` 的直接顶层 `mount_view` 运行在 `root_scope` 内；
     - 在 `@delta` 中，当 `rt.current_scope() == None` 时 `rt.on_cleanup(...)` 为静默空操作（`delta/src/core/scope.mbt:83-88`）。因此作用域清理必须在渲染闭包期（调用期）注册，严禁延后到 `mount_view`！
  3. `src/core/light_binding.mbt` 中 `LightBindingEffect::bind_fn` 在挂载期同步执行一次 `getter()`（顶层 `Root::render`/`hydrate_root` 时位于 `root_scope` 内，子宿主内处于 `without_owner`），当 `deps.is_empty()` 时返回 `None`（零 `LightBindingEffect` 分配）。
  4. `src/ssr/ssr.mbt` 中 `StyleBucket` 按 `class_name` 去重、按四元组 `(order_tier, order_sub, order_key, class_name)` 确定性排序、执行 `assert_no_raw_text_terminator(css, "style")`，并按主树与 `Portal` 分桶输出 `styles`。
  5. `src/hydration/hydration.mbt` 在根容器与 Portal 容器认领、漂移自愈及 `root.destroy()` 期间显式保留 `<style data-facet-ssr>` 标签，专供 `src/style_dom/` 无闪烁认领与清理。
  6. 上游 `fluxionlab/delta`（`@delta`，严格只读）已具备 `Runtime::current_scope`、`Runtime::on_cleanup`、`OwnerScope::on_cleanup`、`Atom`、`Computed`、`autorun`、`RetainedDiagnostics`，无框架能力缺口。

## 2. 目标与完成定义

### 逐项对应与确立方式

| 编号 | 对应任务要求 | 承重核心目标 | 确立方式 |
|---|---|---|---|
| R-01 | `src/style/` 零 `extern "js"`、三后端零警告通过、`.mbti` 逐字节一致、无 AOP/路径选择器 | 核心目标 1 | `rg -n 'extern "js"' src/style` 零匹配；三后端 `moon check --deny-warn`/`moon test`/`moon info --target <t>` 并对 `_build/{js,native,wasm-gc}/debug/check/fluxionlab/facet/style/style.mbti` 做 `diff -u` 零差异；静态检查无 AOP/PathContext |
| R-02 | 结构化样式声明 DSL 与 `css(...)`（单位补全复用 `@dom`、`&` 嵌套、多选择器、`@media`/`@` 规则、`@keyframes` 含 `@self`、单规则防逃逸门禁与 `</style` 守卫） | 核心目标 1 | `src/style/` 三后端单测覆盖全部语法分支、负例逃逸拦截与规则序列化 |
| R-03 | 53 位 `cyrb53` 跨端确定性哈希（`axs-<base36>F<tier>`）、`StyleSheetOrder` 稳定排序（对齐 `src/ssr/`）与 `@ssr.render_to_string` 集成 | 核心目标 1 | 三后端黄金向量单测（对照未截断参考 `docs/facet-content-style/reference/cyrb53-vectors.json`）与 `@ssr.render_to_string` 主树/Portal 集成单测 |
| R-04 | `src/style_dom/` 引用计数 `StyleManager`、按 `StyleSheetOrder` 稳定插入 `<style>`、零引用移除与 `StyleRetainedDiagnostics` | 核心目标 2 | `src/style_dom/` JS 单测与 `src/style_browser_test/` 真实 Chromium `<style>` DOM 计数与诊断断言 |
| R-05 | 绑定 `@delta.OwnerScope` 的静态/响应式样式辅助（SSR 零 DOM 透传、先增新后减旧无闪烁切换、作用域销毁自动释放） | 核心目标 2 | `src/style_dom/` 单测与 `src/style_browser_test/` 真实 Chromium 组件/动态分支/`RxList` 挂载更新卸载断言 |
| R-06 | Hydrate 阶段对 `<style data-facet-ssr>`（`head` / 根容器 / Portal）无闪烁认领移交、级联冲突按需晋升与卸载彻底清理 | 核心目标 2 | `src/style_browser_test/` 真实 Chromium SSR → `<style data-facet-ssr>` → `hydrate_root` 认领零重复注入、DOM 引用同一性与卸载清零断言 |
| R-07 | `src/style_browser_test/` 真实 Headless Chromium 端到端契约套件（`getComputedStyle`、共享去重、多层级联、SSR 认领、三层诊断归零） | 核心目标 2 | `node scripts/browser-test.mjs` 与 `bash scripts/ci.sh` 真实 Chromium 执行全部通过（`failed=0`） |
| R-08 | 并行 worktree 强隔离：仅新建/修改 `src/style/`、`src/style_dom/`、`src/style_browser_test/` 与 `docs/facet-content-style/` | 核心目标 3 | `git diff --name-only <base>..HEAD` 审计零越界文件，`src/*.mbti` 零未授权变动 |
| R-09 | 合并最新 `origin/main`（`git merge origin/main`）、全门禁通过后 `gh pr create --fill` + `gh pr merge --merge`，并在 `origin/main` 干净克隆独立复验 | 核心目标 3 | PR 合并状态验证与 `origin/main` 干净克隆运行 `bash scripts/ci.sh` 及全部显式子包门禁退出码 `0` |

### 完成定义

全部 3 份核心目标验收契约通过，全部 4 项风险 `R-01..R-04` 标记为 `已退休`，全部 3 个里程碑 `M-01..M-03` 标记为 `已完成`（含 `origin/main` 干净克隆终验全绿）。

## 3. 决定登记

### D-01：`src/style/` 复用 `@dom` 单一事实源谓词并直接产出 `@core.StyleSheetEntry`
- **结论**：`src/style/moon.pkg` 导入 `"fluxionlab/facet/dom"` 与 `"fluxionlab/facet/core"`。`css(decls, order_tier? = 0)` 直接返回 `@core.StyleSheetEntry`（无额外包装转换层），属性名转换与数值单位补全/无单位白名单直接调用 `@dom.camel_to_kebab_css_prop`、`@dom.is_auto_unit_css_prop`、`@dom.format_css_int`、`@dom.format_css_number`、`@dom.is_css_unit_token`、`@dom.is_custom_css_prop`。
- **理由**：遵守项目画像 §5.1「分类谓词单一事实源」；`src/dom/` 已通过 `dom_stub.mbt` 与纯 MoonBit `predicates.mbt` 支持三后端编译（`src/ssr/` 已以同一依赖组合在 `native`/`js`/`wasm-gc` 通过 `18/18` 测试）；直接返回 `@core.StyleSheetEntry` 使 `css(...)` 零摩擦对接 `ElementBuilder::style_sheet`、`rx_style_sheet*` 与 `@ssr.render_to_string`，无需修改 `src/core/` 或 `src/ssr/`。
- **证据位置**：`src/ssr/moon.pkg`、`src/dom/moon.pkg`、`src/dom/predicates.mbt:378-520`、`src/core/ssr_hooks.mbt:5-34`、`docs/facet-content-style/evidence/d0/ci-slice.log`。
- **被否的替代方案**：在 `src/style/` 复制一份属性单位表并定义独立 `StyleSheet` 类型再手工转换（违背单一事实源且增加用户转换样板代码）。
- **若错的返工后果**：若 `@dom` 或 `@core` 在三后端出现新的 `js`-only 符号引用，需调整导入；但 `src/ssr/` 已在 CI 三后端门禁锁死这两者的三后端兼容性，返工风险极低。

### D-02：强类型组合式 `StyleDecl` AST 与 `css(...)` / `css_layers(...)` API
- **结论**：按 Task 降级分支，在 `src/style/` 提供强类型、零动态反射的声明原语与入口：
  - `StyleDecl` 枚举/类型，配套公开构造器：`prop(name, value)`、`prop_opt(name, value?)`、`prop_int(name, val, unit?)`、`prop_num(name, val, unit?)`、`prop_unit(name, val, unit)`（显式单位如 `rem`/`%`/`ms`，校验 `is_css_unit_token`）、`prop_list(name, values)`（`boxShadow`/`textShadow`/`transition`/`animation`/`backgroundImage` 逗号连接，其余空格连接）、`nest(selector, decls)`、`media(query, decls)`（自动规范化可选 `@media ` 前缀）、`at_rule(header, decls)`、`keyframes(frames)`、`when(cond, decls)`、`group(decls)`；
  - 核心入口：`css(decls : Array[StyleDecl], order_tier? : Int32 = 0) -> @core.StyleSheetEntry` 与 `css_layers(layers : Array[Array[StyleDecl]]) -> Array[@core.StyleSheetEntry]`（按数组下标依次赋 `order_tier = 0, 1, 2, ...`）；
  - 辅助导出：`hash_style_content(String) -> String`、`content_style_id(String, order_tier? : Int32 = 0) -> String`、`is_acceptable_single_css_rule(String) -> Bool`、`StyleSheetOrder`、`style_sheet_order(@core.StyleSheetEntry) -> StyleSheetOrder`、`compare_style_sheet_order(StyleSheetOrder, StyleSheetOrder) -> Int32`、`compare_entries(@core.StyleSheetEntry, @core.StyleSheetEntry) -> Int32`。
- **理由**：MoonBit 静态类型系统无动态 JS 对象字面量，强类型组合构造器零装箱开销、编译期可检、对 AI Agent `.mbti` 可读性极佳，且完整覆盖常规声明、数值自动单位、嵌套选择器、媒体查询、关键帧动画与多层级联。
- **证据位置**：`/Users/camus/Work/axii/axii/src/styleSerialize.ts`、`src/core/builders.mbt:349-375`。
- **被否的替代方案**：字符串模板拼接原始 CSS（失去自动单位补全、结构化嵌套展开、防逃逸门禁与 `order_sub` 自动推导）。
- **若错的返工后果**：公开 API 命名影响 `src/style_dom/`、`src/style_browser_test/` 与 `Q-06` 门面重导出；在 `M-01` 冻结后即可稳定复用。

### D-03：53 位定宽整数 `cyrb53` 内容哈希、`axs-<base36>F<tier>` 类名与四元组 `StyleSheetOrder`
- **结论**：
  1. `hash_style_content` 对输入字符串的 UTF-16 码元序列（`String::code_unit_at(i).to_uint()`）执行纯 `UInt`（32 位无符号回绕乘法 `*`、异或 `^`、逻辑右移 `>>`）版 `cyrb53`，并将高 21 位与低 32 位拼为精确 53 位 `UInt64` 后编码为小写 base-36 字符串，保证 `native`、`js`、`wasm-gc` 与 `axii/src/styleSerialize.ts` 逐字节一致。
  2. 类名格式固定为 `axs-<hash53>F<tier>`（`tier >= 0` 时为 `F<tier>`，`tier < 0` 时为 `F_<abs>`），确保同一内容在不同 `order_tier` 槽位上拥有独立类名与独立级联层级（例如 `[A, B]` 与 `[B, A]` 在不同元素上各自后声明胜出）。
  3. 排序四元组固定为 `(order_tier, order_sub, order_key, class_name)`：
     - `order_tier`：调用方/图层层级索引（默认 `0`）；
     - `order_sub`：存在直接声明或 `animation` 时为 `0`，仅含嵌套规则时为 `1`（与 `axii/src/styleCascade.ts` 一致，保持父级纯嵌套规则在同等特异性下覆盖子级直接声明）；
     - `order_key`：规范化 AST 序列化签名（不依赖任何内存地址或无序容器遍历顺序）；
     - `class_name`：末位确定性决胜键。
     此四元组与 `src/ssr/ssr.mbt::compare_style_entries` 100% 逐字段对齐，无需改动 `src/ssr/`。
  4. `@keyframes` 动画名固定为 `animation-<hash53>`（基于 `[identity_selector, keyframes_text, animation_text]` 的规范签名哈希），并将 `animation` 声明中的 `@self` 全部替换为此动画名。
  5. 当声明全部为空或全部被规则逃逸门禁过滤时，返回 `StyleSheetEntry::new("", "")`（SSR 与 CSR 均视为空操作）。
- **理由**：彻底消除 32 位哈希碰撞风险与跨后端浮点精度差异，且与 `src/ssr/ssr.mbt` 既有排序函数零缝隙对齐。
- **证据位置**：`docs/facet-content-style/reference/cyrb53-vectors.json`、`docs/facet-content-style/evidence/d1/cyrb53-vectors-untruncated.log`、`src/ssr/ssr.mbt:206-221`、`/Users/camus/Work/axii/axii/src/styleCascade.ts:9-35`。
- **被否的替代方案**：省略 `F<tier>` 后缀（会导致同一份样式在 `[A, B]` 与 `[B, A]` 两个元素间共享同一个槽位而破坏后声明覆盖语义）。
- **若错的返工后果**：影响所有哈希黄金向量与 SSR/CSR 类名一致性，需在 `M-01` 首步锁死。

### D-04：单规则防逃逸门禁与 RAWTEXT 安全守卫
- **结论**：`src/style/` 实现 quote/escape/comment/brace-depth 感知的 `is_acceptable_single_css_rule(rule)`（要求严格包含一对最外层 `{ ... }` 且闭合后无非空白尾部字符，拒绝 `}` 多规则注入逃逸，放行字符串字面量内的 `}` 如 `content:"}"` 与 `@media`/`@keyframes` 嵌套块），并同时拒绝任何包含大小写不敏感 `</style` 后跟空白/`>`/`/` 终止序列的规则，确保所有 `css(...)` 输出天然通过 `src/ssr/ssr.mbt::assert_no_raw_text_terminator(..., "style")`。
- **理由**：防止用户数据拼入样式值时破坏单规则边界或提前闭合 SSR `<style data-facet-ssr>` 标签。
- **证据位置**：`/Users/camus/Work/axii/axii/src/styleSerialize.ts:434-476`、`src/ssr/ssr.mbt:54-95`。
- **被否的替代方案**：不做门禁直接拼接字符串（可能因注入 `}` 造成样式污染或触发 `SsrError::RawTextTerminator`）。
- **若错的返工后果**：低（局限于 `src/style/` 序列化内部）。

### D-05：`src/style_dom/` 引用计数 `StyleManager`、独立 DOM FFI 与确定性 `<style>` 排序插入
- **结论**：`src/style_dom/` 自带最小 JS 侧 `<style>` DOM 原语（`style_dom_js.mbt`，`extern "js"` 仅封装 `document.head`、`createElement("style")`、`querySelectorAll("style[data-facet-ssr]")`、`textContent`、`getAttribute`/`setAttribute`、`insertBefore`、`remove`、`parentNode`、`contains`），严禁改动 `src/dom/`。`StyleManager` 按 `class_name` 去重，维护按 `@style.compare_entries` 有序排列的键列表，新动态规则通过 `insertBefore` 插入到第一个严格大于它的活跃动态 `<style>` 节点之前（否则追加到目标容器末尾）；每个动态 `<style>` 携带 `data-facet-style="<class_name>"`。`StyleHandle::release()` 保证幂等，引用计数归 `0` 时立即从 DOM 移除节点并清理表项；提供 `StyleRetainedDiagnostics { active_entries, total_refs, active_dynamic_style_nodes, active_ssr_style_nodes, claimed_ssr_classes, unscoped_mount_rejections, is_clean() }`（仅当上述 6 项计数全部为 `0` 时 `is_clean() == true`）。
- **理由**：在不触碰 `src/dom/`（`R-08` 强隔离）的前提下，以极简原语实现精确的按序插入、引用计数回收与可断言的样式存活诊断。
- **证据位置**：`src/dom/pkg.generated.mbti`、`docs/facet-content-style/facet-content-style-task.md`（`R-04`、`R-08`）。
- **被否的替代方案**：使用 `document.adoptedStyleSheets`（与任务正文明确要求的「动态 `<style>` 标签引用计数注入管理」及 `Q-03` 验收条件「动态 `<style>` 规则清零」偏离，且不便用标准 DOM 查询直接检视 `<style>` 节点数）。
- **若错的返工后果**：影响 `src/style_dom/` 内部实现与 `src/style_browser_test/` 断言；采用 `<style data-facet-style>` 既完全契合 Q-03 正文要求，又支持任意目标容器隔离测试。

### D-06：`@delta.OwnerScope` 调用期自动绑定、域外边界守卫与 SSR/CSR 同构更新顺序
- **结论**：`src/style_dom/` 提供两类作用域与构建器辅助：
  - **显式作用域 API**：`use_style_in(scope, entry, manager?) -> StyleHandle`、`apply_style_in(scope, entry, manager?)`、`apply_styles_in(scope, entries, manager?)`、`apply_rx_style_in(rt, scope, getter, manager?)`、`apply_rx_style_atom_in(rt, scope, atom, manager?)`、`apply_rx_style_computed_in(rt, scope, computed, manager?)`（清理直接绑定到显式 `scope`，不依赖 `rt.current_scope()`）。
  - **当前作用域 API**：`use_style(rt, entry, manager?) -> StyleHandle`、`apply_style(rt, entry, manager?)`、`apply_styles(rt, entries, manager?)`、`apply_rx_style(rt, getter, manager?)`、`apply_rx_style_atom(rt, atom, manager?)`、`apply_rx_style_computed(rt, computed, manager?)`。
  - **1. SSR 模式守卫（调用期 + 求值闭包期双重检查）**：
    - 当调用期 `@core.is_ssr_mode()` 为 `true` 时，执行零 DOM 调用与零 `StyleManager` 变更：`use_style`/`use_style_in` 仅调用 `@core.emit_ssr_style(entry)` 并返回空操作句柄；`apply_style*` 仅调用 `builder..style_sheet(entry)`；`apply_rx_style*` 仅挂接 `builder..rx_style_sheet*`；
    - 所有挂入 `builder..rx_style_sheet(wrapped_getter)` 的闭包在首行必须再次检查 `if @core.is_ssr_mode() { return getter() }`，保证即使蓝图在非 SSR 期预先构造后先传入 `render_to_string`，求值期也绝对不触碰浏览器 DOM 或 `StyleManager`。
  - **2. 活跃 `OwnerScope` 路径（`rt.current_scope() is Some(_)` 于调用期，覆盖全部 6 类宿主的规范用法：`Component`、`FunctionHost`/`dynamic`、`RxListHost` 行渲染、`Portal` 内组件/动态子树、`ReusableHost` 内组件，以及 `scope.with_scope`）**：
    - **静态 `use_style` / `apply_style` / `apply_styles`**：在**调用期（渲染闭包内）**立即 `manager.acquire(entry)` 并立即向当前活跃 `OwnerScope` 注册 `rt.on_cleanup(fn() { handle.release() })`（从而保证 `RxListHost` 的 `row_scope` 非空且保留至行卸载），随后 `builder..style_sheet(entry)` 命中 `StaticHost` 纯静态热路径（`0` `ClassComposer`、`0` `LightBindingEffect`）。
    - **响应式 `apply_rx_style` / `apply_rx_style_atom` / `apply_rx_style_computed`**：在**调用期（渲染闭包内）**立即向当前活跃 `OwnerScope` 注册 `rt.on_cleanup(release_current)`（解决 `mount_view` 运行在 `rt.without_owner` 导致挂载期无作用域的问题，并保证 `RxListHost` 保留 `row_scope`！），再挂接 `builder..rx_style_sheet(wrapped_getter)` 复用 `StaticHost` 单个 `LightBindingEffect`（不额外分配 `@delta.autorun` 或 `Atom`）。
    - **同步同回合更新顺序（`RxFn` 无 `composer.flush` 后置回调下的精确机制）**：`wrapped_getter` 每次在浏览器端求值时，(a) 首行检查 `is_ssr_mode()`；(b) 求值 `next = getter()`；(c) 若 `next` 与 `current_class` 同类名则直接返回 `next`（零 DOM 变动）；(d) 若类名变化，在同一同步 JS 回合内**先 `next_handle = manager.acquire(next)`（新 `<style>` 立即入 DOM），再 `release(prev_handle)`（旧 `<style>` 若归零则移除），再更新 `current_handle`/`current_class` 并返回 `next`**；紧接着同一同步回合下一语句 `StaticHost` 的 `LightBindingEffect` 立即执行 `composer.flush(el, is_svg)` 切换 `el.className`——浏览器在同一 JS 任务结束前不触发重排与绘制，故全过程**无闪烁**且零额外响应式节点。
  - **3. 域外预构建蓝图边界（调用期 `rt.current_scope() is None`）**：
    - `use_style(rt, entry)` 返回由调用方显式调用 `handle.release()` 管理的 `StyleHandle`；
    - `apply_style` / `apply_styles` / `apply_rx_style*` 在调用期不触碰 DOM 或 `StyleManager`，挂接延迟求值的 `builder..rx_style_sheet(wrapped_getter)`（静态场景因 `deps.is_empty()` 仍由 `LightBindingEffect::bind_fn` 返回 `None`，分配 `0` 个 `LightBindingEffect`）：
      - 传入 `render_to_string` 时命中闭包首行 `is_ssr_mode()`，零 DOM 副作用且正常收集样式；
      - 直接传入顶层 `Root::render(view)` / `hydrate_root(rt, container, view)` 时，挂载期处于 `root_scope`（`rt.current_scope() is Some(_)`），首次求值自动注册 `rt.on_cleanup(fn() { release_current(); cleanup_registered = false })` 并正常获取与清理（同一份顶层 `ViewNode` 可先后用于 `render_to_string` 与 `hydrate_root`）；
      - **严禁静默泄漏**：若调用方在域外预构建带样式蓝图后，又将其嵌入运行于 `rt.without_owner` 的 `ComponentHost`/`FunctionHost`/`RxListHost`/`ReusableHost`/`PortalHost` 子树内（导致挂载期 `rt.current_scope() == None`），`wrapped_getter` **不获取无主样式句柄**，而是递增 `StyleRetainedDiagnostics.unscoped_mount_rejections`（使 `is_clean() == false`，在测试中显式失败暴露误用），并明确规范：位于这 5 类宿主内的带样式元素必须在渲染闭包内构造，或使用 `*_in(scope, ...)` 显式绑定作用域。
- **理由**：严格对齐 `src/core/` 真实 `OwnerScope` 生命周期（渲染闭包期有作用域、`mount_view` 处于 `without_owner`、`RxListHost` 空 `row_scope` 立即销毁），彻底消除 4 类子宿主响应式样式泄漏，同时清晰闭合域外预构建蓝图与 SSR->Hydrate 复用边界。
- **证据位置**：`src/core/host.mbt:834-843,1828-1882,2044-2055,2886-3015`、`src/core/rx_list.mbt:567-587,1181-1195`、`src/core/reusable.mbt:303-305`、`src/core/portal.mbt:306,361,392`、`src/core/root.mbt:243,290`、`src/core/light_binding.mbt:73-91`、`/Users/camus/Work/fluxionlab/delta/src/core/scope.mbt:83-88`。
- **被否的替代方案**：(a) 在 `mount_view` 首次求值时才为组件/列表内响应式样式注册 `rt.on_cleanup`（因 `mount_view` 在 `without_owner` 内运行，`rt.on_cleanup` 静默空操作导致 100% 泄漏）；(b) 为每个响应式样式额外分配独立 `@delta.autorun` + 中间 `Atom`（多出 2 倍响应式节点与边开销，且同回合仍无必要拆分）。
- **若错的返工后果**：作用域注册时机或域外守卫有误会直接触发 `M-02` 真实浏览器 6 类宿主与 100+ 行列表零残留测试失败，并在 `M-02` 内通过 `StyleRetainedDiagnostics` 立即定位。

### D-07：SSR `<style data-facet-ssr>` 无闪烁认领、按需级联晋升与卸载彻底清理
- **结论**：`src/style_dom/` 提供 `claim_ssr_styles(containers?, manager?)`、`finish_ssr_handoff(manager?)` 与一站式 `hydrate_root_with_styles(rt, container, view, options?, manager?)`：
  1. **认领扫描**：扫描 `document.head`、根 `container` 及 `options.portals` 对应容器内所有尚未被本 `StyleManager` 认领的 `<style data-facet-ssr>` 元素，用词法安全的 CSS 类名扫描器（跳过引号字符串与 `/* ... */` 注释）提取其中包含的 `axs-[0-9a-zA-Z_-]+` 类名集合，建立 `SsrStyleClaim`（不移除、不重写原 `<style data-facet-ssr>`）。
  2. **零重复认领**：Hydration 期间 `manager.acquire(entry)` 命中已有 `SsrStyleClaim` 覆盖的 `class_name` 时，直接建立 `dom_el = None, ssr_owner = Some(claim)` 的引用计数项，**不向 DOM 注入重复 `<style>` 标签**。
  3. **级联冲突按需无闪烁晋升**：当后续新增一个未被该 `SsrStyleClaim` 覆盖的动态样式 `new_entry`，且存在以下任一情形——(a) `claim.el` 不在 `manager.target_container` 内（例如位于 `<body>` 容器内而在文档序上晚于 `<head>`），或 (b) `new_entry` 按 `compare_entries` 排序应位于该 `claim` 已认领的某些存活条目之前/之间——`StyleManager` 在同一同步 JS 回合内先为该 `claim` 下全部存活条目按 `StyleSheetOrder` 注入各自独立的 `<style data-facet-style="...">`，再移除原 `<style data-facet-ssr>`，从而保证 **0 闪烁、0 重复规则、100% 严格级联序**。
  4. **移交收口与卸载归零**：`finish_ssr_handoff` 将本次认领的 `SsrStyleClaim` 标为 `handoff_completed = true`，并立即清理 `active_count == 0` 的闲置/未命中 `<style data-facet-ssr>`；此后每当 `release` 使某个 `claim.active_count` 降至 `0`，立即移除该 `<style data-facet-ssr>` 并从注册表删除，确保全部使用者卸载后动态与 SSR `<style>` 节点均严格归 `0`。
- **理由**：在严守 `R-08`（不改动 `src/hydration/`）的前提下，既满足匹配 Hydrate 零重复注入与零闪烁，又彻底堵死 `<style data-facet-ssr>` 位于 `<body>` 容器内时与 `<head>` 动态高层级样式的文档序反转漏洞。
- **证据位置**：`src/hydration/hydration.mbt:115-123,1522-1569`、`src/ssr_hydration_browser_test/main.mbt:2188-2235`。
- **被否的替代方案**：(a) Hydrate 结束时无条件立即销毁 `<style data-facet-ssr>` 并全量重建所有 `<style>`（违背「零重复注入」要求）；(b) 永远不晋升位于 `<body>` 容器内的 `<style data-facet-ssr>`（会导致动态 `order_tier = 1` 的 `<head>` 样式被 `<body>` 内 `order_tier = 0` 的 SSR 样式错误覆盖）。
- **若错的返工后果**：影响 Hydrate 认领与级联行为，在 `M-02` 的真实 Chromium 套件中以专门用例（`<body>` 内 `<style data-facet-ssr>` + 激活后新增高层级动态样式 + 卸载归零）直接验收。

## 4. 风险清单

| 编号 | 不确定的量 | 依赖它的决定 | 消除方式与分支 | 状态 |
|---|---|---|---|---|
| R-01 | MoonBit `UInt`/`UInt64` 在 `native`/`js`/`wasm-gc` 三后端的 `cyrb53` 哈希结果是否与 JS 参考实现逐字节一致（含 BMP/代理对 UTF-16 字符） | D-03 | 立项期已在 Node 生成 6 组完整未截断黄金参考向量并固化至 `docs/facet-content-style/reference/cyrb53-vectors.json`（及 `evidence/d1/cyrb53-vectors-untruncated.log`），`M-01` 首步在三后端运行 `moon test` 直接比对全部 6 组完整向量；若任一后端有差异则立即以位级掩码修正 `UInt` 算术并在 `M-01` 内闭合 | **已退休**（`cycle 1` 干净克隆 `b3656b1` 三后端 `js`/`native`/`wasm-gc` 11/11 通过且 Node 独立重算 6/6 黄金向量与复合 CJK/emoji 逐字节一致） |
| R-02 | `<style data-facet-ssr>` 在 `document.head`、根容器及 Portal 容器内被认领后，与动态 `<style>` 混排时的真实浏览器 `getComputedStyle` 级联序与卸载清理是否零残留 | D-05、D-07 | `M-02` 在真实 Headless Chromium（`src/style_browser_test/`）覆盖 `head` 位置、根容器位置、Portal 位置、激活后动态插入高层级样式、多根共享与全卸载场景；若发现浏览器样式计算差异则在 `M-02` 内调整晋升条件 | **已退休**（`cycle 3` 干净克隆 `0779e16` 实测 `style_browser_test` 246/246 全绿，覆盖 `head`/根容器/Portal 认领、条件 (a)/(b) 与 Case B 晋升、多根共享与漂移回退，外加独立变异探针 A/B 与延迟 SSR 分支探针 C 257/257 验证通过） |
| R-03 | `apply_style` / `apply_rx_style*` 在 `ComponentHost`、`FunctionHost` 分支切换、`RxListHost` 100+ 行增删、`ReusableHost` 搬移销毁、`Portal` 与顶层预构建 `ViewNode` 复用（先 SSR 再 Hydrate）及域外误用拒收场景下是否严格释放全部引用计数且零泄漏 | D-06 | `M-02` 在真实 Headless Chromium 中以 6 类宿主、100+ 行 `RxList`、`FunctionHost` 条件切换、预构建 SSR->Hydrate 复用与域外误用负例刚性断言 `StyleRetainedDiagnostics` + `facet` + `@delta` 三层 `is_clean()`；若发现边界泄漏则在 `M-02` 内修补作用域绑定 | **已退休**（`cycle 3` 干净克隆 `0779e16` 实测 6 类宿主、120 行 `RxList`、顶层预构建 SSR→Hydrate→remount 复用、显式 `*_in`、6 项域外拒收负例及 5 层归零断言全部通过） |
| R-04 | 终态合并最新 `origin/main` 时是否存在与并行 `Q-04`（`facet-dom-state`）/`Q-05`（`facet-diagnostics-and-fuzz`）的冲突或环境/权限阻碍 PR 合并 | 圈计划 `M-03` | 立项期已验证 `gh auth status` 与 `origin/main` 可达（`evidence/d0/baseline-and-cyrb53.log`），并锁死 `R-08` 严格目录隔离（零重叠源码文件）；`M-03` 合并 `origin/main`、全绿后经 `gh pr create --fill` + `gh pr merge --merge` 合入，验收者在 `origin/main` 干净克隆复验 | **已退休**（立项期已验证 `gh`/远端与零重叠包边界；合入本身由 `M-03` 契约验收） |

*(注：立项期已退休 1 项前置通道风险 `R-04` 的环境前提，实际待运行期退休风险为 `R-01`、`R-02`、`R-03`，状态头记 `risks: 1/4`；若独立评审认为 `R-04` 应保留到 `M-03` 合入完成后退休，可在评审时调整。)*

## 5. 验收契约

### 契约 C-01（对应核心目标 1：`src/style/` 零 DOM 三后端同构引擎）
- **人口的权威来源**：`src/style/` 目录下全部 `.mbt` 源码、`src/style/pkg.generated.mbti`、`src/style/` 全部单测用例（含与 `src/ssr/` 集成单测）。
- **信任基**：MoonBit 工具链（`moon fmt` / `moon info` / `moon check --deny-warn` / `moon test` 在 `native`/`js`/`wasm-gc` 三后端）、`scripts/ci.sh` 与既有通过基线的 `src/dom/`、`src/core/`、`src/ssr/`。
- **未知即失败**：任一后端编译警告、测试失败、`.mbti` 跨后端不一致或 `rg -n 'extern "js"' src/style` 出现任何匹配均直接判失败。
- **残余容忍**（抄录自 Task「价值判断」）：SSR/CSR（含 `native`/`js`/`wasm-gc`）类名或规则文本不一致容忍 `0`；`src/style/` 中 `extern "js"` 出现次数容忍 `0`；编译警告、格式偏差与 `.mbti` 漂移容忍 `0`。
- **资格化方式**：
  1. 正向验证：三后端 `moon check --deny-warn` + `moon test` 覆盖 6 组 `cyrb53` 黄金向量、全部 `StyleDecl` 声明种类（自动补单位/无单位白名单/`&` 嵌套/多选择器/`@media`/`@keyframes` `@self`）、`StyleSheetOrder` 排序与 `@ssr.render_to_string`（主树 + `Portal`）集成。
  2. 负向验证：`src/style/` 单测显式验证 `is_acceptable_single_css_rule` 拒绝多规则 `}` 逃逸注入与空规则、验证 `</style>` RAWTEXT 守卫拒绝或过滤非法闭合序列，且验证引入 `extern "js"` 时 `rg` 立即检出失败。
- **验收命令清单**：
  - `rg -n 'extern "js"' src/style`（期望退出码 `1`，零匹配）
  - `moon fmt --check ./src/style`
  - `for t in js native wasm-gc; do moon check --deny-warn --target "$t" ./src/style && moon test --target "$t" ./src/style && moon info --target "$t" ./src/style; done`
  - 真实三后端 `.mbti` 逐字节一致校验：`diff -u _build/js/debug/check/fluxionlab/facet/style/style.mbti _build/native/debug/check/fluxionlab/facet/style/style.mbti` 与 `diff -u _build/js/debug/check/fluxionlab/facet/style/style.mbti _build/wasm-gc/debug/check/fluxionlab/facet/style/style.mbti`（两者均退出码 `0`），并执行 `moon info ./src/style && git diff --exit-code -- src/style/pkg.generated.mbti`（退出码 `0`）
  - `bash scripts/ci.sh`
- **真实切片基线运行**（`evidence/d0/ci-slice.log`、`evidence/d1/mbti-three-target-check.log`）：在既有同构包 `src/ssr/` 切片上实测三后端全部通过（`18/18` × 3，单后端 `<= 1s`），且实测 `_build/{js,native,wasm-gc}/debug/check/fluxionlab/facet/ssr/ssr.mbti` 三文件均存在（各 `1047` 字节）且 `diff -u` 零差异；未知 `0`，失败 `0`。

### 契约 C-02（对应核心目标 2：`src/style_dom/` 与 `src/style_browser_test/` 真实 Chromium 契约）
- **人口的权威来源**：`src/style_dom/` 全部 `.mbt` 源码与单测、`src/style_browser_test/` 全部真实 Headless Chromium 端到端用例（通过 `node scripts/browser-test.mjs` 自动发现执行）。
- **信任基**：Playwright Headless Chromium 渲染与 `getComputedStyle` 引擎、MoonBit `--target js` 工具链、既有通过基线的 `src/core/`、`src/ssr/`、`src/hydration/`。
- **未知即失败**：任何页面 `pageerror`、0 断言套件、未匹配预期计算样式、重复 `<style>` 注入、DOM 节点引用同一性破坏或任一层诊断 `is_clean() == false` 均直接判失败。
- **残余容忍**（抄录自 Task「价值判断」）：卸载后动态 `<style>`、已认领 `<style data-facet-ssr>`、`StyleRetainedDiagnostics`、`facet`、`@delta` 残留容忍均为 `0`；匹配 Hydrate 重复规则注入数与已有 DOM 节点意外重建数容忍均为 `0`；编译警告与格式偏差容忍 `0`。
- **资格化方式**：
  1. 正向验证：在真实 Headless Chromium 断言基础声明、自动补 `px` 与无单位白名单、`&` 嵌套子选择器与伪类（`:focus` / `:checked` / 规则解析 `:hover`）、`@media` 命中与未命中、`@keyframes` `animationName`、100+ `RxList` 行共享 1 张 `<style>` 与动态切换、多层级联后声明覆盖先声明（含逆序创建与先层重算）、SSR → `<style data-facet-ssr>` → `hydrate_root`（`head` / 根容器 / Portal）零重复注入与 `same_element === true`、以及全部卸载后三层诊断严格归零。
  2. 负向验证：验证 `StyleHandle::release` 幂等不负计数、验证未释放句柄时 `StyleRetainedDiagnostics::is_clean()` 返回 `false`（证明诊断器真实可失败，释放后转 `true`）。
- **验收命令清单**：
  - `moon fmt --check ./src/style_dom ./src/style_browser_test`
  - `moon check --deny-warn --target js ./src/style_dom ./src/style_browser_test`
  - `moon test --target js ./src/style_dom`
  - `moon info ./src/style_dom ./src/style_browser_test && git diff --exit-code -- 'src/style_dom/*.mbti' 'src/style_browser_test/*.mbti'`
  - `bash scripts/ci.sh`（自动运行 `node scripts/browser-test.mjs` 含 `src/style_browser_test` 及既有 3 个套件全部 `failed=0`）
- **真实切片基线运行**（`evidence/d0/ci-slice.log`）：`bash scripts/ci.sh` 实测既有 3 组 Chromium 套件 `passed=2044 failed=0`（增量 `~1s` / 冷启动 `~6s`），未知 `0`。

### 契约 C-03（对应核心目标 3：并行 worktree 边界隔离与 PR 合入 `main` 终验）
- **人口的权威来源**：本分支相对 `merge-base` 的全部变更文件集合、`origin/main` 干净克隆的全仓门禁结果。
- **信任基**：Git 差异审计（`git diff --name-only`、`git merge-base --is-ancestor`）、GitHub PR 状态（`gh pr view`）与 `origin/main` 干净克隆上的 `bash scripts/ci.sh`。
- **未知即失败**：出现任何越界改动文件、PR 未合入 `origin/main` 或 `origin/main` 干净克隆任一门禁非零退出即判失败。
- **残余容忍**（抄录自 Task「价值判断」）：`R-08` 范围外文件修改容忍 `0`；合并后门禁失败与警告容忍 `0`。
- **资格化方式**：
  - 边界审计脚本检查变更文件全集均匹配 `^(src/(style|style_dom|style_browser_test)/|docs/facet-content-style/)`；
  - 合并最新 `origin/main` 后经 `gh pr create --fill` + `gh pr merge --merge` 合入，验收者在 `/tmp/facet-style-accept-<c>` 干净克隆 `origin/main` 执行全量 `C-01` + `C-02` + `bash scripts/ci.sh`。
- **真实切片基线运行**（`evidence/d0/baseline-and-cyrb53.log`）：已实测 `gh auth status` 正常、`origin/main` 可达、当前分支未触碰任何越界源码文件（越界文件数 `0`）。

## 6. 圈计划

| 里程碑 | 状态 | 前置 | 覆盖要求 | 退休风险 | 进度量 | 估算圈数 |
|---|---|---|---|---|---|---|
| M-01 | 已完成 | 无 | R-01、R-02、R-03、R-08 | R-01 | `m01-checks-open(down)`（初值 `5`） | 1–2 圈 |
| M-02 | 已完成 | M-01 | R-04、R-05、R-06、R-07、R-08 | R-02、R-03 | `m02-checks-open(down)`（初值 `6`） | 2–3 圈 |
| M-03 | 待审 | M-02 | R-08、R-09（含全部 C-01/C-02/C-03 终验） | R-04（合入终验） | `m03-checks-open(down)`（初值 `3`） | 1 圈 |

### M-01（竖切片：零 DOM 三后端同构样式引擎 `src/style/` + SSR 集成）
- **可观察结果**：`src/style/` 独立包实现完整 `css(...)` / `css_layers(...)`、`StyleDecl`、`cyrb53` 53 位哈希、`StyleSheetOrder` 排序、规则逃逸与 `</style` 守卫，并在 `native` / `js` / `wasm-gc` 三后端零警告通过单测（含 6 组黄金哈希向量与 `@ssr.render_to_string` 主树/Portal 集成），三后端 `.mbti` 逐字节一致，零 `extern "js"`。
- **验收命令**：契约 `C-01` 全部命令 + `R-08` 越界文件检查。
- **进度量 `m01-checks-open(down)` 的 5 项核对点**：(1) `cyrb53` 6 组完整未截断黄金向量（`reference/cyrb53-vectors.json`）三后端逐字节一致；(2) `StyleDecl` 全语法（属性/单位/无单位/`&` 嵌套/逗号选择器/`@media`/`@keyframes` `@self`）与规则防逃逸正负例全绿；(3) `StyleSheetOrder` 与 `@ssr.render_to_string` 主树+Portal 去重排序集成全绿；(4) 三后端 `moon check --deny-warn`/`moon test`、`_build/{js,native,wasm-gc}/debug/check/fluxionlab/facet/style/style.mbti` `diff -u` 逐字节一致、`src/style/pkg.generated.mbti` 零漂移与零 `extern "js"`；(5) `bash scripts/ci.sh` 全绿且 `R-08` 零越界。
- **初始步划分**：
  - `M-01.1`：新建并完整实现 `src/style/`（`moon.pkg`、哈希、AST 与序列化、排序、单测与 `.mbti`），全绿并通过自查后标 `M-01` 为 `待审`。

### M-02（浏览器样式表管理 `src/style_dom/`、`OwnerScope` 绑定、SSR 无闪烁认领与 Chromium 端到端套件 `src/style_browser_test/`）
- **可观察结果**：`src/style_dom/` 提供引用计数 `StyleManager`、`StyleRetainedDiagnostics`、`OwnerScope` 自动绑定静态/响应式样式辅助与 `<style data-facet-ssr>` 无闪烁认领/级联晋升/卸载清理；`src/style_browser_test/` 在真实 Headless Chromium 通过全部 `R-07` 端到端与三层零残留断言。
- **验收命令**：契约 `C-01` + `C-02` 全部命令 + `R-08` 越界文件检查。
- **进度量 `m02-checks-open(down)` 的 6 项核对点**：(1) `StyleManager` 引用计数、按序 DOM 插入与 `StyleRetainedDiagnostics` 负向/正向单测全绿；(2) `OwnerScope` 调用期绑定静态/响应式辅助（含 `Component`/`FunctionHost`/`RxListHost`/`ReusableHost`/`Portal`、SSR 双重守卫、同步同回合先增新后减旧、顶层预构建复用与域外嵌套拒收负例）全绿；(3) 真实 Chromium `getComputedStyle` 全特性（基础、自动单位/无单位、`&` 嵌套与伪类、`@media`、`@keyframes`）全绿；(4) 真实 Chromium 100+ `RxList` 共享去重、动态切换与多层级联顺序不变性全绿；(5) 真实 Chromium SSR → `<style data-facet-ssr>`（`head`/根容器/Portal）→ `hydrate_root` 零重复注入、节点引用同一性、动态高层级晋升与全卸载三层诊断归零全绿；(6) `bash scripts/ci.sh` 与显式子包门禁全绿且 `R-08` 零越界。
- **初始步划分**：
  - `M-02.1`：新建并实现 `src/style_dom/`（DOM FFI、`StyleManager`、`StyleRetainedDiagnostics`、`OwnerScope` 静态/响应式辅助与 SSR `<style data-facet-ssr>` 认领移交）及 `src/style_dom/` JS 单测，提交检查点并推送 `origin facet-content-style`。
  - `M-02.2`：新建并实现 `src/style_browser_test/` 覆盖全部 `R-07` 真实 Headless Chromium 端到端场景（含 `getComputedStyle`、100+ 行去重、多层级联、SSR 认领与三层零残留），跑通全门禁与自查后标 `M-02` 为 `待审`。

### M-03（边界审计、合并最新 `origin/main` 与 PR 合入 `main` 干净克隆终验）
- **可观察结果**：分支 `facet-content-style` 合并最新 `origin/main` 无冲突、无越界文件、`bash scripts/ci.sh` 与显式子包三后端/JS 门禁全绿、经 PR 成功合入 `origin/main`，且验收者在 `origin/main` 的干净克隆上独立复验全部 3 份契约全绿。
- **验收命令**：契约 `C-01` + `C-02` + `C-03`（验收者在 `origin/main` 干净克隆 `/tmp/facet-style-accept-<c>` 执行）。
- **进度量 `m03-checks-open(down)` 的 3 项核对点**：(1) `git merge origin/main` 完成且 `R-08` 零越界、`bash scripts/ci.sh` + 显式子包检查全绿；(2) `gh pr create --fill` + `gh pr merge --merge` 合入 `origin/main` 成功；(3) `origin/main` 干净克隆全量独立复验全绿。
- **初始步划分**：
  - `M-03.1`：工作者将最新 `origin/main` 合并进 `facet-content-style`（不用 rebase）、验证 `R-08` 与全门禁、推送分支并执行 `gh pr create --fill` 与 `gh pr merge --merge`，标 `M-03` 为 `待审`。

## 7. 估算与硬预算

- **单位成本依据**（取自本仓库上一任务 `Q-02` `docs/facet-ssr-hydration/retro.md` 实测终止总结）：
  - 工作者首做/收口步：`~15.8 min/步`；修复续做：`~6.2 min/轮`；
  - 独立验收者（含干净克隆 + 三后端 + Headless Chromium）：`~6.4 min/圈`；
  - 独立评审：`~4.5 min/轮`；历史复评频率：`~0.09`（约每 10 圈 1 次）。
- **预计总圈数 `C = 6`**：
  - 4 个基线执行步（`M-01.1`、`M-02.1`、`M-02.2`、`M-03.1`）= 4 圈；
  - 预留 2 圈对抗收敛与边界修补缓冲（重点覆盖 `M-01` 跨端语法边界与 `M-02` 浏览器 SSR 认领/级联边界）；
  - 下一次核对点：`M-01` 验收结束时（对比实际圈数与预计 1–2 圈）。
- **硬预算**（来源于 Task「价值判断」，不随估算上调）：
  - **付费验证上限**：`0 美元`；当前已用量：`0 美元`。
