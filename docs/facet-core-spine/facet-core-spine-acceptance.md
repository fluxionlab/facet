# facet-core-spine 验收记录

## 未闭合缺陷

无。第 12 圈独立验收（基于提交 `174a516` 的干净克隆 `/tmp/facet-accept-12` 与 `/tmp/facet-accept-12b`，已清理）已确认阻塞缺陷 `DEF-08` 完全闭合、零新增阻塞缺陷；里程碑 `M-03` 全部检查项归零（`m03-checks-open(down)` 从 `1` 降至 `0`，完整序列 `5, 5, 4, 0 || 5, 4, 2, 0 || 4, 3, 3, 2, 2, 1, 0`），风险 `R-03` 标为 `已退休`（`risks: 5/5`），`M-03` 标为 `已完成`（`milestones: 3/3`），且全任务最终核验（`R-01`..`R-09`、全部 3 份核心目标验收契约、`bash scripts/ci.sh` 全 6 道门禁及三后端一致性）全部通过。本圈最终验收结论：**`已完成`**。

### 缺陷卡片 `DEF-08`（已闭合 · 第 12 圈独立复验通过）

- **状态**：**已闭合**（提交 `174a516`，机制：`生命周期未闭合` · `src/core`）。
- **复验与结构闭合证据**：
  1. **先红后绿独立复现**：在提交 `174a516` 的干净克隆 `/tmp/facet-accept-12` 中临时将 `src/core/` 检出回修复前提交 `c6ba6c8` 并运行 `node scripts/browser-test.mjs`，稳定复现精确 `14` 项红灯（`8A(Q2c)`、`8B(Q2c-layout)` 与 `8C(Q7 element_children & static_array)`，`REPRO_EXIT_CODE=1`，与 `docs/facet-core-spine/evidence/cycle-12/repro-before-fix.log` 完全一致）；恢复 `174a516` 后 `core_browser_test` `1322/1322` 全绿。
  2. **结构性不变量核查**：
     - `src/core/host.mbt` 的 `ComponentHost::push_layout_cleanup` 与 `ComponentHost::push_effect_cleanup` 均在 `self.destroyed == true` 时于 `self.rt.without_owner` 下立即同步执行 `cleanup()` 且仅执行 1 次；
     - `src/core/host.mbt` 的 `mount_view`、`materialize_children_into`、`mount_static_array_host` 及 `src/core/reusable.mbt` 的 `mount_reusable_host` 统一以 `!ctx.gen.alive` 截断失活代次尾随挂载，使死代结构性地无法实例尾随组件或窃取活后继 `v2` 的共享 `ReusableHandle`。
  3. **独立对抗验证全绿**：在干净克隆运行 `accept12_browser_test` 与 `accept12b_browser_test`，覆盖离屏 `notify_attach()` `use_layout_effect` 自销毁返回 `Some(cleanup)`、`RxListHost` 初始与动态行 `use_layout_effect`/`use_effect` 自清 `list.clear()` 返回 `Some(cleanup)`、父 `FunctionHost` `use_effect` 自卸载返回 `Some(cleanup)`，以及 `Q7` 死代尾随共享 `ReusableHandle` 跨 `Fragment` / `ContextProvider` / `Component::render` / `RxListHost` 四类容器截断与 `Context` 栈平衡，全部通过且双层存活诊断严格归零。

### 缺陷卡片 `DEF-07`（已闭合 · 第 11 圈独立复验通过，第 12 圈无退化）

- **状态**：**已闭合**（提交 `c6ba6c8`，机制：`生命周期未闭合` / `多副本漂移` · `src/core`）。第 12 圈全量复验无退化。

### 缺陷卡片 `DEF-06`（已闭合 · 第 9 圈独立复验通过，第 12 圈无退化）

- **状态**：**已闭合**（提交 `b316191`，机制：`状态模型缺维度` / `生命周期未闭合` · `src/core`）。第 12 圈同步更新 `6B(v1_after)`/`6C` 尾随未挂断言为 `!is_mounted()`（前序已挂 `v1_reusable` 仍断言 `is_destroyed()`），与 `Q7` 不变量一致，无退化。

### 缺陷卡片 `DEF-05`（已闭合 · 第 8 圈独立复验通过，第 12 圈无退化）

- **状态**：**已闭合**（提交 `580e47c`，机制：`生命周期未闭合` · `src/core`）。第 12 圈无退化。

### 缺陷卡片 `DEF-04`（已闭合 · 第 8 圈独立复验通过，第 12 圈无退化）

- **状态**：**已闭合**（提交 `580e47c`，机制：`生命周期未闭合` · `src/core`）。第 12 圈无退化。

## 根因与范围

### 第 12 圈全任务最终独立核验摘要（提交 `174a516`，干净克隆 `/tmp/facet-accept-12` & `/tmp/facet-accept-12b`，均已清理）

1. **核心目标 1 / 契约 1（`R-01`、`R-02`、`R-03`）**：
   - `moon fmt --check ./src ./src/dom ./src/core ./src/core_browser_test` 退出码 `0`；
   - `moon check --deny-warn`：`js`（4 包）、`native`（`./src/dom ./src/core`）、`wasm-gc`（`./src/dom ./src/core`）全部退出码 `0`，零警告；
   - `moon test`：`js`（`./src ./src/dom ./src/core`）`24/24`、`native`（`./src/dom ./src/core`）`23/23`、`wasm-gc`（`./src/dom ./src/core`）`23/23`，`0` 失败（含无 DOM 环境下 `ViewNode` 蓝图构造遍历与事件/属性分类谓词单测）；
   - `moon info --target js|native|wasm-gc ./src/dom ./src/core` 与 `js` 其余包产出的 `pkg.generated.mbti` 跨三后端逐字节一致，与 Git 已提交版本 `diff` 零差异。
2. **核心目标 2 / 契约 2（`R-04`、`R-05`、`R-06`）**：
   - `src/core_browser_test/` 在真实 Headless Chromium 中通过全部 `1322/1322` 项断言（含 10 类扁平 Host、组件 Run-Once `== 1`、单元素行 100% `CompactElementHost` 零 `<!--rx list item-->`、`ReusableHost` 跨父/跨行搬移 DOM `===` 与输入值保活、`Context[T]` 嵌套覆盖与延迟重放、`lazy_component` 按需加载与早卸载安全、`RxListHost` 全 5 类 `ListPatch` + `MutationObserver` 验证 LIS 最小 DOM 搬移、400 步纯行 + 200 步混合 11 类行形态/嵌套 `RxList`/`ReusableHost` 确定性随机差分零错位、4+1 类开发诊断 DOM 顺序篡改捕错及 `DEF-01`..`DEF-08` 全套回归）；
   - 静态代码核查确认 `src/core/` 非测试代码零中间派生 `@delta.rx_list` / `RxList::new` 分配、零 `extern "js"`，全 `src/` 零 `PathContext`/`hostPath`/`detachStyledChildren`/`listenerBoundArgs`。
3. **核心目标 3 / 契约 3（`R-07`、`R-08`）**：
   - `bash scripts/ci.sh` 全 6 道门禁退出码 `0`（`facet` 单测 `1/1`、`browser_smoke` `1/1`、`core_browser_test` `1322/1322`，总计 `1323/1323`，`failed=0`）；
   - 所有浏览器测试场景与 200/400 步差分套件在 `clear()` / `root.destroy()` 后均通过 `get_retained_diagnostics(rt).is_clean() == true`（`facet` 与 `@delta` 双层存活计数严格归零）。
4. **范围与边界核查（`R-09`）**：
   - `git diff --name-only c6ba6c8..174a516` 仅含 `src/core/host.mbt`、`src/core/reusable.mbt`、`src/core_browser_test/main.mbt`、`src/core_browser_test/rx_list_fuzz.mbt` 共 4 个文件；
   - 自基线 `a0331b2db2ba81b3832ed5d641712bfb77d6ff5e..174a516` 全量仅含 `src/dom/`（7 文件）、`src/core/`（17 文件）、`src/core_browser_test/`（4 文件）共 28 个文件（加流程目录 `docs/facet-core-spine/`），未改动根包 `src/facet.mbt`/`src/moon.pkg` 或外部只读仓库。
5. **独立对抗验证观察（非阻塞语义记录）**：
   - 在 `accept12_browser_test` `A2` 中确认：动态 `Splice` 触发的新行 `use_layout_effect` 若在 `list.on_change` 回调执行栈内调用 `list.clear()`，`@delta` 的 `PatchChannel` 按既有非重入 FIFO 契约将 `Clear` 排入同批次队列并在外层 `on_change` 返回后立即排空销毁行与执行全部清理，无任何泄漏；在非 `on_change` 回调栈内（`accept12b_browser_test` `A2-sync`：`Root::render` 的 `flush_attach_queue`）调用 `list.clear()` 则同步销毁组件、立即执行返回清理闭包恰好 1 次并阻断第 2 个 `use_layout_effect`（`5/5` 全绿）。

## 下一步要达成的结果

- **任务状态**：`已完成`（全部里程碑 `M-01`..`M-03` `已完成`，全部风险 `R-01`..`R-05` `已退休`，全部 3 份核心目标验收契约与 `R-01`..`R-09` 最终核验全部通过）。
- **交回主 agent**：按任务「运行记录」补充最终终止总结、向用户报告，并按「队列接力条款」启动队列 `/Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md` 的下一会话。

## 门禁

- **当前应红**：无（全部阻塞缺陷 `DEF-01`..`DEF-08` 已闭合）。
- **全部已绿（提交 `174a516` 干净克隆独立复验通过）**：
  - `moon fmt --check ./src ./src/dom ./src/core ./src/core_browser_test`
  - `moon check --deny-warn --target js ./src ./src/dom ./src/core ./src/core_browser_test`
  - `moon check --deny-warn --target native ./src/dom ./src/core`
  - `moon check --deny-warn --target wasm-gc ./src/dom ./src/core`
  - `moon test --target js ./src ./src/dom ./src/core`（`24/24`）
  - `moon test --target native ./src/dom ./src/core`（`23/23`）
  - `moon test --target wasm-gc ./src/dom ./src/core`（`23/23`）
  - 三后端 `moon info --target js|native|wasm-gc ./src/dom ./src/core` 产出的 `pkg.generated.mbti` 逐字节一致且与 Git 已提交版本零 diff
  - `bash scripts/ci.sh`（全 6 道门禁退出码 `0`，`browser_smoke` `1/1` + `core_browser_test` `1322/1322` = `1323/1323`，`failed=0`）
- **不得退化**：上述全套命令、`R-09` 边界及零 `extern "js"` / 零 AOP 不变量。

## 工作者提案

（任务已于第 12 圈终态 `已完成`，无待处理工作者提案。）
