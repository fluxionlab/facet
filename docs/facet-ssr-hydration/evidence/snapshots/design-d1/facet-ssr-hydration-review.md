# 设计评审账本

跨轮追加，不覆盖。类别：blocking（阻塞）、note（注意事项）、out-of-scope（范围外）。状态：open、closed、rebutted、note。

| id | 轮次 | 类别 | 攻击对象 | 后果或内容 | 状态 | 处置说明 |
|---|---|---|---|---|---|---|
| B-01 | d0 | blocking | D-07 | D-07 将 render_to_string（及 render_to_string_el/render_to_string_stateless）声明为无 raise 错误通道的 -> SsrResult，但同段主张经 defer 保证“即使发生异常也能无条件销毁临时 OwnerScope、弹出 ContextFrame 与恢复 SSR 标志/样式桶，使 rt.diagnostics() 严格归零”，且 R-01/R-03/R-04 要求对非法/空 portal_key、重复 portal_key 与 RAWTEXT 终止序列（</style、</script 等）明确报错并在 native/js/wasm-gc 三后端及浏览器可执行套件中验证零残留。在 MoonBit 1.0 中，无 raise 签名只能通过 abort(...) 报错，而 abort 属于不可恢复 panic（不执行 defer 清理块，且在 native/wasm-gc 单测与 browser_test fn main 中无法捕获后继续校验 rt.diagnostics().is_clean()、is_ssr_mode()==false 与 Context::stack_depth()==0）；上游 @delta（Runtime::untrack/with_scope/without_owner）与 src/core（Context::with_value）均已专门采用 () -> R raise? 以支撑受检错误与 defer 清理。同类检查范围：D-07 全部 SSR 入口签名，以及 D-02（with_ssr_style_sink）与 D-04（with_ssr_mode）的闭包参数与返回类型是否支持 raise?。后果：1) 关键技术主张（异常时 defer 保证零残留）与函数签名直接矛盾；2) render_to_string 与 with_ssr_mode/with_ssr_style_sink 是跨 M-01/M-02/M-03 及下游 Q-03/Q-05/Q-06 的核心公开接口，若在 M-01 按无 raise 签名落地，验证报错与异常后零残留时将被迫破坏性变更跨里程碑公开签名并返工已完成里程碑与 .mbti。 | open | |
| N-01 | d0 | note | D-06 | exit_element 清理游标之后未认领 Element/Text 节点并报告 OrphanNode 时，需豁免受控 <textarea>（经 FormBinding::StaticValue/RxValue* 渲染转义正文而 bp.children 为空）以及 dangerouslySetInnerHTML 元素的服务端 DOM 子节点，避免在 M-03 误报 OrphanNode 并清除合法初始内容。 | note | |
| N-02 | d0 | note | D-04 | LazyComponentWith::view 中的 is_ssr_mode() 分支应位于 component(name=self.name, fn(ctx) { ... }) 渲染闭包内部而非外层 view() 构造期，确保先构造 ViewNode 再调用 render_to_string 时同样不触发 ensure_started 并保持 ComponentHost + FunctionHost 边界对齐。 | note | |
| N-03 | d0 | note | 契约:1/2 | 验收契约 1 与 2 的静态 extern "js" 扫描正则 ^\s*(pub\s+)?extern\s+"js" 未覆盖 priv extern "js"；建议一并覆盖 priv（或匹配非注释行的 extern "js"）以与 Task 准入扫描口径完全一致。 | note | |

## d0 首次立项评审结论：需要修订

- **评审四条件核验**：
  1. **条件 1（无未反驳阻塞问题）**：**不满足** — 存在 1 项阻塞问题 `B-01`（攻击对象：`D-07`，同类检查范围含 `D-02` `with_ssr_style_sink` 与 `D-04` `with_ssr_mode` 的 `raise?` 签名）。
  2. **条件 2（核心目标验收契约与编号要求确立方式齐全、残余容忍与 Task 一致）**：**满足** — 3 条核心目标各有完整 A 类验收契约，`R-01`..`R-09` 确立方式清晰，残余容忍与 Task「价值判断」逐项一致（`0`）。
  3. **条件 3（每份契约真实切片实测有计数与单位成本、估算基于实测并区分硬预算）**：**满足** — 已独立复跑验证基线（`fb8bde78`，`./src/dom ./src/core` 三后端 `23/23` 全绿，`bash scripts/ci.sh` 全绿 `1323/1323`，`src/core/` 零 `extern "js"` 声明，零外部 `ElementBlueprint` 字面量构造），5 次中位单位成本与 `Q-01` 实测参照有效，硬预算（`0 美元`）与估算（`C = 8`）分离。
  4. **条件 4（风险清单消除方式完备、立项期义务已退休、M-01 为竖切片）**：**满足** — `R-01`、`R-02` 实测证据核验成立，`R-03`..`R-05` 分别锚定 `M-01`..`M-03`；`M-01` 为 `Portal` + `core` + `ssr` + `hydration` + 真实 Chromium 的完整端到端竖切片。
- **独立核验事实**：
  - 源码与上游契约核验：`src/dom/pkg.generated.mbti`、`src/core/host.mbt`、`src/core/rx_list.mbt`、`src/core/lazy.mbt`、`src/core/root.mbt`、`src/core/context.mbt`、`src/core/diagnostics.mbt`、`delta/src/core/pkg.generated.mbti`（确认 `Runtime::untrack`/`with_scope`/`without_owner` 与 `Context::with_value` 均为 `() -> T raise?`）。
  - 实测命令：`moon check --deny-warn` + `moon test`（`js`/`native`/`wasm-gc` 三后端 `./src/dom ./src/core` 全部 `23/23` 通过），`bash scripts/ci.sh` 退出码 `0`（`suites=2 passed=1323 failed=0`）。
- **状态头更新**：`status` 保持 `立项中`，`design-round` 已通过 runner 更新为 `1/3`。请主 agent 进入 `d1` 再设计，一次闭合 `B-01`（含 `D-07`/`D-02`/`D-04` 同类位置）后重新提请独立评审；`N-01`..`N-03` 为注意事项，不阻塞通过。
