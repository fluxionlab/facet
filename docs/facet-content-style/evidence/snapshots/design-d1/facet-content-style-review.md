# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | D-06 | OwnerScope 注册时机与更新顺序主张与真实源码矛盾，按原方案会导致核心目标 2（R-05/R-07 零残留）不可达并触发方案级返工：src/core/host.mbt（1828-1831,1880-1882,2048,2053,2886,2922,3006,3009）、src/core/rx_list.mbt（568-587,1182-1195）与 src/core/reusable.mbt（303-305）仅在渲染闭包期处于子 OwnerScope，随后 mount_view/mount_compact_element_host 全部在 rt.without_owner 中执行（且 RxListHost 空 row_scope 在挂载前即 dispose）；delta/src/core/scope.mbt:83-88 确认 current_scope()==None 时 rt.on_cleanup 为静默空操作。故：(1) apply_rx_style* 若在首次挂载时注册 rt.on_cleanup，在 ComponentHost/FunctionHost/RxListHost 行内 100% 静默泄漏；(2) apply_style 域外预构建后挂入上述 4 类 Host 同样无 OwnerScope 而泄漏（仅直传顶层 Root/Portal 根存活），须明确边界；(3) 预构建 apply_rx_style* 先经 render_to_string 时构建期 is_ssr_mode()==false，须在求值闭包内复检 is_ssr_mode()；(4) src/core/host.mbt:834-843 的 RxFn 无 composer.flush 后置回调，须明确同步同回合 acquire->release->return 或 OwnerScope 驱动 Atom+autorun 方案并验证。同类检查范围：use_style/use_style_in/apply_style/apply_styles/apply_rx_style* 在 6 类宿主上下文与 SSR->Hydrate 复用路径，及 §1 第 2 条表述。 | open | |
| B-02 | d0 | blocking | C-01 | 验收命令清单第 4 条（三后端 .mbti 逐字节一致判定）为假阳性验证：实测 moon info --help 与 moon info --target native ./src/ssr 证实，moon info --target <t> 不改写 src/<pkg>/pkg.generated.mbti（始终按 preferred_target=js 输出），而是分别写入 _build/<t>/debug/check/fluxionlab/facet/<pkg>/<pkg>.mbti（实测 ssr 三后端文件存在且可 diff -u）。按原命令对 src/style/pkg.generated.mbti 做 diff 永远零差异，无法拒绝三后端接口分叉，导致 R-01 确立方式不真实。同类检查范围：C-01 验收命令清单、M-01 进度核对点 (4) 与 §2 R-01 确立方式。 | open | |
| B-03 | d0 | blocking | R-01 | 立项实验证据 docs/facet-content-style/evidence/d0/baseline-and-cyrb53.log（第 17-20 行）的 6 组 cyrb53 黄金参考向量中有 3 组输入字符串被截断（...(41)、...(49)、...(256)），其中第 3、4 组原始输入在日志与仓库中完全缺失，工作者与独立验收者无法还原完整输入并与 axii/src/styleSerialize.ts 独立比对，导致 R-01 / C-01(1) / M-01(1) 引用的实验证据不可复核。同类检查范围：设计引用的全部黄金向量与实验日志（应保留未截断输入或固化至 reference/）。 | open | |
| N-01 | d0 | note | R-04 | 状态头 risks: 1/4 且 §4 将 R-04 标为已退休，但 §6 圈计划 M-03 仍列退休风险为 R-04（合入终验），计数口径不一致；建议 d1 统一（R-04 保持开放由 M-03 退休，risks: 0/4，环境前置验证留在 §1）。 | note | |
| N-02 | d0 | note | D-07 | src/hydration/hydration.mbt:1487-1497 在未传 options.portals 时支持按 document.getElementById(key) 认领 portal_to_id 容器；建议在 hydrate_root_with_styles 中提供 extra_containers? 或明确说明 portal_to_id 场景需通过 options.portals / claim_ssr_styles(containers=...) 覆盖 Portal 的 <style data-facet-ssr>。 | note | |
| N-03 | d0 | note | C-03 | 建议在 C-03 真实切片基线补充边界审计脚本实测耗时（< 1s），与 C-01/C-02 的单位成本字段格式保持齐整。 | note | |

## d0 独立评审结论（首次立项）

- **结论**：**需要修订**（`design-round` 推进为 `1/3`，`status` 保持 `立项中`）。
- **四项评审条件核验**：
  1. 无未反驳的阻塞问题：**未满足**（存在 3 项未闭合阻塞问题：`B-01`、`B-02`、`B-03`；另有 3 项非阻塞注意事项 `N-01`..`N-03`）。
  2. 每条核心目标有字段齐全的验收契约且残余容忍与 Task 一致、阻塞性编号要求写明确立方式：**部分未满足**（`C-01` 验收命令清单第 4 条三后端 `.mbti` 对比命令为假阳性，见 `B-02`；其余字段、残余容忍与 `C-02`/`C-03` 均齐全并与 Task 一致）。
  3. 每份契约在真实切片运行过一次并测得单位成本、估算使用实测数字、硬预算分开：**基本满足**（`src/ssr/` 三后端与 3 组 Chromium 切片实测及 `Q-02` 实测单位成本可复核；但 `R-01`/`C-01` 引用的 `cyrb53` 黄金向量证据被截断不可复核，见 `B-03`）。
  4. 风险清单有消除方式、立项期义务已退休、M-01 为竖切片：**基本满足**（`M-01` 为合理竖切片；`D-01`..`D-05`、`D-07` 与源码核对通过，实测 `src/dom` 在 `js`/`native`/`wasm-gc` 三后端 `9/9` 通过验证 `Double::to_string()` 跨端一致；但 `D-06` 关键作用域生命周期主张与 `src/core/` 源码直接矛盾，见 `B-01`）。
- **独立核验记录**：
  - 阅读并核对了 `src/dom/{moon.pkg,predicates.mbt,pkg.generated.mbti}`、`src/core/{ssr_hooks.mbt,light_binding.mbt,builders.mbt,root.mbt,host.mbt,rx_list.mbt,reusable.mbt,portal.mbt}`、`src/ssr/{moon.pkg,ssr.mbt}`、`src/hydration/hydration.mbt`、`src/ssr_hydration_browser_test/main.mbt`、`/Users/camus/Work/fluxionlab/delta/src/core/{pkg.generated.mbti,scope.mbt}`、`/Users/camus/Work/axii/axii/src/{styleSerialize.ts,styleCascade.ts}` 与 `scripts/{ci.sh,browser-test.mjs}`。
  - 独立实测命令：
    - `for t in js native wasm-gc; do moon test --target "$t" ./src/dom; done`（三后端均 `9/9` 通过）；
    - `moon info --help`、`moon info --target {js,native,wasm-gc} ./src/ssr` 与 `diff -u _build/{js,native,wasm-gc}/debug/check/fluxionlab/facet/ssr/ssr.mbti`（确认跨后端 `.mbti` 位于 `_build/<t>/debug/check/fluxionlab/facet/<pkg>/<pkg>.mbti` 且三后端逐字节一致，同时证实 `src/<pkg>/pkg.generated.mbti` 仅写 `preferred_target`）；
    - `git fetch origin main` + `git diff --name-only d5fdc1e2..origin/main`（仅 `docs/facet-roadmap/facet-roadmap.md` 领先）。
- **下一轮预期**：
  1. 主 agent 在 `d1` 修订前先执行 `snapshot design-d1`，对 `B-01`、`B-02`、`B-03` 全部完成「修」或有据「驳」并通过 `ledger set` 记录。
  2. `B-01` 修正后，`D-06` 与 §1 第 2 条与 `src/core/` 真实 `OwnerScope` 边界（渲染闭包有作用域、`mount_view` 处于 `without_owner`）完全一致，并明确 `apply_rx_style*` 的清理注册时机、SSR 闭包复检与更新顺序。
  3. `B-02` 修正后，`C-01` 使用 `_build/{js,native,wasm-gc}/debug/check/fluxionlab/facet/style/style.mbti` 做三后端 `diff -u`；`B-03` 修正后，6 组 `cyrb53` 黄金向量保留完整未截断输入可供直接复核。
