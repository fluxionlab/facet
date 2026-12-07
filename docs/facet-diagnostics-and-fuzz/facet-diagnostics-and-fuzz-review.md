# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | D-06 | MoonBit JS 编译下 defer 为顺序后置调用（无 try/finally，实证见 _build/js/.../core_browser_test.js:8243-8277），且 @delta Runtime 在 FunctionHost::recompute 与 RxList::on_change 回调期间置 flushing=true（delta/src/core/runtime.mbt:1710,1755,1853,2535-2551；patch/channel.mbt:170-178）。未注册 Root::on_error 时 abort 逃逸出 @delta::flush 会使该 Runtime 的 flushing 永久锁死为 true 且跳过所有外层 defer，同一 Runtime 上后续 Atom/RxList 变更将静默失效。后果：D-06 第 2 条「未注册 on_error 抛错且销毁后同一 Runtime 新建 Root 可恢复」关键技术主张验证不真实，且 D-07 未约束 run_catching_abort 必须置于 with_scope/untrack/with_context_env/enter_dep_probe 最内层，M-02 实施将撞上同 Runtime 失活返工或误触发 @delta 自有框架终止。须在 D-06/D-07 明确区分已捕获路径（含 on_error 与非 flush 的 Root::destroy 路径：同一 Runtime 新 Root 含后续响应式更新完全可恢复）与未捕获 abort 逃逸 @delta::flush 路径（销毁后双层诊断归零 + 新建独立 Runtime 恢复，或立项实验核实边界），并明文要求 run_catching_abort 位于所有 defer 帧最内层。 | closed | d1: 已修订 D-06、D-07、R-04、C-02 与 M-02：明确区分已捕获/非 flush 路径（同一 Runtime 含响应式更新完全可恢复）与未捕获 abort 逃逸 @delta::flush 路径（清理归零 + 独立新 Runtime 恢复），并强制约束 run_catching_abort 置于 with_scope/untrack/with_context_env/enter_dep_probe 最内层。 |
| B-02 | d0 | blocking | C-02 | Task R-07（承重：核心目标 2）明文要求覆盖「use_effect / use_layout_effect / on_cleanup / FunctionHost / RxListHost / Root::on_error 钩子自身抛错等场景」，且 src/core/rx_list.mbt:568-636 的 mount_rx_list_row/mount_rx_list_rows_guarded 当前未隔离行渲染抛错（会跳过 row_scope.dispose() 与已挂载前序行清理）。但 C-02 人口权威来源、D-07 第 1 条与 M-02 完成条件第 3 项三处均遗漏了 RxListHost 回调异常。后果：与 Task 明文约束及评审条件 2 冲突，缺失必需人口成员导致 M-02 与 C-02 通过仍未覆盖核心目标 2 全部对象。须在 C-02、D-07 与 M-02 同步补齐 RxListHost 回调异常隔离清理与恢复。 | closed | d1: 已在 D-07、R-04、C-02 人口与 M-02 完成条件第 3 项及 M-02.1 同步补齐 RxListHost 初始挂载/Splice/SetAt/ReplaceAll 行渲染回调异常隔离清理与恢复。 |
| B-03 | d0 | blocking | D-06 | 实查 src/core/host.mbt 证实 StaticArrayHost::destroy(false)（host.mbt:415-441）逐子移除节点而不经过 safe_delete_range，且 safe_delete_range（host.mbt:24）与 StaticHost（host.mbt:1431-1443）均不持有 Root 引用。后果：D-06 第 2–3 条声称「仅在 safe_delete_range 开启 dev_diagnostics 校验即可覆盖 StaticHost/StaticArrayHost 根区间倒置并上报 Root::on_error」关键技术主张验证不真实，按此实现将漏检 StaticArrayHost 或被迫违背画像 §3.1 给热路径 StaticHost 增配 Root 字段。须修正 D-06 第 3 条为在持有 self:Root 的 Root::destroy 入口（或零字段开销的销毁上下文）执行 dev_diagnostics 根区间可达性校验并上报 Root::on_error，同时完善 safe_delete_range 倒置时的残余节点安全清理。 | closed | d1: 已修订 D-06、C-02、M-02 与背景：改为在持有 self:Root 的 Root::destroy 入口于 dev_diagnostics 开启时校验根区间可达性（覆盖 StaticHost Fragment 与 StaticArrayHost 等全部根 Host，零新增 StaticHost/StaticArrayHost 字段，先完整清理再按需 abort），并同步加固 safe_delete_range 倒置残余清理。 |
| N-01 | d0 | note | D-03 | OuterRow 的 row_id 应严格单调递增不复用，确保 portal_owner/reusable_owner 跨行切换时同一时刻至多 1 行匹配，避免 DuplicatePortalKey 或误抢占；同一次 Atom.set 中新行先挂旧行后卸时，ReusableMountSlot::mount_id 与 PortalHost 独立 inner_root 区间移除均可安全承接。 | note | |
| N-02 | d0 | note | D-04 | src/fuzz/ 的 moon test --target js ./src/fuzz 运行于无 DOM 的 Node 环境，单测应仅覆盖纯内存 PRNG/状态机/12 操作与 5 形态分布/Oracle/seed-step-op 格式化器，DOM 序列化器调用置于 src/fuzz_browser_test/ 的真实 Chromium 中执行。 | note | |
| N-03 | d0 | note | D-05 | src/core/diagnostics.mbt 的 diag_state 为进程全局单例；双轨并发运行同一轮种子时，get_retained_diagnostics(csr_rt) 与 get_retained_diagnostics(hyd_rt) 共享全局 facet 计数但隔离各自 @delta.Runtime 诊断，建议在先销毁单轨后也断言 facet 活跃计数严格下降，防止双轨计数互掩。 | note | |
| N-04 | d1 | note | D-06 | src/core/root.mbt:354-355 当前在调用 h.destroy(false) 之前即清空 self.error_handlers 与 self.parent_error_root；M-02.1 实现 Root::destroy 入口根区间倒置上报与 ComponentHost::destroy 清理异常分发时，需延后至根区间校验、h.destroy(false) 与 gen.dispose() 完成后再清空 error_handlers/parent_error_root，确保销毁期异常能正常触达 Root::on_error 及外层 Portal parent_error_root。 | note | |

## d0 首次立项评审结论

- **结论**：`需要修订`（`design-round` 已更新为 `1/3`）
- **四项评审条件核验**：
  1. **无未反驳阻塞问题**：**未通过**。共登记 `3` 项阻塞问题（`B-01`、`B-02`、`B-03`，状态均为 `open`）与 `3` 项注意事项（`N-01`..`N-03`，不阻塞）。
  2. **核心目标契约与编号要求确立方式**：**部分未通过**。`C-01`、`C-03` 字段齐全且残余容忍与 Task 一致；`C-02` 遗漏 `R-07`（承重：核心目标 2）明文要求的 `RxListHost` 回调异常成员（见 `B-02`）。
  3. **真实切片运行、单位成本与估算**：**通过**。已独立复跑 `bash scripts/ci.sh`（3 套件 `2044/2044` 全过）与显式多包命令（`moon fmt --check` / `moon check --deny-warn --target js` / `moon info` + `.mbti` 零漂移），并核实 `Q-01`/`Q-02` 历史单位成本引用准确、硬预算（`0 美元`、`15000ms`）与估算 `C = 8` 分离清晰。
  4. **风险清单与首个里程碑竖切**：**通过**。`R-01`（立项期义务）已实证退休，`R-02`..`R-05` 消除分支明确，`M-01` 为 5 种子竖切再扩 32 种子的合格竖切片。
- **主 agent 修订要求（进入 `d1` 再设计）**：先执行 `snapshot design-d0`，逐项修或驳 `B-01`、`B-02`、`B-03`（不将 `N-01`..`N-03` 写入设计阻塞项），并用 `ledger set` 更新处置说明后重提首次立项评审。


## d1 首次立项评审结论

- **结论**：`通过`（状态头已更新为 `status: 实现中`，`next-step` 已设为 `M-01.1`，验收记录初稿已写入 `facet-diagnostics-and-fuzz-acceptance.md`）
- **上一轮 `open` 阻塞项逐项核验**（对照 `diff design-d0` 与相关源码）：
  - `B-01`（`closed` → **确认成立**）：`D-06`、`D-07`、`R-04`、`C-02` 与 `M-02` 已同步区分「已捕获 / 非 `@delta::flush` 路径（同 `Runtime` 含后续响应式更新完全可恢复）」与「未捕获 `abort` 逃逸 `@delta::flush` 路径（清理归零 + 独立新 `Runtime` 恢复）」，并在 `D-07` 与 `M-02` 明文约束 `run_catching_abort` 置于 `with_scope`/`untrack`/`with_context_env`/`enter_dep_probe` 及 `@delta::flush` 回调最内层。
  - `B-02`（`closed` → **确认成立**）：`D-07`、`R-04`、`C-02` 人口权威来源与 `M-02` 完成条件第 3 项、`M-02.1` 均已补齐 `R-07`（承重：核心目标 2）要求的 `RxListHost` 行渲染回调异常（覆盖初始挂载、`Splice`、`SetAt`、`ReplaceAll` 的隔离清理与同 `Runtime` 恢复）。
  - `B-03`（`closed` → **确认成立**）：`D-06`、`C-02`、`M-02` 与背景已修订为在持有 `self : Root` 的 `Root::destroy` 入口（`is_dev_diagnostics_enabled() == true` 时）检测 `h.first_node()` 至 `h.last_node()` 区间可达性，覆盖 `StaticHost` Fragment 与 `StaticArrayHost` 且对热路径 Host 零新增字段，先完整执行 `h.destroy(false)` 与 `gen.dispose()` 再按需 `abort`，同时加固 `safe_delete_range` 倒置残余清理。另补充非阻塞注意事项 `N-04`（提示 `M-02.1` 注意 `src/core/root.mbt:354-355` 延后清空 `error_handlers` / `parent_error_root`）。
- **四项评审条件核验**：
  1. **无未反驳阻塞问题**：**通过**（`B-01`..`B-03` 均已验证闭合，无新增阻塞问题；累计 4 条非阻塞 `note`）。
  2. **核心目标契约与编号要求确立方式**：**通过**（`C-01`..`C-03` 字段齐全、残余容忍与 Task 价值判断完全一致，`R-01`..`R-09` 确立方式完整无遗漏）。
  3. **真实切片运行、单位成本与估算**：**通过**（三份契约均在基线真实切片运行并留档，估算 `C = 8` 基于 `Q-01`/`Q-02` 实测单位成本与 `1.07s` 基线且与硬预算 `0 美元`、`15000ms` 分离）。
  4. **风险清单与首个里程碑竖切**：**通过**（立项期义务 `R-01` 已退休，`R-02`..`R-05` 消除路径与分支明确，`M-01.1` 为 5 种子 × 60 步复合双轨差分竖切并实测单种子耗时）。
