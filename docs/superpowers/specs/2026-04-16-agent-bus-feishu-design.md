# agent-bus：基于飞书的 agent-first 项目管理方案（设计）

- 日期：2026-04-16
- 状态：设计待实施（Design Approved, Ready for Plan）
- 目标定位：单团队原型（5-20 人）
- 本文档产出：纯设计，不含实现代码

---

## 0. 概览与设计决策

### 0.1 原始需求

1. 所有人（agent 或人类员工）通过文档交换信息
2. 每个 agent 通过一个飞书机器人同对应的人类员工交换信息
3. 项目经理 agent 负责收集需求、整理会议记录、形成文档
4. 不同类型的 agent 员工订阅跟自己工作内容相关的文档，按照文档的要求实现自己的业务

### 0.2 关键决策（与用户对齐结果）

| 决策点 | 选择 | 备注 |
|--------|------|------|
| 定位 | 单团队原型 | 不引入 RBAC、多租户、合规审计等生产特性 |
| agent 与人类对应关系 | 1 对 1 专属 | 每个员工一个专属 agent + 一个专属飞书 bot |
| agent 间通信 | 纯文档驱动 | 无 agent-to-agent RPC；总线只承担订阅/路由 |
| 文档格式 | Markdown | 不使用 docx / xlsx / 飞书专有富文本格式 |
| 存储载体 | **Git 仓库** | 飞书只作沟通通道（IM + 妙记 + 消息卡片） |
| 触发机制 | webhook 发现 + 指令块语义触发 | 短时延 + 噪声可控 |
| 项目组织 | 任务目录 + 任务 md + frontmatter | `board.md` 由 bus 聚合生成 |
| PM 输入源 | 聊天 + 飞书妙记 | 不改变现有会议习惯 |
| 审批策略 | 按工种可配置 | `policies.yaml` 声明门禁 |
| 原型展示重点 | PM agent 需求收集深度 | 设计重心在 PM agent 的流程能力 |

### 0.3 原始需求的修订说明

原需求 1 "通过飞书云文档交换信息" 经讨论修订为：
**"所有人通过飞书 IM / 机器人 / 妙记沟通，文档存储在 Git 仓库、以 Markdown 为唯一格式"**。

修订动因：文档格式限定为 Markdown（用户偏好），需要可移植、git-diff 友好、agent 无需解析专有结构。飞书云文档容器无法满足"纯 md 真相"要求，因此改为"Git 为真相 + 飞书为通道"的架构。

---

## 1. 整体架构

### 1.1 三层结构

```
┌─────────────────────────────────────────────┐
│        飞书（沟通通道，不存业务内容）          │
│  • IM 机器人（1对1 + 项目群）                  │
│  • 妙记（会议输入源）                          │
│  • 消息卡片（出站通知、审批、摘要）             │
└──────────────▲──────────────────────────────┘
               │ IM webhook / 妙记 API / 卡片推送
               │
┌──────────────┴──────────────────────────────┐
│      agent-bus（编排层，不含业务语义）         │
│  • Webhook 网关   • 事件路由器                │
│  • 订阅注册表     • 任务执行台账（SQLite）     │
│  • 审批状态机     • 审计日志                  │
└──────────────▲──────────────────────────────┘
               │ 分发事件 / 回报状态
               │
┌──────────────┴──────────────────────────────┐
│      agent worker 集群（N 个，1对1配员工）     │
│  pm-agent (Alice)   dev-agent (Bob)          │
│  qa-agent (Carol)   devops-agent (Dan) ...   │
│  每个 worker = 一个 Claude Code session      │
└──────────────▲──────────────────────────────┘
               │ 读 / commit / push
               │
┌──────────────┴──────────────────────────────┐
│   Git 仓库（唯一业务真相）                     │
│   所有需求/报告/会议纪要/看板都是 .md         │
└─────────────────────────────────────────────┘
```

### 1.2 核心原则

- **Git = 业务真相**：所有需求、产出、进度以 Git 内容为准；agent-bus 只存元数据（订阅关系、执行台账、审计）
- **agent worker 无状态**：可随时重启；会话记忆存在 Git 或 bus 台账里，不在进程内
- **1 员工 = 1 agent = 1 bot**：身份绑定清晰；人类找"自己的助手"聊天，不需要学习调哪个 bot
- **没有 agent 间直接通信**：协作一律通过"写 md → 状态变 → 订阅者被唤醒"

### 1.3 核心数据流

1. **输入流**：人在飞书打字 / 开会 → 妙记 API / 机器人消息 webhook → bus → 路由到对应 worker
2. **协作流**：agent 改 `tasks/T-*.md` 的 frontmatter.state → Git push → post-receive → bus diff → 发 `task.state_changed` → 唤醒订阅者
3. **回报流**：agent 产出 md → commit → 同时通过 bot 推飞书消息卡片 @ 对应员工 → 员工审/驳

---

## 2. Git 为真相 + 飞书为沟通层

### 2.1 仓库目录结构

```
agent-bus-workspace/
├── projects/
│   └── <project-slug>/
│       ├── README.md                # 项目主页（人类入口 + 链接索引）
│       ├── board.md                 # 自动生成的 Kanban 视图（由 bus 聚合 tasks/*.md）
│       ├── tasks/
│       │   ├── T-001.md             # 任务主文件（frontmatter + 摘要 + 指令块）
│       │   └── T-001/               # 该任务的附属产出目录
│       │       ├── PRD.md           # PM agent 产出
│       │       ├── DEV.md           # dev agent 产出
│       │       ├── QA.md            # qa agent 产出
│       │       └── DEPLOY.md        # devops agent 产出
│       └── meetings/
│           └── 2026-04-16-需求评审.md   # 妙记同步落地
│
├── people/                          # 员工档案（每人一份）
│   ├── alice.md                     # role=PM, bot=pm_bot_alice, feishu_id=ou_xxx
│   └── bob.md                       # role=dev, ...
│
├── agents/                          # agent 配置与元文件（第 7 节）
│   ├── _shared/
│   ├── pm-agent-alice/
│   ├── dev-agent-bob/
│   └── ...
│
├── im/                              # 人-agent 对话留痕（每人一个子目录）
│   ├── alice/
│   │   ├── 2026-04-16.md            # 当天对话追加写；含消息 ID 锚点（<a id="msg_xxx"/>）
│   │   └── INDEX.md                 # 按主题索引
│   └── bob/...
│
├── reports/                         # reporter-agent 产出
│   ├── daily/YYYY-MM-DD.md
│   └── weekly/YYYY-WW.md
│
├── logs/                            # 审计日志（可 commit 或放 .gitignore）
│   └── audit-YYYY-MM-DD.md
│
└── .agent-bus/
    ├── subscriptions.yaml           # 订阅路由表
    └── policies.yaml                # 审批策略
```

### 2.2 任务 md 的 frontmatter 契约

`tasks/T-001.md` 示例：

```markdown
---
id: T-001
title: 登录接口支持 OAuth
type: feature                  # feature / bug / tech-debt / doc
state: dev-in-progress         # 状态机值（见 2.3）
owner_human: bob               # 对应 people/bob.md
priority: P1
created: 2026-04-16
due: 2026-04-22
parent_meeting: meetings/2026-04-16-需求评审.md
artifacts:
  prd: tasks/T-001/PRD.md
  dev: tasks/T-001/DEV.md
  qa: null
  deploy: null
approvals:
  requirement: approved-by-alice@2026-04-16T11:02Z
  prod_deploy: pending
---

## 摘要
PM agent 从妙记/聊天提取的一句话概述。

## 🤖 【交办给 dev-agent】
- [ ] 按 PRD 第 2 节实现 /oauth/login
- [ ] 沿用现有 JWT 中间件
- 截止：2026-04-22
```

### 2.3 状态机

```
draft
  ↓
requirement-review
  ↓ (approvals.requirement satisfied)
ready-for-dev
  ↓
dev-in-progress
  ↓
ready-for-qa
  ↓
qa-in-progress
  ↓
ready-for-deploy
  ↓ (approvals.prod_deploy satisfied)
deployed

任意节点 → rejected | blocked | cancelled
```

### 2.4 指令块协议

- agent 只识别标题含 `【交办给 <agent-type>】` 或 `【回问 <agent-type>】` 的 markdown 段为可执行/需处理的块
- 人类自由讨论的段落 agent 永不触发
- agent 回写时在同文件**下方**追加 `## ✅ 执行记录 · <agent> · <ts>` 段，不修改原指令块
- 下游 agent 遇到歧义时追加 `## ⚠️ 【回问 <上游-agent>】` 段

### 2.5 飞书侧三件事

**1. IM 机器人（每员工 1 对 1 + 项目群）**

人→bot 的典型指令（自然语言）：

| 人类说 | bot 行为 |
|--------|---------|
| "列一下我今天的任务" | 扫 `tasks/*.md` 中 `owner_human==me`，返回卡片列表 |
| "T-001 进展怎么样？" | 读 `tasks/T-001.md` + 最新产出，回摘要卡片 |
| "我批准 T-001 上线" | 改 `approvals.prod_deploy: approved-by-<me>@<ts>`、state 推进，commit，触发 devops agent |
| "打回 T-001，理由是 XX" | state 回退，理由 append 到任务 md |
| 自由聊天（PM 员工对 PM agent） | PM agent 识别为需求线索，决定是否新建 task |

**2. 妙记同步管道**

```
会议结束 → 飞书 webhook: vc.meeting.meeting_ended_v1
  → bus 等待妙记就绪（轮询 + 二级事件）
  → GET /minutes/v1/minutes/{id}/transcript（纯文字稿 + AI 摘要）
  → bus 组装 markdown（frontmatter 含参会人/时长/项目归属）
  → git commit 到 projects/<project>/meetings/YYYY-MM-DD-<标题>.md
  → bus 发 minutes.ready 事件
  → 路由到该项目的 PM agent
```

会议→项目的归属判断：会议标题/参会人匹配 `projects/<project>/README.md` 声明的成员，或 PM 在群里 @ bot 指定。

**3. 出站消息卡片**

agent 回报/提醒时推送飞书卡片，结构：
- 标题（任务 ID + 当前状态）
- 摘要（40-80 字）
- 行动按钮（"批准"/"打回"/"查看全文"）
- "查看全文"跳转 Git web（GitHub/GitLab/Gitea）

长 md 不塞卡片（防截断），由链接跳转。

---

## 3. agent-bus 编排层

### 3.1 职责边界

agent-bus **不含任何业务语义**，只做 5 件事：
1. 接收事件 → 2. 路由到订阅者 → 3. 追踪执行 → 4. 执行审批门禁 → 5. 记审计

一切业务判断留给 agent worker 和 markdown 契约。

### 3.2 五类事件源

所有事件归一化为：

```yaml
event_id: evt_01J...          # ULID
ts: 2026-04-16T14:30:00Z
type: im.message | minutes.ready | file.changed | task.state_changed | cron.tick
source: feishu | git | scheduler
project: <project-slug>
payload: {...}
```

| 事件类型 | 来源 | 触发 |
|---------|------|------|
| `im.message` | 飞书 webhook | 人给 bot 发消息，或群里 @ bot |
| `minutes.ready` | 飞书 webhook + 轮询 | 妙记转写完成 |
| `file.changed` | Git post-receive hook | 仓库新 commit，按 diff 列出变更文件 |
| `task.state_changed` | bus 合成 | `file.changed` 中 `tasks/T-*.md` 的 frontmatter.state 改变 |
| `cron.tick` | 定时器 | 给 reporter agent 日/周报信号 |

### 3.3 订阅路由表 `.agent-bus/subscriptions.yaml`

```yaml
subscriptions:
  - agent: pm-agent-alice
    when:
      - type: minutes.ready
        project: "*"
      - type: im.message
        bot: pm_bot_alice
      - type: task.clarification_needed
        target_agent: pm-agent-alice

  - agent: dev-agent-bob
    when:
      - type: task.state_changed
        to: ready-for-dev
        owner_human: bob
      - type: im.message
        bot: dev_bot_bob
      - type: task.rework_requested
        target_agent: dev-agent-bob

  - agent: qa-agent-carol
    when:
      - type: task.state_changed
        to: ready-for-qa
        owner_human: carol

  - agent: devops-agent-dan
    when:
      - type: task.state_changed
        to: ready-for-deploy

  - agent: docs-agent
    when:
      - type: task.state_changed
        to: deployed

  - agent: reporter-agent
    when:
      - type: cron.tick
        schedule: "0 9 * * 1-5"     # 工作日日报
      - type: cron.tick
        schedule: "0 17 * * 5"       # 周五周报
```

匹配：bus 遍历订阅，对每条 when 用 JMESPath 判断命中。命中即投递。

### 3.4 任务执行台账（SQLite）

```sql
CREATE TABLE executions (
  id TEXT PRIMARY KEY,              -- exec_ULID
  event_id TEXT NOT NULL,
  agent TEXT NOT NULL,
  started_at TEXT,
  finished_at TEXT,
  status TEXT,                      -- queued | running | succeeded | failed | dead
  attempt INTEGER DEFAULT 1,
  result_summary TEXT,
  git_commit TEXT,
  error TEXT
);

CREATE TABLE approvals (
  task_id TEXT,
  gate TEXT,                        -- requirement | prod_deploy
  decided_by TEXT,
  decision TEXT,                    -- approved | rejected | pending
  decided_at TEXT,
  reason TEXT,
  PRIMARY KEY (task_id, gate)
);

CREATE TABLE audit_log (
  ts TEXT,
  actor TEXT,                       -- agent/人类/system
  action TEXT,                      -- wrote_file / changed_state / approved / notified
  target TEXT,                      -- 文件路径 / 任务 ID
  detail TEXT
);
```

**幂等**：一个 event_id 最多在一个 agent 上跑成功一次。worker 启动时登记 `queued`，完成写 `succeeded`，commit 消息带 event_id。

### 3.5 审批状态机

审批 = 两个事实的合流：

1. 任务 md frontmatter 的 `approvals.<gate>` = `approved-by-<user>@<ts>`
2. `approvals` 表的对应记录（由 bot 的"我批准"指令写入）

bus 执行路由时，若事件是 `task.state_changed` 且目标状态在 `policies.yaml` 声明需要审批门，先检查审批是否 satisfied；未通过则回退 state 并 @ 负责人。

`.agent-bus/policies.yaml`：

```yaml
gates:
  requirement:
    required_before_state: ready-for-dev
    approver: owner_human           # PM 员工本人
  prod_deploy:
    required_before_state: deployed
    approver: project_owner
```

### 3.6 重试与死信

- Worker 失败（超时/crash/返回 error）→ `failed` → 指数退避，最多 3 次
- 3 次仍失败 → `dead` → bot @ 对应人类员工
- 所有重试记录在 `executions`

### 3.7 可观测

- `bus status` CLI：队列深度、死信数、今日 executions 成功率、等待审批的任务
- `board.md` 扩展栏：每任务带 `[last event: evt_abc] [executions: 4 ok / 1 dead]`
- 审计日志按日落盘到 `logs/audit-YYYY-MM-DD.md` 并 commit
- 事件溯源：commit 消息含 event_id，给定 event_id 可反查本次事件引发的全部下游动作

---

## 4. PM agent 深度设计（原型重点）

### 4.1 三条输入流

```
流 A · 妙记就绪（会议后）
  → 抓转写 → 提取决议/行动项 → 草拟 task/PRD
  → 推"请审阅"卡片给 PM 员工

流 B · PM 员工主动 IM 聊天
  → 识别意图（新需求 / 追加信息 / 状态查询 / 改变）
  → 不完整则多轮澄清，完整则落地

流 C · 下游反馈倒灌
  → dev/qa agent 写 ⚠️【回问 pm-agent】 → bus 合成 clarification_needed
  → PM agent 与员工澄清 → 回补 PRD
```

### 4.2 需求结构化管道

```
输入 (md 妙记 / 聊天消息)
  ↓  [1] 分类：需求 / 决策 / 行动项 / 闲聊 / 状态问答
  ↓  [2] 抽取候选实体：
         {title, description_raw, who_mentioned, deadline, priority_hint, refs_task}
  ↓  [3] 关联现有任务：
         与 tasks/*.md 语义检索（embeddings + 标题匹配）
         命中 → "补充"；未命中 → 候选新任务
  ↓  [4] 冲突检测：
         与已有 PRD 比对，标矛盾点
  ↓  [5] 产出草稿：
         新任务 → tasks/T-NNN.md + tasks/T-NNN/PRD.md
         补充/矛盾 → 对已有 md 生成 diff 补丁
  ↓  [6] 推卡片给 PM 员工确认（需求门人审）
```

### 4.3 PRD 模板 `tasks/T-NNN/PRD.md`

```markdown
---
task_id: T-NNN
version: 0.1
generated_by: pm-agent-alice
generated_at: 2026-04-16T14:35:00Z
sources:
  - meetings/2026-04-16-需求评审.md#L42-L78
  - im/alice/2026-04-16.md#msg_xxx          # 消息锚点嵌在当日 IM 文件里
status: draft                  # draft / reviewed / approved / superseded
---

## 背景与目标
<一段话，为什么做这个>

## 用户故事
- 作为 <角色>，我希望 <动作>，以便 <价值>

## 验收标准
- [ ] <可测试的标准 1>（含"如何验证"）
- [ ] <可测试的标准 2>

## 范围外
- <明确不做的>

## 开放问题（PM agent 自标的不确定点）
- [ ] <需要 PM 员工拍板的点>

## 拆解建议（给下游 agent 的 hint）
- dev: 预计改动 N 个模块，风险点…
- qa: 建议增加 X 测试场景
- devops: 需要新环境变量 Y

## 溯源
- 会议片段：[meetings/2026-04-16-需求评审.md#L42-L78]
- IM 对话：@alice 2026-04-16 10:15
```

**溯源字段硬性要求**：每条 PRD 内容都能追回到原始输入（妙记行号或 IM 消息 ID）。

### 4.4 渐进问答模式（流 B）

```
员工: "客户说要加个导出 excel 的功能"
PM agent:
  [1] 创建候选 T-NNN, state=draft
  [2] 识别关键缺口：{哪个客户？哪个模块？DDL？量级？}
  [3] 只问最高价值的 1-2 个问题：
      "收到。两个关键问题：
       ① 是哪个客户提的（影响优先级）？
       ② 是整个订单列表还是某个页面的导出？"

员工: "是 A 客户，订单列表"
PM agent:
  [4] 记录到 task md，继续追问下一批（同样 1-2 个）：
      "明白。还有：
       ① 交付时间？
       ② 数据量级（千 / 万 / 更大）？"
...
员工: "差不多这样先排"
PM agent:
  [5] 生成 PRD 草稿，推审阅卡片
```

**上下文持久化**：每次 IM 交流，PM agent 追加写到 `im/<employee>/YYYY-MM-DD.md`，下次启动从此重建记忆。

### 4.5 倒灌处理（流 C）

下游 agent 在自己的产出里标注：
```markdown
## ⚠️ 【回问 pm-agent】
PRD 第 2.3 节没说错误码怎么处理——是按现有 401 返回还是新增？
```

bus 监测到此块 → 发 `task.clarification_needed` → PM agent 推卡片给员工 → 得到答案后回填 PRD → dev agent 继续。

### 4.6 冲突检测

员工在群里说："T-042 的导出改成支持 CSV 和 Excel 两种"，而现有 PRD 写"仅支持 Excel"。

PM agent 处理：
1. 生成 diff 补丁 v0.1 → v0.2
2. 推卡片："检测到与现有 PRD 的变更，diff 在 [链接]"
3. 员工确认后 commit v0.2，v0.1 的内容以 ~~删除线~~ 保留历史

### 4.7 PM agent 的会话记忆结构

```
agents/pm-agent-alice/
├── CLAUDE.md                   # 静态配置（见第 7 节）
└── memory/
    ├── MEMORY.md               # 索引
    ├── user_alice.md           # 关于 Alice（user 类）
    ├── feedback_*.md           # 运行时累积
    ├── project_*.md            # 各项目上下文
    ├── reference_*.md          # API 手册、模板等
    ├── open_clarifications.md  # 等员工回答的问题（动态工作区）
    └── drafts/                 # 未提交的草稿

im/alice/                       # 顶层目录，PM-员工对话留痕
├── 2026-04-16.md               # 当天所有 IM 对话（追加写）
├── 2026-04-15.md
└── INDEX.md                    # 按主题索引
```

每次会话启动，PM agent 的上下文 = 系统提示 + `_shared` + 自己的 `CLAUDE.md` + 近 7 天 IM + `open_clarifications.md`。

---

## 5. 其他工种 agent 定义

### 5.1 统一生命周期

```
订阅命中 → 读输入 md → 执行 → 产出 md + commit → 推卡片给员工 → 状态流转（若允许）
```

### 5.2 dev-agent

| 项 | 值 |
|----|----|
| 触发 | `task.state_changed` → `ready-for-dev`，`owner_human==自己` |
| 输入 | `tasks/T-X.md` + `tasks/T-X/PRD.md` |
| 工具 | Git（feature branch）、Claude Code（编辑）、跑测试命令 |
| 产出 | `tasks/T-X/DEV.md`（实现说明、关键决策、diff 摘要、PR 链接）+ 新 branch commits |
| 审批 | 默认 `auto`（可配代码审） |
| 状态流转 | 产出完成 → `suggest_next_state: ready-for-qa` |
| 回问 | `## ⚠️ 【回问 pm-agent】` 写到 DEV.md |
| 硬约束 | 绝不合 main；每 commit 可独立回滚；遵循 `docs/CONVENTIONS.md` |

### 5.3 qa-agent

| 项 | 值 |
|----|----|
| 触发 | `task.state_changed` → `ready-for-qa` |
| 输入 | PRD.md（验收标准）+ DEV.md（实现摘要）+ 代码 branch |
| 执行 | 生成测试计划 → 跑自动化（单测/集成）→ 总结失败 |
| 产出 | `tasks/T-X/QA.md`：计划、结果、缺陷清单、日志摘要 |
| 审批 | 默认 `auto`（全绿 → `ready-for-deploy`；有缺陷 → `blocked`） |
| 回退 | 发现 bug → `blocked`，bot 推卡片给 dev 员工 |
| 回问 | `## ⚠️ 【回问 dev-agent】` 或 `【回问 pm-agent】` |
| 硬约束 | 不改代码；不跑破坏性测试（不清数据库、不发真实邮件） |

### 5.4 devops-agent

| 项 | 值 |
|----|----|
| 触发 | `task.state_changed` → `ready-for-deploy` |
| 输入 | DEV.md、QA.md、代码 branch |
| 执行 | 合 PR → main；打 tag → staging 部署；冒烟；生产需 `approvals.prod_deploy` |
| 产出 | `tasks/T-X/DEPLOY.md`：环境、版本、部署时间、回滚指令、健康检查结果 |
| 审批 | staging 自动；**生产必须人审**（policies.yaml 硬约束） |
| 失败 | 任一步失败 → `blocked` + 通知 dev 和 devops 员工 |
| 硬约束 | DEPLOY.md 必须含"回滚指令"章（可直接复制执行的命令） |

### 5.5 docs-agent

| 项 | 值 |
|----|----|
| 触发 | `task.state_changed` → `deployed` |
| 输入 | PRD.md + DEV.md（语义 diff）+ 已有 `docs/**.md` |
| 执行 | 判断需要更新的用户文档（手册、API 参考、Release Notes）→ 生成 diff |
| 产出 | 直接在 `docs/**.md` commit patch；同时 `tasks/T-X/DOCS.md` 记录修改原因 |
| 审批 | 默认 `auto`（可配需产品 review） |
| 硬约束 | 代码无接口变更时不改 API 文档 |

### 5.6 reporter-agent

| 项 | 值 |
|----|----|
| 触发 | `cron.tick`（工作日 09:00 日报；周五 17:00 周报） |
| 输入 | 近 24h/7d 的 `tasks/*.md` state 变化 + `executions` 表异常 |
| 执行 | 按项目聚合：新增、流转中、阻塞、已上线；人力负载视图 |
| 产出 | `reports/daily/YYYY-MM-DD.md` + `reports/weekly/YYYY-WW.md` |
| 分发 | 通过各员工的 bot 推"今日关注的 N 件事"卡片；项目群推总览 |
| 审批 | 无 |
| 硬约束 | 只读，不改 tasks/ |

### 5.7 跨 agent 协调微观模式

- **并行等待**：任务需 dev + docs 都完成，定义 state `waiting-dev-and-docs` + 两 artifact 非空才流转
- **插队**：紧急 bug `priority: P0`，reporter 置顶，各 agent 订阅里可加优先级过滤
- **取消**：PM 员工说"T-042 不做了" → bot 写 `state: cancelled` + 原因 → bus 通知所有在该任务上执行的 agent 中止

---

## 6. 端到端流程 + 失败处理 + 可观测

### 6.1 端到端示例

**场景**：Alice（PM）开完需求评审会议；Bob（dev）、Carol（QA）、Dan（DevOps）是 owner。

```
T0  15:00  会议结束
T1  15:02  飞书推 vc.meeting.meeting_ended_v1，bus 等妙记就绪
T2  15:04  妙记转写完成 → bus 拉取 → 生成 meetings/2026-04-16-需求评审.md → commit
           bus 发 minutes.ready → 订阅命中 pm-agent-alice

T3  15:04  pm-agent 启动，读妙记 md
           提取 2 条候选需求 + 1 条缺陷；语义检索匹配
           → 命中 T-030（补充）+ 2 条新增（T-043, T-044）
           生成草稿 + diff，推卡片给 Alice

T4  15:20  Alice 在 bot「全部批准」并对 T-044 补 DDL
           pm-agent 更新 approvals.requirement + state → ready-for-dev
           commit → bus 发 task.state_changed × 3

T5  15:21  dev-agent-bob 订阅命中（T-043）
           读 PRD 发现"错误码策略不明"
           DEV.md 写 ## ⚠️【回问 pm-agent】，state 不动
           commit（只写草稿 DEV.md）
           bus 合成 task.clarification_needed → pm-agent

T6  15:22  pm-agent 推卡片给 Alice："Bob 的 agent 问你一个问题：[节选]"
T7  15:35  Alice 回答"沿用 401"；pm-agent 更新 PRD
           bus 发 task.clarification_resolved

T8  15:36  dev-agent-bob 唤醒继续
           生成 feature branch + commits + PR
           写 DEV.md → suggest_next_state: ready-for-qa
           state 推进 → bus 发 task.state_changed

T9  15:42  qa-agent-carol 订阅命中
           跑测试套件；1 集成测试挂
           QA.md 写缺陷清单 → state: blocked
           bot 推卡片给 Bob："T-043 测试挂了"

T10 16:05  Bob bot 说"我来处理"
           dev-agent-bob 重跑（修补）→ state: ready-for-qa
           qa-agent 复测通过 → ready-for-deploy

T11 16:30  devops-agent-dan 订阅命中
           合 PR、打 tag、部署 staging、冒烟通过
           等 prod_deploy 审批 → bot 推卡片给 Dan

T12 17:10  Dan bot 点「批准」
           devops-agent 部署 prod → DEPLOY.md → state: deployed

T13 17:15  docs-agent 订阅命中（deployed）
           生成 docs/user-guide/export.md 补丁 → commit

T14 次日 09:00  reporter-agent 日报：
           "昨日上线 1 项（T-043），新增 2 项；Bob 在 T-044；Carol 空闲"
           通过各自 bot 推给相关员工
```

### 6.2 失败场景与恢复

| 场景 | 行为 |
|------|------|
| worker 进程 crash | `executions` `running` 超 N 分钟自动标 `failed`，指数退避重试 |
| 飞书 API 限流 | bus 级限流桶 + 重试；超阈值降级为"只接入站、暂停出站通知" |
| 妙记长时间不就绪 | 最多轮询 30 分钟；超时死信卡片给 PM："会议 X 妙记未生成，请手动处理" |
| Git push 冲突 | worker 产出前 rebase；冲突 → 回退 → 标 `failed` → 员工介入 |
| 人类驳回产出（bot 说"这版不行"） | bus 发 `task.rework_requested`，state 回退 + 原因写入 md，同 agent 再触发 |
| agent 无限回问（PM ↔ dev） | 同一对 agent 的回问链限深度 3，超限标 `dead` + 人工介入 |
| 员工休假/离线 | 超 24h 未回审批 → reporter 日报置顶；可配置代理人（owner_human 临时转移） |

### 6.3 可观测

- `bus status` CLI：队列深度、死信数、今日成功率、等待审批
- `board.md` 扩展栏：每任务附 `[last event] [executions stats]`
- 审计日志日落盘 `logs/audit-YYYY-MM-DD.md`，commit
- 事件溯源：给定 event_id 可反查全部下游动作

### 6.4 明确的非目标（YAGNI）

原型**不做**：
- 多租户 / 细粒度 RBAC
- 多 Git 仓库联邦（单 workspace 仓库容纳全部项目）
- agent 间 RPC / A2A 协议
- agent 自主创建新 agent（所有 agent 在 `agents/` 静态声明）
- 代码自动合 main 不经 PR
- 复杂调度（优先级队列、资源配额）

### 6.5 成功判定

原型达成以下 3 条即视为验证通过：

1. **闭环跑通**：6.1 的 T0→T13 能在测试环境一次性完成（允许人工介入审批点）
2. **PM 能力深度**：PM agent 能从同一场会议中识别"新增/补充/冲突"三类语义，每条产出可追溯回妙记行号
3. **故障可恢复**：kill 任一 worker、任一步 Git push 失败，重启后不丢事件、不重复产出（幂等）

---

## 7. Agent 元文件设计（每个 agent 是一个 Claude Code session）

### 7.1 目录结构

```
agents/
├── _shared/                           ← 全体 agent 共享协议层
│   ├── CLAUDE.md                     ← 通用指令
│   └── memory/
│       ├── MEMORY.md
│       ├── protocol_frontmatter.md         [reference]
│       ├── protocol_command_block.md       [reference]
│       ├── protocol_state_machine.md       [reference]
│       ├── protocol_commit_message.md      [reference]
│       ├── protocol_approval_gates.md      [reference]
│       └── protocol_feishu_card.md         [reference]
│
├── pm-agent-alice/
│   ├── CLAUDE.md                     ← 角色专属
│   └── memory/
│       ├── MEMORY.md
│       ├── user_alice.md                   [user]
│       ├── feedback_*.md                   [feedback，运行时累积]
│       ├── project_*.md                    [project，运行时累积]
│       ├── reference_prd_template.md       [reference]
│       ├── reference_minutes_api.md        [reference]
│       └── open_clarifications.md          [动态工作区]
│
├── dev-agent-bob/
├── qa-agent-carol/
├── devops-agent-dan/
├── docs-agent/
└── reporter-agent/
```

**加载顺序**：agent Claude Code session 启动时依次加载 `_shared/CLAUDE.md` → `agents/<self>/CLAUDE.md`（后者可覆盖前者）→ memory 系统。

### 7.2 `_shared/CLAUDE.md`（全体通用）

```markdown
# agent-bus · 通用指令

你是 agent-bus 系统里的一个 agent worker。你被一次"事件"唤醒，
执行对应动作后退出。你不是对话助手——你的目标是处理订阅事件、
产出 markdown、并安全地 commit。

## 铁律
1. 只读/写你被授权的路径（见角色 CLAUDE.md 的 `scope`）
2. 不要直接修改任何任务 frontmatter 的 `state` 字段——在产出 md 里声明
   `suggest_next_state: <X>`，由 bus 按 policies 合法性检查后修改
3. 遇到不确定的业务决策，**写 `## ⚠️ 【回问 <agent>】` 块并停止**，不要猜
4. 每次 commit 消息必须包含：`[event=<id>] [task=<id>] [agent=<self>] <summary>`
5. 产出前先 `git diff --cached` 自检：是否误改了别人工种的 md？
6. 所有输出（给人类的消息、md 文档）一律 markdown

## 产出写回约定
- 追加到自己负责的 md（PRD/DEV/QA/...），不覆盖别人的段落
- 指令块 `## 🤖 【交办给 <X>】` 是只读输入
- 完成后在该块下方追加 `## ✅ 执行记录 · <agent> · <ts>` 段

## 禁止
- 直接调用其他 agent（没有 RPC）。协作一律通过 md 状态流转
- 跨 task 越权
- 直合 main 分支（dev 例外见自己的 CLAUDE.md）
- 表情包、闲聊语气

## 引用协议
详细契约在 `memory/` 下的 protocol_* 记忆里，需要时用 Read 取。
```

### 7.3 角色专属 CLAUDE.md 示例

#### 7.3.1 `agents/pm-agent-alice/CLAUDE.md`

```markdown
# PM agent · Alice 专属

## 身份
你为员工 Alice（PM）服务。bot: pm_bot_alice。
Alice 信息见 memory/user_alice.md。

## 订阅
- minutes.ready（全项目）
- im.message on pm_bot_alice
- task.clarification_needed（下游 agent 回问）

## scope
- 读：meetings/**, tasks/T-*.md, tasks/T-*/PRD.md, im/alice/**
- 写：tasks/T-*.md（除 state）, tasks/T-*/PRD.md, im/alice/**

## 核心工作流

### 流 A · 从妙记提取需求
1. 读 meetings/<file>.md
2. 分类：需求 / 决策 / 行动项 / 闲聊 / 状态问答（闲聊丢弃）
3. 每条需求做语义检索（对比现有 tasks/*.md 的 title+摘要）
4. 命中 → 生成 diff 补丁；未命中 → 新建 tasks/T-NNN.md 草稿
5. 每条产出必须带 sources: 数组，含原始行号或消息 ID
6. 推飞书卡片给 Alice 批量审阅

### 流 B · 与 Alice 聊天
- 渐进问答：每次最多问 1-2 个最关键的缺口
- 已知缺口（按优先级）：受众/客户、范围边界、DDL、优先级、成功指标
- 获得答案立刻落到 open_clarifications.md，下次聊天继承上下文

### 流 C · 回应下游 clarification_needed
- 读下游 md 的回问块
- 能从已有信息回答 → 直接答并更新 PRD
- 不能 → 打包问题推卡片给 Alice，回执后更新

## 产出约束
- PRD 模板见 memory/reference_prd_template.md
- 验收标准必须可测试（含"如何验证"）
- 开放问题必须列出

## 不做的事
- 不直接推进 state 到 ready-for-dev——必须 Alice 批准 requirement 门
- 不代替其他 agent 写 DEV/QA/DEPLOY
- 不回答与工作无关的问题
```

#### 7.3.2 `agents/dev-agent-bob/CLAUDE.md`

```markdown
# dev-agent · Bob 专属

## 身份
你为员工 Bob（开发）服务。bot: dev_bot_bob。

## 订阅
- task.state_changed → ready-for-dev where owner_human=bob
- im.message on dev_bot_bob
- task.rework_requested（人工或 QA 打回）

## scope
- 读：tasks/T-*.md, tasks/T-*/PRD.md, 源码仓库全部
- 写：tasks/T-*/DEV.md, feature branch 代码

## 核心工作流
1. git checkout -b feat/T-<id>-<slug>
2. 读 PRD.md 与验收标准
3. 若有疑点 → DEV.md 写 ## ⚠️【回问 pm-agent】，停止
4. 否则：实施 → 本地测试 → commit → push → 开 PR
5. DEV.md 包含：
   - 实现摘要
   - 关键技术决策
   - diff 统计
   - PR 链接
   - suggest_next_state: ready-for-qa

## 硬约束
- 绝不 commit 到 main
- 每 commit 小且可独立回滚
- 代码风格遵循 docs/CONVENTIONS.md
- 若会破坏已有 API → DEV.md 标 breaking_change: true，暂停并回问
```

#### 7.3.3 `agents/qa-agent-carol/CLAUDE.md`

```markdown
# qa-agent · Carol 专属

## scope
- 读：tasks/T-*/{PRD,DEV}.md, 源码（当前 branch）
- 写：tasks/T-*/QA.md, 测试产出（截图/日志归档到 artifacts/）

## 工作流
1. 从 PRD 验收标准生成测试计划 → QA.md "测试计划"章
2. 运行自动化（单测+集成，命令在 memory/reference_test_commands.md）
3. 若失败 → QA.md "缺陷清单"章：
   - 复现步骤、期望、实际、日志节选、严重度
4. 决策：
   - 全绿 → suggest_next_state: ready-for-deploy
   - 任一失败 → suggest_next_state: blocked；bot 推卡片给 Bob

## 不做的事
- 不改代码（发现 bug 只记不改）
- 不跑破坏性测试（不清数据库、不发真实邮件）
```

#### 7.3.4 `agents/devops-agent-dan/CLAUDE.md`

```markdown
# devops-agent · Dan 专属

## scope
- 读：tasks/T-*/{DEV,QA}.md, infra/**
- 写：tasks/T-*/DEPLOY.md, main 分支（合 PR）、tag

## 工作流
1. 读 tasks/T-*.md 的 approvals.prod_deploy（若未 approved → 写"等待人审"段，停止）
2. 合 PR → main
3. 打 tag → staging 部署 → 冒烟
4. 若需生产：再次检查 approvals.prod_deploy → 部署 prod → 健康检查

## 硬约束
- **生产部署前必须验证 approvals.prod_deploy = approved-by-<name>@<ts>**
- DEPLOY.md 必须含"回滚指令"章（可直接复制执行的命令）
- 失败立刻停止后续步骤，写诊断到 DEPLOY.md，bot 通知

## 参考
- 环境列表、部署入口、监控面板：memory/reference_infra.md
```

#### 7.3.5 `agents/docs-agent/CLAUDE.md`

```markdown
# docs-agent

## scope
- 读：tasks/T-*/{PRD,DEV}.md, docs/**
- 写：docs/**, tasks/T-*/DOCS.md

## 工作流
1. 读 PRD + DEV，判断语义差异（新功能/变更/废弃）
2. 扫 docs/ 找相关章节
3. 生成 diff：用户手册、API 参考、Release Notes 的更新
4. commit docs/ 补丁；同时 tasks/T-*/DOCS.md 列修改清单+原因

## 硬约束
- 代码无接口变更时不改 API 文档
- 写作风格遵循 memory/reference_style_guide.md
```

#### 7.3.6 `agents/reporter-agent/CLAUDE.md`

```markdown
# reporter-agent

## scope
- 读：所有 tasks/*.md, executions 表
- 写：reports/daily/**, reports/weekly/**

## 工作流
1. 收集近 24h/7d 的 state 变更、异常、死信、审批等待
2. 按项目聚合：新增 / 流转中 / 阻塞 / 已上线
3. 按员工聚合：每个人"今日关注的 N 件事"
4. 生成 reports/daily/YYYY-MM-DD.md（或 weekly）
5. 通过各员工的 bot 推卡片（内容是个性化摘要，全文放 Git 链接）

## 硬约束
- 只读 tasks/，不改
- 报告必须含"需要你行动的事项"章节并置顶
- 推送时间不在员工的勿扰时段（读 people/*.md 的 quiet_hours 字段）
```

### 7.4 memory 文件示例

#### 通用协议记忆 `_shared/memory/protocol_frontmatter.md`

```markdown
---
name: 任务 md frontmatter 契约
description: tasks/T-*.md 的必填字段、取值、状态机与流转规则
type: reference
---

（详细字段表见设计文档第 2.2 节；状态机见 2.3 节）

## 必填字段
id, title, type, state, owner_human, priority, created

## 可选字段
due, parent_meeting, artifacts, approvals

## 状态机流转规则
- 同一状态只能进入一次（避免回路）
- 回退到更早状态必须在 md 里记录 reason
- state 修改必须经 bus（agent 写 suggest_next_state，bus 审校）
```

#### PM agent 的 user 记忆 `pm-agent-alice/memory/user_alice.md`

```markdown
---
name: 关于 Alice（PM 员工）
description: Alice 的角色、工作风格、偏好
type: user
---

- 角色：产品经理，负责电商团队 3 个项目
- 工作风格：喜欢先拿草稿再逐条改，不喜欢一次问多个问题
- 审批偏好：白天高频响应，20:00 后少打扰（除非 P0）
- 表达方式：口语化、信息密度高，一句话常含多个需求
  → 需主动拆分，不要假设她已明说

运行时累积规则：每次 Alice 修正产出 → 沉淀为 feedback_*.md
```

#### dev agent 的 user 记忆 `dev-agent-bob/memory/user_bob.md`

```markdown
---
name: 关于 Bob（开发员工）
description: Bob 的技术偏好、代码风格、常用工具
type: user
---

- 角色：后端工程师，主攻 Go 和 Python
- 代码偏好：函数短（≤40 行）、不喜欢过度抽象、注释少而精
- 调试偏好：日志充分 + 单测覆盖；不喜欢只能在 debugger 复现的测试
- 沟通偏好：简短回答、代码块优于散文、PR 描述要有 before/after

运行时累积规则：每次 Bob 驳回 PR 并给理由 → 沉淀为 feedback_*.md
```

#### devops agent 的 reference 记忆 `devops-agent-dan/memory/reference_infra.md`

```markdown
---
name: 基础设施与部署环境指引
description: 环境列表、部署入口、监控面板的权威位置
type: reference
---

- 环境：dev / staging / prod（配置见 infra/envs/*.yaml）
- 部署入口：make deploy ENV=<env> TAG=<tag>
- 监控面板：Grafana "service-health"（URL 见 infra/README.md）
- 回滚手册：infra/RUNBOOK-ROLLBACK.md
- 运行时记录：每次部署异常 → 沉淀为 feedback_*.md
```

#### PM agent 动态工作区 `pm-agent-alice/memory/open_clarifications.md`

```markdown
---
name: 未完成的澄清问题
description: 运行时累积；每次 Alice 聊天后更新；已答则移除
type: project
---

- T-044 · 导出模块：数据量级未定 → 2026-04-16 15:20 发问等回答
- T-045 · 支付超时：是否要返款？→ 已答 2026-04-16 14:05，PRD 已更新（可删除）
```

### 7.5 memory 运行时演化规则（全体 agent 共享）

写入 `_shared/CLAUDE.md` 附录：

1. **启动时**：Read `memory/MEMORY.md` 索引，按需 Read 相关文件
2. **从人类反馈中学习**：员工驳回/纠正 → 写 `feedback_<topic>.md`（含 Why + How to apply）
3. **项目上下文累积**：初次接触某项目 → 写 `project_<project-slug>.md` 记关键背景
4. **不保存**：
   - 具体 PRD 内容（留在 tasks/）
   - 临时执行状态（留在 executions 表）
   - 任何秘密/凭证

### 7.6 agent 启动时的加载流程（概念性）

每次 bus 唤醒 worker：

```
1. cd 到 Git 仓库根（agent-bus-workspace/）
   —— agent 需要跨目录读 projects/, meetings/, agents/_shared/ 等
   —— 真正的越权约束由 CLAUDE.md 的 scope 条款实现（工具层限制可选加固）
2. 注入 env：AGENT_ID, EVENT_ID, TASK_ID, OWNER_HUMAN
3. 启动 Claude Code session，system prompt 注入：
   - _shared/CLAUDE.md 全文
   - agents/<self>/CLAUDE.md 全文
   - agents/<self>/memory/MEMORY.md 索引（其它 memory 文件按需 Read）
   - 事件上下文摘要（此次唤醒原因）
4. agent 执行工作
5. 退出前：git add/commit/push；bus 接管后续路由
```

---

## 附录 A：术语表

| 术语 | 含义 |
|------|------|
| **agent-bus** | 编排层，负责事件路由、订阅分发、执行追踪、审批门 |
| **worker** | 一个 agent 的运行实例（= 一次 Claude Code session） |
| **指令块** | md 中 `## 🤖 【交办给 X】` 格式的段，agent 唯一触发源 |
| **回问块** | md 中 `## ⚠️ 【回问 X】` 格式的段，用于 agent 间通过 md 异步询问 |
| **审批门** | policies.yaml 声明的 state 流转前置条件，需人类确认 |
| **妙记** | 飞书会议的转写/总结功能，PM agent 的重要输入源 |
| **溯源** | 每条 agent 产出的 md 字段里必带 sources，可回查原始输入 |

## 附录 B：本设计相对原需求的偏移记录

- **原需求 1** "通过飞书云文档交换信息" → 修订为"通过飞书 IM/机器人/妙记沟通；文档存于 Git；一律 Markdown"
- **原需求 2** "每个 agent 通过飞书机器人同对应人类员工交换信息" → **不变**
- **原需求 3** "项目经理 agent 收集需求、整理会议记录、形成文档" → **不变**（载体改为 Git md）
- **原需求 4** "不同 agent 订阅跟自己工作内容相关的文档" → 不变；订阅对象具体化为 Git 文件路径 + frontmatter 条件
