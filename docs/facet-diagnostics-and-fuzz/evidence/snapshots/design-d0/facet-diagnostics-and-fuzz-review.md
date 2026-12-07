# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | D-06 | MoonBit JS 编译下 defer 为顺序后置调用（无 try/finally，实证见 _build/js/.../core_browser_test.js:8243-8277），且 @delta Runtime 在 FunctionHost::recompute 与 RxList::on_change 回调期间置 flushing=true（delta/src/core/runtime.mbt:1710,1755,1853,2535-2551；patch/channel.mbt:170-178）。未注册 Root::on_error 时 abort 逃逸出 @delta::flush 会使该 Runtime 的 flushing 永久锁死为 true 且跳过所有外层 defer，同一 Runtime 上后续 Atom/RxList 变更将静默失效。后果：D-06 第 2 条「未注册 on_error 抛错且销毁后同一 Runtime 新建 Root 可恢复」关键技术主张验证不真实，且 D-07 未约束 run_catching_abort 必须置于 with_scope/untrack/with_context_env/enter_dep_probe 最内层，M-02 实施将撞上同 Runtime 失活返工或误触发 @delta 自有框架终止。须在 D-06/D-07 明确区分已捕获路径（含 on_error 与非 flush 的 Root::destroy 路径：同一 Runtime 新 Root 含后续响应式更新完全可恢复）与未捕获 abort 逃逸 @delta::flush 路径（销毁后双层诊断归零 + 新建独立 Runtime 恢复，或立项实验核实边界），并明文要求 run_catching_abort 位于所有 defer 帧最内层。 | open | |
| B-02 | d0 | blocking | C-02 | Task R-07（承重：核心目标 2）明文要求覆盖「use_effect / use_layout_effect / on_cleanup / FunctionHost / RxListHost / Root::on_error 钩子自身抛错等场景」，且 src/core/rx_list.mbt:568-636 的 mount_rx_list_row/mount_rx_list_rows_guarded 当前未隔离行渲染抛错（会跳过 row_scope.dispose() 与已挂载前序行清理）。但 C-02 人口权威来源、D-07 第 1 条与 M-02 完成条件第 3 项三处均遗漏了 RxListHost 回调异常。后果：与 Task 明文约束及评审条件 2 冲突，缺失必需人口成员导致 M-02 与 C-02 通过仍未覆盖核心目标 2 全部对象。须在 C-02、D-07 与 M-02 同步补齐 RxListHost 回调异常隔离清理与恢复。 | open | |
| B-03 | d0 | blocking | D-06 | 实查 src/core/host.mbt 证实 StaticArrayHost::destroy(false)（host.mbt:415-441）逐子移除节点而不经过 safe_delete_range，且 safe_delete_range（host.mbt:24）与 StaticHost（host.mbt:1431-1443）均不持有 Root 引用。后果：D-06 第 2–3 条声称「仅在 safe_delete_range 开启 dev_diagnostics 校验即可覆盖 StaticHost/StaticArrayHost 根区间倒置并上报 Root::on_error」关键技术主张验证不真实，按此实现将漏检 StaticArrayHost 或被迫违背画像 §3.1 给热路径 StaticHost 增配 Root 字段。须修正 D-06 第 3 条为在持有 self:Root 的 Root::destroy 入口（或零字段开销的销毁上下文）执行 dev_diagnostics 根区间可达性校验并上报 Root::on_error，同时完善 safe_delete_range 倒置时的残余节点安全清理。 | open | |
| N-01 | d0 | note | D-03 | OuterRow 的 row_id 应严格单调递增不复用，确保 portal_owner/reusable_owner 跨行切换时同一时刻至多 1 行匹配，避免 DuplicatePortalKey 或误抢占；同一次 Atom.set 中新行先挂旧行后卸时，ReusableMountSlot::mount_id 与 PortalHost 独立 inner_root 区间移除均可安全承接。 | note | |
| N-02 | d0 | note | D-04 | src/fuzz/ 的 moon test --target js ./src/fuzz 运行于无 DOM 的 Node 环境，单测应仅覆盖纯内存 PRNG/状态机/12 操作与 5 形态分布/Oracle/seed-step-op 格式化器，DOM 序列化器调用置于 src/fuzz_browser_test/ 的真实 Chromium 中执行。 | note | |
| N-03 | d0 | note | D-05 | src/core/diagnostics.mbt 的 diag_state 为进程全局单例；双轨并发运行同一轮种子时，get_retained_diagnostics(csr_rt) 与 get_retained_diagnostics(hyd_rt) 共享全局 facet 计数但隔离各自 @delta.Runtime 诊断，建议在先销毁单轨后也断言 facet 活跃计数严格下降，防止双轨计数互掩。 | note | |

## d0 首次立项评审结论

- **结论**：`需要修订`（`design-round` 已更新为 `1/3`）
- **四项评审条件核验**：
  1. **无未反驳阻塞问题**：**未通过**。共登记 `3` 项阻塞问题（`B-01`、`B-02`、`B-03`，状态均为 `open`）与 `3` 项注意事项（`N-01`..`N-03`，不阻塞）。
  2. **核心目标契约与编号要求确立方式**：**部分未通过**。`C-01`、`C-03` 字段齐全且残余容忍与 Task 一致；`C-02` 遗漏 `R-07`（承重：核心目标 2）明文要求的 `RxListHost` 回调异常成员（见 `B-02`）。
  3. **真实切片运行、单位成本与估算**：**通过**。已独立复跑 `bash scripts/ci.sh`（3 套件 `2044/2044` 全过）与显式多包命令（`moon fmt --check` / `moon check --deny-warn --target js` / `moon info` + `.mbti` 零漂移），并核实 `Q-01`/`Q-02` 历史单位成本引用准确、硬预算（`0 美元`、`15000ms`）与估算 `C = 8` 分离清晰。
  4. **风险清单与首个里程碑竖切**：**通过**。`R-01`（立项期义务）已实证退休，`R-02`..`R-05` 消除分支明确，`M-01` 为 5 种子竖切再扩 32 种子的合格竖切片。
- **主 agent 修订要求（进入 `d1` 再设计）**：先执行 `snapshot design-d0`，逐项修或驳 `B-01`、`B-02`、`B-03`（不将 `N-01`..`N-03` 写入设计阻塞项），并用 `ledger set` 更新处置说明后重提首次立项评审。
