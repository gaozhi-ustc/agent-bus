# agent-bus：基于飞书的 agent-first 项目管理方案 · 实施计划

> **Note to future executor:** 本计划对应的 spec 是 `docs/superpowers/specs/2026-04-16-agent-bus-feishu-design.md`。原始需求明确"不需要实际运行的代码"，所以本计划的产出物是**设计级骨架**（模板、契约、配置、文档），不是可运行的业务代码。如果未来要真正落地，每个任务可作为独立的代码实施出发点。

**Goal:** 把 agent-bus 设计方案落成一组可直接使用的仓库骨架（目录结构 + 协议文档 + 配置模板 + agent 元文件 + 契约规范），使得任一工程师拿到这套骨架即可开始编码，无需再翻 spec 推断字段。

**Architecture:** 先搭共享协议层（_shared），再分阶段产出 agent-bus 编排层契约、PM agent 元文件（重点）、其他工种 agent 元文件、端到端演练脚本。所有产出物 Markdown + YAML，不含业务代码。

**Tech Stack:**
- 文档/契约：Markdown（含 frontmatter）、YAML
- 平台：飞书 Open API（IM、妙记）
- 存储：Git 仓库 + SQLite（agent-bus 元数据，仅定义 schema，不建库）
- Agent runtime：Claude Code session（本计划只定义元文件，不启动 session）

---

## 交付物一览（最终看到的仓库）

计划跑完后，仓库应长这样：

```
agent-bus-workspace/
├── README.md                                # 项目总入口 + 导航
├── docs/
│   ├── superpowers/
│   │   ├── specs/2026-04-16-agent-bus-feishu-design.md     （已存在）
│   │   └── plans/2026-04-16-agent-bus-feishu-plan.md        （本文件）
│   ├── contracts/
│   │   ├── frontmatter.md                   # 任务 md frontmatter 契约
│   │   ├── command-block.md                 # 指令块/回问块协议
│   │   ├── state-machine.md                 # 状态机与流转规则
│   │   ├── commit-message.md                # agent commit 消息格式
│   │   ├── approval-gates.md                # 审批门禁规则
│   │   └── feishu-card.md                   # 出站消息卡片结构
│   └── runbooks/
│       ├── e2e-demo.md                      # 端到端演练脚本
│       └── troubleshooting.md               # 常见故障处理
├── projects/                                # 样例项目（占位，方便直观理解）
│   └── demo-ecommerce/
│       ├── README.md
│       ├── board.md
│       ├── tasks/T-001.md                   # 示例任务卡
│       ├── tasks/T-001/PRD.md               # 示例 PRD
│       └── meetings/.gitkeep
├── people/
│   ├── alice.md                             # 示例：PM
│   ├── bob.md                               # 示例：dev
│   ├── carol.md                             # 示例：QA
│   └── dan.md                               # 示例：DevOps
├── agents/
│   ├── _shared/
│   │   ├── CLAUDE.md                        # 通用指令
│   │   └── memory/
│   │       ├── MEMORY.md
│   │       ├── protocol_frontmatter.md
│   │       ├── protocol_command_block.md
│   │       ├── protocol_state_machine.md
│   │       ├── protocol_commit_message.md
│   │       ├── protocol_approval_gates.md
│   │       └── protocol_feishu_card.md
│   ├── pm-agent-alice/
│   │   ├── CLAUDE.md
│   │   └── memory/
│   │       ├── MEMORY.md
│   │       ├── user_alice.md
│   │       ├── reference_prd_template.md
│   │       ├── reference_minutes_api.md
│   │       └── open_clarifications.md
│   ├── dev-agent-bob/  (同结构)
│   ├── qa-agent-carol/
│   ├── devops-agent-dan/
│   ├── docs-agent/
│   └── reporter-agent/
├── im/                                      # 占位
│   └── alice/.gitkeep
├── reports/                                 # 占位
│   ├── daily/.gitkeep
│   └── weekly/.gitkeep
├── logs/                                    # 占位
│   └── .gitkeep
└── .agent-bus/
    ├── subscriptions.yaml.example           # 订阅路由表模板
    ├── policies.yaml.example                # 审批策略模板
    └── schema.sql                           # SQLite 建表脚本
```

---

## Phase 0 · 仓库骨架与导航

### Task 0.1：初始化仓库骨架

**Files:**
- Create: `README.md`
- Create: 所有 `.gitkeep`（见上图）

**Steps:**
- [ ] 建立上图的顶层目录结构（所有空目录用 `.gitkeep` 占位）
- [ ] 写 `README.md`：项目简介（2 段）+ 导航（到 spec、plan、contracts、runbooks 的链接）+ "如何阅读本仓库"章节（先读 spec 第 0/1 节，再来看 contracts，再看 agents/_shared）
- [ ] `git init && git add -A && git commit -m "chore: initial scaffolding"`

---

## Phase 1 · 协议契约层（_shared 的心脏）

说明：这层是所有 agent 共同依赖的"语言"。先定义清楚契约，agent 元文件才能引用。

### Task 1.1：`docs/contracts/frontmatter.md` —— 任务 md frontmatter 契约

**Files:**
- Create: `docs/contracts/frontmatter.md`

**Deliverable 内容要点（必须全部覆盖）：**
- 必填字段表（id/title/type/state/owner_human/priority/created），每个字段：类型、取值空间、示例、校验规则
- 可选字段表（due/parent_meeting/artifacts/approvals）
- artifacts 子 schema（prd/dev/qa/deploy 四个键的类型约定）
- approvals 子 schema（requirement/prod_deploy 的值格式 `approved-by-<user>@<ISO8601>` / `pending` / `rejected-by-<user>@<ts>`）
- 非法/边界案例清单（例：state 跳过中间态、artifacts 指向不存在的文件、approvals 值格式不合法）
- 完整样例 md（可直接复制当作新任务模板）

**Steps:**
- [ ] 写 `docs/contracts/frontmatter.md` 覆盖上述所有要点
- [ ] 在文档末尾附上"改这个契约时要同步改哪些文件"清单（agents/_shared/memory/protocol_frontmatter.md 等）
- [ ] commit：`docs: add frontmatter contract`

### Task 1.2：`docs/contracts/command-block.md` —— 指令块与回问块协议

**Files:**
- Create: `docs/contracts/command-block.md`

**内容要点：**
- 指令块语法：`## 🤖 【交办给 <agent-type>】`
  - `<agent-type>` 的合法值（pm-agent / dev-agent / qa-agent / devops-agent / docs-agent / reporter-agent）
  - 块内允许的元素（checkbox 列表、纯文本描述、文件引用、备注）
- 回问块语法：`## ⚠️ 【回问 <agent-type>】`
  - 块内必须含"问题"段 + "上下文/已知"段
- 执行记录块：`## ✅ 执行记录 · <agent-id> · <ISO8601>`
  - 必须在指令块下方追加，不修改原块
- 扫描规则：agent 读 md 时只识别这三类块，其他段落忽略
- 反例：人类自由讨论段落不会被误触发的边界（给 3 个反例）

**Steps:**
- [ ] 撰写协议文档 + 3 个正例 + 3 个反例
- [ ] commit：`docs: add command block protocol`

### Task 1.3：`docs/contracts/state-machine.md` —— 状态机

**Files:**
- Create: `docs/contracts/state-machine.md`

**内容要点：**
- 合法状态集合（9 个：draft / requirement-review / ready-for-dev / dev-in-progress / ready-for-qa / qa-in-progress / ready-for-deploy / deployed / 终态三个 rejected / blocked / cancelled）
- 合法流转图（graphviz DOT 源码，嵌入 md 里）
- 每条流转的触发主体（谁能触发：agent 的 suggest_next_state、bus 审批合流、人类 bot 指令）
- 回退允许性表（哪些状态可以回退、回退时必须做什么——比如加 reason 字段）
- `suggest_next_state` 的语义：agent 不直接写 state，而是在产出 md 顶部 frontmatter 写这个字段；bus 按 policies 审校后写 state

**Steps:**
- [ ] 撰写状态机文档（含 DOT 图）
- [ ] 列 15 条"典型流转场景"及每条对应的日志条目样例
- [ ] commit：`docs: add state machine contract`

### Task 1.4：`docs/contracts/commit-message.md` —— agent commit 消息格式

**Files:**
- Create: `docs/contracts/commit-message.md`

**内容要点：**
- 强制前缀：`[event=<evt_ULID>] [task=<T-NNN>] [agent=<agent-id>]`
- 消息体结构：一句话 summary（imperative 式，≤60 字符）+ 可选空行 + 详细（可选）
- 特殊场景：
  - 系统同步（如妙记）：`author=system`、`[event=<id>] sync minutes`
  - 人类通过 bot 指令改动：`author=<human>`（可通过 bot 代签）
- 反例（commit message 错误的 5 个典型案例）

**Steps:**
- [ ] 撰写文档
- [ ] commit：`docs: add commit message convention`

### Task 1.5：`docs/contracts/approval-gates.md` —— 审批门禁

**Files:**
- Create: `docs/contracts/approval-gates.md`

**内容要点：**
- 门禁定义 schema（`policies.yaml` 里 `gates.<name>` 结构）
  - `required_before_state`: 在进入哪个状态前必须通过
  - `approver`: owner_human / project_owner / specific_user
  - `timeout`: 等待人审的超时时长（超时行为：继续等 / 升级通知 / 自动拒绝——原型默认继续等 + 日报置顶）
- 合流规则：md frontmatter 的 `approvals.<gate>` 字段 + SQLite `approvals` 表 两者必须一致；不一致时 bus 以谁为准（md 为准，表只是索引）
- 人类通过 bot 审批的指令解析（"我批准 T-001 上线"/"驳回 T-001，理由 XX"）

**Steps:**
- [ ] 撰写文档
- [ ] commit：`docs: add approval gates contract`

### Task 1.6：`docs/contracts/feishu-card.md` —— 出站消息卡片

**Files:**
- Create: `docs/contracts/feishu-card.md`

**内容要点：**
- 飞书消息卡片的 JSON 结构模板（标题 / 摘要 / 行动按钮）
- 卡片分类：
  - 审阅卡片（PM 把草稿给员工看）
  - 审批卡片（要人批准某个 gate）
  - 告警卡片（死信、测试挂、冲突）
  - 日/周报卡片
  - 澄清卡片（下游问 PM 的问题）
- 每类给出完整 JSON 示例 + 字段映射（如何从 task md + executions 记录组装出卡片）
- 行动按钮与 bot 指令的映射（按钮 callback 格式）

**Steps:**
- [ ] 撰写文档含所有分类的 JSON 样例
- [ ] commit：`docs: add feishu card contract`

### Task 1.7：把 1.1-1.6 的契约镜像到 `agents/_shared/memory/protocol_*.md`

**Files:**
- Create: `agents/_shared/memory/MEMORY.md`
- Create: `agents/_shared/memory/protocol_frontmatter.md`
- Create: `agents/_shared/memory/protocol_command_block.md`
- Create: `agents/_shared/memory/protocol_state_machine.md`
- Create: `agents/_shared/memory/protocol_commit_message.md`
- Create: `agents/_shared/memory/protocol_approval_gates.md`
- Create: `agents/_shared/memory/protocol_feishu_card.md`

**说明：** 每个 `protocol_*.md` 有 reference 类型的 frontmatter（name/description/type），正文是"指向权威位置 + 执行者视角的快速要点"——不重复全文，而是告诉 agent"细节在 docs/contracts/<X>.md，以下是你执行时最常用的 3-5 条"。

MEMORY.md 是索引：每行一条 `- [协议名](protocol_<x>.md) — 一行简介`。

**Steps:**
- [ ] 逐个创建 protocol_*.md（6 个），每个 ~50 行，结构：frontmatter + "权威位置"段 + "快速参考"段（5 条最常用的条款）
- [ ] 写 MEMORY.md 索引
- [ ] commit：`feat(agents): add shared protocol memory for agents`

### Task 1.8：`agents/_shared/CLAUDE.md` —— 全体 agent 通用指令

**Files:**
- Create: `agents/_shared/CLAUDE.md`

**说明：** 内容已在 spec 第 7.2 节给出（铁律 6 条 + 产出写回约定 + 禁止 + 引用协议指引）。Task 任务是把这份内容作为权威位置写入，并增加：
- "启动时的初始化清单"（读 MEMORY.md → 按需读 protocol_*.md → 读 agents/<self>/CLAUDE.md → 读事件负载）
- "退出前的自检清单"（git diff 自查、commit 消息格式、是否还有未解决的回问块）

**Steps:**
- [ ] 完整写 `_shared/CLAUDE.md`
- [ ] commit：`feat(agents): add shared CLAUDE.md for all agents`

---

## Phase 2 · 基础设施契约（agent-bus 编排层）

说明：这一 phase 不建 SQLite 库、不写 Python/Go 代码；只产出契约文档和配置模板。未来实施者拿到这些能直接 `CREATE TABLE` 和加载 YAML。

### Task 2.1：`.agent-bus/schema.sql` —— SQLite 建表脚本

**Files:**
- Create: `.agent-bus/schema.sql`

**内容：** spec 第 3.4 节的三张表（executions / approvals / audit_log）的完整可执行 SQL。

**附加：** 每张表后面用 SQL 注释形式说明：
- 每个字段的语义和取值空间
- 索引建议（event_id、task_id、agent 上建索引）
- 查询样例（最近 24h 死信、某任务的所有执行历史、等审批任务列表）

**Steps:**
- [ ] 写完整 SQL 脚本
- [ ] commit：`feat(bus): add SQLite schema for agent-bus metadata`

### Task 2.2：`.agent-bus/subscriptions.yaml.example` —— 订阅路由表模板

**Files:**
- Create: `.agent-bus/subscriptions.yaml.example`

**内容：** spec 第 3.3 节的完整 YAML（6 个 agent 的订阅规则），加上：
- 顶部注释块：schema 说明、JMESPath 匹配规则、热加载行为
- 每个 when 项加内联注释解释"为什么这样配"
- 结尾附"添加新订阅时的检查清单"（是否已在 agent CLAUDE.md 里授权 scope、是否定义了 SuggestedNextState 与状态机兼容）

**Steps:**
- [ ] 写 YAML 模板（基于 demo 场景：alice/bob/carol/dan + docs + reporter）
- [ ] commit：`feat(bus): add subscriptions.yaml.example`

### Task 2.3：`.agent-bus/policies.yaml.example` —— 审批策略模板

**Files:**
- Create: `.agent-bus/policies.yaml.example`

**内容：** spec 第 3.5 节的 policies 结构，含：
- `gates.requirement`：before ready-for-dev，approver owner_human
- `gates.prod_deploy`：before deployed，approver project_owner
- 扩展示例（注释形式）：可选的代码评审门、文档评审门（默认关闭）
- `policies_per_agent`：每工种默认 `approval: auto` 还是 `auto_with_opt_in`

**Steps:**
- [ ] 写 YAML 模板含注释
- [ ] commit：`feat(bus): add policies.yaml.example`

### Task 2.4：`docs/runbooks/event-types.md` —— 五类事件的规范

**Files:**
- Create: `docs/runbooks/event-types.md`

**内容要点：**
- 五类事件的字段 schema（JSON Schema 风格）
- 每类事件的来源、触发时机、负载示例（真实的 payload JSON）
- bus 如何合成 `task.state_changed`（从 `file.changed` 的 diff 中解析 frontmatter 变化的伪代码级描述）
- bus 如何合成 `task.clarification_needed`（从 `file.changed` 中识别新增的 `## ⚠️ 【回问 X】` 块）
- bus 如何合成 `task.rework_requested`（人类 bot 说"打回"、state 从某个状态回退）

**Steps:**
- [ ] 完整写五类事件的文档
- [ ] commit：`docs: add event types reference`

---

## Phase 3 · PM agent 元文件（重点）

说明：设计重点是 PM agent 能力深度。本 phase 产出 PM agent 所有元文件，让执行者拿到就能启动一个"需求收集 agent"。

### Task 3.1：`agents/pm-agent-alice/CLAUDE.md` —— PM 角色主文件

**Files:**
- Create: `agents/pm-agent-alice/CLAUDE.md`

**内容：** spec 第 7.3.1 节的完整内容 + 下列增强：
- "流 A 的输入分类树"（具体判断规则：如何区分需求/决策/行动项/闲聊/状态问答——用判断清单形式）
- "语义检索阈值建议"（新需求 vs 命中已有任务的判定：标题余弦相似度 > 0.8 且关键实体一致 → 视为命中）
- "渐进问答的问题模板库"（按缺口类型：受众/范围/DDL/优先级/成功指标，各给 2-3 条模板问句）
- "冲突检测的差异层级"：字段级（单字段改）/ 章节级（整章改）/ 方向级（根本取向变）——三级的处理策略
- "退出前 checklist"（open_clarifications.md 是否更新、PRD sources 字段是否齐全、是否推送了审阅卡片）

**Steps:**
- [ ] 写完整 PM CLAUDE.md（~250 行）
- [ ] commit：`feat(pm-agent): add Alice PM agent CLAUDE.md`

### Task 3.2：`agents/pm-agent-alice/memory/user_alice.md` —— 关于 Alice

**Files:**
- Create: `agents/pm-agent-alice/memory/user_alice.md`

**内容：** spec 第 7.4 节的模板 + 下列增强：
- "Alice 的典型工作场景 3 个"（早会紧急需求、客户来电记录、月度规划）——让 agent 有画面感
- "语境词汇表"（Alice 常说的行业术语和别名，比如"海豹"指 XX 客户、"大导"指订单导出功能）
- "历史陷阱"占位章节（初次为空，运行时累积；附示例结构）

**Steps:**
- [ ] 写 user_alice.md
- [ ] commit：`feat(pm-agent): add user memory for Alice`

### Task 3.3：`agents/pm-agent-alice/memory/reference_prd_template.md`

**Files:**
- Create: `agents/pm-agent-alice/memory/reference_prd_template.md`

**内容：** spec 第 4.3 节的 PRD 模板骨架（reference 类型记忆）+ 下列增强：
- 每段的"写作指南"（背景与目标：一段话、≤80 字；用户故事：至少 1 条、用 `作为-我希望-以便` 格式；验收标准：每条必须可测试）
- "何时 superseded"：什么情况下把旧版本标 superseded 并写新版
- 3 个完整 PRD 示例（新功能、缺陷、技术债——直接可复制当起点）

**Steps:**
- [ ] 写 PRD 模板文档
- [ ] commit：`feat(pm-agent): add PRD template reference`

### Task 3.4：`agents/pm-agent-alice/memory/reference_minutes_api.md`

**Files:**
- Create: `agents/pm-agent-alice/memory/reference_minutes_api.md`

**内容：**
- 飞书妙记 API 端点清单（GET /minutes/v1/minutes/{id}、transcript 等）、鉴权方式（自建 app 的 app_id/app_secret、tenant_access_token）
- 事件订阅 webhook 的负载结构（vc.meeting.meeting_ended_v1）
- 轮询 fallback 策略（30 分钟超时）
- 错误码与处理建议（permission denied、not ready、rate limit）

**说明：** 这是 reference 类型记忆，内容偏"操作手册"而非策略。agent 启动时按需 Read。

**Steps:**
- [ ] 撰写飞书妙记 API 参考
- [ ] commit：`feat(pm-agent): add minutes API reference`

### Task 3.5：`agents/pm-agent-alice/memory/MEMORY.md` + `open_clarifications.md`

**Files:**
- Create: `agents/pm-agent-alice/memory/MEMORY.md`
- Create: `agents/pm-agent-alice/memory/open_clarifications.md`

**MEMORY.md 内容：** 索引指向上面四个记忆文件，每条一行 ≤150 字符。

**open_clarifications.md 内容：** 初始为空模板（project 类型 frontmatter），含"如何添加条目"的说明注释。

**Steps:**
- [ ] 写 MEMORY.md（索引）
- [ ] 写 open_clarifications.md（空模板 + 使用说明）
- [ ] commit：`feat(pm-agent): add memory index and clarifications template`

---

## Phase 4 · 其他工种 agent 元文件

说明：dev / qa / devops / docs / reporter 各自的 CLAUDE.md + memory。篇幅考虑，此 phase 用批量任务。

### Task 4.1：dev-agent-bob 元文件

**Files:**
- Create: `agents/dev-agent-bob/CLAUDE.md`
- Create: `agents/dev-agent-bob/memory/MEMORY.md`
- Create: `agents/dev-agent-bob/memory/user_bob.md`
- Create: `agents/dev-agent-bob/memory/reference_repo_conventions.md`
- Create: `agents/dev-agent-bob/memory/reference_test_commands.md`

**产出要点：**
- CLAUDE.md：spec 第 7.3.2 节内容 + "分支命名规则""PR 描述模板"（from spec 第 5.2）+ "遇到下列情况必须停下回问"清单（PRD 矛盾、接口破坏、依赖升级）
- user_bob.md：spec 第 7.4 节模板
- reference_repo_conventions.md：指向仓库根的 `docs/CONVENTIONS.md`（如不存在则本 phase 也要占位创建，作为未来存编码规范的地方）
- reference_test_commands.md：测试命令与期望输出的清单（Makefile targets 的约定，原型阶段写 `make test` / `make lint` / `make typecheck` 的占位）

**Steps:**
- [ ] 创建 5 个文件（每个 50-150 行）
- [ ] commit：`feat(dev-agent): add Bob dev agent elements`

### Task 4.2：qa-agent-carol 元文件

**Files:**
- Create: `agents/qa-agent-carol/CLAUDE.md`
- Create: `agents/qa-agent-carol/memory/MEMORY.md`
- Create: `agents/qa-agent-carol/memory/user_carol.md`
- Create: `agents/qa-agent-carol/memory/reference_test_strategy.md`

**产出要点：**
- CLAUDE.md：spec 第 7.3.3 节 + "QA.md 的缺陷清单结构"（复现/期望/实际/日志/严重度分级）
- user_carol.md：Carol 的测试哲学（基于测试金字塔、重集成）、关注点（幂等、回滚、边界）
- reference_test_strategy.md：覆盖"如何从 PRD 验收标准生成测试计划"的方法（每条 AC → 至少一个正向 + 一个异常用例）

**Steps:**
- [ ] 创建 4 个文件
- [ ] commit：`feat(qa-agent): add Carol qa agent elements`

### Task 4.3：devops-agent-dan 元文件

**Files:**
- Create: `agents/devops-agent-dan/CLAUDE.md`
- Create: `agents/devops-agent-dan/memory/MEMORY.md`
- Create: `agents/devops-agent-dan/memory/user_dan.md`
- Create: `agents/devops-agent-dan/memory/reference_infra.md`
- Create: `agents/devops-agent-dan/memory/reference_runbook.md`

**产出要点：**
- CLAUDE.md：spec 第 7.3.4 节 + "生产部署前置 checklist"（approvals.prod_deploy 验证的精确条件表达式）+ DEPLOY.md 模板
- reference_infra.md：环境清单（dev/staging/prod）的占位，未来填真实基础设施坐标；附"怎样扩展新环境"
- reference_runbook.md：回滚/应急操作手册索引（本 phase 只建骨架，具体手册后续产品项目补）

**Steps:**
- [ ] 创建 5 个文件
- [ ] commit：`feat(devops-agent): add Dan devops agent elements`

### Task 4.4：docs-agent 元文件

**Files:**
- Create: `agents/docs-agent/CLAUDE.md`
- Create: `agents/docs-agent/memory/MEMORY.md`
- Create: `agents/docs-agent/memory/reference_doc_structure.md`
- Create: `agents/docs-agent/memory/reference_style_guide.md`

**产出要点：**
- CLAUDE.md：spec 第 7.3.5 节 + "如何判断需要更新哪些用户文档"决策树
- reference_doc_structure.md：`docs/` 下的文档分类（用户手册、API 参考、Release Notes、故障排查）+ 各自的风格要求
- reference_style_guide.md：写作风格指南（句式、术语、示例要求）

**说明：** docs-agent 无 1 对 1 人类 binding，所以没有 user_*.md。

**Steps:**
- [ ] 创建 4 个文件
- [ ] commit：`feat(docs-agent): add docs agent elements`

### Task 4.5：reporter-agent 元文件

**Files:**
- Create: `agents/reporter-agent/CLAUDE.md`
- Create: `agents/reporter-agent/memory/MEMORY.md`
- Create: `agents/reporter-agent/memory/reference_report_templates.md`
- Create: `agents/reporter-agent/memory/reference_distribution.md`

**产出要点：**
- CLAUDE.md：spec 第 7.3.6 节 + 日报/周报生成算法（伪代码级：扫 tasks 变更、按项目聚合、按人聚合、识别需要行动的事项置顶）
- reference_report_templates.md：日报模板、周报模板（md 骨架含变量占位符，非 Jinja 等真实模板引擎）
- reference_distribution.md：分发规则（quiet_hours 表、项目群映射、例外处理）

**Steps:**
- [ ] 创建 4 个文件
- [ ] commit：`feat(reporter-agent): add reporter agent elements`

---

## Phase 5 · 样例项目与人员档案（让骨架可被直观理解）

说明：前面全是契约和元文件，缺"真实感"。这一 phase 填一个示例项目和 4 份员工档案，让任何人 clone 仓库就能看懂怎么用。

### Task 5.1：员工档案

**Files:**
- Create: `people/alice.md`
- Create: `people/bob.md`
- Create: `people/carol.md`
- Create: `people/dan.md`

**每份员工档案 schema（frontmatter）：**
```yaml
---
id: alice
name: Alice Wang
role: pm                        # pm / dev / qa / devops / docs
agent: pm-agent-alice
bot: pm_bot_alice
feishu_id: ou_xxxxx
email: alice@example.com
quiet_hours: "20:00-09:00"
backup: bob                     # 代理人
projects: [demo-ecommerce]
---

## 工作风格
（一段话）

## 专长领域
- ...

## 联系偏好
- 紧急：飞书 / 电话
- 常规：飞书 bot
```

**Steps:**
- [ ] 写 4 个员工档案（内容虚构但合理）
- [ ] commit：`feat(people): add demo employee profiles`

### Task 5.2：样例项目 `projects/demo-ecommerce/`

**Files:**
- Create: `projects/demo-ecommerce/README.md`
- Create: `projects/demo-ecommerce/board.md`
- Create: `projects/demo-ecommerce/tasks/T-001.md`
- Create: `projects/demo-ecommerce/tasks/T-001/PRD.md`
- Create: `projects/demo-ecommerce/tasks/T-002.md`
- Create: `projects/demo-ecommerce/meetings/.gitkeep`

**产出：**
- README.md：项目简介、团队成员（链到 people/）、当前里程碑
- board.md：自动生成的看板视图样例（"此文件由 bus 自动生成，手改会被覆盖"的头部声明 + markdown 表格展示所有任务）
- T-001.md + PRD.md：完整可读的"登录接口支持 OAuth"样例（覆盖 dev-in-progress 状态）
- T-002.md：更简单的状态样例（draft）

**Steps:**
- [ ] 写所有样例文件，让它们内部互相引用、sources 字段有真实锚点
- [ ] commit：`feat(demo): add sample project for readability`

---

## Phase 6 · 端到端演练脚本 + 故障手册

### Task 6.1：`docs/runbooks/e2e-demo.md` —— 端到端演练

**Files:**
- Create: `docs/runbooks/e2e-demo.md`

**内容：** spec 第 6.1 节的 T0→T14 流程，展开为**可读的剧本格式**：
- 每一步包含：时间戳、触发、涉及文件（真实路径，指向 demo-ecommerce 的样例）、执行者（人/agent/system）、期望产出、可检查的 signal（文件是否出现、SQL 条件、bot 消息）
- 末尾附"如果某步没按预期发生，去看哪个日志/表"的排查索引

**Steps:**
- [ ] 撰写完整剧本
- [ ] commit：`docs: add e2e demo runbook`

### Task 6.2：`docs/runbooks/troubleshooting.md` —— 故障手册

**Files:**
- Create: `docs/runbooks/troubleshooting.md`

**内容：** spec 第 6.2 节的 7 种失败场景，每种：
- 症状（人类看到什么）
- 如何确认（查什么表、什么日志、跑什么命令）
- 恢复动作（可以自动的 / 需要人介入的）
- 预防建议

**Steps:**
- [ ] 撰写 7 个场景的故障手册
- [ ] commit：`docs: add troubleshooting runbook`

---

## Phase 7 · 成功判定清单 + 项目收尾

### Task 7.1：`docs/acceptance-checklist.md` —— 验收清单

**Files:**
- Create: `docs/acceptance-checklist.md`

**内容：** spec 第 6.5 节的 3 条成功判定，展开为可逐项打勾的清单：
- 闭环跑通：14 个时间点的 checkbox
- PM 能力深度：3 类语义（新增/补充/冲突）各给出验证方法
- 故障可恢复：幂等、无丢事件、无重复产出的具体验证步骤

每条后面留"验证者/日期/结果"三列（未来真正实施时填写）。

**Steps:**
- [ ] 撰写验收清单
- [ ] commit：`docs: add acceptance checklist`

### Task 7.2：更新 `README.md` 的导航

**Files:**
- Modify: `README.md`

**变更：** 项目骨架搭完后，README 的导航章节应当覆盖所有产出：
- Spec 链接
- Plan 链接（本文件）
- 六份 contracts
- 两份 runbooks
- 验收清单
- `agents/_shared/CLAUDE.md`
- 各 agent 目录

**Steps:**
- [ ] 更新 README
- [ ] commit：`docs: complete navigation in README`

### Task 7.3：最终审查

- [ ] 检查所有 `.gitkeep` 是否该删（创建了实际文件的目录要删 gitkeep）
- [ ] 检查所有交叉引用是否有效（md 链接指向存在的路径）
- [ ] 检查 spec 与 plan 之间是否仍有矛盾（以 plan 产出为准修 spec，或反之）
- [ ] 用 `grep -rn "TBD\|TODO\|XXX"` 扫整个仓库，确保没有占位符残留
- [ ] commit：`chore: final cleanup and cross-ref check`

---

## 执行注记

### 不做 TDD 循环的原因

标准 writing-plans 模板要求"写测试 → 跑测试（失败）→ 实现 → 跑测试（通过）→ commit"的微步循环。本计划产出物**全部是 Markdown/YAML/SQL 的静态文档**，没有可执行代码，因此：
- 没有"测试用例跑失败"的概念
- 每个 task 的验收是"文件是否写对"（人工/lint review），不是"自动化测试通过"

### 如果将来要真正落地

每个 contracts/*.md 和 *.yaml.example 都是"契约先行"——实施者可以：
1. 按 `schema.sql` 建 SQLite 库
2. 按 `subscriptions.yaml` 的 schema 实现事件路由器
3. 按 agent 元文件 + `_shared/CLAUDE.md` 组装每个 agent 的 system prompt
4. 按 `frontmatter.md` / `command-block.md` 实现 markdown 解析器
5. 按 `feishu-card.md` 对接飞书 Open API
6. 按 `e2e-demo.md` 做端到端冒烟测试

每一步都有清晰契约可依，不需要回头猜测 spec。

### 本计划的依赖拓扑

```
Phase 0  →  Phase 1  →  Phase 2
                    \→  Phase 3  →→→  Phase 6
                    \→  Phase 4  →→→
                    \→  Phase 5  →→→  Phase 7
```

Phase 1-5 之间 3、4、5 可并行（彼此无依赖，只都依赖 Phase 1 的契约）。Phase 6 依赖 Phase 3/4/5 的实物。

---

## 自审记录（完成后勾选）

- [ ] **Spec 覆盖：** spec 的 7 节 + 附录都有任务承接
  - 第 1 节 架构 → Phase 0 README
  - 第 2 节 Git 真相 → Phase 1 契约 + Phase 5 样例
  - 第 3 节 agent-bus 编排 → Phase 2
  - 第 4 节 PM agent → Phase 3（重点，5 个任务）
  - 第 5 节 其他工种 → Phase 4
  - 第 6 节 端到端+故障 → Phase 6
  - 第 7 节 元文件 → Phase 1.7/1.8 + Phase 3 + Phase 4
- [ ] **占位符扫描：** 无 TBD/TODO/XXX（验收清单除外，那里是空白字段设计）
- [ ] **类型一致性：** CLAUDE.md 里引用的 `protocol_*.md` 名字 = Phase 1.7 创建的名字 = MEMORY.md 索引的名字；`approvals.<gate>` 字段格式在 frontmatter/approval-gates/state-machine 三处一致；状态机 9 个状态名全一致
- [ ] **依赖拓扑：** Phase 间依赖已在"依赖拓扑"小节标出，执行者可参考
