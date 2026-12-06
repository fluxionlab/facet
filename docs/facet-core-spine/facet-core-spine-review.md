# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | D-01 | D-01 规定的 targets glob 写法（*_js.mbt / *_stub.mbt）在 MoonBit 1.0 实测三后端均编译失败（[4051] 重复声明与 [4156] extern js unsupported），因 moon.pkg targets 不支持通配符须列显式文件名；且若 JS 用 #external pub type 而非 JS 用 pub struct 会导致 moon info --target native 报跨后端接口分叉（统一 #external pub type 可三后端零分叉）；exp1-moon-targets.log 未录配置、命令、moon info 与耗时（3.5s 无日志依据），验证不真实。后果：直接影响 M-01 src/dom 跨三后端基础边界及 Q-02 SSR 同构依赖（返工检验）。需修正 D-01 与 R-01，重跑可复核 Exp 1 验证三后端 check/test/moon info 零分叉并记录真实日志与耗时。 | closed | d1: 已修订 D-01 为显式文件名 targets 与共享 pub struct { priv raw } 零分叉包装，重跑 Exp 1 v2（evidence/d1/exp1-moon-targets-v2.log）验证 js/native/wasm-gc 三后端 check/test/moon info 逐字节零差异（2831ms），同步更新 R-01 与契约 1。 |
| B-02 | d0 | blocking | D-07 | D-07 设计的 Context[T] 依赖 ContextEnv 存放 value_any 并在 use_context 时取回泛型 T，但 MoonBit 1.0 无纯语言层面的 Any/trait object 运行时向下转型；若用 extern js 强转则直接破坏 D-01、契约 1 与跨后端前瞻约束（src/core 在 native/wasm-gc 三后端零警告编译，供 Q-02 无 DOM SSR 传递 Context）。同类检查范围包含 D-05/D-07 的 ComponentCtx::exposed 与组件 Ref[T] 跨蓝图类型传递。该关键主张既未做立项期最小实验，也未列为风险。后果：字面方案在三后端不可编译，ViewNode::ContextProvider 与 MountCtx 属跨 M-01/M-02 及 Q-02 的核心公共接口，实现期证伪将导致跨里程碑返工。需在 D-07（并核对同类 expose/Ref[T]）给出纯 MoonBit 三后端类型安全机制并通过 js/native/wasm-gc 最小实验验证。 | closed | d1: 已修订 D-05/D-07 彻底移除 value_any 与无类型 exposed：Context[T] 改用纯 MoonBit 泛型 stack + ContextFrame(push/pop) + with_context_env 重放；组件对外暴露改用强类型 expose_to[H]/expose_to_rx[H] + 惰性 attach_refs/detach_refs 闭包；新增并退休 R-05，经 Exp 3（evidence/d1/exp3-context-and-expose.log）验证 js/native/wasm-gc 三后端 check/test/moon info 零分叉全绿（1093ms）。 |
| N-01 | d0 | note | D-02 | 项目画像要求 AtomHost 覆盖 Atom[T]/Computed[T] 的文本或动态子树，而 D-02 当前仅列出 AtomText；另 Q-02 SSR 需对 lazy 同步输出 fallback 而不触发 loader，建议在蓝图设计时兼顾，减少 Q-02 接口扩展成本。 | note | |
| N-02 | d0 | note | D-04 | FunctionHost 首次 enter_dep_probe 求值若注册了 rt.on_cleanup 或子信号，需在独立 OwnerScope 中求值并经 initial_eval_scope~ 移交给 attach_probed_autorun_plain（deps 为空时由 FunctionHost::destroy 释放），否则首轮清理回调在重算时不会执行。 | note | |
| N-03 | d0 | note | R-02 | 任务编号要求（R-01..R-09）与设计风险清单（R-01..R-04）复用 R-xx 前缀，在里程碑表并列展示时易混淆；另 exp2-delta-primitives.log 未录命令与墙钟（契约 2 引用的 1.8s 无日志依据），建议后续实验日志统一附命令、断言摘要与实测耗时。 | note | |
| N-04 | d1 | note | D-07 | D-07 的 pub struct Ref[T] 与 MoonBit 内置 @builtin.Ref[T] 同名（D-09 提及内置 Ref(x) 构造）；实现 src/core 时注意避免同包遮蔽冲突（可用 @builtin.Ref 或明确区分导出名）。 | note | |

## d0 独立评审结论（首次立项）

- **结论**：`需要修订`（`design-round` 推进为 `1/3`）
- **四项评审条件核对**：
  1. **无未反驳阻塞问题**：未通过。存在 2 项阻塞问题（`B-01` 攻击 `D-01`/`R-01`，`B-02` 攻击 `D-07` 及同类类型擦除传递）；另记 3 项非阻塞注意事项（`N-01`..`N-03`）。
  2. **核心目标契约与编号要求确立方式**：结构齐全且残余容忍与 Task「价值判断」一致（全为 `0`），但契约 1 所依赖的 Exp 1 证据因 `B-01` 不成立。
  3. **真实切片运行与单位成本、估算、硬预算**：基线 `bash scripts/ci.sh` 已独立复跑验证通过（`662ms`），硬预算（`0 美元`）与估算（`C = 6`）分开列明；`B-01` 修订并补做 `B-02` 最小实验后需在证据日志中给出真实可复核的命令、输出与耗时。
  4. **风险清单与竖切首里程碑**：`M-01` 确为真实 Chromium 端到端竖切片，但 `R-01` 退休依据因 `B-01` 失效，且 `Context[T]` 跨三后端类型擦除属于立项期返工检验义务（`B-02`），须在立项期用最小实验闭环。
- **修订要求**：先执行 `snapshot design-d0`，逐项关闭或有据反驳 `B-01` 与 `B-02`，补齐真实可复核的三后端实验证据后再次提交评审。

## d1 独立评审结论（首次立项）

- **结论**：`通过`（`status` 更新为 `实现中`，`next-step` 设为 `M-01.1`）
- **上一轮 `open` 项核验（`diff design-d1` + 独立复现实验）**：
  - `B-01`（`D-01`/`R-01`）：**关闭成立**。设计已修订为显式文件名 `targets` 与目标无关共享 `pub struct <Name> { priv raw : Raw<Name> }`（JS 内部 `#external priv type Raw<Name>`、非 JS 内部 `priv struct Raw<Name>`）。独立评审在临时 MoonBit 1.0 模块中按设计重现 `src/dom` 与依赖它的 `src/core`，对 `js` / `native` / `wasm-gc` 三后端全部执行 `moon check --deny-warn`、`moon test`、`moon info` 并对三后端 `.mbti` 执行 `diff -u`，零警告、零差异全绿通过；Exp 1 v2 日志（`docs/facet-core-spine/evidence/d1/exp1-moon-targets-v2.log`，`2831ms`）完整可复核。
  - `B-02`（`D-05`/`D-07`/`R-05`）：**关闭成立**。设计已移除 `value_any` 与无类型 `exposed`，改用纯 MoonBit 泛型 `Context[T]`（`stack` + 不可变 `ContextFrame` + `with_context_env` + `defer` 清栈）及强类型 `expose_to[H]` / `expose_to_rx[H]` + 惰性 `attach_refs`/`detach_refs` 闭包，并新增立项期风险 `R-05`。独立评审在同一三后端实验中复现 `Context[String]`/`Context[Int]` 嵌套覆盖、兄弟隔离、延迟重放、栈归零及 `expose_to[Int]` 挂载/卸载生命周期，`js` / `native` / `wasm-gc` 三后端 `check --deny-warn`、`test`（`3/3`）与 `moon info` 零分叉全部通过；Exp 3 日志（`docs/facet-core-spine/evidence/d1/exp3-context-and-expose.log`，`1093ms`）完整可复核。
  - 本轮新增非阻塞注意事项 `N-04`（提醒 `D-07` `Ref[T]` 与 `@builtin.Ref[T]` 同名遮蔽），不阻塞通过。
- **四项评审条件核对**：
  1. **无未反驳阻塞问题**：通过。`B-01`、`B-02` 均已验证闭合，无新阻塞问题。
  2. **核心目标契约与编号要求确立方式**：通过。3 份核心目标契约字段齐全，残余容忍全为 `0`（与 Task「价值判断」一致）；`R-01`..`R-09` 均明确确立方式与覆盖里程碑。
  3. **真实切片运行与单位成本、估算、硬预算**：通过。Exp 1 v2（`3/3` 后端、`2831ms`）、Exp 2（`2/2` 后端）、Exp 3（`3/3` 后端、`1093ms`）与基线 `bash scripts/ci.sh`（`passed=2`、`662ms/次`）均有计数与单位成本记录；未验证项列为开放风险 `R-03`/`R-04`；估算（`C = 6` 及假设、核对点）与硬预算（付费上限 `0 美元`，已用量 `0 美元`）分开列明。
  4. **风险清单与竖切首里程碑**：通过。立项期义务风险 `R-01`、`R-02`、`R-05` 全部已退休（`risks: 3/5`），实现期风险 `R-03`（`M-03`）、`R-04`（`M-02`）各有消除方式与分支；`M-01` 为真实端到端竖切片，步划分（`M-01.1`、`M-01.2`）合理。
- **下一步**：进入实现期，执行 `M-01.1`（见 `docs/facet-core-spine/facet-core-spine-acceptance.md`「下一步要达成的结果」）。
