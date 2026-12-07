# 验收记录：facet-content-style

> 本文件由 `cycle 1` 独立验收者更新，保留四个常设段落与末尾「工作者提案」。

## 未闭合缺陷

无（`M-01` 已于 `cycle 1` 在干净克隆 `/tmp/facet-style-accept-1`（`b3656b1` / 代码检查点 `f3b5774`）独立复验通过，0 阻塞实现缺陷，0 验证缺口）。

- **非阻塞开放人口观察（记录备查，不阻塞 `M-01`）**：对抗探针在开放文本输入上构造的跨边界注释+引号碰撞 `at_rule("@media (all) { .evil { color: green; } /*", [prop("content", "\"*/'\" /* ' { */")])` 因整体构成单个最外层平衡 `{ ... }` 块，可被 `is_acceptable_single_css_rule` 放行；该写法未掩盖当前树中任何成员，`is_acceptable_single_css_rule` 与 `D-04` 及 `axii/src/styleSerialize.ts` 一致，按协议记录供后续复评或可选加固参考，不作为不接受的理由。

## 根因与范围

- **上圈预期核对（`cycle 1` / `M-01.1`）**：
  1. 预期 1（三后端零警告通过、6 组 `reference/cyrb53-vectors.json` 黄金向量逐字节一致、三后端 `_build/{js,native,wasm-gc}/debug/check/fluxionlab/facet/style/style.mbti` `diff -u` 零差异、`rg -n 'extern "js"' src/style` 零匹配）：**命中**（干净克隆 `b3656b1` 实测 `js`/`native`/`wasm-gc` 均 `11/11` 通过、三份 `.mbti` 均 `1965` 字节零差异、`rg` 退出码 `1`，且负向注入 `extern "js"` 被 `rg` 准确检出；证据：`docs/facet-content-style/evidence/cycle-1/acceptor-c1-verification.txt`）。
  2. 预期 2（全语法分支、防逃逸与 `</style` 负例拦截、与 `@ssr.render_to_string` 主树 + `Portal` 去重排序集成）：**命中**（`src/style/style_test.mbt` 11 组测试 + 独立三后端对抗探针 12/12 通过，含 camelCase/kebab-case 同哈希、`±Infinity` 过滤、2×2 笛卡尔后代展开、嵌套 `@media`、尾随 `\` 与未闭合注释安全处理）。
  3. 预期 3（`bash scripts/ci.sh` 全 6 道门禁全绿、3 组 Chromium 套件 2044 断言无退化、`R-08` 越界文件数为 `0`）：**命中**（`bash scripts/ci.sh` 退出码 `0`，`native`/`wasm-gc` 同构包 `29/29` 全过，Headless Chromium `suites=3 passed=2044 failed=0`，变更文件仅限 `src/style/` 与 `docs/facet-content-style/`）。
  4. 偏离与投入核对：工作者将证据保存为 `.txt`（因 `.gitignore` 忽略 `*.log`），满足干净克隆可读目的；实测活动墙钟 `~9 min`（低于预计 `15–20 min` 且全部预期命中）。
- **风险与里程碑结论**：`M-01` 由 `待审` 标为 `已完成`，`R-01` 标为 `已退休`（`milestones: 1/3`，`risks: 2/4`）；进度量 `m01-checks-open(down)` 归 `0` 后切入 `M-02` 并以实测初值 `6` 换量为 `m02-checks-open(down)`（`src/style_dom/` 与 `src/style_browser_test/` 尚未建立，6 项核对点均开放）。
- **复现与阻塞判断**：无实现缺陷卡片，无逃逸或复现项。

## 下一步要达成的结果

- **当前里程碑与步**：`M-02` / `M-02.1`（实现浏览器端样式表生命周期管理包 `src/style_dom/` 与 JS 单测；本步为 `M-02` 首步检查点，不标 `M-02` 为 `待审`，待 `M-02.2` 完成真实 Chromium 端到端套件 `src/style_browser_test/` 后再标 `待审`）。
- **要成立的不变量与输入范围**：
  1. **引用计数 `StyleManager` 与按序 `<style>` 插入（`R-04`、`D-05`）**：
     - 在独立子包 `src/style_dom/` 实现默认全局实例与可隔离测试实例的 `StyleManager`，自有最小 JS `<style>` DOM FFI（严禁改动 `src/dom/`）；
     - 按 `class_name` 去重（空 `class_name` 或空 `css_text` 为无害空操作），按 `@style.compare_entries` 严格有序地将 `<style data-facet-style="<class_name>">` 节点插入目标容器（默认 `document.head`）；
     - 精确维护引用计数：`0 -> 1` 注入、`n -> n+1` 零重复注入、`1 -> 0` 立即从 DOM 移除节点并清除注册表项；`StyleHandle::release()` 多次调用严格幂等不产生负计数；
     - 暴露 `StyleRetainedDiagnostics { active_entries, total_refs, active_dynamic_style_nodes, active_ssr_style_nodes, claimed_ssr_classes, unscoped_mount_rejections, is_clean() }`，当任一计数非零（如存在未释放句柄、未清理 SSR `<style>` 或域外挂载拒收）时 `is_clean() == false`，全部释放并清理后 `is_clean() == true`。
  2. **`@delta.OwnerScope` 调用期自动绑定、域外边界守卫与 SSR/CSR 双重守卫（`R-05`、`D-06`、`N-04`）**：
     - 提供显式作用域 API（`use_style_in` / `apply_style_in` / `apply_styles_in` / `apply_rx_style_in` / `apply_rx_style_atom_in` / `apply_rx_style_computed_in`）与当前作用域 API（`use_style` / `apply_style` / `apply_styles` / `apply_rx_style` / `apply_rx_style_atom` / `apply_rx_style_computed`）；
     - SSR 模式双层守卫：调用期与挂入 `builder..rx_style_sheet(...)` 的求值闭包首行均检查 `@core.is_ssr_mode()`，在 SSR 下执行零浏览器 DOM 操作与零 `StyleManager` 状态变更，仅经 `emit_ssr_style` / `style_sheet` / `rx_style_sheet*` 汇入 SSR 样式输出；
     - 活跃 `OwnerScope` 路径：在调用期（渲染闭包内）立即向活跃 `OwnerScope` 注册 `rt.on_cleanup`（保证 `ComponentHost` / `FunctionHost` / `RxListHost` / `ReusableHost` / `Portal` 销毁时释放全部引用且 `RxListHost` 的 `row_scope` 不因空而被预销毁）；响应式切换在同一同步回合内遵循「同类名无操作；不同类名先 `acquire(next)`、再 `release(prev)`、再返回新 entry 交 `StaticHost` 立即刷新 `el.className`」；
     - 域外预构建蓝图边界：调用期 `rt.current_scope() is None` 时不触碰 DOM/Manager；直传顶层 `Root::render` / `hydrate_root`（或 `Portal` 自建 `inner_root` 作用域）首次挂载时在活跃作用域注册清理，且后续响应式重算（`!cleanup_registered` 之外）不得误触发 `unscoped_mount_rejections`；若误嵌入 `without_owner` 子宿主导致首次挂载时 `rt.current_scope() == None`，不得泄漏无主句柄，须递增 `unscoped_mount_rejections` 使 `is_clean() == false`。
  3. **SSR `<style data-facet-ssr>` 无闪烁认领、按需级联晋升与卸载彻底清理（`R-06`、`D-07`、`N-02`）**：
     - 提供 `claim_ssr_styles`、`finish_ssr_handoff` 与 `hydrate_root_with_styles`（覆盖 `document.head`、根容器、`options.portals` 及可选额外容器/按 `portal_to_id` 容器查找）；
     - 词法安全地扫描 `<style data-facet-ssr>`（跳过引号字符串与 `/* ... */` 注释）提取 `axs-[0-9a-zA-Z_-]+` 类名集合；Hydration 期间命中已认领类名时不向 DOM 重复注入 `<style>`；
     - 当后续新增未覆盖动态样式且遇到 `claim.el` 不在 `manager.target_container` 或新样式按 `@style.compare_entries` 排序应位于该 `claim` 存活条目之前/之间时，在同一同步回合内先按序注入各存活条目的独立 `<style data-facet-style="...">`，再移除原 `<style data-facet-ssr>`；
     - `finish_ssr_handoff` 清理 `active_count == 0` 的闲置 SSR `<style>`；所有引用该 `claim` 的使用者卸载完毕使 `active_count` 归 `0` 时，立即移除 `<style data-facet-ssr>` 并清除注册表，确保 `StyleRetainedDiagnostics::is_clean() == true`。
  4. **严格边界隔离（`R-08`）**：
     - 仅新建/修改 `src/style_dom/` 与 `docs/facet-content-style/`（及 `evidence/cycle-2/`），零越界改动 `src/dom/`、`src/core/`、`src/ssr/`、`src/hydration/`、`src/style/`（除非存在必需修补且需先走评审）、`src/moon.pkg`、`src/pkg.generated.mbti`、`scripts/` 或只读外部仓库。
- **判定标准与完成条件**：
  - `src/style_dom/` 通过 `moon fmt --check ./src/style_dom`、`moon check --deny-warn --target js ./src/style_dom`、`moon test --target js ./src/style_dom`、`moon info ./src/style_dom` 且 `src/style_dom/pkg.generated.mbti` 无未提交漂移；
  - `src/style_dom/` JS 单测覆盖纯逻辑/无 DOM 路径（SSR 双重守卫、`@ssr.render_to_string` 集成、词法安全 CSS 类名扫描器、排序插入位置计算、`StyleRetainedDiagnostics` 负向/正向断言、域外边界与幂等 `release` 逻辑）；
  - `bash scripts/ci.sh` 全 6 道门禁无退化，`R-08` 边界检查越界文件数为 `0`；
  - 验证输出写入 `docs/facet-content-style/evidence/cycle-2/`，完成自查、提交检查点并推送 `origin facet-content-style`，在「工作者提案」写明提交标识、进度量估计与自查结果（`M-02` 保持 `开放`）。
- **下一圈（`cycle 2`）可二元判定的预期**：
  1. `src/style_dom/` 在 `--target js` 下零警告通过 `moon fmt --check`、`moon check --deny-warn`、`moon test` 与 `moon info`（`.mbti` 零未提交漂移），公开 API 覆盖 `D-05`、`D-06`、`D-07` 定义的全部核心能力（`StyleManager`、`StyleHandle`、`StyleRetainedDiagnostics`、`use_style*`/`apply_*style*`、`claim_ssr_styles`/`finish_ssr_handoff`/`hydrate_root_with_styles`）。
  2. `src/style_dom/` 单测验证 SSR 零 DOM 透传与 `@ssr.render_to_string` 联调、词法安全 `axs-*` 扫描（跳过引号/注释）、`StyleRetainedDiagnostics` 负向（非空为 `false`）与正向（归零为 `true`）及 `StyleHandle::release()` 幂等性。
  3. `bash scripts/ci.sh` 全 6 道门禁全绿（含 `src/style/` + `src/ssr/` 三后端 29/29 与 3 组 Chromium 2044 断言无退化），且 `git diff --name-only d5fdc1e2999f32b55f7094d905878ba6fcf80ff2..HEAD` 越界文件数为 `0`。
- **预计投入**：工作者 `M-02.1` 约 `15–20 min`；随后 `cycle 2` 独立验收约 `6–8 min`。

## 门禁

- **当前应红（待 `M-02.1` 建包后转绿）**：
  - `moon check --deny-warn --target js ./src/style_dom`
  - `moon test --target js ./src/style_dom`
- **完成应绿（`M-02.1` 检查点必须全部通过）**：
  - `export PATH="$HOME/.moon/bin:/Users/camus/.nvm/versions/node/v26.11.1/bin:$PATH"`
  - `moon fmt --check ./src/style ./src/style_dom`
  - `moon check --deny-warn --target js ./src/style_dom`
  - `moon test --target js ./src/style_dom`
  - `moon info ./src/style_dom && git diff --exit-code -- src/style_dom/pkg.generated.mbti`
  - `git diff --name-only d5fdc1e2999f32b55f7094d905878ba6fcf80ff2..HEAD | grep -Ev '^(src/(style|style_dom|style_browser_test)/|docs/facet-content-style/)'`（必须无输出）
- **不得退化**：
  - `! rg -n 'extern "js"' src/style`
  - `for t in js native wasm-gc; do moon check --deny-warn --target "$t" ./src/style && moon test --target "$t" ./src/style && moon info --target "$t" ./src/style; done`
  - `diff -u _build/js/debug/check/fluxionlab/facet/style/style.mbti _build/native/debug/check/fluxionlab/facet/style/style.mbti && diff -u _build/js/debug/check/fluxionlab/facet/style/style.mbti _build/wasm-gc/debug/check/fluxionlab/facet/style/style.mbti`
  - `bash scripts/ci.sh`（全 6 道门禁含 `src/ssr/` + `src/style/` 三后端 29/29 与 3 组 Headless Chromium 套件 2044 断言全绿）

## 工作者提案

- **步编号与代码检查点**：`M-02.1`，代码检查点提交 `96b45cb461992ad74608820a6b147a44d0f2a84d`（`feat(style_dom): implement ref-counted browser stylesheet manager, OwnerScope bindings, and SSR style handoff`）；`M-02` 保持 `开放`（待 `M-02.2` 交付真实 Chromium 端到端套件 `src/style_browser_test/` 后再标 `待审`）。
- **本步做了什么**：
  1. 新建独立子包 `src/style_dom/`（`moon.pkg`、`style_dom_js.mbt`、`scanner.mbt`、`manager.mbt`、`bind.mbt`、`pkg.generated.mbti`、`style_dom_test.mbt`、`style_dom_wbtest.mbt`），未触碰 `src/dom/`、`src/core/`、`src/ssr/`、`src/hydration/`、`src/style/` 或根包（`R-08` 越界文件数为 `0`）。
  2. **最小 JS `<style>` DOM 原语与 `StyleManager`（`D-05`、`R-04`）**：`style_dom_js.mbt` 封装 `document.head`（经 `@dom.document_body()` 上溯 `<html>` 查询 `<head>`，并在 `document.body == null` 时回退到最小 `RawStyleEl` FFI）、`createElement("style")`、`insertBefore`、`remove`、`parentNode`、`contains`、`precedes_in_container`、`textContent` 与 `querySelectorAll("style[data-facet-ssr]")`，同时通过内部 `StyleDomOps` 支持 Node.js 白盒 MockDOM 确定性验证；`StyleManager` 支持默认全局实例 `default_style_manager()` 与可隔离实例 `StyleManager::new(target?)`，实现按 `class_name` 去重、按 `@style.compare_entries` 二分有序插入 `<style data-facet-style="...">`、幂等 `StyleHandle::release()`（含 `generation` 防过期句柄误扣）、`StyleManager::clear()` 与 6 字段 `StyleRetainedDiagnostics { active_entries, total_refs, active_dynamic_style_nodes, active_ssr_style_nodes, claimed_ssr_classes, unscoped_mount_rejections, is_clean() }`。
  3. **词法安全扫描器与 SSR `<style data-facet-ssr>` 无闪烁认领/晋升/移交（`D-07`、`R-06`、`N-02`）**：`scan_ssr_style_classes` 跳过 `"..."`/`'...'`（含 `\` 转义）、`/* ... */` 注释、CSS 反斜杠转义与未加引号 `url(...)`，准确提取唯一 `axs-[0-9a-zA-Z_-]+` 类选择器；`claim_ssr_styles`、`finish_ssr_handoff` 与 `hydrate_root_with_styles` / `hydrate_root_el_with_styles` / `hydrate_into_root_with_styles` 覆盖 `document.head`、根容器、`options.portals`、`extra_containers` 及静态 `ViewNode::Portal` 目标（含 `portal_to_id`）；实现零重复认领、条件 (a)（容器外 SSR `<style>`）与条件 (b)（单块 SSR `<style>` 与动态规则序冲突，含 Case B 反向文档序动态先于 SSR 冲突）下的同回合先按序注入独立 `<style data-facet-style>` 再移除 `<style data-facet-ssr>` 的零闪烁晋升，以及 `finish_ssr_handoff` 闲置清理与末位卸载彻底归零。
  4. **`@delta.OwnerScope` 静态/响应式绑定与双层 SSR 守卫（`D-06`、`R-05`、`N-04`）**：实现全套显式作用域与当前作用域 API（`use_style_in`/`use_style`、`apply_style_in`/`apply_style`、`apply_styles_in`/`apply_styles`、`apply_rx_style_in`/`apply_rx_style`、`apply_rx_style_atom_in`/`apply_rx_style_atom`、`apply_rx_style_computed_in`/`apply_rx_style_computed`）；在调用期与 `RxFn` 求值闭包首行双层检查 `@core.is_ssr_mode()` 保证 SSR 零 DOM 副作用；活跃作用域在调用期立即注册 `rt.on_cleanup`（保证 `RxListHost` `row_scope` 非空保留与 `without_owner` 挂载不泄漏）；响应式切换同回合严格执行「同类名无操作；不同类名先 `acquire(next)`、再 `release(prev)`、再返回新 entry 交 `StaticHost` 刷新 `el.className`」；域外预构建蓝图支持顶层 `Root`/`Portal` 首次挂载注册清理、后续 `attach_probed_autorun_plain` 更新仅在 `!cleanup_registered` 时检查作用域（`N-04`）、销毁后可再次挂载，且误嵌入 `without_owner` 子宿主时递增 `unscoped_mount_rejections` 不泄漏句柄。
  5. **单测与自查**：新增 4 组黑盒测试（`style_dom_test.mbt`）+ 7 组 MockDOM 白盒测试（`style_dom_wbtest.mbt`），共 `11/11` 通过；自查发现并当轮修复了「`<style data-facet-ssr>` 追加在 `<head>` 既有高层级动态 `<style>` 之后时的 Case B 反向文档序冲突」并补齐 `precedes_in_container` 与专属白盒回归测试。
- **实际投入**：活动墙钟 `~14 min`（低于预计 `15–20 min`）。
- **对照预期的完成情况**：
  1. 预期 1（`src/style_dom/` 在 `--target js` 下零警告通过 `moon fmt --check`、`moon check --deny-warn`、`moon test` 与 `moon info` `.mbti` 零漂移，公开 API 覆盖 `D-05`/`D-06`/`D-07`）：自测全部通过（`11/11`，0 警告，`pkg.generated.mbti` 0 diff；证据：`docs/facet-content-style/evidence/cycle-2/m02-1-verification.txt`）。
  2. 预期 2（单测验证 SSR 零 DOM 透传与 `@ssr.render_to_string` 联调、词法安全 `axs-*` 扫描、`StyleRetainedDiagnostics` 负向/正向断言与 `StyleHandle::release()` 幂等性）：自测全部通过（含主树 + Portal SSR 联调、引号/注释/转义/`url()` 负例、MockDOM 零闪烁操作序日志与条件 (a)/(b)/反向冲突晋升）。
  3. 预期 3（`bash scripts/ci.sh` 全 6 道门禁全绿无退化、`src/style/` 三后端零退化、`R-08` 越界文件数为 `0`）：自测全部通过（`src/style/` 三后端 `11/11` 且 `style.mbti` 逐字节一致、`bash scripts/ci.sh` `native`/`wasm-gc` `29/29` + Chromium 3 套件 `2044/2044`、`R-08` 越界 `0`）。
- **进度量本步估计及来源**：`m02-checks-open(down)` 预计由 `6` 降至 `4`（核对点 (1) `StyleManager` 引用计数/有序插入/诊断正负向单测 与 (2) `OwnerScope` 绑定/SSR 双重守卫/同回合先增后减/域外边界单测已就绪；剩余 4 项 (3)–(6) 为 `M-02.2` 的真实 Headless Chromium `src/style_browser_test/` 端到端与 `M-02` 整体验收；最终数字以 `cycle 2` 独立验收者复跑为准）。
- **下一步提案及理由**：验收者复验 `M-02.1` 通过后推进至 `M-02.2`（新建并实现 `src/style_browser_test/` 覆盖全部 `R-07` 真实 Headless Chromium `getComputedStyle`、100+ `RxList` 共享去重与动态切换、多层级联顺序、SSR → `<style data-facet-ssr>` → `hydrate_root_with_styles` 零重复认领与级联晋升、6 类宿主与三层诊断严格归零，完成后标 `M-02` 为 `待审`）。
- **复评或换量提案**：无。
- **向主 agent 提过的问题及得到的回答**：无（设计文档 `D-05`、`D-06`、`D-07` 与 `N-02`、`N-04` 清晰完整，无未决问题）。
