# 任务

status: 进行中

会话后端：Antigravity（独立顶层会话；编排任务内部子角色使用 Antigravity 原生 `invoke_subagent` 隔离执行）
会话启动：`prompt/skill/new-antigravity-session.md`
会话启动参数：`-w /Users/camus/Work/fluxionlab/facet --model gemini-4-neon-high`
主仓库根：`/Users/camus/Work/fluxionlab/facet`（检出主分支 `main`，远端 `origin`）
hub：`/Users/camus/Work/fluxionlab`（隔离 worktree 建在 `<hub>/<任务名>`）
并发上限：3（同时处于`修复中`的行数上限）
模型放置（编排项）：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High

你的任务是：作为**队列调度者**检查一次本文「队列」表，严格按下方「分支」完成状态更新与新 session 派发；处理完立即结束，不向用户提问，不等待下游任务完成。

职责红线：你只做按第 0 步拉取与同步本文改动、按「建立 worktree」与「收尾 worktree」执行 git 命令、按模板启动新 session。**严禁**自己调用任务生成 skill、自己当主 agent、自己建立并行监督或执行汇合、自己执行 Task 1、自己修复业务代码、修改来源文档或改写队列项的范围与正文。

## 分支

0. 在主仓库根执行 `git pull --ff-only`，然后读本文开头 `status` 与「队列」表。本文的每次改动在标记后立即同步。下文的「同步」指：在主仓库根提交本文的改动并 `git push origin main`；推送被拒绝时 `git pull --ff-only`，从第 0 步重新执行一次。

1. 如果本文开头 `status` 为 `已解除` 或 `已完成`：直接结束，不启动新 session。

2. 对每一个 `修复中` 的任务，按该行 `类型` 检查进度：`编排` 项与 `循环` 项读 `<执行目录>/docs/${任务名}/${任务名}.md`（按 2.1–2.3）；`并列` 项读主仓库根下的 `prompt/${任务名}.md`（按 2.4–2.6）。`执行目录` 由该行 `隔离` 列决定：`main` 为主仓库根，`worktree` 为 `/Users/camus/Work/fluxionlab/${任务名}`。

   2.1. 如果 status 为 `已完成`：`隔离`=`worktree` 时先按「收尾 worktree」执行；收尾成立后（或 `隔离`=`main`）将该行状态改为 `已修复`，同步。收尾不成立时该行保持 `修复中`，在结束前报告。

   2.2. 如果 status 为 `停止尝试`、`不可实现` 或 `协议失败`：将该行状态改为 `已终止`，同步。worktree 与分支保留给用户，本文不处理。

   2.3. 如果没有该文件，或 status 为 `立项中` 或 `实现中`：该行不动。

   2.4. 如果 status 为 `已完成`：将该行状态改为 `已修复`，同步。

   2.5. 如果 status 为 `部分完成` 或 `已解除`：将该行状态改为 `已终止`，同步。汇合残留的 worktree 与分支保留给用户，本文不处理。

   2.6. 如果没有该文件，或 status 为 `进行中` 或 `汇合中`：该行不动。

3. 当 `修复中` 的行数少于 `并发上限` 时，循环派发可运行的任务，直到 `修复中` 行数达到 `并发上限` 或没有可派发的行：

   3.1. **选行**：按优先级（`P0` → `P1` → `P2`，优先级相同取表中更靠前的一行）选取第一行满足以下全部条件的任务：
        - `状态` 为 `未修复`；
        - `依赖` 为 `无`，或所列每个 `id` 的状态都为 `已修复`（`依赖` 中含 `已终止` 任务的行不可派发，留到第 5 步报告）；
        - 若该行 `隔离`=`main`，当前没有其它 `隔离`=`main` 的 `修复中` 行。

   3.2. **占槽与建环境**：先把该行状态改为 `修复中` 并同步；若该行 `隔离`=`worktree`，按「建立 worktree」执行。

   3.3. **渲染与启动**：按该行 `类型` 选用对应派发模板（`编排` / `循环` / `并列`），把模板中的 `${任务名}` 换成该行任务名、`${范围}` 换成该行范围原文、`${执行目录}` 换成该行执行目录；仅 `隔离`=`worktree` 的 `编排` 项保留「编排派发模板」第 6 条，其它情况删去第 6 条。用「会话启动」中的方法启动新 session，启动参数取「会话启动参数」并把其中的 `-w` 目录改为 `${执行目录}`，prompt 为填好的模板。

4. 如果完成第 2、3 步后，表中已经没有 `未修复` 也没有 `修复中` 的行：将本文开头 `status` 改为 `已完成`，同步。

5. 结束前报告：本轮改动的行、启动的 session、因依赖未满足（含依赖 `已终止`）或收尾不成立而未处理的行。本轮没有任何改动时只报告一句。

## 建立 worktree

在主仓库根执行；`git status --porcelain` 非空时先 `git add -A && git commit -m "queue: 派发前提交" && git push origin main`。

```bash
git worktree add -b ${任务名} /Users/camus/Work/fluxionlab/${任务名} main
bash /Users/camus/Work/fluxionlab/facet/scripts/ensure-deps.sh /Users/camus/Work/fluxionlab/${任务名}
```

## 收尾 worktree

在主仓库根执行。成立条件：`git fetch origin && git merge-base --is-ancestor ${任务名} origin/main` 退出 0（任务的分支已合入 `main`）。成立时（远端分支已不存在时跳过最后一条）：

```bash
git worktree remove /Users/camus/Work/fluxionlab/${任务名}
git branch -d ${任务名}
git push origin --delete ${任务名}
```

不成立时不执行任何删除，该行保持 `修复中`。

## 编排派发模板

```
生成主从编排任务并执行：
使用全局 skill orchestrated-task 生成任务文件，然后在本 session 里作为主 agent 执行它。需求：${范围}，以其中描述的事项为任务需求。特别注意：fluxionlab/delta（@delta） 是我们自己的框架，如果是因为框架原因导致问题无法解决，应该直接提出需求，我们可以修改框架来支持，不能用其他方法强行绕过。如果发现对 fluxionlab/delta（@delta） 有需求，你应该立即停止生成任务，到主仓库根队列文档 `/Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`「队列」表中将 `${任务名}` 状态改为 `已终止` 并按队列文档第 0 步同步，然后使用 `Please execute /Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md` 作为 prompt 启动一个新的 chat，只要启动就可以结束。**使用 `prompt/skill/new-antigravity-session.md` 中的方法来启动新的 chat，启动参数 `-w /Users/camus/Work/fluxionlab/facet --model gemini-4-neon-high`。**

注意：
1. 一定使用 ${任务名} 作为任务 slug（任务文件 docs/${任务名}/${任务名}-task.md）。范围中的「本文」指队列文档 `/Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`。
2. 模型放置：主 agent Gemini 4 Neon / High；独立评审 Gemini 4 Neon / High；工作者 Gemini 4 Neon / High；验收者 Gemini 4 Neon / High。
3. 本任务属于队列 `/Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`。生成任务文件时，在「任务」一节的「任务特定说明」里写入下面这段接力条款（原文），并在 retro.md 的运行标题之后重复一次：「本任务属于队列 `/Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`。主 agent 在任何终止出口（状态头 status 为 已完成、停止尝试、不可实现 或 协议失败）向用户报告之后，使用 `prompt/skill/new-antigravity-session.md` 中的方法启动一个新的 chat，prompt 为 `Please execute /Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`，启动参数 `-w /Users/camus/Work/fluxionlab/facet`，只要启动就可以结束，不要自己执行队列文档。主会话中断后恢复的主 agent 到终态时同样执行本条。」
4. 生成后不要停下等待用户：立即按任务文件「主 agent」段的「首次进入」开始立项，并全程作为主 agent 运行到终态，终态后按第 3 条接力。若 docs/${任务名}/${任务名}-task.md 已经存在（上一个主会话中断），不要重新生成，按「主会话中断后的恢复」继续。
5. 生成阶段无法完成（准入分类或价值判断写不出、前置资源不满足等需要用户决定的情况）时不要向用户提问：把原因写进 docs/${任务名}/retro.md（目录不存在则创建；不要写任务文件和方案文档），到主仓库根的队列文档 `/Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`「队列」表中把任务名为 ${任务名} 的一行状态改为`已终止`并按队列文档第 0 步同步改动，然后用第 3 条的方法启动 `Please execute /Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`，启动即结束。重新派发时沿用同一 slug 与目录（只留下 retro.md、没有任务文件的目录不算已有任务），不改用 -v2 等新 slug。
6. 本任务在隔离 worktree `${执行目录}`（分支 `${任务名}`，从 `main` 切出）上执行，不直接改动 `main`：检查点提交推送到 `origin ${任务名}`。生成任务文件时把本条写进「任务特定说明」，并把「合入 main」作为最后一个里程碑的完成条件：工作者把最新 `origin/main` 合并进分支（`git merge origin/main`，不用 rebase；冲突按仓库规则解决，共享的台账与清单取并集），`bash scripts/ci.sh` 通过后 `gh pr create --fill`，然后 `gh pr merge --merge`；验收者在 `origin/main` 的干净克隆上核验该里程碑。终态之后、接力之前，主 agent 把终态的记录提交合入 `main`：`git fetch origin && git merge --no-edit origin/main`，然后 `git push origin HEAD:main`（此时分支领先 `main` 的只有 `docs/${任务名}/` 的记录提交，不重跑合入前检查）。本地依赖与浏览器测试环境由 scripts/ensure-deps.sh 幂等准备，各并行 worktree 只允许修改本任务归属的 src/<子包>/ 目录与自身 docs/${任务名}/，严禁越界改动其它子包或根包 .mbti。队列文档本身只在主仓库根改动，不在本 worktree 改动。
```

## 循环派发模板

```
生成循环任务：
${范围}，深度求证其中指出的所有问题，如果问题存在就进行修复。特别注意：fluxionlab/delta（@delta） 是我们自己的框架，如果是因为框架原因导致问题无法解决，应该直接提出需求，我们可以修改框架来支持，不能用其他方法强行绕过。如果发现对 fluxionlab/delta（@delta） 有需求，你应该立即停止生成任务，到主仓库根队列文档 `/Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`「队列」表中将 `${任务名}` 状态改为 `已终止` 并按队列文档第 0 步同步，然后使用 `Please execute /Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md` 作为 prompt 启动一个新的 chat，只要启动就可以结束。**使用 `prompt/skill/new-antigravity-session.md` 中的方法来启动新的 chat，启动参数 `-w /Users/camus/Work/fluxionlab/facet --model gemini-4-neon-high`。**

注意：
1. 一定使用 ${任务名} 作为任务名.
2. 启动新 session 的部分使用 Antigravity（`prompt/skill/new-antigravity-session.md`）的版本.
3. 如果正常生成任务，完成后应该直接启动新 session 执行 Task 1.
4. 本循环任务属于队列 `/Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`。生成任务文件时必须把该路径写入任务文件头部 `queue:` 字段，并把所有终止出口写成启动 `Please execute /Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`（不要写成「终止，不启动新的 chat」）。
```

## 并列派发模板

```
建立并行监督（队列内嵌模式）：
使用全局 skill parallel-supervisor 的队列内嵌模式建立并行监督。${范围}，按该正文小节中的子项表建立，不要重新拆分、不要合并子项，也不要重新判定改动面。

注意：
1. 一定使用 ${任务名} 作为监督名，并列文档为 prompt/${任务名}.md。范围中的「本文」指队列文档 `/Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`。
2. 本批次属于队列 `/Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`：建立时必须把 `queue: /Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md` 写入并列文档头部，汇合终止句写成启动 `Please execute /Users/camus/Work/fluxionlab/facet/docs/facet-roadmap/facet-roadmap.md`；队列接力使用 `prompt/skill/new-antigravity-session.md` 的版本，启动参数 `-w /Users/camus/Work/fluxionlab/facet --model gemini-4-neon-high`。
3. 全部扇出即完成，不要等待，不要自己执行 Task 1，也不要自己执行「分支」或「汇合」一节。
4. 扇出模板中按 parallel-supervisor 的自有框架条款示例写入自有框架条款（框架：fluxionlab/delta）。
```

## 队列

来源：对照本机原版 TypeScript 前端框架 `/Users/camus/Work/axii/axii/src/`、`docs/ssr-support/` 与 `__tests__/`（严格只读语义参考；**明确砍掉原版 Component AOP 与 `PathContext` 祖先路径链表机制**），基于已完成的 `fluxionlab/delta`（`@delta`）在 MoonBit 1.0 下重写 `fluxionlab/facet`（全局静态级联构建器 DSL 与显式插槽/`Modifier` 组合、扁平化 Run-Once 全家族 Host 与 `RxListHost` 增量挂载、同构无 DOM SSR 与客户端游标认领 Hydration + `Portal`、无路径耦合的轻量内容寻址样式引擎 `css(...)`、`RxDOM` 几何交互状态与 `Form`、可重放双轨差分 Fuzz 与 1,000 行真实浏览器性能/零泄漏基准）。

| id | 优先级 | 状态 | 类型 | 任务名 | 依赖 | 隔离 | 范围 |
|---|---|---|---|---|---|---|---|
| Q-01 | P0 | 未修复 | 编排 | facet-core-spine | 无 | main | 阅读本文 Q-01 正文 |
| Q-02 | P0 | 未修复 | 编排 | facet-ssr-hydration | Q-01 | main | 阅读本文 Q-02 正文 |
| Q-03 | P1 | 未修复 | 编排 | facet-content-style | Q-02 | worktree | 阅读本文 Q-03 正文 |
| Q-04 | P1 | 未修复 | 编排 | facet-form-and-dom-state | Q-02 | worktree | 阅读本文 Q-04 正文 |
| Q-05 | P2 | 未修复 | 编排 | facet-diagnostics-and-fuzz | Q-02 | worktree | 阅读本文 Q-05 正文 |
| Q-06 | P2 | 未修复 | 编排 | facet-facade-and-benchmark | Q-03, Q-04, Q-05 | main | 阅读本文 Q-06 正文 |

### 各项共同约定

每一项正文均以本节为共同前提与默认价值判断；各项正文只补充该项特有的目标、包边界与验收约束。

- **权威画像与环境**：`docs/agent-project-profile.md` 已在仓库就绪（生成编排任务时直接逐字嵌入，无需停下等待人工确认画像）。执行任何命令前设置 `export PATH="$HOME/.moon/bin:/Users/camus/.nvm/versions/node/v26.11.1/bin:$PATH"`；前置资源 `moon`（v1.0.0-rc1）、`node`（v26）、Playwright Headless Chromium、`gh` 与上游本地依赖 `/Users/camus/Work/fluxionlab/delta`（经 `scripts/ensure-deps.sh` 链接至 `.deps/delta`）均已验证就绪。
- **Antigravity 子角色执行约定**：单个编排任务内部的主 agent 派发 `独立评审`、`工作者`、`验收者` 子角色时，使用 Antigravity 原生 `invoke_subagent`（`TypeName: "self"`, `Model: "inherit"`）与 `send_message` 执行；只有终态接力回队列文档时才调用 `prompt/skill/new_antigravity_session.sh` 启动新的独立顶层会话。
- **只读外部仓库纪律**：`/Users/camus/Work/axii/axii` 与 `/Users/camus/Work/fluxionlab/delta` 严格只读，严禁修改其任何文件；若因 `fluxionlab/delta` 接口不足导致无法优雅实现，严禁写轮询或全量重建黑科技绕过，按编排派发模板中的自有框架条款终止并提需求。
- **统一门禁（A 类可执行契约基础）**：每个工作步检查点与里程碑验收均须通过 `bash scripts/ci.sh`（覆盖依赖链接检查、`moon fmt --check ./src`、`.mbti` 接口零未提交漂移、`moon check --deny-warn --target js ./src`、无 DOM 同构包 `src/ssr` 与 `src/style` 在 `native`/`wasm-gc` 下的静态检查与单测、`moon test --target js ./src` 以及 `node scripts/browser-test.mjs` 真实 Headless Chromium 套件）。
- **准入分类与价值判断通用口径**：
  - 核心目标均通过仓库内确定性单测、真实 Headless Chromium 端到端断言与 `bash scripts/ci.sh` 判定（A 类）；涉及“卸载/清空后零存活泄漏”、“组件函数只执行 1 次”、“列表增量更新复杂度 $O(|\Delta|)$”或“Hydration 保持已有 DOM 节点引用同一性”的性质，全部通过显式计数器与节点引用判等在测试中刚性断言，残余容忍为 `0`。
  - 付费验证上限：`0 美元`（纯本地编译与本地无头 Chromium 验证，禁止调用任何付费外部服务）。
  - 范围判定：本任务归属子包目录以外的功能或后续模块扩展登记在设计文档风险清单或 `retro.md`，严禁越界改动其它子包源码或 `.mbti` 文件。
  - 降级分支：核心目标、零警告检查、真实浏览器门禁与零残留断言均无降级分支；个别因静态类型无法直接照搬原 TS 动态重载签名的辅助 API，拆分为语义明确的具名方法（如静态 `.text(...)` 与响应式 `.rx_text(...)`）并在设计决定中登记。

### Q-01 正文

目标：
1. 建立最小端到端核心竖切主干（`src/dom/` + `src/core/` + 真实浏览器套件 `src/core_browser_test/`），确立全框架零 AOP 包袱的极简公共契约：
   - 在 `src/dom/` 封装 `--target js` 零额外分配的浏览器 DOM / SVG / Comment / DocumentFragment / Event `extern "js"` 原语，以及单一事实源的事件名识别谓词与属性分类工具。
   - 在 `src/core/` 设计**与宿主物化解耦（为 Q-02 的无 DOM SSR 与游标认领 Hydration 保留完整结构信息，不在构建器调用瞬间提前触发 `document.createElement`）**的**全局纯静态**级联构建器 DSL（如 `div()..class(..)..rx_text(atom)..on_click(..)..children([..])`），支持常用 HTML/SVG 元素、Fragment、静态与 `@delta` 响应式属性/class/内联 style/受控表单值绑定 `LightBindingEffect`、单次事件绑定与 `eventAlias`、以及**零开销显式构建器修饰闭包（`.apply(modifier)`，替代原版黑盒 AOP）**。无需向组件注入专属 `createElement` 闭包，亦无需维护 `PathContext` / `hostPath` 链表。
2. 在 `src/core/` 实现扁平化 Run-Once Host 家族与生命周期体系：
   - 实现 `StaticHost`、`CompactElementHost`（所有单元素列表行 100% 走零注释节点快路径）、`PrimitiveHost`（布尔值渲染为空串 `""`）、`EmptyHost`（`<!--empty-->` 锚点）、`StaticArrayHost`、`AtomHost`、`FunctionHost`、轻量 `ComponentHost`（纯函数组件在独立子 `@delta.OwnerScope` 内严格只执行 1 次，惰性分配 `use_effect`/`use_layout_effect`/`expose`/`on_cleanup`）、`ReusableHost`（跨父位置移动保留内部 DOM 与响应式状态）、`Ref`/`RxRef`、`ContextProvider`/`create_context`、`lazy` 组件与 `create_root`（`render` / `destroy`）。
   - 实现直接订阅 `@delta.RxList::on_change` 的 `RxListHost`（不产生中间派生 `RxList`）：完整处理 `Splice`、`SetAt`、`Reorder`（含 `Swap`/`Reposition`/`Sort`）、`Clear`、`ReplaceAll` 的 DOM 区间插入/移除/原位移动与行级子 `OwnerScope` 回收，并在开发诊断开启时校验 DOM 节点顺序与源列表一致。
   - 实现 `facet` 自身的 `RetainedDiagnostics` 并与 `@delta.Runtime::diagnostics()` 联动。
3. 在 `src/core_browser_test/`（真实 Headless Chromium）验证：组件仅执行 1 次、显式插槽与 `Modifier` 闭包零开销定制组件、`Atom`/`Computed` 局部属性与文本更新不重建父元素、`ReusableHost` 移动保留 DOM 引用与输入框状态、`Context` 透传、确定性种子驱动的 200 步 `RxListHost` 随机混合增删改重排差分测试，以及 `clear()` 与 `root.destroy()` 后 `facet` 与 `@delta` 全部存活诊断计数严格归零。
边界：只新增和修改 `src/dom/`、`src/core/`、`src/core_browser_test/`；明确不实现任何 Component AOP（`as`、`$xxx:`、`PathContext`）；不做 SSR 与 `hydrate_root`（归 Q-02）、内容寻址样式表（归 Q-03）、`RxDOMRect` 与 `Form`（归 Q-04）。
验收约束：`bash scripts/ci.sh` 全绿；真实 Chromium 套件覆盖上述全部契约与零泄漏断言。
价值判断：A 类确定性契约；组件重复执行、DOM 顺序错位及销毁后存活残留容忍均为 `0`；付费上限 `0 美元`。

### Q-02 正文

目标：
1. 对照原版 `axii/src/Portal.tsx`、`ssr.ts`、`hydration.ts` 与 `docs/ssr-support/`，打通 `Portal` 以及最高跨层架构风险——**无虚拟 DOM 同构 SSR（`src/ssr/`）与客户端游标认领 Hydration（`src/hydration/`）**：
   - 在 `src/core/` 补齐或对接 `Portal`（支持客户端目标容器选择器/元素挂载、`destroy_on_unmount`，以及 SSR 模式下按 `portal_key` / 容器 ID 分桶导出）。
   - 在 `src/ssr/` 实现**零浏览器 DOM 依赖（严禁使用 `extern "js"`，同时在 `native`、`js`、`wasm-gc` 三后端编译并运行测试）**的 `render_to_string`：精确序列化 HTML 标签、布尔/数值/字符串属性与受控表单属性（`value`/`checked`/`selected` 及 `<textarea>` 正文）、HTML 转义、`Context` 传递、`EmptyHost`（`<!--empty-->`）、相邻动态文本边界注释、`RxListHost`（`CompactElementHost` 行与 `<!--rx list item-->` 动态行边界、嵌套 `RxList`、`table` 自动结构规避）、`lazy`（同步输出 fallback）、结尾 `<!--root-->` 以及 `{ html, styles, portals }` 返回结构（预留纯数据级样式收集槽位供 Q-03 接入）。
2. 在 `src/hydration/` 实现客户端 `hydrate_root(container, view, options?)` 游标认领引擎，并在 `src/ssr_hydration_browser_test/`（真实 Headless Chromium）完成端到端契约验收：
   - 将 `render_to_string` 产出的主树 HTML 与 `portals` HTML 写入真实 DOM 容器后执行 `hydrate_root`，用元素引用判等断言已有真实 DOM 节点在激活前后 **100% 保持同一对象实例（零销毁重建）**；
   - 激活后触发点击/输入事件、`Atom` 修改、`FunctionHost` 分支切换、`RxList` `push`/`splice`/`reorder`/`clear`、`ReusableHost` 移动及 `lazy` 异步加载完成，断言后续增量更新与 `create_root` 路径完全一致，卸载后双层存活诊断计数归零；
   - 对照 `ssrAdjudication*.spec.tsx` 验证当服务端预置 DOM 与客户端初始值故意不一致时，准确记录不匹配诊断并在当前游标处局部自愈重建而不破坏相邻兄弟节点。
边界：主要新建与修改 `src/ssr/`、`src/hydration/`、`src/ssr_hydration_browser_test/`，仅允许对 `src/core/` 做支撑 `Portal`、纯数据样式槽位与 Hydration 游标挂接所需的最小接口扩展并同步通过既有 `core_browser_test`。
验收约束：`bash scripts/ci.sh` 全绿（其中 `src/ssr/` 必须同时通过 `native`、`js`、`wasm-gc` 三后端检查与单测，Chromium 套件通过引用同一性与漂移自愈测试）。
价值判断：A 类确定性契约；匹配场景下节点意外重建数容忍 `0`、销毁残留容忍 `0`；付费上限 `0 美元`。

### Q-03 正文

目标：
1. 在独立子包 `src/style/`（**零 DOM 依赖，不含 `extern "js"`，支持 `native`/`js`/`wasm-gc` 三后端同构运行，与组件层级路径完全解耦**）实现轻量内容寻址样式引擎（`css(...)`）：
   - 支持结构化样式规则声明（含数值单位自动补全与无单位属性白名单、`&` 嵌套伪类与子选择器展开如 `&:hover` / `& > span`、`@media` 媒体查询、`@keyframes` 关键帧动画）。
   - 实现 53 位跨端确定性内容哈希生成唯一类名（`axs-...`）与 `StyleSheetOrder` 稳定排序（确保 Native/Node SSR 与浏览器 CSR 对同一份样式声明产出逐字一致的类名与 CSS 规则文本），支持将使用到的样式规则同步汇入 SSR `styles` 输出。
2. 在独立子包 `src/style_dom/` 与浏览器测试包 `src/style_browser_test/` 实现浏览器端动态 `<style>` 标签引用计数注入管理、响应式类名/动态样式绑定辅助（挂载在当前 `@delta.OwnerScope` 上自动增减引用计数并清理无引用规则），以及 Hydrate 阶段对服务端 `<style data-facet-ssr>` 的无闪烁认领移交。
边界（并行 worktree 强隔离）：**只允许新建与修改 `src/style/`、`src/style_dom/`、`src/style_browser_test/` 及 `docs/facet-content-style/`**；严禁修改 `src/dom/`、`src/core/`、`src/ssr/`、`src/hydration/`、`src/moon.pkg` 或其它子包，确保与并行运行的 Q-04、Q-05 合并零冲突；明确不做任何 Component AOP 或组件路径选择器。
验收约束：`bash scripts/ci.sh` 全绿（`src/style/` 通过 `native`/`js`/`wasm-gc` 三后端测试；真实 Chromium 通过 `getComputedStyle` 校验伪类/嵌套选择器/媒体查询/关键帧动画生效、相同样式内容寻址去重、SSR 样式认领零重复注入，以及所有使用该样式的组件卸载后动态 `<style>` 规则与存活计数清零）；完成 PR 合入 `main` 并在干净克隆核验通过。
价值判断：A 类确定性契约；SSR/CSR 类名不一致容忍 `0`、样式残留容忍 `0`；付费上限 `0 美元`。

### Q-04 正文

目标：
1. 在独立子包 `src/dom_state/` 对照 `axii/src/reactiveDOMState.ts` 与 `reactiveState.spec.tsx` 实现绑定 `@delta.OwnerScope` 自动生命周期的响应式 DOM 几何与交互状态工具集：
   - 实现通用基座（支持将 `ref` 回调绑定到元素，且当 `ref` 从一个非空元素直接切换到另一个非空元素而不经过 `None` 时，必须先解绑旧元素的监听器/Observer 再绑定新元素，杜绝监听器泄漏与脏写）。
   - 实现 `RxDOMRect`、`RxDOMSize`（基于 `ResizeObserver`）、`RxDOMScroll`、`RxDOMFocus`、`RxDOMHover`、`RxDOMIntersection`（支持 `requestAnimationFrame`、指定事件触发、`@delta.Atom` 信号触发与手动刷新策略）。
2. 在独立子包 `src/form/` 对照 `axii/src/Form.tsx` 与 `form.spec.tsx` 实现基于 `Context` + `@delta.RxMap` / `@delta.RxList` 的声明式 `Form` 模块：
   - 支持表单字段实例 `register` / `unregister`、多值字段（`multiple=true`）初始值自动收敛为 `@delta.RxList`、聚合 `on_change`、`submit`、`reset`（恢复初始快照）、`clear`（清空全部注册字段）。
3. 在 `src/form_dom_state_browser_test/`（真实 Headless Chromium）验证真实布局尺寸变化触发 `RxDOMSize`/`RxDOMRect` 更新、滚动位置同步、元素直接切换 `ref` 零旧监听残留、表单单值/多值联动重置清空，以及卸载后全部 Observer/监听器与 `@delta` 诊断计数归零。
边界（并行 worktree 强隔离）：**只允许新建与修改 `src/dom_state/`、`src/form/`、`src/form_dom_state_browser_test/` 及 `docs/facet-form-and-dom-state/`**；严禁修改 `src/dom/`、`src/core/`、`src/ssr/`、`src/hydration/`、`src/moon.pkg` 或其它子包，确保与并行运行的 Q-03、Q-05 合并零冲突。
验收约束：`bash scripts/ci.sh` 全绿；真实 Chromium 套件覆盖上述全部场景与零泄漏断言；完成 PR 合入 `main` 并在干净克隆核验通过。
价值判断：A 类确定性契约；监听器/Observer 泄漏容忍 `0`；付费上限 `0 美元`。

### Q-05 正文

目标：
1. 在独立子包 `src/fuzz/` 与浏览器测试包 `src/fuzz_browser_test/` 对照 `axii/__tests__/rxListFuzz.spec.tsx`、`listInvariant.spec.tsx`、`errorHandling.spec.tsx` 与 `fatalBugs*.spec.tsx` 典型缺陷模式，构建面向 `facet` 的确定性种子可重放差分 Fuzz 与边界硬化验证套件：
   - 覆盖多层复合结构：`RxListHost` 嵌套 `RxListHost`、`RxListHost` 行内含 `FunctionHost`（动态在空、纯文本、单元素、Fragment、嵌套列表之间切换）、`AtomHost`、`ReusableHost` 跨列表行搬移、`Portal` 动态挂载卸载。
   - **CSR × SSR/Hydrate 双轨差分校验**：对随机生成的初始状态树同时执行 ① 直接 `create_root` 渲染与 ② `render_to_string` + `hydrate_root` 激活，随后施加相同的 50~100 步随机序列变更（`push`/`pop`/`shift`/`unshift`/`splice`/`set`/`reorder`/`swap`/`reposition`/`sort_self`/`clear`/`replace_data` 及行内 `Atom` 翻转），每一步断言两条轨道的真实 DOM 序列化结构与参考模型 100% 一致；任意一步失败时输出精确 `seed / step / op` 复现信息；每轮结束后销毁根容器并断言 `facet` 与 `@delta` 存活诊断全归零。
   - 验证开发诊断开关关闭时零额外校验状态驻留，开启时能精准捕获人为构造的非法 DOM 篡改或回调异常并保持后续会话可恢复。
边界（并行 worktree 强隔离）：**默认只新建与修改 `src/fuzz/`、`src/fuzz_browser_test/` 及 `docs/facet-diagnostics-and-fuzz/`**，严禁触碰 Q-03（`src/style/`、`src/style_dom/`）与 Q-04（`src/dom_state/`、`src/form/`）目录；若 Fuzz 真实打出了 `src/core/`、`src/ssr/` 或 `src/hydration/` 的深水区边界 Bug，允许在附带先红后绿最小回归测试的前提下做最小根因修复（因 Q-03、Q-04 均不改这几个基础包，不会引发合并冲突）。
验收约束：`bash scripts/ci.sh` 全绿，真实 Chromium 下至少 30 个不同确定性种子的复合差分 Fuzz 全量通过且每轮卸载零残留；完成 PR 合入 `main` 并在干净克隆核验通过。
价值判断：A 类确定性契约；双轨 DOM 结构不一致容忍 `0`、存活残留容忍 `0`；付费上限 `0 美元`。

### Q-06 正文

目标：
1. 在根包 `src/`（`fluxionlab/facet`）构建统一、简洁的对外门面（Facade）：聚合重导出 `core`、`ssr`、`hydration`、`style`、`style_dom`、`dom_state`、`form` 的核心公开类型、全局静态视图构建器与渲染入口，使业务方仅需导入 `fluxionlab/facet`（`@facet`）与 `fluxionlab/delta`（`@delta`）即可编写完整同构 Web 应用；同步完善 `README.mbt.md` 快速上手、响应式列表、显式插槽/`Modifier` 组件定制、内容寻址 `css(...)` 样式与 SSR/Hydrate 可执行示例。
2. 在 `src/integration_browser_test/` 建立全模块联动集成与 `js-framework-benchmark` 标准场景基准验证套件（真实 Headless Chromium）：
   - 全链路同构联调：在单个应用中同时使用纯函数组件（具名插槽 + `Modifier` 扩展）、内容寻址 `css(...)` 伪类与媒体查询样式、`Portal`、`Context`、`Form`、`RxDOMSize` 与 `@delta.create_single_selection`，跑通 `render_to_string`（导出 `html` + `styles` + `portals`）→ 注入真实 DOM → `hydrate_root` 原位零重建激活 → 交互更新 → 完整卸载零残留。
   - 性能与内存压力门禁：跑通 1,000 行创建（验证单元素行 100% 落入无注释 `CompactElementHost`）、每 10 行局部文本更新、首尾行交换（`swap`）、追加 1,000 行、单行高亮切换（验证 $O(1)$ 仅 2 行重算）、整表 `clear()` 与 `root.destroy()`，输出各阶段耗时摘要并刚性断言清空与销毁后 `facet` 及 `@delta` 所有存活计数器严格归零。
边界：允许整理根包 `src/`、`README.mbt.md`、新增 `src/integration_browser_test/` 及对各子包公开可见性做必要重导出微调；不新增首期非目标特性。
验收约束：`bash scripts/ci.sh` 与 `moon test --target js --release ./src` 全部零警告通过，顶层 `src/pkg.generated.mbti` 干净清晰、无内部私有辅助类型泄漏。
价值判断：A 类确定性契约；存活残留与编译警告容忍均为 `0`；付费上限 `0 美元`。
