# 文档标准

表达方式参考 `~/projects/upstream/deepseek-harness`。目标不是照抄它的标题或版式，而是让读者读起来像同一个作者写的：同样的信息密度、同样的职责边界、同样的具体程度。

## 文档分层

| 文档 | 负责 | 不负责 |
| --- | --- | --- |
| `README.md` | 产品入口：一句话定义、为什么需要它、最短可用路径、当前状态、文档索引 | 请求状态机、配置表、排障细节 |
| `docs/SPEC.md` | 用户指南：用户看到什么、能做什么、结果是什么、配置怎么影响行为 | 内部模块、协议字段表、设计理由 |
| `docs/INSTALL.md` | 操作指南：前置条件、安装、启动、替换旧 agent、验证、升级、卸载、打包、排障 | 设计理由、完整协议 |
| `docs/DESIGN.md` | 架构：术语、流程、注册、状态机、helper/frontend 边界、失败映射、决策、路线图 | 用户操作步骤、字段级协议 |
| `docs/PROTOCOL.md` | 当前状态参考：socket、framing、握手、消息、字段、状态、安全 | 用户行为说明、设计理由 |
| `docs/CHANGELOG.md` | 版本历史 | 当前行为说明 |

README 结尾链接所有面向读者的文档；至少包含 SPEC、INSTALL、DESIGN，存在协议或变更记录时也列出 PROTOCOL、CHANGELOG。文件名大写；除 README 外都放在 `docs/`。

## 写作顺序

1. 先定读者和入口：第一次使用、正在操作、查字段，还是改内部实现。入口不同，文档不同。
2. 先查源码或实测，再写事实：默认值、错误信息、调用顺序、失败路径都必须能回到代码或运行结果。
3. 一个事实一个家：机制放在 DESIGN，字段放在 PROTOCOL，操作放在 INSTALL，用户结果放在 SPEC；其他文档链接过去，不重复。操作文档可以重复读者当下必须知道的最小值，完整表只放在一个地方并链接过去。
4. 先写事实，再调节奏。不要用“为什么这样设计”“这套机制保证什么”这类元叙述代替机制本身。

## dsh 风格的可操作定义

- 每段一个物理行，换行交给编辑器软换行；代码块、表格和列表结构保持多行。
- 用声明式句子，主语是具体对象：`AgentHandle`、`UiProcess`、`polkitd`、frontend，而不是“系统”“我们”“你可以”。
- 用 `owns` / `belongs to` / `outside this document's scope` 交代职责和阅读边界。
- 标题是名词短语或任务动作：`Request state machine`、`Check that it works`、`Limits worth knowing`；不要 `Why this split`、`What it guarantees`。
- 先定义术语，再使用术语。例如：`A **request** is one BeginAuthentication call and the frontend process, cookie and helper attempts it owns.`
- 关键限制用加粗句，例如 `**The daemon must not run as root.**`；不要满篇加粗。
- 表格只放对照数据：字段、默认值、状态映射、路径。表格里出现多段解释时，把解释移到表下。
- 长句用分号、破折号承载条件；不要把所有内容拆成短句和 bullet。bullet 只用于独立条目，不用于替代机制说明。
- 每个 section 结尾给 owning link 或 implementation link，让读者知道下一层在哪里。
- 语言行只在存在真实中文对照时添加；没有翻译就不写 `English | [中文]`。
- 只复用与读者任务对应的 dsh 章节形状，不复制没有对应内容的章节。

## 内容密度

dsh 的“像”主要来自内容，不来自标题。只改标题和排版、保留概括性句子，观感仍然不像。

反例：

> 守护进程拥有请求状态机。请求一次只运行一个，后来的请求等待。

正例：

> `AgentHandle` 拥有一张 cookie 到取消 watch 的 map、一个 waiting 计数和一个 request-id 计数。请求在获取 permit 前递增 `waiting`，获取后递减，因此 `auth_request.pending` 是排在运行中请求之后的请求数。

每段写完后逐项核对：

- 这段说的是机制，还是结论？
- 是否写了顺序、条件、边界和失败后果？
- 是否使用了源码中的真实名称：函数、错误串、配置键、D-Bus 方法、事件名？
- 是否区分了请求的不同阶段：排队、等待 identity、helper 运行、frontend 关闭？
- 是否删掉了“This guide covers...”后面没有信息量的句子？
- 是否把不属于本文档的事实链接出去，而不是重写一遍？

简洁指删掉没有信息量的句子，不是删掉条件和边界。一个段落可以很长，只要每个从句都在增加事实。

## 各文档的写法

- README：产品入口，短。定义产品、说明为什么需要常驻进程、给最短可用路径、写当前版本状态、链接其余文档。机制细节留给 DESIGN。
- SPEC：用户指南。写清请求携带什么、用户回答什么、结果是什么、取消发生在哪一步、配置如何覆盖默认值。可以具体，但不要把内部状态机搬进来。
- INSTALL：操作指南。写清前置条件、构建命令、配置文件位置、systemd unit 行为、session 解析顺序、helper 路径回退、替换旧 agent、验证步骤、升级和卸载。每一步都要能照着做。
- DESIGN：架构文档。先定义 request/attempt/prompt 等术语，再写认证流程、D-Bus 注册、请求状态机、helper 边界、frontend 生命周期、失败映射、决策、边界和路线图。可以写模块名、函数名和顺序；代码只用于辅助说明。
- PROTOCOL：当前状态参考。写清 socket 路径和权限、framing、握手、消息方向、字段、请求状态和结果映射。字段用表格，解释留在表下；实现位置用链接。
- CHANGELOG：版本历史，不改写为当前行为说明。

## 验证

- `git diff --check`：空白和补丁格式。
- `glow -s notty -w 100 <file>`：渲染是否可读，表格是否溢出。
- 本地链接、标题锚点、代码围栏、标题层级：用脚本检查，不靠肉眼。
- 配置或 JSON 示例改动后，实际解析一次：TOML 用 `tomllib`，JSON 用 `jq` 或 `python -m json.tool`。
- 事实核对：用 `grep` 找错误串、默认值、方法名和配置键；找不到就不能写。
- 段落检查：确认每个段落是一个物理行，列表项没有被硬换行拆开。
- 只改文档时，明确说明没有运行代码测试；不要用文档检查冒充行为验证。

## 反模式

- 只改标题、加几个表格和 bullet，就宣称对齐 dsh。
- 用 `Why this split`、`What it guarantees`、`This guide covers` 这类元叙述代替机制。
- 用 bullet 列表承载需要条件、顺序和失败路径的说明。
- 把“排队中取消”“等待 identity 时取消”“helper 运行中取消”“frontend 启动失败”写成同一条路径。
- 编造错误信息、默认值、调用顺序或平台行为。
- 在 README 里塞架构细节，在 DESIGN 里重复用户操作步骤。
- 满篇加粗、满篇“simply / just / basically”，或者用营销语气描述行为。
- 为了“完整”复制 dsh 的章节、语言行或生成物，而不检查本项目是否有对应内容。

## 一句话

像 dsh，不是像它的标题，而是像它一样对每个机制给出可核对的细节，并把不属于本文档的事实链接出去。
