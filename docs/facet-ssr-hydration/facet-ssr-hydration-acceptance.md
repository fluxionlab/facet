# 验收记录：facet-ssr-hydration

## 未闭合缺陷

无（`M-03` 及全任务 0 未闭合阻塞缺陷）。

### 当前里程碑（`M-03`）已闭合缺陷卡片存档

- **`DEF-07`（已闭合 · `状态模型缺维度` · `跨模块`）**：`cycle 8` 检出的 `Dynamic` 结构↔文本/异构结构/文本→多节点结构漂移 11 项失败已在提交 `c5569d9` 通过 LL(1) 平衡 `<!--facet:d-->`..`<!--computed node-->` 括号闭合，并于提交 `4350a55` 统一并入单一事实源 5 对平衡宿主槽位表与通用 `slot_bounds` 边界栈。
- **`DEF-08`（已闭合 · `状态模型缺维度` · `src/hydration`）**：`cycle 8` 检出的 `RxList` 非单元素行漂移为带静态 `id` `CompactElementHost` 行跨越 `<!--facet:r-->` 拆行失败已在提交 `c5569d9` 闭合，并于提交 `4350a55` 经 `@core.ssr_slot_close_anchor` 单源扩展至全部 5 类非根宿主槽位开括号。
- **`DEF-09`（已闭合 · `状态模型缺维度` · `src/hydration` — 同「机制·模块」二次复现已完成结构性修改）**：
  - **原现象与证据**：`cycle 9` 在提交 `c5569d9` 检出非 `Dynamic` 宿主槽位漂移共 11 项真实 Chromium 兄弟 DOM 身份破坏（`C9-1a..1d` `RxList` 非单元素行 5 项 + `C9-9/10/12/13/14/15` `StaticArray`/`Component`/`Reusable` 6 项）；工作者在修复前提交 `c5569d9` 稳定复现 13 项红灯（`evidence/cycle-11/def09-repro-red.log`）。
  - **结构性闭合与核验**：提交 `4350a55559901342afcd111417036da5592adca9` 在 `src/core/ssr_hooks.mbt` 建立全部 5 类非根宿主槽位唯一双射表 `ssr_slot_open_marker` / `ssr_slot_close_anchor`，在 `src/core/hydrate.mbt` 收敛为单一 `SlotEnter` + `enter_slot`/`exit_slot`，在 `src/ssr/ssr.mbt` 经单源 `emit_slot_open` 输出 1:1 平衡开括号，在 `src/hydration/hydration.mbt` 移除 `function_bounds` 与硬编码白名单并收敛为单一通用 `CursorFrame.slot_bounds` 边界栈；`has_residual_facet_marker_comments` 升级为通用 `data.has_prefix("facet:")` 机检。`cycle 11` 干净克隆 `/tmp/facet-ssr-accept-11` 复验 `ssr_hydration_browser_test` `721/721` 及额外 12 组 20 项未列出衍生对抗探针 `C11-1..C11-12`（`741/741` 全绿）全部通过，零残留 `facet:` 注释、兄弟 `same_element === true`、双层存活诊断 `is_clean() == true`。

## 根因与范围

### `M-03` 与全任务最终独立核验摘要（`cycle 11`，干净克隆 `/tmp/facet-ssr-accept-11`，提交 `4350a55559901342afcd111417036da5592adca9`，核验后已清理临时目录）

- **全量门禁与 3 份核心目标验收契约独立复跑全部通过**：
  1. **格式检查**：`moon fmt --check ./src ./src/dom ./src/core ./src/ssr ./src/hydration ./src/core_browser_test ./src/ssr_hydration_browser_test` 退出码 `0`。
  2. **三后端同构检查、单测与 `.mbti` 逐字节一致性（契约 1 & 2、`R-01`–`R-04`）**：`./src/dom ./src/core ./src/ssr` 在 `--target js` / `--target native` / `--target wasm-gc` 三后端 `moon check --deny-warn` 与 `moon test` 全部 `48/48` 通过（其中 `src/ssr/` 每后端 `18/18`）；三后端 `moon info` 产出的 `src/core/pkg.generated.mbti` 与 `src/ssr/pkg.generated.mbti` 各自 `diff -u` 零差异且 `git diff --exit-code` 零未提交漂移。
  3. **静态与结构性单一事实源审计**：
     - `rg -n '^\s*(pub\s+|priv\s+)?extern\s+"js"' src/core src/ssr` 退出码 `1`（`0` 匹配）；`src/core/` 零非注释 `PathContext`/`hostPath`/`detachStyledChildren`/`listenerBoundArgs`；
     - `rg -n 'function_bounds' src/hydration src/core src/ssr` `0` 匹配；`rg -n 'facet:'` 确认 `facet:d`/`facet:r`/`facet:a`/`facet:u`/`facet:c` 仅在唯一事实源 `src/core/ssr_hooks.mbt` 定义，`src/ssr/ssr.mbt` 与 `src/hydration/hydration.mbt` 零硬编码副本；`has_residual_facet_marker_comments` 仅使用通用 `c.data().has_prefix("facet:")` 机检；
     - 核查 `evidence/cycle-11/def09-repro-red.log` 确认修复前在 `c5569d9` 稳定复现 `13` 项红灯，并核查 `4350a55` 的 `m02_tests.mbt`/`main.mbt`/`ssr_test.mbt`/`pkg.generated.mbti` diff 确认无任何既有断言削弱。
  4. **JS 静态检查与单测**：`moon check --deny-warn --target js ./src/hydration ./src/core_browser_test ./src/ssr_hydration_browser_test` 退出码 `0`，`moon test --target js ./src/hydration` `1/1` 通过。
  5. **统一 6 道 CI 门禁（契约 1/2/3、`R-05`–`R-08`）**：`bash scripts/ci.sh` 退出码 `0`（第 4 步自动执行 `src/ssr/` `native`/`wasm-gc` 均 `18/18` 通过；第 6 步真实 Headless Chromium `suites=3 passed=2044 failed=0`，其中 `browser_smoke` `1/1`、`core_browser_test` `1322/1322` 严格只读未改、`ssr_hydration_browser_test` `721/721`）。
  6. **`R-09` 改动范围审计**：`git diff --name-only fb8bde78cc33b397f8863cd885ecfaf8aab91fb5..HEAD` 共 `25` 个文件，100% 位于允许集合 `{src/core/, src/ssr/, src/hydration/, src/ssr_hydration_browser_test/}`（外加流程目录 `docs/facet-ssr-hydration/`）；`src/dom/`、`src/core_browser_test/`、`src/moon.pkg`、`scripts/ci.sh` 及只读外部仓库零改动。
- **独立对抗验证（干净克隆额外注入 12 组 20 项未列出真实 Headless Chromium 探针 `C11-1..C11-12`）**：
  - `C11-1`（嵌套 `StaticArray([StaticArray([...])])` 内层漂移保内外 4 个无/有 `id` 兄弟）、`C11-2`（嵌套 `Component(Fragment([Component(...)]))` 漂移保内外 4 个无/有 `id` 兄弟）、`C11-3a/3b/3c`（`Reusable` 活↔毁双向漂移与嵌套 `Reusable(Reusable)` 漂移）、`C11-4a/4b`（`enter_slot` `node.next_sibling() == close_anchor` 边界：`Component(Fragment([p]))→Component(Fragment([Component(span)]))` 与 `Component(Fragment([BoolText(false)]))→Component(Fragment([Component(Empty)]))` 零 `facet:0` 残留）、`C11-5a/5b`（嵌套 `Dynamic(Dynamic)` 内层 `Struct↔Text` 双向漂移）、`C11-6a/6b`（`Dynamic(Fragment)↔Component(Fragment)` 跨槽位双向漂移）、`C11-7`（`<table>` 隐式 `<tbody>` + `RxList` 非单元素 `Fragment([tr, tr])→Fragment([tr])` 漂移保无/有 `id` `CompactElementHost` 行且计数精确）、`C11-8a/8b`（元素直接 `RxList` 含多余 `Fragment([RxList])` 行平衡深度清扫 + `Component(RxList)` 增行）、`C11-9`（外层完好 `Component` 内层删除 `<!--array item-->` 走 `bound == None` 报 `CommentAnchorMissing` 不吞内外兄弟）、`C11-10`（根级 `Fragment` 缩容清尾并保双 `<style data-facet-ssr>`）、`C11-11a/11b`（`RxList` 无 `id` `CompactElementHost↔Fragment` 双向漂移保无 `id` 下一行与精确 `CompactElementHost` 计数）、`C11-12`（Portal 内嵌 `Component` 漂移局部自愈保 Portal 与主树兄弟）。
  - 全部 `20/20` 额外探针一次通过（`ssr_hydration_browser_test` `741/741`，`suites=3 passed=2064 failed=0`），通用 `has_prefix("facet:")` 零残留且双层存活诊断 `is_clean() == true`。
- **任务完成判定**：3 份核心目标验收契约、`R-01`..`R-09`、全部 3 个里程碑（`M-01`..`M-03` 均 `已完成`）与全部 5 项风险（`R-01`..`R-05` 均 `已退休`）全部闭合，结论：**`已完成`**。

## 下一步要达成的结果

无（本任务全部里程碑与最终独立核验均已通过，状态头已置为 `status: 已完成`；请主 agent 按「运行记录」补充终止总结、向用户报告并执行队列接力条款）。

## 门禁

- **当前应红**：无。
- **全部已绿（终验核实退出码 `0`）**：
  - `moon fmt --check ./src ./src/dom ./src/core ./src/ssr ./src/hydration ./src/core_browser_test ./src/ssr_hydration_browser_test`
  - `for t in js native wasm-gc; do moon check --deny-warn --target "$t" ./src/dom ./src/core ./src/ssr && moon test --target "$t" ./src/dom ./src/core ./src/ssr; done`（每后端 `48/48`）及三后端 `moon info` `.mbti` 逐字节一致、`git diff --exit-code` 零漂移
  - `! rg -n '^\s*(pub\s+|priv\s+)?extern\s+"js"' src/core src/ssr`
  - `moon check --deny-warn --target js ./src/hydration ./src/core_browser_test ./src/ssr_hydration_browser_test` & `moon test --target js ./src/hydration`（`1/1`）
  - `bash scripts/ci.sh`（全 6 道门禁，`src/ssr/` `native`/`wasm-gc` `18/18`，Headless Chromium `suites=3 passed=2044 failed=0`）
  - `git diff --name-only fb8bde78cc33b397f8863cd885ecfaf8aab91fb5..HEAD` 严守 `R-09`（25 文件全部在允许目录内）

## 工作者提案

（任务已终验完成，无后续工作者提案。）
